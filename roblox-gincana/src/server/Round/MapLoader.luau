--!strict
-- Carga e descarga do mapa da rodada (docs/CONTRATO.md, seções 2 e 4).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapContract = require(Shared.MapContract)
local State = require(Shared.Net.State)
local MapCheck = require(Shared.Logic.MapCheck)
local Settings = require(script.Parent.Settings)

export type Vec3 = { x: number, y: number, z: number }

-- Caixa de detecção em espaço local (cframe) com meias-medidas `half`.
export type Zone = { index: number, cframe: CFrame, half: Vec3 }

export type KillBox = { cframe: CFrame, half: Vec3 }

export type MapInfo = {
	name: string,
	displayName: string,
	model: Model,
	timeLimit: number,
	killY: number,
	startPad: BasePart,
	finish: BasePart,
	checkpointCount: number,
	gates: { BasePart },
	killBoxes: { KillBox },
	-- zones[j] para j = 1..N+1 (N+1 = chegada)
	zones: { Zone },
	-- StartPad, CP1..N, chegada (posição no mundo)
	points: { Vec3 },
}

local DEFAULT_GRAVITY = 196.2
local DEFAULT_TIME_LIMIT = 120
local DEFAULT_KILL_Y = -100

local MapLoader = {}

local obstaclesApi: any = nil
local obstaclesLoaded = false

-- Módulo de obstáculos da Equipe 1: pode não existir ou falhar, e nada disso derruba a rodada.
local function getObstacles(): any
	if obstaclesLoaded then
		return obstaclesApi
	end
	obstaclesLoaded = true
	local server = (script.Parent :: Instance).Parent :: Instance
	local module = server:FindFirstChild("Obstacles")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok then
			obstaclesApi = result
		else
			warn("[Gincana] Obstacles falhou ao carregar: " .. tostring(result))
		end
	end
	return obstaclesApi
end

local function callObstacles(method: string, map: Model)
	local api = getObstacles()
	if type(api) ~= "table" then
		return
	end
	local fn = (api :: any)[method]
	if type(fn) ~= "function" then
		return
	end
	local ok, err = pcall(fn, map)
	if not ok then
		warn(`[Gincana] Obstacles.{method} falhou: {err}`)
	end
end

local function ensureArena(): Folder
	local arena = workspace:FindFirstChild(State.ARENA_FOLDER)
	if arena and arena:IsA("Folder") then
		return arena
	end
	local folder = Instance.new("Folder")
	folder.Name = State.ARENA_FOLDER
	folder.Parent = workspace
	return folder
end

local function vec(v: Vector3): Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

local function zoneOf(index: number, part: BasePart): Zone
	local height = Settings.CHECKPOINT_ZONE_HEIGHT
	-- A peça estendida para cima: a área de detecção são os 14 studs acima do piso.
	return {
		index = index,
		cframe = part.CFrame * CFrame.new(0, height / 2, 0),
		half = { x = part.Size.X / 2, y = part.Size.Y / 2 + height / 2, z = part.Size.Z / 2 },
	}
end

local function taggedParts(map: Model, tag: string): { BasePart }
	local list: { BasePart } = {}
	for _, instance in map:GetDescendants() do
		if instance:IsA("BasePart") and CollectionService:HasTag(instance, tag) then
			table.insert(list, instance)
		end
	end
	return list
end

