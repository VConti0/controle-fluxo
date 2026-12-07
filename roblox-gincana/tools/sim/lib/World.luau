-- Motor de mentira do simulador: carrega o lugar (build/gincana.rbxlx), embrulha cada Instance do Lune
-- num proxy que acrescenta só o que está em Members.luau, e roda o Script do servidor e o LocalScript
-- de cada cliente com ambiente próprio por lado. Relógio virtual em quadros de 1/60 s.
--
-- Uma árvore só para servidor e clientes (sem replicação de verdade): o que um lado escreve o outro vê
-- na hora. Remotes chegam no quadro seguinte, com os argumentos copiados.

local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Scheduler = require("./Scheduler")
local Signal = require("./Signal")
local Members = require("./Members")

local Vector3 = roblox.Vector3
local Vector2 = roblox.Vector2
local CFrame = roblox.CFrame
local Enum = roblox.Enum

local nativeTypeof = typeof

local World = {}
World.__index = World

-- Valores padrão do Roblox para propriedades que o banco do Lune tem, mas sem valor padrão (ler
-- dá erro). São gravados direto na instância do Lune quando ela é criada ou carregada.
local NATIVE_DEFAULTS: { [string]: { [string]: any } } = {
	BasePart = {
		AssemblyLinearVelocity = Vector3.zero,
		AssemblyAngularVelocity = Vector3.zero,
	},
	Humanoid = {
		Sit = false,
		Jump = false,
		PlatformStand = false,
		MoveDirection = Vector3.zero,
		WalkToPoint = Vector3.zero,
		CameraOffset = Vector3.zero,
		TargetPoint = Vector3.zero,
	},
	Attachment = {
		Axis = Vector3.new(1, 0, 0),
		SecondaryAxis = Vector3.new(0, 1, 0),
	},
	Lighting = {
		ClockTime = 14,
		ShadowColor = roblox.Color3.new(0.7, 0.7, 0.72),
	},
}

local VIEWPORT_DEFAULT = Vector2.new(1280, 720)
-- O CoreScript do Roblox só aceita SetCore("ResetButtonCallback") um pouco depois de o cliente subir.
local SETCORE_READY_SECONDS = 0.2
local INFINITE_YIELD_SECONDS = 5

-- Lista de classes da Instance (a própria e as superclasses), memorizada.
local function makeClassChain(db)
	local cache = {}
	return function(className: string): { string }
		local chain = cache[className]
		if chain then
			return chain
		end
		chain = {}
		local class = db:GetClass(className)
		while class do
			table.insert(chain, class.Name)
			class = if class.Superclass then db:GetClass(class.Superclass) else nil
		end
		cache[className] = chain
		return chain
	end
end

local function deepCopy(value: any, seen: { [any]: any }?): any
	if type(value) ~= "table" then
		return value
	end
	local memo = seen or {}
	if memo[value] then
		error("tabela com ciclo não pode atravessar um remote", 0)
	end
	memo[value] = true
	local out = {}
	for k, v in value do
		if type(v) == "function" or type(v) == "thread" then
			-- O Roblox descarta funções e linhas em remotes.
			continue
		end
		out[deepCopy(k, memo)] = deepCopy(v, memo)
	end
	memo[value] = nil
	return out
end

function World.new(options: { [string]: any }?)
	local opts = options or {}
	local self = setmetatable({}, World)
	self.dt = 1 / 60
	self.T0 = 1700000000 -- base do GetServerTimeNow
	self.clockBase = 1000 -- base do os.clock virtual
	self.logs = {}
	self.remoteLog = {}
	self.phaseLog = {}
	self.attrHooks = {}
	self.echo = opts.echo == true
	self.rawOf = {}
	self.proxyOf = {}
	self.data = {}
	self.classOf = {}
	self.memberCache = {}
	self.nativeMethodCache = {}
	self.safeProp = {}
	self.dbPropCache = {}
	self.remoteQueue = {}
	self.pendingRemote = {}
	self.clients = {}
	self.touchWatch = {}
	self.contacts = {}
	self.movers = {}
	self.tagAdded = {}
	self.tagRemoved = {}
	self.collisionGroups = { Default = true }
	self.collidable = {}
	self.sideOfPlayer = {}
	self.compiled = {}
	self.humanoidStates = {}
	self.workarounds = {}
	self.dataStoreFailures = 0
	self.dataStoreBudget = 100

	self.sched = Scheduler.new(function(side, message, traceback)
		self:_log(side, "error", message, traceback)
	end)

	self.db = roblox.getReflectionDatabase()
	self.chainOf = makeClassChain(self.db)
	self:_checkMembers()

	math.randomseed(opts.seed or 1)
	local bytes = fs.readFile(opts.place or "build/gincana.rbxlx")
	self.gameRaw = roblox.deserializePlace(bytes)
	for _, d in self.gameRaw:GetDescendants() do
		self:_initDefaults(d)
	end
	if opts.config then
		-- Troca valores de ReplicatedStorage.Shared.Config antes de o jogo compilá-lo: { CHAVE = "literal Luau" }.
		local cfg = self.gameRaw:GetService("ReplicatedStorage").Shared.Config
		local source = cfg.Source
		for key, literal in opts.config do
			local count
			source, count = string.gsub(source, "(\n%s*" .. key .. " = )[^\n]*,\n", function(prefix)
				return prefix .. literal .. ",\n"
			end)
			assert(count == 1, `config: {key} não encontrado em Config.luau`)
		end
		cfg.Source = source
	end
	self.workspaceRaw = self.gameRaw:GetService("Workspace")
	self.playersRaw = self.gameRaw:GetService("Players")
	self.runServiceRaw = self.gameRaw:GetService("RunService")
	self.collectionRaw = self.gameRaw:GetService("CollectionService")
	for _, name in { "ReplicatedStorage", "ServerStorage", "ServerScriptService", "StarterPlayer", "StarterGui", "Lighting", "PhysicsService" } do
		self:_initDefaults(self.gameRaw:GetService(name))
	end

	self.server = { kind = "server", name = "servidor", modules = {}, dead = false }
	self.game = self:wrap(self.gameRaw)
	self.workspace = self:wrap(self.workspaceRaw)
	return self
end

-- Conferência da lista explícita: classe e propriedade têm de existir no banco do Roblox; todo
-- membro listado tem implementação aqui, e nada é implementado fora da lista.
function World:_checkMembers()
	local impl = self:_impl()
	self.impl = impl
	for className, members in Members do
		local class = self.db:GetClass(className)
		assert(class, `Members.luau: classe {className} não existe no Roblox`)
		for name, kind in members do
			assert(impl[className] and impl[className][name], `Members.luau: {className}.{name} sem implementação`)
			assert(impl[className][name].kind == kind, `Members.luau: {className}.{name} declarado {kind}`)
			if kind == "prop" then
				local found = false
				for _, c in self.chainOf(className) do
					if self.db:GetClass(c).Properties[name] then
						found = true
					end
				end
				assert(found, `Members.luau: propriedade {className}.{name} não existe no Roblox`)
			end
		end
	end
	for className, members in impl do
		for name in members do
			assert(Members[className] and Members[className][name], `World: {className}.{name} implementado fora da lista`)
		end
	end
end

-- Registro ------------------------------------------------------------------------------------------

function World:_log(side: any, kind: string, text: string, extra: string?)
	local entry = {
		t = self.sched.now,
		side = if side then side.name else "simulador",
		kind = kind,
		text = text,
		extra = extra,
	}
	table.insert(self.logs, entry)
	if self.echo or kind == "workaround" then
		print(self:formatLog(entry))
	end
end

function World:formatLog(entry): string
	local line = string.format("[%7.2f %s] %s: %s", entry.t, entry.side, entry.kind, entry.text)
	if entry.kind == "error" and entry.extra then
		line ..= "\n" .. string.gsub(entry.extra, "\n$", "")
	end
	return line
end

function World:logsOf(kind: string): { any }
	local out = {}
	for _, entry in self.logs do
		if entry.kind == kind then
			table.insert(out, entry)
		end
	end
	return out
end

-- Contorno visível de defeito de outra equipe (o relatório lista todos).
function World:workaround(text: string)
	table.insert(self.workarounds, text)
	self:_log(nil, "workaround", "CONTORNO NO SIMULADOR: " .. text)
end

-- Proxies -------------------------------------------------------------------------------------------

function World:_data(raw)
	local d = self.data[raw]
	if not d then
		d = { signals = {}, attrSignals = {}, propSignals = {}, waiters = {} }
		self.data[raw] = d
	end
	return d
end

function World:_initDefaults(raw)
	local className = raw.ClassName
	for _, c in self.chainOf(className) do
		local defaults = NATIVE_DEFAULTS[c]
		if defaults then
			for name, value in defaults do
				local ok = pcall(function()
					return raw[name]
				end)
				if not ok then
					raw[name] = value
				end
			end
		end
	end
end

function World:unwrap(value: any): any
	local raw = self.rawOf[value]
	if raw ~= nil then
		return raw
	end
	return value
end

function World:wrap(raw: any): any
	if raw == nil then
		return nil
	end
	local proxy = self.proxyOf[raw]
	if proxy then
		return proxy
	end
	proxy = newproxy(true)
	local mt = getmetatable(proxy)
	local world = self
	local className = raw.ClassName
	self.classOf[raw] = className
	mt.__index = function(_, key)
		return world:_index(raw, className, key)
	end
	mt.__newindex = function(_, key, value)
		world:_newindex(raw, className, key, value)
	end
	mt.__tostring = function()
		return raw.Name
	end
	mt.__metatable = "The metatable is locked"
	self.proxyOf[raw] = proxy
	self.rawOf[proxy] = raw
	return proxy
end

function World:wrapValue(value: any): any
	local basic = type(value)
	if basic ~= "userdata" and basic ~= "table" then
		return value
	end
	local t = nativeTypeof(value)
	if t == "Instance" then
		return self:wrap(value)
	elseif t == "table" then
		local out = {}
		for k, v in value do
			out[k] = if nativeTypeof(v) == "Instance" then self:wrap(v) else v
		end
		return out
	end
	return value
end

function World:_member(className: string, key: string)
	local cache = self.memberCache[className]
	if not cache then
		cache = {}
		self.memberCache[className] = cache
	end
	local entry = cache[key]
	if entry == nil then
		entry = false
		for _, c in self.chainOf(className) do
			local members = self.impl[c]
			if members and members[key] then
				entry = members[key]
				entry.owner = entry.owner or c
				break
			end
		end
		cache[key] = entry
	end
	return entry
end

function World:_isDbProp(className: string, key: string)
	local cache = self.dbPropCache[className]
	if not cache then
		cache = {}
		self.dbPropCache[className] = cache
	end
	local hit = cache[key]
	if hit ~= nil then
		return hit or nil
	end
	local found = false
	for _, c in self.chainOf(className) do
		local prop = self.db:GetClass(c).Properties[key]
		if prop then
			found = { Scriptability = prop.Scriptability, Datatype = prop.Datatype }
			break
		end
	end
	cache[key] = found
	return found or nil
