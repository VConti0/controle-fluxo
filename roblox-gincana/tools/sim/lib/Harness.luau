-- Roteiro: cria o mundo de um cenário, registra a linha do tempo das fases, confere as asserções e
-- imprime o resumo. Aviso ou erro de script que o cenário não declarou como esperado é falha.

local roblox = require("@lune/roblox")
local World = require("./World")

local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3

local Harness = {}
Harness.__index = Harness

-- Mapa fixo: desliga a votação do intervalo (Config.FIXED_MAP não vazio), como no modo de teste. Os cenários da
-- Etapa 1 usam este para continuar jogando sempre no Píer, com a variação padrão.
Harness.PIER = { FIXED_MAP = '"Pier"' }

function Harness.new(name: string, options: { [string]: any }?)
	local self = setmetatable({}, Harness)
	self.name = name
	self.checks = {}
	self.notes = {}
	self.expected = {}
	self.timeline = {}
	self.failed = false
	local opts = options or {}
	local world = World.new({ seed = opts.seed or 7, echo = opts.echo, config = opts.config })
	self.world = world
	table.insert(world.attrHooks, function(raw, attr, value)
		if attr == "Phase" and raw.Name == "RoundState" then
			table.insert(self.timeline, { t = world:now(), phase = value, round = raw:GetAttribute("RoundId") })
		end
	end)
	return self
end

function Harness:check(condition: any, label: string, detail: any?)
	local ok = condition and true or false
	table.insert(self.checks, { ok = ok, label = label, detail = detail, t = self.world:now() })
	if not ok then
		self.failed = true
	end
	return ok
end

function Harness:equal(actual: any, expected: any, label: string)
	return self:check(actual == expected, label, `esperado {tostring(expected)}, veio {tostring(actual)}`)
end

function Harness:note(text: string)
	table.insert(self.notes, string.format("[%7.2f] %s", self.world:now(), text))
end

-- Aviso que o cenário provoca de propósito (padrão Lua, procurado no texto).
function Harness:expectWarn(pattern: string, why: string)
	table.insert(self.expected, { pattern = pattern, why = why, seen = 0 })
end

-- Fases -----------------------------------------------------------------------------------------

function Harness:waitPhase(phase: string, timeout: number): number
	local w = self.world
	return w:runUntil(function()
		return w:phase() == phase
	end, timeout, "fase " .. phase)
end

function Harness:phasesSince(t: number): { string }
	local list = {}
	for _, entry in self.timeline do
		if entry.t >= t then
			table.insert(list, entry.phase)
		end
	end
	return list
end

-- Entra na fila tocando no botão da tela do jogador.
function Harness:joinQueue(player)
	local w = self.world
	local clicked = false
	w:runUntil(function()
		clicked = w:click(player, "GincanaHud.QueueButton")
		return clicked
	end, 5, "botão Entrar na gincana visível")
	w:runUntil(function()
		return w:attr(player, "Queued") == true
	end, 2, "atributo Queued ligado")
end

-- Remotes e atributos ---------------------------------------------------------------------------

-- O cliente do jogador dispara um remote (FireServer), como o botão da tela faria.
function Harness:fire(player, remoteName: string, ...)
	local w = self.world
	local args = table.pack(...)
	w:runAs(w:sideOf(player), function()
		local remote = w.game:GetService("ReplicatedStorage"):FindFirstChild("Remotes"):FindFirstChild(remoteName)
		remote:FireServer(table.unpack(args, 1, args.n))
	end)
	w:runFor(0.1)
end

-- Avisos de dupla (DuoUpdate) recebidos pelo jogador a partir do instante `since`, em ordem.
function Harness:duoUpdates(player, since: number?): { any }
	local name = self.world:unwrap(player).Name
	local list = {}
	for _, r in self.world.remoteLog do
		if r.remote == "DuoUpdate" and r.player == name and r.t >= (since or 0) then
			table.insert(list, r.args[1])
		end
	end
	return list
end

-- Atributo de RoundState como texto/valor (nil se não existe).
function Harness:roundAttr(name: string): any
	return self.world:round(name)