-- Lê tudo o que a rodada precisa do mapa já posicionado. Erro se o mapa não segue o contrato.
local function readMap(name: string, model: Model): MapInfo
	local startPad = model.PrimaryPart
	assert(startPad, `mapa {name}: sem PrimaryPart (StartPad)`)
	-- Chegada pela etiqueta (contrato); o nome "Finish" fica como reserva.
	local finishInstance: Instance? = taggedParts(model, MapContract.Tags.Finish)[1] or model:FindFirstChild("Finish")
	assert(finishInstance and finishInstance:IsA("BasePart"), `mapa {name}: sem Finish`)
	local checkpointsFolder = model:FindFirstChild(MapContract.Folders.Checkpoints)
	assert(checkpointsFolder, `mapa {name}: sem pasta Checkpoints`)

	local byIndex: { [number]: BasePart } = {}
	local count = 0
	for _, child in checkpointsFolder:GetChildren() do
		local index = child:GetAttribute(MapContract.PartAttributes.CheckpointIndex)
		if child:IsA("BasePart") and type(index) == "number" and index >= 1 then
			byIndex[index] = child
			count = math.max(count, index)
		end
	end
	assert(count >= 1, `mapa {name}: nenhum checkpoint`)
	for i = 1, count do
		assert(byIndex[i], `mapa {name}: falta o checkpoint {i}`)
	end

	local zones: { Zone } = {}
	local points: { Vec3 } = { vec(startPad.Position) }
	for i = 1, count do
		table.insert(zones, zoneOf(i, byIndex[i]))
		table.insert(points, vec(byIndex[i].Position))
	end
	table.insert(zones, zoneOf(count + 1, finishInstance))
	table.insert(points, vec(finishInstance.Position))

	-- Peças Kill: etiquetadas em qualquer lugar do mapa, mais as da pasta KillZones.
	local killSet: { [BasePart]: boolean } = {}
	local killBoxes: { KillBox } = {}
	local function addKill(part: BasePart)
		if killSet[part] then
			return
		end
		killSet[part] = true
		table.insert(killBoxes, {
			cframe = part.CFrame,
			half = { x = part.Size.X / 2, y = part.Size.Y / 2, z = part.Size.Z / 2 },
		})
	end
	for _, part in taggedParts(model, MapContract.Tags.Kill) do
		addKill(part)
	end
	local killFolder = model:FindFirstChild(MapContract.Folders.KillZones)
	if killFolder then
		for _, child in killFolder:GetChildren() do
			if child:IsA("BasePart") then
				addKill(child)
			end
		end
	end

	local rawTimeLimit = model:GetAttribute(MapContract.MapAttributes.TimeLimit)
	local timeLimit =
		MapCheck.timeLimit(rawTimeLimit, Settings.MAP_TIME_LIMIT_MIN, Settings.MAP_TIME_LIMIT_MAX, DEFAULT_TIME_LIMIT)
	if timeLimit ~= rawTimeLimit then
		warn(`[Gincana] mapa {name}: TimeLimit {tostring(rawTimeLimit)} fora de {Settings.MAP_TIME_LIMIT_MIN}..{Settings.MAP_TIME_LIMIT_MAX}; usando {timeLimit}`)
	end
	local killY = model:GetAttribute(MapContract.MapAttributes.KillY)
	local displayName = model:GetAttribute(MapContract.MapAttributes.DisplayName)

	return {
		name = name,
		displayName = if type(displayName) == "string" then displayName else name,
		model = model,
		timeLimit = timeLimit,
		killY = if type(killY) == "number" then killY else DEFAULT_KILL_Y,
		startPad = startPad,
		finish = finishInstance,
		checkpointCount = count,
		gates = taggedParts(model, MapContract.Tags.StartGate),
		killBoxes = killBoxes,
		zones = zones,
		points = points,
	}
end

-- Clona o mapa, posiciona antes de entrar no Workspace, aplica a gravidade e liga os obstáculos.
function MapLoader.load(name: string): MapInfo
	local mapsFolder = ServerStorage:FindFirstChild("Maps")
	local template = mapsFolder and mapsFolder:FindFirstChild(name)
	assert(template and template:IsA("Model"), `[Gincana] mapa {name} não existe em ServerStorage.Maps`)

	local model = template:Clone() :: Model
	model:PivotTo(CFrame.new(Settings.MAP_ORIGIN))
	model.Parent = ensureArena()

	local ok, result = pcall(function()
		local info = readMap(name, model)
		local gravity = model:GetAttribute(MapContract.MapAttributes.Gravity)
		workspace.Gravity = if type(gravity) == "number" then gravity else DEFAULT_GRAVITY
		-- RoundStart antes de Obstacles.start: obstáculos cíclicos calculam a posição a partir dele.
		model:SetAttribute("RoundStart", workspace:GetServerTimeNow())
		callObstacles("start", model)
		return info
	end)
	if not ok then
		workspace.Gravity = DEFAULT_GRAVITY
		model:Destroy()
		error(result, 0)
	end
	return result :: MapInfo
end

function MapLoader.unload(info: MapInfo)
	callObstacles("stop", info.model)
	info.model:Destroy()
	workspace.Gravity = DEFAULT_GRAVITY
end

-- Rede de segurança: devolve a gravidade padrão e apaga o que sobrou em Workspace.Arena (um mapa de
-- rodada que deu erro no meio), chamando Obstacles.stop em cada modelo antes.
function MapLoader.sweepArena()
	workspace.Gravity = DEFAULT_GRAVITY
	local arena = workspace:FindFirstChild(State.ARENA_FOLDER)
	if not arena then
		return
	end
	for _, child in arena:GetChildren() do
		if child:IsA("Model") then
			callObstacles("stop", child)
		end
	end
	arena:ClearAllChildren()
end

return MapLoader