end

local function getRaw(raw, key)
	return raw[key]
end

local function setRaw(raw, key, value)
	raw[key] = value
end

local function translateError(className: string, key: string, err: any, fullName: string): string
	local text = tostring(err)
	if string.find(text, "is not a valid member", 1, true) then
		return `não implementado no simulador: {className}.{key} (ou "{key}" não é membro nem filho de {fullName})`
	elseif string.find(text, "missing default value", 1, true) then
		return `propriedade sem valor no simulador: {className}.{key}`
	elseif string.find(text, "malformed property info", 1, true) then
		return `propriedade não legível no simulador: {className}.{key}`
	end
	return (string.gsub(text, "\n%[Stack Begin%].*", ""))
end

function World:_index(raw, className: string, key: any)
	if type(key) ~= "string" then
		error(`índice inválido em {className}: {tostring(key)}`, 3)
	end
	local member = self:_member(className, key)
	if member then
		if member.kind == "method" then
			return member.public
		elseif member.kind == "event" then
			return self:_signal(raw, key, member).public
		else
			return member.get(self, raw)
		end
	end
	local safe = self.safeProp[className]
	if safe and safe[key] then
		local v = raw[key]
		if nativeTypeof(v) == "Instance" then
			return self:wrap(v)
		end
		return v
	end
	local methodCache = self.nativeMethodCache[className]
	if methodCache and methodCache[key] then
		return methodCache[key]
	end
	local ok, value = pcall(getRaw, raw, key)
	if not ok then
		error(translateError(className, key, value, raw:GetFullName()), 3)
	end
	if type(value) == "function" then
		local world = self
		local native = value
		local rawOf = self.rawOf
		local wrapper = function(selfArg, ...)
			local selfRaw = rawOf[selfArg]
			if selfRaw == nil then
				error(`{className}.{key} precisa ser chamado com ':'`, 2)
			end
			local n = select("#", ...)
			if n <= 2 then
				-- caminho rápido (quase todas as chamadas): até 2 argumentos, até 2 resultados
				local a, b = ...
				local ra = if a ~= nil then rawOf[a] else nil
				local rb = if b ~= nil then rawOf[b] else nil
				if ra == nil then
					ra = a
				end
				if rb == nil then
					rb = b
				end
				local okCall, r1, r2 = pcall(native, selfRaw, ra, rb)
				if not okCall then
					error(translateError(className, key, r1, selfRaw:GetFullName()), 2)
				end
				if r2 == nil then
					return world:wrapValue(r1)
				end
				return world:wrapValue(r1), world:wrapValue(r2)
			end
			local args = table.pack(...)
			for i = 1, n do
				local r = world.rawOf[args[i]]
				if r ~= nil then
					args[i] = r
				end
			end
			local results = table.pack(pcall(native, selfRaw, table.unpack(args, 1, n)))
			if not results[1] then
				error(translateError(className, key, results[2], selfRaw:GetFullName()), 2)
			end
			for i = 2, results.n do
				results[i] = world:wrapValue(results[i])
			end
			return table.unpack(results, 2, results.n)
		end
		if not methodCache then
			methodCache = {}
			self.nativeMethodCache[className] = methodCache
		end
		methodCache[key] = wrapper
		return wrapper
	end
	if self:_isDbProp(className, key) then
		safe = self.safeProp[className]
		if not safe then
			safe = {}
			self.safeProp[className] = safe
		end
		safe[key] = true
	end
	if nativeTypeof(value) == "Instance" then
		return self:wrap(value)
	end
	return value
end

function World:_newindex(raw, className: string, key: any, value: any)
	if type(key) ~= "string" then
		error(`índice inválido em {className}: {tostring(key)}`, 3)
	end
	local rawValue = self:unwrap(value)
	local member = self:_member(className, key)
	if member then
		if member.kind ~= "prop" then
			error(`{className}.{key} não pode ser atribuído`, 3)
		end
		if not member.set then
			error(`Unable to assign property {key}. Property is read only`, 3)
		end
		member.set(self, raw, rawValue)
		self:_propChanged(raw, key)
		return
	end
	if key == "Parent" then
		self:_setParent(raw, rawValue, 4)
		return
	end
	local prop = self:_isDbProp(className, key)
	if prop and prop.Scriptability ~= "ReadWrite" then
		error(`Unable to assign property {key}. Property is read only`, 3)
	end
	local d = self.data[raw]
	if d and d.destroyed and key == "Parent" then
		error(`The Parent property of {raw.Name} is locked`, 3)
	end
	local old
	local watched = d and d.propSignals[key]
	if watched then
		old = raw[key]
	end
	local ok, err = pcall(setRaw, raw, key, rawValue)
	if not ok then
		error(translateError(className, key, err, raw:GetFullName()), 3)
	end
	if watched and old ~= rawValue then
		self:_propChanged(raw, key)
	end
end

function World:_propChanged(raw, key: string)
	local d = self.data[raw]
	local sig = d and d.propSignals[key]
	if sig then
		Signal.fire(sig, nil)
	end
end

function World:_signal(raw, name: string, member: any?)
	local d = self:_data(raw)
	local sig = d.signals[name]
	if not sig then
		local className = self.classOf[raw] or raw.ClassName
		sig = Signal.new(self.sched, `{className}.{name}`, member and member.guard)
		d.signals[name] = sig
		if member and member.onCreate then
			member.onCreate(self, raw, sig)
		end
	end
	return sig
end

-- Árvore: Parent, sinais de filho/descendente e etiquetas --------------------------------------------

function World:_inGame(raw): boolean
	return raw == self.gameRaw or raw:IsDescendantOf(self.gameRaw)
end

function World:_subtree(raw): { any }
	local list = { raw }
	for _, d in raw:GetDescendants() do
		table.insert(list, d)
	end
	return list
end

function World:_fireTagSignals(list: { any }, added: boolean)
	local signals = if added then self.tagAdded else self.tagRemoved
	if next(signals) == nil then
		return
	end
	for _, inst in list do
		for _, tag in inst:GetTags() do
			local sig = signals[tag]
			if sig then
				local proxy = self:wrap(inst)
				local hidden = self:_hiddenFromClients(inst)
				Signal.fire(sig, function(side)
					return side == nil or side.kind == "server" or not hidden
				end, proxy)
			end
		end
	end
end

-- O cliente não enxerga ServerStorage nem ServerScriptService (só para as etiquetas; o resto da árvore
-- é compartilhado).
function World:_hiddenFromClients(raw): boolean
	local ss = self.gameRaw:FindFirstChildOfClass("ServerStorage")
	local sss = self.gameRaw:FindFirstChildOfClass("ServerScriptService")
	return (ss ~= nil and raw:IsDescendantOf(ss)) or (sss ~= nil and raw:IsDescendantOf(sss))
end

function World:_setParent(raw, newParent, level: number?)
	local d = self.data[raw]
	if d and d.destroyed then
		error(`The Parent property of {raw.Name} is locked, current parent: NULL, new parent {if newParent then newParent.Name else "NULL"}`, level or 3)
	end
	if newParent ~= nil and nativeTypeof(newParent) ~= "Instance" then
		error(`Parent precisa ser Instance, recebeu {nativeTypeof(newParent)}`, level or 3)
	end
	if newParent ~= nil and (newParent == raw or newParent:IsDescendantOf(raw)) then
		error(`Attempt to set {raw:GetFullName()} as its own parent`, level or 3)
	end
	local oldParent = raw.Parent
	if oldParent == newParent then
		return
	end
	local wasInGame = oldParent ~= nil and self:_inGame(oldParent)
	local subtree = self:_subtree(raw)

	if oldParent then
		-- DescendantRemoving antes de sair (como no Roblox)
		local ancestor = oldParent
		while ancestor do
			local ad = self.data[ancestor]
			local sig = ad and ad.signals.DescendantRemoving
			if sig then
				for _, inst in subtree do
					Signal.fire(sig, nil, self:wrap(inst))
				end
			end
			ancestor = ancestor.Parent
		end
	end

	raw.Parent = newParent
	local isInGame = newParent ~= nil and self:_inGame(newParent)

	if oldParent then
		local od = self.data[oldParent]
		if od and od.signals.ChildRemoved then
			Signal.fire(od.signals.ChildRemoved, nil, self:wrap(raw))
		end
	end
	if newParent then
		local nd = self:_data(newParent)
		if nd.signals.ChildAdded then
			Signal.fire(nd.signals.ChildAdded, nil, self:wrap(raw))
		end
		-- WaitForChild
		local waiters = nd.waiters[raw.Name]
		if waiters then
			nd.waiters[raw.Name] = nil
			for _, w in waiters do
				if not w.done then
					w.done = true
					self.sched:defer(w.side, w.co, self:wrap(raw))
				end
			end
		end
		local ancestor = newParent
		while ancestor do
			local ad = self.data[ancestor]
			local sig = ad and ad.signals.DescendantAdded
			if sig then
				for _, inst in subtree do
					Signal.fire(sig, nil, self:wrap(inst))
				end
			end
			ancestor = ancestor.Parent
		end
	end
	for _, inst in subtree do
		local id = self.data[inst]
		if id and id.signals.AncestryChanged then
			Signal.fire(id.signals.AncestryChanged, nil, self:wrap(raw), self:wrap(newParent))
		end
	end
	if wasInGame ~= isInGame then
		self:_fireTagSignals(subtree, isInGame)
	end
	if self.sched.depth == 0 then
		self.sched:flush()
	end
end

function World:_destroy(raw)
	local d = self:_data(raw)
	if d.destroyed then
		return
	end
	local subtree = self:_subtree(raw)
	-- Destroying roda na hora (não é adiado no Roblox).
	for _, inst in subtree do
		local id = self.data[inst]
		local sig = id and id.signals.Destroying
		if sig then
			for _, conn in table.clone(sig.connections) do
				if conn.connected then
					self.sched:spawn(conn.side, conn.fn)
				end
			end
		end
	end
	if raw.Parent ~= nil then
		self:_setParent(raw, nil)
	end
	for _, inst in subtree do
		local id = self:_data(inst)
		id.destroyed = true
		for _, sig in id.signals do
			Signal.disconnectAll(sig)
		end
		for _, sig in id.attrSignals do
			Signal.disconnectAll(sig)
		end
		for _, sig in id.propSignals do
			Signal.disconnectAll(sig)
		end
	end
end

function World:_setAttribute(raw, name: string, value: any)
	local old = raw:GetAttribute(name)
	local ok, err = pcall(function()
		raw:SetAttribute(name, value)
	end)
	if not ok then
		error(translateError(raw.ClassName, "SetAttribute", err, raw:GetFullName()), 3)
	end
	if old == value then
		return
	end
	for _, hook in self.attrHooks do
		hook(raw, name, value, old)
	end
	local d = self.data[raw]
	if d then
		if d.signals.AttributeChanged then
			Signal.fire(d.signals.AttributeChanged, nil, name)
		end
		local sig = d.attrSignals[name]
		if sig then
			Signal.fire(sig, nil)
		end
	end
