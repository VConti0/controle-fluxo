--!strict
-- Obstáculos no servidor. `start(map)` / `stop(map)` são chamados pela Equipe 2 (CONTRATO §4).
-- Um único laço Heartbeat atende todos os obstáculos de todos os mapas ativos; cada tipo registra o
-- seu passo com `ctx.onStep` e a sua limpeza com `ctx.own`.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapContract = require(Shared:WaitForChild("MapContract"))
local Schema = require(Shared:WaitForChild("Obstacles"):WaitForChild("Schema"))
local Physics = require(script.Physics)
local Theme = require(script.Theme)

export type Ctx = Physics.Ctx
export type Kind = { start: (ctx: Ctx) -> () }

-- Registro explícito: tipo que não aparece aqui não tem lado servidor.
local KINDS: { [string]: Kind } = {
	Sweeper = require(script.Kinds.Sweeper),
	MovingPlatform = require(script.Kinds.MovingPlatform),
	FallingPlatform = require(script.Kinds.FallingPlatform),
	Conveyor = require(script.Kinds.Conveyor),
	Pendulum = require(script.Kinds.Pendulum),
	RollingLog = require(script.Kinds.RollingLog),
	PushWall = require(script.Kinds.PushWall),
	RotatingDisc = require(script.Kinds.RotatingDisc),
}

type Step = { fn: (dt: number) -> (), dead: boolean }
type MapState = {
	cleanups: { () -> () },
	steps: { Step },
}

local active: { [Model]: MapState } = {}
local heartbeat: RBXScriptConnection? = nil
-- Tipos que precisam de servidor (família F ou S) e ainda não têm módulo; avisados uma vez por mapa.
local warnedUnknown: { [Model]: { [string]: boolean } } = {}

local function runCleanup(fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warn(`[Obstacles] erro na limpeza: {err}`)
	end
end

local function ensureLoop()
	if heartbeat then
		return
	end
	heartbeat = RunService.Heartbeat:Connect(function(dt: number)
		for map, state in active do
			for _, step in state.steps do
				if step.dead then
					continue
				end
				local ok, err = pcall(step.fn, dt)
				if not ok then
					-- Um passo com erro não pode inundar a saída nem parar os outros.
					step.dead = true
					warn(`[Obstacles] passo desligado em {map.Name} após erro: {err}`)
				end
			end
		end
	end)
end

local function stopLoopIfIdle()
	if next(active) == nil and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

local function makeCtx(map: Model, root: Model, state: MapState, params: { [string]: any }): Ctx
	local function own(thing: Instance | RBXScriptConnection | () -> ())
		local kind = typeof(thing)
		if kind == "function" then
			table.insert(state.cleanups, thing :: () -> ())
		elseif kind == "RBXScriptConnection" then
			table.insert(state.cleanups, function()
				(thing :: RBXScriptConnection):Disconnect()
			end)
		else
			table.insert(state.cleanups, function()
				(thing :: Instance):Destroy()
			end)
		end
	end
	return {
		root = root,
		params = params,
		elapsed = function(): number?
			local roundStart = map:GetAttribute(MapContract.MapAttributes.RoundStart)
			if typeof(roundStart) ~= "number" then
				return nil
			end
			return workspace:GetServerTimeNow() - roundStart
		end,
		onStep = function(fn: (dt: number) -> ())
			table.insert(state.steps, { fn = fn, dead = false })
		end,
		own = own,
	}
end

local Obstacles = {}

function Obstacles.start(map: Model)
	if active[map] then
		Obstacles.stop(map)
	end
	local state: MapState = { cleanups = {}, steps = {} }
	active[map] = state
	warnedUnknown[map] = {}
	ensureLoop()

	local themed, themeError = pcall(Theme.apply, map)
	if not themed then
		warn(`[Obstacles] Theme.apply falhou: {themeError}`)
	end

	local folder = map:FindFirstChild(MapContract.Folders.Obstacles)
	if folder == nil then
		return
	end
	for _, root in folder:GetDescendants() do
		if not (root:IsA("Model") and CollectionService:HasTag(root, MapContract.Tags.Obstacle)) then
			continue
		end
		local problems = Schema.validate(root)
		if #problems > 0 then
			warn(`[Obstacles] {root.Name} ignorado: {table.concat(problems, "; ")}`)
			continue
		end
		local typeName = root:GetAttribute(MapContract.PartAttributes.ObstacleType) :: string
		local kind = KINDS[typeName]
		if kind == nil then
			-- Tipos só de cliente (famílias C e P) não têm lado servidor: normal. Já um tipo de
			-- física ou de estado do servidor sem módulo é um tipo ainda não implementado.
			local family = Schema.KINDS[typeName].family
			local warned = warnedUnknown[map]
			if (family == "F" or family == "S") and not warned[typeName] then
				warned[typeName] = true
				warn(`[Obstacles] o tipo {typeName} ainda não tem comportamento no servidor ({map.Name})`)
			end
			continue
		end
		local params = Schema.read(root)
		local ctx = makeCtx(map, root, state, params)
		local ok, err = pcall(kind.start, ctx)
		if not ok then
			warn(`[Obstacles] {root.Name} ({typeName}) falhou ao iniciar: {err}`)
		end
	end
end

function Obstacles.stop(map: Model)
	local state = active[map]
	if state == nil then
		return
	end
	active[map] = nil
	warnedUnknown[map] = nil
	-- Ordem inversa: o que foi criado por último (constraints) cai antes do que veio primeiro.
	for index = #state.cleanups, 1, -1 do
		runCleanup(state.cleanups[index])
	end
	Theme.restore(map)
	stopLoopIfIdle()
end

return Obstacles
