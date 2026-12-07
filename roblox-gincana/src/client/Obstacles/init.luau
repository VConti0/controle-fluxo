--!strict
-- Obstáculos no cliente. `Obstacles.init()` é chamado uma vez (CONTRATO §4) e passa a cuidar sozinho de
-- toda peça etiquetada `Obstacle` que estiver no Workspace. Um único laço PreSimulation atende todos.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapContract = require(Shared:WaitForChild("MapContract"))
local Schema = require(Shared:WaitForChild("Obstacles"):WaitForChild("Schema"))

export type Ctx = {
	root: Model,
	params: { [string]: any },
	elapsed: () -> number?, -- GetServerTimeNow() - RoundStart; nil se ainda não há RoundStart
	onStep: (fn: (dt: number) -> ()) -> (), -- RunService.PreSimulation
	own: (thing: Instance | RBXScriptConnection | () -> ()) -> (),
}
export type Kind = { start: (ctx: Ctx) -> () }

-- Registro explícito: tipo que não aparece aqui não tem lado cliente.
local KINDS: { [string]: Kind } = {
	FallingPlatform = require(script.Kinds.FallingPlatform),
	DisappearingFloor = require(script.Kinds.DisappearingFloor),
	Press = require(script.Kinds.Press),
	Trampoline = require(script.Kinds.Trampoline),
	Ice = require(script.Kinds.Ice),
	Fan = require(script.Kinds.Fan),
	Laser = require(script.Kinds.Laser),
}

local WAIT_FOR_PARTS_SECONDS = 5

type Step = { fn: (dt: number) -> (), dead: boolean }
type Entry = {
	root: Model,
	removed: boolean,
	cleanups: { () -> () },
	steps: { Step },
	destroying: RBXScriptConnection?,
}

local tracked: { [Instance]: Entry } = {}
local connections: { RBXScriptConnection } = {}
local warnedKinds: { [string]: boolean } = {}
local initialized = false

-- O mapa é o Model ancestral que tem o atributo Order.
local function findMap(root: Instance): Model?
	local current = root.Parent
	while current do
		if current:IsA("Model") and current:GetAttribute(MapContract.MapAttributes.Order) ~= nil then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function untrack(root: Instance)
	local entry = tracked[root]
	if entry == nil then
		return
	end
	tracked[root] = nil
	entry.removed = true
	if entry.destroying then
		entry.destroying:Disconnect()
	end
	for index = #entry.cleanups, 1, -1 do
		local ok, err = pcall(entry.cleanups[index])
		if not ok then
			warn(`[Obstacles] erro na limpeza de {root.Name}: {err}`)
		end
	end
end

local function makeCtx(entry: Entry, params: { [string]: any }): Ctx
	local cachedMap: Model? = nil
	local function own(thing: Instance | RBXScriptConnection | () -> ())
		local kind = typeof(thing)
		if kind == "function" then
			table.insert(entry.cleanups, thing :: () -> ())
		elseif kind == "RBXScriptConnection" then
			table.insert(entry.cleanups, function()
				(thing :: RBXScriptConnection):Disconnect()
			end)
		else
			table.insert(entry.cleanups, function()
				(thing :: Instance):Destroy()
			end)
		end
	end
	return {
		root = entry.root,
		params = params,
		elapsed = function(): number?
			if cachedMap == nil or cachedMap.Parent == nil then
				cachedMap = findMap(entry.root)
			end
			local map = cachedMap
			if map == nil then
				return nil
			end
			local roundStart = map:GetAttribute(MapContract.MapAttributes.RoundStart)
			if typeof(roundStart) ~= "number" then
				return nil
			end
			return workspace:GetServerTimeNow() - roundStart
		end,
		onStep = function(fn: (dt: number) -> ())
			table.insert(entry.steps, { fn = fn, dead = false })
		end,
		own = own,
	}
end

local function setup(entry: Entry)
	local root = entry.root
	local typeName = root:GetAttribute(MapContract.PartAttributes.ObstacleType)
	local spec = if typeof(typeName) == "string" then Schema.KINDS[typeName] else nil
	if spec == nil then
		warn(`[Obstacles] {root.Name}: Type desconhecido ({tostring(typeName)})`)
		return
	end

	local kind = KINDS[typeName :: string]
	if kind == nil then
		-- Tipos de servidor (famílias F e S) não têm nada a fazer aqui; só C e P deveriam ter módulo.
		if (spec.family == "C" or spec.family == "P") and not warnedKinds[typeName :: string] then
			warnedKinds[typeName :: string] = true
			warn(`[Obstacles] o tipo {typeName} ainda não tem comportamento no cliente`)
		end
		return
	end

	-- As peças podem chegar um pouco depois da raiz.
	for _, partName in spec.parts do
		if root:WaitForChild(partName, WAIT_FOR_PARTS_SECONDS) == nil then
			warn(`[Obstacles] {root.Name}: a peça {partName} não chegou em {WAIT_FOR_PARTS_SECONDS} s; ignorado`)
			return
		end
		if entry.removed then
			return
		end
	end

	local problems = Schema.validate(root)
	if #problems > 0 then
		warn(`[Obstacles] {root.Name} ignorado: {table.concat(problems, "; ")}`)
		return
	end

	local ok, err = pcall(kind.start, makeCtx(entry, Schema.read(root)))
	if not ok then
		warn(`[Obstacles] {root.Name} ({typeName}) falhou ao iniciar: {err}`)
	end
end

local function track(instance: Instance)
	if tracked[instance] or not instance:IsA("Model") or not instance:IsDescendantOf(workspace) then
		return
	end
	local entry: Entry = { root = instance, removed = false, cleanups = {}, steps = {}, destroying = nil }
	tracked[instance] = entry
	entry.destroying = instance.Destroying:Connect(function()
		untrack(instance)
	end)
	task.spawn(function()
		setup(entry)
		-- Se foi removido enquanto esperava as peças, setup já devolveu; limpa o que tenha registrado.
		if entry.removed then
			for index = #entry.cleanups, 1, -1 do
				pcall(entry.cleanups[index])
			end
			entry.cleanups = {}
		end
	end)
end

local Obstacles = {}

function Obstacles.init()
	if initialized then
		return
	end
	initialized = true

	table.insert(connections, CollectionService:GetInstanceAddedSignal(MapContract.Tags.Obstacle):Connect(track))
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(MapContract.Tags.Obstacle):Connect(untrack)
	)
	for _, instance in CollectionService:GetTagged(MapContract.Tags.Obstacle) do
		track(instance)
	end

	table.insert(
		connections,
		RunService.PreSimulation:Connect(function(dt: number)
			for root, entry in tracked do
				for _, step in entry.steps do
					if step.dead then
						continue
					end
					local ok, err = pcall(step.fn, dt)
					if not ok then
						step.dead = true
						warn(`[Obstacles] passo de {root.Name} desligado após erro: {err}`)
					end
				end
			end
		end)
	)
end

return Obstacles