end

function World:_addTag(raw, tag: string)
	if raw:HasTag(tag) then
		return
	end
	raw:AddTag(tag)
	if self:_inGame(raw) then
		local sig = self.tagAdded[tag]
		if sig then
			local hidden = self:_hiddenFromClients(raw)
			Signal.fire(sig, function(side)
				return side == nil or side.kind == "server" or not hidden
			end, self:wrap(raw))
		end
	end
end

function World:_removeTag(raw, tag: string)
	if not raw:HasTag(tag) then
		return
	end
	raw:RemoveTag(tag)
	if self:_inGame(raw) then
		local sig = self.tagRemoved[tag]
		if sig then
			Signal.fire(sig, nil, self:wrap(raw))
		end
	end
end

-- Lados ---------------------------------------------------------------------------------------------

function World:currentSide()
	return self.sched.current
end

local function sideFilter(target)
	return function(side)
		return side == target
	end
end

local function isServer(side)
	return side ~= nil and side.kind == "server"
end

local function requireSide(world, kind: string, what: string)
	local side = world.sched.current
	if side == nil or side.kind ~= kind then
		local here = if side then side.name else "fora de um script"
		error(`{what} só pode ser usado no {if kind == "server" then "servidor" else "cliente"} (chamado em: {here})`, 4)
	end
	return side
end

-- Física mínima -------------------------------------------------------------------------------------

local function partAabb(raw)
	local cf = raw.CFrame
	local size = raw.Size
	local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local ex = math.abs(r.X) * hx + math.abs(u.X) * hy + math.abs(l.X) * hz
	local ey = math.abs(r.Y) * hx + math.abs(u.Y) * hy + math.abs(l.Y) * hz
	local ez = math.abs(r.Z) * hx + math.abs(u.Z) * hy + math.abs(l.Z) * hz
	local p = cf.Position
	return p.X - ex, p.Y - ey, p.Z - ez, p.X + ex, p.Y + ey, p.Z + ez
end

local TOUCH_EPSILON = 0.05

local function aabbOverlap(a, b): boolean
	return a[1] <= b[4] + TOUCH_EPSILON
		and b[1] <= a[4] + TOUCH_EPSILON
		and a[2] <= b[5] + TOUCH_EPSILON
		and b[2] <= a[5] + TOUCH_EPSILON
		and a[3] <= b[6] + TOUCH_EPSILON
		and b[3] <= a[6] + TOUCH_EPSILON
end

function World:pivotOf(raw): any
	if raw:IsA("BasePart") then
		return raw.CFrame * raw.PivotOffset
	end
	local primary = raw:IsA("Model") and raw.PrimaryPart or nil
	if primary then
		return primary.CFrame * primary.PivotOffset
	end
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	for _, d in raw:GetDescendants() do
		if d:IsA("BasePart") then
			local a, b, c, e, f, g = partAabb(d)
			minX, minY, minZ = math.min(minX, a), math.min(minY, b), math.min(minZ, c)
			maxX, maxY, maxZ = math.max(maxX, e), math.max(maxY, f), math.max(maxZ, g)
		end
	end
	if minX == math.huge then
		return CFrame.new()
	end
	return CFrame.new((minX + maxX) / 2, (minY + maxY) / 2, (minZ + maxZ) / 2)
end

function World:pivotTo(raw, target)
	if raw:IsA("BasePart") then
		raw.CFrame = target * raw.PivotOffset:Inverse()
		return
	end
	local offset = target * self:pivotOf(raw):Inverse()
	for _, d in raw:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = offset * d.CFrame
		end
	end
end

local function rayBox(cf, size, origin, direction): number?
	local o = cf:PointToObjectSpace(origin)
	local dir = cf:VectorToObjectSpace(direction)
	local tMin, tMax = 0, 1
	local oo = { o.X, o.Y, o.Z }
	local dd = { dir.X, dir.Y, dir.Z }
	local hh = { size.X / 2, size.Y / 2, size.Z / 2 }
	for i = 1, 3 do
		if math.abs(dd[i]) < 1e-9 then
			if math.abs(oo[i]) > hh[i] then
				return nil
			end
		else
			local t1, t2 = (-hh[i] - oo[i]) / dd[i], (hh[i] - oo[i]) / dd[i]
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tMin = math.max(tMin, t1)
			tMax = math.min(tMax, t2)
			if tMin > tMax then
				return nil
			end
		end
	end
	return tMin
end

-- Interface: tamanho e posição absolutos ------------------------------------------------------------

function World:_viewportFor(raw)
	local player = raw:FindFirstAncestorOfClass("Player")
	local side = player and self.sideOfPlayer[player]
	return if side then side.viewport else VIEWPORT_DEFAULT
end

local function clampToConstraint(raw, sx: number, sy: number): (number, number)
	for _, child in raw:GetChildren() do
		if child:IsA("UISizeConstraint") then
			local minSize, maxSize = child.MinSize, child.MaxSize
			sx = math.clamp(sx, minSize.X, math.max(minSize.X, maxSize.X))
			sy = math.clamp(sy, minSize.Y, math.max(minSize.Y, maxSize.Y))
		end
	end
	return sx, sy
end

function World:_sizeIn(raw, psx: number, psy: number): (number, number)
	local size = raw.Size
	local sx = psx * size.X.Scale + size.X.Offset
	local sy = psy * size.Y.Scale + size.Y.Offset
	return clampToConstraint(raw, sx, sy)
end

function World:_canvasSize(raw, wx: number, wy: number): (number, number)
	local canvas = raw.CanvasSize
	local cx = wx * canvas.X.Scale + canvas.X.Offset
	local cy = wy * canvas.Y.Scale + canvas.Y.Offset
	local auto = raw.AutomaticCanvasSize
	if auto == Enum.AutomaticSize.Y or auto == Enum.AutomaticSize.XY then
		local layout = raw:FindFirstChildOfClass("UIListLayout")
		local total, count = 0, 0
		for _, child in raw:GetChildren() do
			if child:IsA("GuiObject") and child.Visible then
				local _, sy = self:_sizeIn(child, wx, wy)
				total += sy
				count += 1
			end
		end
		if layout and count > 1 then
			total += layout.Padding.Offset * (count - 1)
		end
		cy = math.max(cy, total)
	end
	return cx, cy
end

function World:absRect(raw): (number, number, number, number)
	if raw:IsA("LayerCollector") then
		local vp = self:_viewportFor(raw)
		return 0, 0, vp.X, vp.Y
	end
	if not raw:IsA("GuiObject") then
		return 0, 0, 0, 0
	end
	local parent = raw.Parent
	if parent == nil or not parent:IsA("GuiBase2d") then
		return 0, 0, 0, 0
	end
	local ppx, ppy, psx, psy = self:absRect(parent)
	if parent:IsA("ScrollingFrame") then
		local cx, cy = self:_canvasSize(parent, psx, psy)
		local pos = parent.CanvasPosition
		ppx -= pos.X
		ppy -= pos.Y
		psx, psy = cx, cy
	end
	local sx, sy = self:_sizeIn(raw, psx, psy)
	local pos = raw.Position
	local anchor = raw.AnchorPoint
	local px = ppx + psx * pos.X.Scale + pos.X.Offset - anchor.X * sx
	local py = ppy + psy * pos.Y.Scale + pos.Y.Offset - anchor.Y * sy
	return px, py, sx, sy
end

-- Está desenhado na tela do jogador? (Visible em toda a cadeia, ScreenGui ligada e dentro do PlayerGui)
function World:guiShown(raw): boolean
	local current = raw
	while current do
		if current:IsA("GuiObject") then
			if not current.Visible then
				return false
			end
		elseif current:IsA("ScreenGui") then
			if not current.Enabled then
				return false
			end
			local parent = current.Parent
			return parent ~= nil and parent:IsA("PlayerGui")
		end
		current = current.Parent
	end
	return false
end

-- Implementações (a lista de nomes está em Members.luau) ---------------------------------------------