end

-- Mapa e rota -----------------------------------------------------------------------------------

function Harness:map()
	local w = self.world
	local arena = w.workspaceRaw:FindFirstChild("Arena")
	local name = w:round("MapName")
	return arena and name and arena:FindFirstChild(name)
end

-- Ponto do mundo a partir de coordenadas do arquivo do mapa (o StartPad é a origem do arquivo).
function Harness:mapPoint(x: number, y: number, z: number)
	local map = self:map()
	assert(map, "sem mapa carregado")
	return (map.PrimaryPart.CFrame * CFrame.new(x, y, z)).Position
end

-- Caminha pelos pontos (coordenadas do mapa, altura da raiz) e roda até chegar.
function Harness:walkMap(player, points: { { number } }, speed: number?, timeout: number?): string
	local w = self.world
	local world = {}
	for i, p in points do
		world[i] = self:mapPoint(p[1], p[2], p[3])
	end
	local result = nil
	w:walk(player, world, speed or 16, function(r)
		result = r
	end)
	w:runUntil(function()
		return result ~= nil
	end, timeout or 120, "caminhada terminar")
	return result :: string
end

-- Várias caminhadas ao mesmo tempo: { { player, points, speed } }. Devolve o resultado de cada uma.
function Harness:walkTogether(list: { { any } }, timeout: number?): { string }
	local w = self.world
	local results = {}
	for i, item in list do
		local points = {}
		for j, p in item[2] do
			points[j] = self:mapPoint(p[1], p[2], p[3])
		end
		w:walk(item[1], points, item[3] or 16, function(r)
			results[i] = r
		end)
	end
	w:runUntil(function()
		for i in list do
			if results[i] == nil then
				return false
			end
		end
		return true
	end, timeout or 120, "caminhadas terminarem")
	return results
end

function Harness:rootMapPosition(player)
	local root = self.world:rootOf(player)
	local map = self:map()
	return map.PrimaryPart.CFrame:PointToObjectSpace(root.CFrame.Position)
end

-- Relatório -------------------------------------------------------------------------------------

function Harness:finish(err: any?)
	local w = self.world
	if err then
		self:check(false, "roteiro rodou até o fim", tostring(err))
	end
	local unexpected = {}
	for _, entry in w.logs do
		if entry.kind == "warn" or entry.kind == "error" then
			local matched = false
			for _, e in self.expected do
				if string.find(entry.text, e.pattern) then
					e.seen += 1
					matched = true
				end
			end
			if not matched then
				table.insert(unexpected, entry)
			end
		end
	end
	self:check(#unexpected == 0, "nenhum aviso/erro de script inesperado", `{#unexpected} inesperado(s)`)

	print(string.rep("=", 78))
	print(`CENÁRIO {self.name}`)
	local line = {}
	for _, entry in self.timeline do
		table.insert(line, string.format("%.1f %s", entry.t, entry.phase))
	end
	print("  fases: " .. table.concat(line, " → "))
	for _, n in self.notes do
		print("  " .. n)
	end
	for _, c in self.checks do
		local mark = if c.ok then "  ok     " else "  FALHOU "
		local text = mark .. c.label
		if not c.ok and c.detail ~= nil then
			text ..= " — " .. tostring(c.detail)
		end
		print(text)
	end
	for _, e in self.expected do
		print(`  aviso esperado ({e.why}): {e.seen} ocorrência(s)`)
	end
	for _, entry in unexpected do
		print("  INESPERADO " .. w:formatLog(entry))
	end
	for _, text in w.workarounds do
		print("  CONTORNO: " .. text)
	end
	local passed, total = 0, #self.checks
	for _, c in self.checks do
		if c.ok then
			passed += 1
		end
	end
	print(string.format("  resultado: %d/%d verificações; %.1f s virtuais", passed, total, w:now()))
	return not self.failed
end

Harness.Vector3 = Vector3
Harness.CFrame = CFrame
Harness.Enum = roblox.Enum

return Harness