function World:_impl()
	local world = self
	local impl = {}
	local function method(className: string, name: string, fn)
		impl[className] = impl[className] or {}
		local entry = { kind = "method" }
		entry.public = function(selfArg, ...)
			local raw = world.rawOf[selfArg]
			if raw == nil then
				error(`{className}.{name} precisa ser chamado com ':'`, 2)
			end
			return fn(raw, ...)
		end
		impl[className][name] = entry
	end
	local function event(className: string, name: string, extra)
		impl[className] = impl[className] or {}
		local entry = { kind = "event" }
		if extra then
			for k, v in extra do
				entry[k] = v
			end
		end
		impl[className][name] = entry
	end
	local function prop(className: string, name: string, get, set)
		impl[className] = impl[className] or {}
		impl[className][name] = { kind = "prop", get = get, set = set }
	end
	local function guardKind(kind: string, what: string)
		return function(side)
			if side == nil or side.kind ~= kind then
				local here = if side then side.name else "fora de um script"
				error(`{what} só pode ser usado no {if kind == "server" then "servidor" else "cliente"} (chamado em: {here})`, 4)
			end
		end
	end

	-- Instance
	method("Instance", "WaitForChild", function(raw, name: string, timeout: number?)
		if type(name) ~= "string" then
			error("WaitForChild: nome precisa ser string", 3)
		end
		local child = raw:FindFirstChild(name)
		if child then
			return world:wrap(child)
		end
		local side = world.sched.current
		local co = coroutine.running()
		local waiter = { co = co, side = side, done = false }
		local d = world:_data(raw)
		d.waiters[name] = d.waiters[name] or {}
		table.insert(d.waiters[name], waiter)
		if timeout then
			world.sched:delay(side, timeout, function()
				if not waiter.done then
					waiter.done = true
					world.sched:resume(co, nil)
				end
			end)
		else
			local fullName = raw:GetFullName()
			world.sched:delay(side, INFINITE_YIELD_SECONDS, function()
				if not waiter.done then
					world:_log(side, "warn", `Infinite yield possible on '{fullName}:WaitForChild("{name}")'`)
				end
			end)
		end
		return world.sched:suspend()
	end)
	method("Instance", "SetAttribute", function(raw, name, value)
		world:_setAttribute(raw, name, value)
	end)
	method("Instance", "AddTag", function(raw, tag)
		world:_addTag(raw, tag)
	end)
	method("Instance", "RemoveTag", function(raw, tag)
		world:_removeTag(raw, tag)
	end)
	method("Instance", "Destroy", function(raw)
		world:_destroy(raw)
	end)
	method("Instance", "ClearAllChildren", function(raw)
		for _, child in raw:GetChildren() do
			world:_destroy(child)
		end
	end)
	method("Instance", "GetAttributeChangedSignal", function(raw, name)
		local d = world:_data(raw)
		local sig = d.attrSignals[name]
		if not sig then
			sig = Signal.new(world.sched, `{raw.ClassName}.AttributeChanged({name})`)
			d.attrSignals[name] = sig
		end
		return sig.public
	end)
	method("Instance", "GetPropertyChangedSignal", function(raw, name)
		local className = world.classOf[raw] or raw.ClassName
		if not world:_isDbProp(className, name) and not world:_member(className, name) then
			error(`{name} is not a valid property name.`, 3)
		end
		local d = world:_data(raw)
		local sig = d.propSignals[name]
		if not sig then
			sig = Signal.new(world.sched, `{className}.Changed({name})`)
			d.propSignals[name] = sig
		end
		return sig.public
	end)
	for _, name in { "AttributeChanged", "ChildAdded", "ChildRemoved", "DescendantAdded", "DescendantRemoving", "AncestryChanged", "Destroying" } do
		event("Instance", name)
	end

	method("DataModel", "BindToClose", function(_raw, fn)
		world.bindToClose = world.bindToClose or {}
		table.insert(world.bindToClose, fn)
	end)

	-- DataStoreService: armazenamento em memória por nome; o conteúdo é copiado ao entrar e ao sair, como a
	-- serialização do Roblox. Cada pedido espera um instante (yield), como o real. `world.dataStoreFailures` > 0
	-- faz os próximos pedidos darem erro (para os cenários testarem a falha); `world.dataStoreBudget` é o
	-- orçamento devolvido por GetRequestBudgetForRequestType.
	method("DataStoreService", "GetDataStore", function(_raw, name, scope)
		if type(name) ~= "string" or name == "" or #name > 50 then
			error("GetDataStore: o nome precisa ser uma string de 1 a 50 caracteres", 3)
		end
		if scope ~= nil and type(scope) ~= "string" then
			error("GetDataStore: o escopo precisa ser uma string", 3)
		end
		return world:_dataStore(name, scope or "global")
	end)
	method("DataStoreService", "GetRequestBudgetForRequestType", function(_raw, requestType)
		if nativeTypeof(requestType) ~= "EnumItem" or requestType.EnumType ~= Enum.DataStoreRequestType then
			error("GetRequestBudgetForRequestType espera Enum.DataStoreRequestType", 3)
		end
		return world.dataStoreBudget
	end)
	method("GlobalDataStore", "GetAsync", function(raw, key)
		local box = world:_dataStoreRequest(raw, key, "GetAsync")
		return world:_dataCopy(box.values[key], "GetAsync")
	end)
	method("GlobalDataStore", "UpdateAsync", function(raw, key, transform)
		if type(transform) ~= "function" then
			error("UpdateAsync: o segundo argumento precisa ser uma função", 3)
		end
		local box = world:_dataStoreRequest(raw, key, "UpdateAsync")
		local result = transform(world:_dataCopy(box.values[key], "UpdateAsync"))
		if result == nil then
			return nil -- cancelado: nada é gravado
		end
		box.values[key] = world:_dataCopy(result, "UpdateAsync")
		return world:_dataCopy(box.values[key], "UpdateAsync")
	end)

	-- PVInstance
	method("PVInstance", "GetPivot", function(raw)
		return world:pivotOf(raw)
	end)
	method("PVInstance", "PivotTo", function(raw, target)
		if nativeTypeof(target) ~= "CFrame" then
			error(`PivotTo espera CFrame, recebeu {nativeTypeof(target)}`, 3)
		end
		world:pivotTo(raw, target)
	end)

	-- BasePart
	prop("BasePart", "Position", function(_, raw)
		return raw.CFrame.Position
	end, function(_, raw, value)
		raw.CFrame = raw.CFrame.Rotation + value
	end)
	prop("BasePart", "AssemblyLinearVelocity", function(_, raw)
		return raw.AssemblyLinearVelocity
	end, function(_, raw, value)
		if nativeTypeof(value) ~= "Vector3" then
			error("AssemblyLinearVelocity espera Vector3", 4)
		end
		raw.AssemblyLinearVelocity = value
		world:_onVelocitySet(raw, value)
	end)
	prop("BasePart", "AssemblyAngularVelocity", function(_, raw)
		return raw.AssemblyAngularVelocity
	end, function(_, raw, value)
		raw.AssemblyAngularVelocity = value
	end)
	-- Massa: volume x densidade (Plastic 0,7 ou CustomPhysicalProperties). Num personagem, a soma das
	-- peças do modelo (a montagem inteira); fora dele, só a peça.
	local function partMass(raw)
		local size = raw.Size
		local custom = raw.CustomPhysicalProperties
		local density = if custom then custom.Density else 0.7
		return size.X * size.Y * size.Z * density
	end
	prop("BasePart", "AssemblyMass", function(_, raw)
		if raw.Anchored then
			return math.huge
		end
		local model = raw.Parent
		if model and model:IsA("Model") and model:FindFirstChildOfClass("Humanoid") then
			local total = 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and not d.Massless then
					total += partMass(d)
				end
			end
			return total
		end
		return partMass(raw)
	end, nil)
	method("BasePart", "SetNetworkOwner", function(raw, player)
		requireSide(world, "server", "SetNetworkOwner")
		if raw.Anchored then
			error("Network Ownership API cannot be called on Anchored parts", 3)
		end
		if not raw:IsDescendantOf(world.workspaceRaw) then
			error("Network Ownership API can only be called on descendants of Workspace", 3)
		end
		world:_data(raw).networkOwner = player
	end)
	method("BasePart", "GetNetworkOwner", function(raw)
		requireSide(world, "server", "GetNetworkOwner")
		return world:_data(raw).networkOwner
	end)
	event("BasePart", "Touched", {
		onCreate = function(_, raw)
			world.touchWatch[raw] = true
		end,
	})
	event("BasePart", "TouchEnded", {
		onCreate = function(_, raw)
			world.touchWatch[raw] = true
		end,
	})

	-- Attachment
	prop("Attachment", "Position", function(_, raw)
		return raw.CFrame.Position
	end, function(_, raw, value)
		raw.CFrame = raw.CFrame.Rotation + value
	end)
	prop("Attachment", "WorldCFrame", function(_, raw)
		local parent = raw.Parent
		if parent and parent:IsA("BasePart") then
			return parent.CFrame * raw.CFrame
		end
		return raw.CFrame
	end, nil)
	prop("Attachment", "WorldPosition", function(_, raw)
		local parent = raw.Parent
		if parent and parent:IsA("BasePart") then
			return (parent.CFrame * raw.CFrame).Position
		end
		return raw.CFrame.Position
	end, nil)

	-- Humanoid
	prop("Humanoid", "Health", function(_, raw)
		local d = world:_data(raw)
		if d.health == nil then
			d.health = raw.MaxHealth
		end
		return d.health
	end, function(_, raw, value)
		world:setHealth(raw, value)
	end)
	prop("Humanoid", "RootPart", function(_, raw)
		local model = raw.Parent
		local root = model and model:FindFirstChild("HumanoidRootPart")
		return world:wrap(root)
	end, nil)
	prop("Humanoid", "MoveDirection", function(_, raw)
		return raw.MoveDirection
	end, nil)
	method("Humanoid", "ChangeState", function(raw, state)
		if nativeTypeof(state) ~= "EnumItem" then
			error("ChangeState espera Enum.HumanoidStateType", 3)
		end
		local d = world:_data(raw)
		d.state = state
		table.insert(world.humanoidStates, { t = world.sched.now, humanoid = raw, state = state })
	end)
	method("Humanoid", "GetState", function(raw)
		return world:_data(raw).state or Enum.HumanoidStateType.Running
	end)
	event("Humanoid", "Died")

	-- Player
	event("Player", "CharacterAdded")
	event("Player", "CharacterRemoving")
	method("Player", "LoadCharacter", function(raw)
		requireSide(world, "server", "LoadCharacter")
		world:spawnCharacter(raw)
	end)

	-- Players
	prop("Players", "LocalPlayer", function(_, _raw)
		local side = world.sched.current
		if side and side.kind == "client" then
			return world:wrap(side.playerRaw)
		end
		return nil
	end, nil)
	method("Players", "GetPlayers", function(raw)
		local list = {}
		for _, child in raw:GetChildren() do
			if child:IsA("Player") then
				table.insert(list, world:wrap(child))
			end
		end
		return list
	end)
	method("Players", "GetPlayerByUserId", function(raw, userId)
		for _, child in raw:GetChildren() do
			if child:IsA("Player") and child.UserId == userId then
				return world:wrap(child)
			end
		end
		return nil
	end)
	method("Players", "GetPlayerFromCharacter", function(raw, character)
		local model = world:unwrap(character)
		if model == nil then
			return nil
		end
		for _, child in raw:GetChildren() do
			if child:IsA("Player") and child.Character == model then
				return world:wrap(child)
			end
		end
		return nil
	end)
	event("Players", "PlayerAdded")
	event("Players", "PlayerRemoving")

	-- Workspace
	method("Workspace", "GetServerTimeNow", function(_raw)
		return world.T0 + world.sched.now
	end)
	method("Workspace", "Raycast", function(_raw, origin, direction, params)
		return world:raycast(origin, direction, params)
	end)
	method("Workspace", "GetPartBoundsInRadius", function(_raw, position, radius, params)
		return world:partsInRadius(position, radius, params)
	end)
	-- Câmera: cada cliente tem a sua (fora da árvore, como detalhe do motor); o servidor não tem.
	-- Padrão do Roblox com o personagem carregado: CameraType Custom e CameraSubject = o próprio
	-- Humanoid, que o motor reata a cada renascimento do personagem (spawnCharacter apaga a escolha).
	prop("Workspace", "CurrentCamera", function(_, _raw)
		local side = world.sched.current
		if side == nil or side.kind ~= "client" then
			return nil
		end
		if side.cameraRaw == nil then
			local camera = roblox.Instance.new("Camera")
			camera.Name = "Camera"
			side.cameraRaw = camera
			world:_data(camera).cameraSide = side
		end
		return world:wrap(side.cameraRaw)
	end, nil)
	prop("Camera", "CameraSubject", function(_, raw)
		local d = world:_data(raw)
		if d.subject ~= nil then
			return world:wrap(d.subject)
		end
		local character = d.cameraSide and d.cameraSide.playerRaw.Character
		return world:wrap(character and character:FindFirstChildOfClass("Humanoid"))
	end, function(_, raw, value)
		if value ~= nil and not (nativeTypeof(value) == "Instance" and (value:IsA("Humanoid") or value:IsA("BasePart"))) then
			error("CameraSubject espera Humanoid ou BasePart", 4)
		end
		world:_data(raw).subject = value
	end)
	prop("Camera", "CameraType", function(_, raw)
		return world:_data(raw).cameraType or roblox.Enum.CameraType.Custom
	end, function(_, raw, value)
		if nativeTypeof(value) ~= "EnumItem" or value.EnumType ~= roblox.Enum.CameraType then
			error("CameraType espera Enum.CameraType", 4)
		end
		world:_data(raw).cameraType = value
	end)

	-- RunService
	method("RunService", "IsServer", function(_raw)
		local side = world.sched.current
		if side == nil then
			error("RunService:IsServer chamado fora de um script do simulador", 3)
		end
		return side.kind == "server"
	end)
	method("RunService", "IsClient", function(_raw)
		local side = world.sched.current
		if side == nil then
			error("RunService:IsClient chamado fora de um script do simulador", 3)
		end
		return side.kind == "client"
	end)
	method("RunService", "IsStudio", function(_raw)
		return false
	end)
	event("RunService", "Heartbeat")
	event("RunService", "RenderStepped", { guard = guardKind("client", "RunService.RenderStepped") })
	event("RunService", "Stepped")
	event("RunService", "PreSimulation")
	event("RunService", "PostSimulation")

	-- CollectionService
	method("CollectionService", "GetTagged", function(_raw, tag)
		local side = world.sched.current
		local list = {}
		for _, inst in world.gameRaw:GetDescendants() do
			if inst:HasTag(tag) and not (side and side.kind == "client" and world:_hiddenFromClients(inst)) then
				table.insert(list, world:wrap(inst))
			end
		end
		return list
	end)
	method("CollectionService", "HasTag", function(_raw, instance, tag)
		return world:unwrap(instance):HasTag(tag)
	end)
	method("CollectionService", "AddTag", function(_raw, instance, tag)
		world:_addTag(world:unwrap(instance), tag)
	end)
	method("CollectionService", "RemoveTag", function(_raw, instance, tag)
		world:_removeTag(world:unwrap(instance), tag)
	end)
	method("CollectionService", "GetInstanceAddedSignal", function(_raw, tag)
		local sig = world.tagAdded[tag]
		if not sig then
			sig = Signal.new(world.sched, `CollectionService.InstanceAdded({tag})`)
			world.tagAdded[tag] = sig
		end
		return sig.public
	end)
	method("CollectionService", "GetInstanceRemovedSignal", function(_raw, tag)
		local sig = world.tagRemoved[tag]
		if not sig then
			sig = Signal.new(world.sched, `CollectionService.InstanceRemoved({tag})`)
			world.tagRemoved[tag] = sig
		end
		return sig.public
	end)

	-- PhysicsService
	method("PhysicsService", "RegisterCollisionGroup", function(_raw, name)
		requireSide(world, "server", "PhysicsService:RegisterCollisionGroup")
		world.collisionGroups[name] = true
	end)
	method("PhysicsService", "IsCollisionGroupRegistered", function(_raw, name)
		return world.collisionGroups[name] == true
	end)
	method("PhysicsService", "CollisionGroupSetCollidable", function(_raw, a, b, value)
		requireSide(world, "server", "PhysicsService:CollisionGroupSetCollidable")
		for _, name in { a, b } do
			if not world.collisionGroups[name] then
				error(`Could not find collision group {name}`, 3)
			end
		end
		world.collidable[a .. "|" .. b] = value
		world.collidable[b .. "|" .. a] = value
	end)
	method("PhysicsService", "CollisionGroupsAreCollidable", function(_raw, a, b)
		local value = world.collidable[a .. "|" .. b]
		return if value == nil then true else value
	end)

	-- StarterGui
	method("StarterGui", "SetCore", function(_raw, name, value)
		local side = requireSide(world, "client", "StarterGui:SetCore")
		if name ~= "ResetButtonCallback" then
			error(`não implementado no simulador: StarterGui.SetCore("{name}")`, 3)
		end
		if world.sched.now - side.startedAt < SETCORE_READY_SECONDS then
			error("SetCore: ResetButtonCallback has not been registered by the CoreScripts", 3)
		end
		local raw = world.rawOf[value]
		if not (type(value) == "boolean" or (raw and raw:IsA("BindableEvent"))) then
			error("SetCore ResetButtonCallback espera boolean ou BindableEvent", 3)
		end
		side.resetCallback = value
		side.resetCallbackLog = side.resetCallbackLog or {}
		table.insert(side.resetCallbackLog, { t = world.sched.now, value = if raw then "BindableEvent" else tostring(value) })
	end)
	method("StarterGui", "GetCore", function(_raw, name)
		local side = requireSide(world, "client", "StarterGui:GetCore")
		if name ~= "ResetButtonCallback" then
			error(`não implementado no simulador: StarterGui.GetCore("{name}")`, 3)
		end
		return side.resetCallback
	end)

	-- RemoteEvent
	method("RemoteEvent", "FireServer", function(raw, ...)
		local side = requireSide(world, "client", "RemoteEvent:FireServer")
		world:_queueRemote(raw, "server", side, table.pack(...))
	end)
	method("RemoteEvent", "FireClient", function(raw, player, ...)
		requireSide(world, "server", "RemoteEvent:FireClient")
		local playerRaw = world.rawOf[player]
		if playerRaw == nil or not playerRaw:IsA("Player") then
			error("FireClient: o primeiro argumento precisa ser um Player", 3)
		end
		local target = world.sideOfPlayer[playerRaw]
		if target then
			world:_queueRemote(raw, "client", target, table.pack(...))
		end
	end)
	method("RemoteEvent", "FireAllClients", function(raw, ...)
		requireSide(world, "server", "RemoteEvent:FireAllClients")
		local args = table.pack(...)
		for _, side in world.clients do
			if not side.dead then
				world:_queueRemote(raw, "client", side, args)
			end
		end
	end)
	event("RemoteEvent", "OnServerEvent", {
		guard = guardKind("server", "RemoteEvent.OnServerEvent"),
		onCreate = function(_, raw, sig)
			sig.onConnect = function(side)
				world:_flushPending(raw, side)
			end
		end,
	})
	event("RemoteEvent", "OnClientEvent", {
		guard = guardKind("client", "RemoteEvent.OnClientEvent"),
		onCreate = function(_, raw, sig)
			sig.onConnect = function(side)
				world:_flushPending(raw, side)
			end
		end,
	})

	-- BindableEvent: só o mesmo lado ouve (não atravessa a rede)
	method("BindableEvent", "Fire", function(raw, ...)
		local side = world.sched.current
		local sig = world:_signal(raw, "Event")
		Signal.fire(sig, function(s)
			return s == side
		end, ...)
	end)
	event("BindableEvent", "Event")

	-- GUI
	event("GuiButton", "Activated")
	event("GuiButton", "MouseButton1Click")
	prop("GuiBase2d", "AbsoluteSize", function(_, raw)
		local _, _, sx, sy = world:absRect(raw)
		return Vector2.new(sx, sy)
	end, nil)
	prop("GuiBase2d", "AbsolutePosition", function(_, raw)
		local px, py = world:absRect(raw)
		return Vector2.new(px, py)
	end, nil)
	prop("ScrollingFrame", "AbsoluteCanvasSize", function(_, raw)
		local _, _, wx, wy = world:absRect(raw)
		local cx, cy = world:_canvasSize(raw, wx, wy)
		return Vector2.new(cx, cy)
	end, nil)

	return impl
end

-- Remotes -------------------------------------------------------------------------------------------

function World:_queueRemote(raw, direction: string, side, args)
	local ok, copied = pcall(deepCopy, args)
	if not ok then
		error(copied, 4)
	end
	copied.n = args.n
	table.insert(self.remoteLog, {
		t = self.sched.now,
		remote = raw.Name,
		direction = if direction == "server" then "C->S" else "S->C",
		player = side.playerRaw and side.playerRaw.Name or "",
		args = copied,
	})
	table.insert(self.remoteQueue, { raw = raw, direction = direction, side = side, args = copied })
end

function World:_deliverRemote(item)
	local raw = item.raw
	local d = self.data[raw]
	if d and d.destroyed then
		return
	end
	if item.side.dead then
		return
	end
	local name = if item.direction == "server" then "OnServerEvent" else "OnClientEvent"
	local member = self:_member(self.classOf[raw] or raw.ClassName, name)
	local sig = self:_signal(raw, name, member)
	local target = if item.direction == "server" then self.server else item.side
	local filter = sideFilter(target)
	local args = item.args
	if not Signal.hasListenersFor(sig, filter) then
		-- Sem ninguém ouvindo, o Roblox guarda o evento até a primeira conexão.
		local data = self:_data(raw)
		data.pending = data.pending or {}
		table.insert(data.pending, item)
		return
	end
	if item.direction == "server" then
		Signal.fire(sig, filter, self:wrap(item.side.playerRaw), table.unpack(args, 1, args.n))
	else
		Signal.fire(sig, filter, table.unpack(args, 1, args.n))
	end
end

function World:_flushPending(raw, side)
	local d = self.data[raw]
	if not d or not d.pending then
		return
	end
	local keep = {}
	local deliver = {}
	for _, item in d.pending do
		local target = if item.direction == "server" then self.server else item.side
		if target == side then
			table.insert(deliver, item)
		else
			table.insert(keep, item)
		end
	end
	d.pending = keep
	for _, item in deliver do
		table.insert(self.remoteQueue, 1, item)
	end
end

-- Personagens ---------------------------------------------------------------------------------------

local CHARACTER_PARTS = {
	{ name = "HumanoidRootPart", size = Vector3.new(2, 2, 1), offset = Vector3.new(0, 0, 0), transparency = 1, collide = false },
	{ name = "Torso", size = Vector3.new(2, 2, 1), offset = Vector3.new(0, 0, 0) },
	{ name = "Head", size = Vector3.new(2, 1, 1), offset = Vector3.new(0, 1.5, 0) },
	{ name = "Left Arm", size = Vector3.new(1, 2, 1), offset = Vector3.new(-1.5, 0, 0) },
	{ name = "Right Arm", size = Vector3.new(1, 2, 1), offset = Vector3.new(1.5, 0, 0) },
	{ name = "Left Leg", size = Vector3.new(1, 2, 1), offset = Vector3.new(-0.5, -2, 0) },
	{ name = "Right Leg", size = Vector3.new(1, 2, 1), offset = Vector3.new(0.5, -2, 0) },
}

function World:_spawnCFrame()
	for _, d in self.workspaceRaw:GetDescendants() do
		if d:IsA("SpawnLocation") then
			return d.CFrame + Vector3.new(0, d.Size.Y / 2 + 3, 0)
		end
	end
	return CFrame.new(0, 3, 0)
end

function World:spawnCharacter(playerRaw)
	local old = playerRaw.Character
	if old then
		local sig = self:_data(playerRaw).signals.CharacterRemoving
		if sig then
			Signal.fire(sig, nil, self:wrap(old))
		end
		self:_destroy(old)
		self.sched:flush()
	end
	local model = roblox.Instance.new("Model")
	model.Name = playerRaw.Name
	local base = self:_spawnCFrame()
	local root
	for _, spec in CHARACTER_PARTS do
		local part = roblox.Instance.new("Part")
		self:_initDefaults(part)
		part.Name = spec.name
		part.Size = spec.size
		part.CFrame = base + spec.offset
		part.Anchored = false
		part.CanCollide = spec.collide ~= false
		part.Transparency = spec.transparency or 0
		part.Parent = model
		if spec.name == "HumanoidRootPart" then
			root = part
			local attachment = roblox.Instance.new("Attachment")
			self:_initDefaults(attachment)
			attachment.Name = "RootAttachment"
			attachment.Parent = part
		end
	end
	local humanoid = roblox.Instance.new("Humanoid")
	self:_initDefaults(humanoid)
	local starter = self.gameRaw:GetService("StarterPlayer")
	humanoid.WalkSpeed = starter.CharacterWalkSpeed
	humanoid.JumpHeight = starter.CharacterJumpHeight
	humanoid.Parent = model
	model.PrimaryPart = root
	playerRaw.Character = model
	local clientSide = self.sideOfPlayer[playerRaw]
	if clientSide and clientSide.cameraRaw then
		self:_data(clientSide.cameraRaw).subject = nil -- o Roblox reata a câmera ao novo personagem
	end
	self:_setParent(model, self.workspaceRaw)
	local sig = self:_data(playerRaw).signals.CharacterAdded
	if sig then
		Signal.fire(sig, nil, self:wrap(model))
	end
	self.sched:flush()
	return model
end

function World:setHealth(humanoidRaw, value: number)
	local d = self:_data(humanoidRaw)
	local maxHealth = humanoidRaw.MaxHealth
	local new = math.clamp(value, 0, maxHealth)
	local wasAlive = (d.health or maxHealth) > 0
	d.health = new
	if wasAlive and new <= 0 then
		d.state = Enum.HumanoidStateType.Dead
		local sig = d.signals.Died
		if sig then
			Signal.fire(sig, nil)
		end
		local model = humanoidRaw.Parent
		local playerRaw
		for _, p in self.playersRaw:GetChildren() do
			if p:IsA("Player") and p.Character == model then
				playerRaw = p
			end
		end
		if playerRaw and self.playersRaw.CharacterAutoLoads then
			self.sched:delay(nil, self.playersRaw.RespawnTime, function()
				if playerRaw.Parent == self.playersRaw and playerRaw.Character == model then
					self:spawnCharacter(playerRaw)
				end
			end)
		end
	end
end

-- Para o trampolim: guarda o último impulso pedido pelo jogo (sem física, a velocidade só é registrada).
function World:_onVelocitySet(raw, value)
	local d = self:_data(raw)
	d.velocityLog = d.velocityLog or {}
	table.insert(d.velocityLog, { t = self.sched.now, value = value })
end

-- DataStore em memória -----------------------------------------------------------------------------

function World:_dataStore(name: string, scope: string)
	self.dataStores = self.dataStores or {}
	self.dataStoreOfRaw = self.dataStoreOfRaw or {}
	local id = name .. "/" .. scope
	local box = self.dataStores[id]
	if not box then
		local raw = roblox.Instance.new("DataStore")
		self:_initDefaults(raw)
		box = { raw = raw, values = {} }
		self.dataStores[id] = box
		self.dataStoreOfRaw[raw] = box
	end
	return self:wrap(box.raw)
end

-- Começo de todo pedido: confere a chave, espera um instante e aplica a falha pedida pelo cenário.
function World:_dataStoreRequest(raw, key, what: string)
	if type(key) ~= "string" or key == "" or #key > 50 then
		error(`{what}: a chave precisa ser uma string de 1 a 50 caracteres`, 4)
	end
	self.dataStoreRequests = (self.dataStoreRequests or 0) + 1
	self.sched:wait(0.05)
	if self.dataStoreFailures > 0 then
		self.dataStoreFailures -= 1
		error(`503: DataStore request was throttled (simulado, {what})`, 4)
	end
	return self.dataStoreOfRaw[raw]
end

-- Cópia profunda com as regras do JSON do Roblox: texto, número finito, booleano; tabela só como lista
-- pura (índices 1..n) ou dicionário puro (chaves texto).
function World:_dataCopy(value, what: string)
	local t = type(value)
	if value == nil or t == "string" or t == "boolean" then
		return value
	elseif t == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			error(`{what}: número não finito não pode ser gravado`, 5)
		end
		return value
	elseif t == "table" then
		local isList, isDict = false, false
		for k in value do
			if type(k) == "number" then
				isList = true
			elseif type(k) == "string" then
				isDict = true
			else
				error(`{what}: chave de tipo {type(k)} não pode ser gravada`, 5)
			end
		end
		if isList and isDict then
			error(`{what}: tabela com índices e chaves de texto não pode ser gravada`, 5)
		end
		local copy = {}
		for k, v in value do
			copy[k] = self:_dataCopy(v, what)
		end
		return copy
	end
	error(`{what}: valor do tipo {t} não pode ser gravado`, 5)
end

-- Raycast -------------------------------------------------------------------------------------------

-- Peças dentro da esfera (centro, raio): caixa da peça (orientada) contra esfera, só peças com CanQuery,
-- filtradas por OverlapParams como no Raycast.
function World:partsInRadius(position, radius, params)
	if nativeTypeof(position) ~= "Vector3" or type(radius) ~= "number" then
		error("GetPartBoundsInRadius espera (Vector3, number, OverlapParams?)", 3)
	end
	local filterType = Enum.RaycastFilterType.Exclude
	local list = {}
	local maxParts = 0
	if params ~= nil then
		local p = self.overlapParams[params]
		if not p then
			error("GetPartBoundsInRadius: terceiro argumento precisa ser OverlapParams", 3)
		end
		filterType = p.FilterType
		list = p.FilterDescendantsInstances
		maxParts = p.MaxParts
	end
	local listed = {}
	for _, inst in list do
		local raw = self.rawOf[inst]
		if raw then
			listed[raw] = true
			for _, d in raw:GetDescendants() do
				listed[d] = true
			end
		end
	end
	local candidates = {}
	if filterType == Enum.RaycastFilterType.Include then
		for raw in listed do
			if raw:IsA("BasePart") and raw:IsDescendantOf(self.workspaceRaw) then
				table.insert(candidates, raw)
			end
		end
	else
		for _, d in self.workspaceRaw:GetDescendants() do
			if d:IsA("BasePart") and not listed[d] then
				table.insert(candidates, d)
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a:GetFullName() < b:GetFullName()
	end)
	local found = {}
	for _, raw in candidates do
		if raw.CanQuery then
			local rel = raw.CFrame:PointToObjectSpace(position)
			local half = raw.Size / 2
			local dx = math.max(math.abs(rel.X) - half.X, 0)
			local dy = math.max(math.abs(rel.Y) - half.Y, 0)
			local dz = math.max(math.abs(rel.Z) - half.Z, 0)
			if dx * dx + dy * dy + dz * dz <= radius * radius then
				table.insert(found, self:wrap(raw))
				if maxParts > 0 and #found >= maxParts then
					break
				end
			end
		end
	end
	return found
end

function World:raycast(origin, direction, params)
	if nativeTypeof(origin) ~= "Vector3" or nativeTypeof(direction) ~= "Vector3" then
		error("Raycast espera (Vector3, Vector3, RaycastParams?)", 3)
	end
	local filterType = Enum.RaycastFilterType.Exclude
	local list = {}
	if params ~= nil then
		local p = self.raycastParams[params]
		if not p then
			error("Raycast: terceiro argumento precisa ser RaycastParams", 3)
		end
		filterType = p.FilterType
		list = p.FilterDescendantsInstances
	end
	local listed = {}
	for _, inst in list do
		local raw = self.rawOf[inst]
		if raw then
			listed[raw] = true
			for _, d in raw:GetDescendants() do
				listed[d] = true
			end
		end
	end
	local candidates = {}
	if filterType == Enum.RaycastFilterType.Include then
		for raw in listed do
			if raw:IsA("BasePart") and raw:IsDescendantOf(self.workspaceRaw) then
				table.insert(candidates, raw)
			end
		end
	else
		for _, d in self.workspaceRaw:GetDescendants() do
			if d:IsA("BasePart") and not listed[d] then
				table.insert(candidates, d)
			end
		end
	end
	local best, bestT = nil, math.huge
	for _, raw in candidates do
		if raw.CanQuery then
			local t = rayBox(raw.CFrame, raw.Size, origin, direction)
			if t and t < bestT then
				best, bestT = raw, t
			end
		end
	end
	if not best then
		return nil
	end
	local result = {
		Instance = self:wrap(best),
		Position = origin + direction * bestT,
		Distance = direction.Magnitude * bestT,
		Normal = Vector3.new(0, 1, 0),
		Material = best.Material,
	}
	local proxy = newproxy(true)
	local mt = getmetatable(proxy)
	mt.__index = function(_, key)
		local v = result[key]
		if v == nil then
			error(`não implementado no simulador: RaycastResult.{key}`, 2)
		end
		return v
	end
	self.simTypes[proxy] = "RaycastResult"
	return proxy
end

-- Ambiente dos scripts ------------------------------------------------------------------------------

local STD_GLOBALS = {
	"assert", "error", "getmetatable", "ipairs", "next", "pairs", "pcall", "rawequal", "rawget", "rawset",
	"rawlen", "select", "setmetatable", "tonumber", "tostring", "type", "unpack", "xpcall", "gcinfo",
	"newproxy", "math", "string", "table", "coroutine", "bit32", "utf8", "buffer", "debug", "_VERSION",
}

local DATATYPES = {
	"Vector3", "Vector2", "CFrame", "Color3", "UDim", "UDim2", "Enum", "PhysicalProperties", "BrickColor",
	"NumberRange", "NumberSequence", "NumberSequenceKeypoint", "ColorSequence", "ColorSequenceKeypoint",
	"Rect", "Ray", "Font", "Faces", "Axes", "Region3", "Region3int16", "Vector3int16", "Vector2int16",
}

function World:_strictTable(name: string, fields: { [string]: any })
	local proxy = newproxy(true)
	local mt = getmetatable(proxy)
	mt.__index = function(_, key)
		local v = fields[key]
		if v == nil then
			error(`não implementado no simulador: {name}.{tostring(key)}`, 2)
		end
		return v
	end
	mt.__newindex = function()
		error(`{name} é somente leitura`, 2)
	end
	return proxy
end

function World:_baseEnv(side)
	if side.env then
		return side.env
	end
	local world = self
	self.simTypes = self.simTypes or setmetatable({}, { __mode = "k" })
	self.raycastParams = self.raycastParams or setmetatable({}, { __mode = "k" })
	self.overlapParams = self.overlapParams or setmetatable({}, { __mode = "k" })
	local env = {}
	for _, name in STD_GLOBALS do
		env[name] = (_G :: any)[name] or getfenv(0)[name]
	end
	for _, name in DATATYPES do
		local ok, v = pcall(function()
			return (roblox :: any)[name]
		end)
		if ok and v ~= nil then
			env[name] = v
		end
	end
	env.game = self.game
	env.workspace = self.workspace
	env.typeof = function(v)
		if world.rawOf[v] ~= nil then
			return "Instance"
		end
		local kind = Signal.kinds[v]
		if kind then
			return kind
		end
		local simType = world.simTypes[v]
		if simType then
			return simType
		end
		return nativeTypeof(v)
	end
	local function where(level: number): string
		local source, line = debug.info(level, "sl")
		if source and line and line > 0 then
			return ` ({source}:{line})`
		end
		return ""
	end
	env.print = function(...)
		local parts = {}
		for i = 1, select("#", ...) do
			parts[i] = tostring((select(i, ...)))
		end
		world:_log(side, "print", table.concat(parts, " "))
	end
	env.warn = function(...)
		local parts = {}
		for i = 1, select("#", ...) do
			parts[i] = tostring((select(i, ...)))
		end
		world:_log(side, "warn", table.concat(parts, " ") .. where(3))
	end
	env.Instance = self:_strictTable("Instance", {
		new = function(className: string, parent: any?)
			local ok, raw = pcall(roblox.Instance.new, className)
			if not ok then
				error(`Unable to create an Instance of type "{className}"`, 2)
			end
			world:_initDefaults(raw)
			local proxy = world:wrap(raw)
			if parent ~= nil then
				world:_setParent(raw, world:unwrap(parent))
			end
			return proxy
		end,
	})
	env.task = self:_strictTable("task", {
		wait = function(seconds: number?)
			return world.sched:wait(seconds or 0)
		end,
		spawn = function(fn, ...)
			return world.sched:spawn(world.sched.current, fn, ...)
		end,
		defer = function(fn, ...)
			return world.sched:defer(world.sched.current, fn, ...)
		end,
		delay = function(seconds: number?, fn, ...)
			return world.sched:delay(world.sched.current, seconds or 0, fn, ...)
		end,
		cancel = function(thread)
			world.sched:cancel(thread)
		end,
	})
	local osTable = {}
	for k, v in os do
		osTable[k] = v
	end
	osTable.clock = function()
		return world.clockBase + world.sched.now
	end
	osTable.time = function()
		return math.floor(world.T0 + world.sched.now)
	end
	osTable.exit = nil
	osTable.getenv = nil
	osTable.remove = nil
	osTable.rename = nil
	osTable.execute = nil
	env.os = osTable
	env.tick = function()
		return world.T0 + world.sched.now
	end
	env.time = function()
		return world.sched.now
	end
	env.RaycastParams = self:_strictTable("RaycastParams", {
		new = function()
			local fields = {
				FilterType = Enum.RaycastFilterType.Exclude,
				FilterDescendantsInstances = {},
				CollisionGroup = "Default",
				IgnoreWater = false,
				RespectCanCollide = false,
				BruteForceAllSlow = false,
			}
			local proxy = newproxy(true)
			local mt = getmetatable(proxy)
			mt.__index = function(_, key)
				local v = fields[key]
				if v == nil then
					error(`{tostring(key)} is not a valid member of RaycastParams`, 2)
				end
				return v
			end
			mt.__newindex = function(_, key, value)
				if fields[key] == nil then
					error(`{tostring(key)} is not a valid member of RaycastParams`, 2)
				end
				if key == "FilterDescendantsInstances" then
					local copy = {}
					for i, v in value do
						if world.rawOf[v] == nil then
							error("FilterDescendantsInstances aceita só Instances", 2)
						end
						copy[i] = v
					end
					value = copy
				end
				fields[key] = value
			end
			world.simTypes[proxy] = "RaycastParams"
			world.raycastParams[proxy] = fields
			return proxy
		end,
	})
	env.OverlapParams = self:_strictTable("OverlapParams", {
		new = function()
			local fields = {
				FilterType = Enum.RaycastFilterType.Exclude,
				FilterDescendantsInstances = {},
				MaxParts = 0,
				CollisionGroup = "Default",
				RespectCanCollide = false,
				BruteForceAllSlow = false,
			}
			local proxy = newproxy(true)
			local mt = getmetatable(proxy)
			mt.__index = function(_, key)
				local v = fields[key]
				if v == nil then
					error(`{tostring(key)} is not a valid member of OverlapParams`, 2)
				end
				return v
			end
			mt.__newindex = function(_, key, value)
				if fields[key] == nil then
					error(`{tostring(key)} is not a valid member of OverlapParams`, 2)
				end
				if key == "FilterDescendantsInstances" then
					local copy = {}
					for i, v in value do
						if world.rawOf[v] == nil then
							error("FilterDescendantsInstances aceita só Instances", 2)
						end
						copy[i] = v
					end
					value = copy
				end
				fields[key] = value
			end
			world.simTypes[proxy] = "OverlapParams"
			world.overlapParams[proxy] = fields
			return proxy
		end,
	})
	env.shared = {}
	env._G = env
	setmetatable(env, {
		__index = function(_, key)
			return nil
		end,
	})
	side.env = env
	return env
end

function World:_compile(raw)
	local cached = self.compiled[raw]
	if cached then
		return cached
	end
	local source = raw.Source
	local ok, bytecode = pcall(luau.compile, source)
	if not ok then
		error(`erro de sintaxe em {raw:GetFullName()}: {bytecode}`, 0)
	end
	self.compiled[raw] = bytecode
	return bytecode
end

function World:_load(raw, side)
	local base = self:_baseEnv(side)
	local world = self
	local env = setmetatable({}, { __index = base })
	env.script = self:wrap(raw)
	env.require = function(target)
		return world:_require(target, side)
	end
	return luau.load(self:_compile(raw), {
		debugName = raw:GetFullName(),
		environment = env,
		injectGlobals = false,
	})
end

function World:_require(target, side)
	local raw = self.rawOf[target]
	if raw == nil or not raw:IsA("ModuleScript") then
		error(`require: esperado ModuleScript, recebeu {if raw then raw.ClassName else nativeTypeof(target)}`, 3)
	end
	local cache = side.modules
	local entry = cache[raw]
	if entry then
		if entry.loading then
			error(`Requested module was required recursively: {raw:GetFullName()}`, 3)
		end
		if entry.failed then
			error(`Requested module experienced an error while loading: {raw:GetFullName()}`, 3)
		end
		return entry.value
	end
	entry = { loading = true }
	cache[raw] = entry
	local fn = self:_load(raw, side)
	local results = table.pack(pcall(fn))
	entry.loading = false
	if not results[1] then
		entry.failed = true
		error(results[2], 0)
	end
	if results.n ~= 2 then
		entry.failed = true
		error(`Module code did not return exactly one value: {raw:GetFullName()}`, 3)
	end
	entry.value = results[2]
	return entry.value
end

function World:_runScript(raw, side)
	local fn = self:_load(raw, side)
	self.sched:spawn(side, fn)
end

-- Partida -------------------------------------------------------------------------------------------

function World:startServer()
	local sss = self.gameRaw:GetService("ServerScriptService")
	for _, d in sss:GetDescendants() do
		if d.ClassName == "Script" and not d.Disabled then
			self:_runScript(d, self.server)
		end
	end
	self.sched:flush()
end

function World:addPlayer(name: string, userId: number, options: { [string]: any }?)
	local opts = options or {}
	local playerRaw = roblox.Instance.new("Player")
	playerRaw.Name = name
	playerRaw.DisplayName = opts.displayName or name
	playerRaw.UserId = userId
	for _, className in { "Backpack", "PlayerGui", "PlayerScripts" } do
		local child = roblox.Instance.new(className)
		child.Parent = playerRaw
	end
	local side = {
		kind = "client",
		name = "cliente " .. name,
		playerRaw = playerRaw,
		modules = {},
		dead = false,
		startedAt = self.sched.now,
		resetCallback = true,
		viewport = opts.viewport or VIEWPORT_DEFAULT,
	}
	self.sideOfPlayer[playerRaw] = side
	table.insert(self.clients, side)
	self:_setParent(playerRaw, self.playersRaw)
	local sig = self:_data(self.playersRaw).signals.PlayerAdded
	if sig then
		Signal.fire(sig, nil, self:wrap(playerRaw))
	end
	self.sched:flush()

	-- Scripts do cliente: cópia de StarterPlayerScripts em PlayerScripts, rodando no lado do cliente.
	local starter = self.gameRaw:GetService("StarterPlayer"):FindFirstChildOfClass("StarterPlayerScripts")
	local playerScripts = playerRaw:FindFirstChildOfClass("PlayerScripts")
	if starter then
		for _, child in starter:GetChildren() do
			local copy = child:Clone()
			copy.Parent = playerScripts
		end
	end
	local starterGui = self.gameRaw:GetService("StarterGui")
	for _, child in starterGui:GetChildren() do
		child:Clone().Parent = playerRaw:FindFirstChildOfClass("PlayerGui")
	end
	for _, d in playerScripts:GetDescendants() do
		if d.ClassName == "LocalScript" and not d.Disabled then
			self:_runScript(d, side)
		end
	end
	if self.playersRaw.CharacterAutoLoads then
		self.sched:delay(nil, opts.characterDelay or 0.1, function()
			if playerRaw.Parent == self.playersRaw then
				self:spawnCharacter(playerRaw)
			end
		end)
	end
	self.sched:flush()
	return self:wrap(playerRaw), side
end

function World:removePlayer(player)
	local playerRaw = self:unwrap(player)
	local side = self.sideOfPlayer[playerRaw]
	local sig = self:_data(self.playersRaw).signals.PlayerRemoving
	if sig then
		Signal.fire(sig, nil, self:wrap(playerRaw))
	end
	self.sched:flush()
	if side then
		side.dead = true
	end
	self.movers[playerRaw] = nil
	local character = playerRaw.Character
	if character then
		self:_destroy(character)
	end
	self:_destroy(playerRaw)
	self.sched:flush()
end

function World:sideOf(player)
	return self.sideOfPlayer[self:unwrap(player)]
end

-- Roda `fn` numa linha do lado indicado (servidor por padrão), como se fosse código do jogo; devolve o
-- que ela devolver (erro se a linha esperar ou falhar). `fn` recebe a função require desse lado.
function World:runAs(side, fn)
	side = side or self.server
	local results
	local failure
	local co = self.sched:create(side, function()
		local packed = table.pack(xpcall(fn, function(e)
			return debug.traceback(tostring(e), 2)
		end, function(target)
			return self:_require(target, side)
		end))
		if packed[1] then
			results = packed
		else
			failure = packed[2]
		end
	end)
	self.sched:resume(co)
	self.sched:flush()
	if failure then
		error(failure, 2)
	end
	if not results then
		error("runAs: a linha esperou (yield); use só código que não espera", 2)
	end
	return table.unpack(results, 2, results.n)
end

-- Laço de quadros -----------------------------------------------------------------------------------

function World:_runService(name: string)
	local d = self.data[self.runServiceRaw]
	return d and d.signals[name]
end

function World:_fireRun(name: string, filter, ...)
	local sig = self:_runService(name)
	if sig then
		Signal.fire(sig, filter, ...)
		self.sched:flush()
	end
end

function World:_characterParts()
	local list = {}
	self.charPartCache = self.charPartCache or setmetatable({}, { __mode = "k" })
	for playerRaw, side in self.sideOfPlayer do
		local character = not side.dead and playerRaw.Character
		if character and character.Parent then
			local parts = self.charPartCache[character]
			if not parts then
				parts = {}
				for _, d in character:GetDescendants() do
					if d:IsA("BasePart") then
						table.insert(parts, d)
					end
				end
				self.charPartCache[character] = parts
			end
			for _, d in parts do
				if d.CanTouch then
					table.insert(list, { raw = d, side = side, box = { partAabb(d) } })
				end
			end
		end
	end
	return list
end

function World:_touches()
	local parts = nil
	local seen = {}
	for raw in self.touchWatch do
		local d = self.data[raw]
		local touched = d and d.signals.Touched
		local ended = d and d.signals.TouchEnded
		local active = (touched and #touched.connections > 0) or (ended and #ended.connections > 0)
		if not active or d.destroyed then
			if d and d.destroyed then
				self.touchWatch[raw] = nil
			end
			continue
		end
		if not raw.CanTouch or not raw:IsDescendantOf(self.workspaceRaw) then
			continue
		end
		parts = parts or self:_characterParts()
		local box = { partAabb(raw) }
		for _, cp in parts do
			local key = raw
			local contacts = self.contacts[key]
			if not contacts then
				contacts = {}
				self.contacts[key] = contacts
			end
			local overlapping = aabbOverlap(box, cp.box)
			seen[key] = true
			if overlapping and not contacts[cp.raw] then
				contacts[cp.raw] = true
				if touched then
					-- Servidor vê todos os toques; cada cliente só os do próprio personagem.
					local owner = cp.side
					Signal.fire(touched, function(side)
						return side == nil or side.kind == "server" or side == owner
					end, self:wrap(cp.raw))
				end
			elseif not overlapping and contacts[cp.raw] then
				contacts[cp.raw] = nil
				if ended then
					local owner = cp.side
					Signal.fire(ended, function(side)
						return side == nil or side.kind == "server" or side == owner
					end, self:wrap(cp.raw))
				end
			end
		end
	end
	self.sched:flush()
end

-- Caminhada dirigida pelo roteiro: move o personagem inteiro (sem física) ao longo dos pontos.
function World:walk(player, points: { any }, speed: number?, onDone: (() -> ())?)
	local playerRaw = self:unwrap(player)
	self.movers[playerRaw] = {
		points = points,
		index = 1,
		speed = speed or 16,
		onDone = onDone,
		last = nil,
		interrupted = false,
	}
end

function World:isWalking(player): boolean
	return self.movers[self:unwrap(player)] ~= nil
end

function World:stopWalking(player)
	local playerRaw = self:unwrap(player)
	local mover = self.movers[playerRaw]
	self.movers[playerRaw] = nil
	local character = playerRaw.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.MoveDirection = Vector3.zero
	end
	return mover
end

function World:rootOf(player)
	local playerRaw = self:unwrap(player)
	local character = playerRaw.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

function World:teleport(player, position)
	local playerRaw = self:unwrap(player)
	local character = playerRaw.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		error("teleport: jogador sem personagem")
	end
	local look = root.CFrame.LookVector
	self:pivotTo(character, CFrame.lookAt(position, position + Vector3.new(look.X, 0, look.Z)))
	local mover = self.movers[playerRaw]
	if mover then
		mover.last = position
	end
end

function World:_moveWalkers()
	for playerRaw, mover in self.movers do
		local character = playerRaw.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid then
			continue
		end
		local position = root.CFrame.Position
		if mover.last and (position - mover.last).Magnitude > 3 then
			-- O jogo teleportou o personagem (queda, largada): a caminhada para.
			mover.interrupted = true
			self.movers[playerRaw] = nil
			humanoid.MoveDirection = Vector3.zero
			mover.result = "interrupted"
			if mover.onDone then
				mover.onDone("interrupted")
			end
			continue
		end
		if root.Anchored then
			mover.last = position
			humanoid.MoveDirection = Vector3.zero
			continue
		end
		local target = mover.points[mover.index]
		local budget = mover.speed * self.dt
		local newPos = position
		while target and budget > 0 do
			local delta = target - newPos
			local dist = delta.Magnitude
			if dist <= budget then
				newPos = target
				budget -= dist
				mover.index += 1
				target = mover.points[mover.index]
			else
				newPos = newPos + delta.Unit * budget
				budget = 0
			end
		end
		local step = newPos - position
		local flat = Vector3.new(step.X, 0, step.Z)
		humanoid.MoveDirection = if flat.Magnitude > 1e-6 then flat.Unit else Vector3.zero
		local velocity = root.AssemblyLinearVelocity
		local horizontal = if flat.Magnitude > 1e-6 then flat.Unit * mover.speed else Vector3.zero
		root.AssemblyLinearVelocity = Vector3.new(horizontal.X, velocity.Y, horizontal.Z)
		local look = if flat.Magnitude > 1e-6 then flat.Unit else root.CFrame.LookVector
		self:pivotTo(character, CFrame.lookAt(newPos, newPos + Vector3.new(look.X, 0, look.Z)))
		mover.last = newPos
		if target == nil then
			self.movers[playerRaw] = nil
			humanoid.MoveDirection = Vector3.zero
			root.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)
			mover.result = "arrived"
			if mover.onDone then
				mover.onDone("arrived")
			end
		end
	end
end

function World:step()
	local dt = self.dt
	self.sched:advance(dt)
	local queue = self.remoteQueue
	self.remoteQueue = {}
	for _, item in queue do
		self:_deliverRemote(item)
	end
	self.sched:flush()
	self:_fireRun("RenderStepped", function(side)
		return side ~= nil and side.kind == "client"
	end, dt)
	self:_fireRun("Stepped", nil, self.sched.now, dt)
	self:_fireRun("PreSimulation", nil, dt)
	self:_moveWalkers()
	self:_touches()
	self:_fireRun("PostSimulation", nil, dt)
	self:_fireRun("Heartbeat", nil, dt)
end

function World:runFor(seconds: number)
	local frames = math.max(1, math.floor(seconds / self.dt + 0.5))
	for _ = 1, frames do
		self:step()
	end
end

-- Roda até `predicate()` ser verdadeiro; erro com `what` se passar de `timeout` segundos virtuais.
function World:runUntil(predicate: () -> boolean, timeout: number, what: string): number
	local start = self.sched.now
	while not predicate() do
		if self.sched.now - start > timeout then
			error(`tempo esgotado ({timeout} s) esperando: {what}`, 2)
		end
		self:step()
	end
	return self.sched.now - start
end

function World:now(): number
	return self.sched.now
end

-- Leituras de apoio para o roteiro ------------------------------------------------------------------

function World:roundState()
	return self.gameRaw:GetService("ReplicatedStorage"):FindFirstChild("RoundState")
end

function World:round(name: string): any
	local folder = self:roundState()
	return folder and folder:GetAttribute(name)
end

function World:phase(): string?
	return self:round("Phase")
end

function World:attr(player, name: string): any
	return self:unwrap(player):GetAttribute(name)
end

function World:playerGui(player)
	return self:unwrap(player):FindFirstChildOfClass("PlayerGui")
end

-- Busca por caminho de nomes a partir do PlayerGui ("GincanaHud.TopBar.Text").
function World:findGui(player, path: string)
	local current = self:playerGui(player)
	for name in string.gmatch(path, "[^%.]+") do
		if current == nil then
			return nil
		end
		current = current:FindFirstChild(name)
	end
	return current
end

-- Toque/clique num botão: só funciona se ele está desenhado na tela.
function World:click(player, path: string): boolean
	return self:clickGui(player, self:findGui(player, path))
end

-- O mesmo toque, num botão já encontrado (linhas de lista, que não têm nome único).
function World:clickGui(player, raw): boolean
	if raw == nil or not raw:IsA("GuiButton") or not self:guiShown(raw) then
		return false
	end
	local side = self:sideOf(player)
	local d = self.data[raw]
	for _, name in { "Activated", "MouseButton1Click" } do
		local sig = d and d.signals[name]
		if sig then
			if name == "Activated" then
				Signal.fire(sig, sideFilter(side), nil, 1)
			else
				Signal.fire(sig, sideFilter(side))
			end
		end
	end
	self.sched:flush()
	return true
end

-- Apoio de roteiro: o que a câmera do cliente mostra. Devolve { subject = Instance?, cameraType = EnumItem }.
function World:cameraOf(player)
	local side = self:sideOf(player)
	local camera = self:runAs(side, function()
		return self:wrap(self.workspaceRaw).CurrentCamera
	end)
	if camera == nil then
		return { subject = nil, cameraType = nil }
	end
	return { subject = self:unwrap(camera.CameraSubject), cameraType = camera.CameraType }
end

-- Apoio de roteiro: simula, no servidor, o que um servidor das Etapas 2 e 3 faria na rede
-- (nomes da docs/equipe2-etapas2-3.md, seção 4). Servem a cenários que exercitam a tela contra o
-- servidor de hoje; nenhum código do jogo passa por aqui.
function World:serverRemote(name: string): any
	local folder = self.gameRaw:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
	assert(folder, "sem ReplicatedStorage.Remotes")
	local existing = folder:FindFirstChild(name)
	if existing then
		return existing
	end
	local remote = roblox.Instance.new("RemoteEvent")
	remote.Name = name
	self:_setParent(remote, folder)
	self.sched:flush()
	return remote
end

function World:setRoundAttr(name: string, value: any)
	self:_setAttribute(self:roundState(), name, value)
	self.sched:flush()
end

function World:setPlayerAttr(player, name: string, value: any)
	self:_setAttribute(self:unwrap(player), name, value)
	self.sched:flush()
end

function World:fireClient(player, remoteName: string, ...)
	local remote = self:serverRemote(remoteName)
	local side = self:sideOf(player)
	self:_queueRemote(remote, "client", side, table.pack(...))
end

-- Pedidos que os clientes mandaram ao servidor por esse remote (do registro de rede).
function World:clientRequests(remoteName: string): { any }
	local list = {}
	for _, item in self.remoteLog do
		if item.remote == remoteName and item.direction == "C->S" then
			table.insert(list, item)
		end
	end
	return list
end

-- Botão "Redefinir" do menu do Roblox.
function World:pressReset(player)
	local side = self:sideOf(player)
	local callback = side.resetCallback
	local raw = self.rawOf[callback]
	if raw then
		local sig = self:_signal(raw, "Event")
		Signal.fire(sig, sideFilter(side))
	elseif callback == true then
		local character = side.playerRaw.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			self:setHealth(humanoid, 0)
		end
	end
	self.sched:flush()
	return if raw then "BindableEvent" else tostring(callback)
end

return World
