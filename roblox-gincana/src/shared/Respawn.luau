--!strict
-- Queda e volta ao checkpoint. Contrato com a Equipe 1: `Respawn.fall(character, motivo)`, chamável no
-- servidor (qualquer personagem) ou no cliente (só o próprio). Fora da corrida (InRace desligado) não faz nada,
-- então outros modos do jogo não são afetados. Nunca recarrega personagem nem mexe em Health.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Config = require(script.Parent.Config)
local MapContract = require(script.Parent.MapContract)
local State = require(script.Parent.Net.State)
local Remotes = require(script.Parent.Net.Remotes)

local Respawn = {}

local IS_SERVER = RunService:IsServer()
local COOLDOWN = Config.FALL_COOLDOWN_SECONDS
local FELL_MIN_INTERVAL = 0.5
local MAX_REASON_LENGTH = 32
local KILL_PROBE_RADIUS = 2.5

local serverCallbacks: { (player: Player, reason: string) -> () } = {}
local localCallbacks: { (reason: string) -> () } = {}
-- Instante (os.clock) da última queda de cada jogador, no servidor.
local lastFall: { [Player]: number } = {}
local lastFellMessage: { [Player]: number } = {}
local lastLocalFall = -math.huge

local function roundState(): Folder?
	local folder = ReplicatedStorage:FindFirstChild(State.ROUND_STATE_FOLDER)
	if folder and folder:IsA("Folder") then
		return folder
	end
	return nil
end

local function roundAttr(name: string): any
	local folder = roundState()
	if folder then
		return folder:GetAttribute(name)
	end
	return nil
end

local function currentMap(): Model?
	local arena = workspace:FindFirstChild(State.ARENA_FOLDER)
	local mapName = roundAttr(State.RoundAttr.MapName)
	if arena and type(mapName) == "string" and mapName ~= "" then
		local map = arena:FindFirstChild(mapName)
		if map and map:IsA("Model") then
			return map
		end
	end
	return nil
end

-- Chegada do mapa: pela etiqueta Finish (contrato), com o nome "Finish" como reserva.
function Respawn.finishPart(map: Model): BasePart?
	for _, descendant in map:GetDescendants() do
		if descendant:IsA("BasePart") and descendant:HasTag(MapContract.Tags.Finish) then
			return descendant
		end
	end
	local byName = map:FindFirstChild("Finish")
	if byName and byName:IsA("BasePart") then
		return byName
	end
	return nil
end

-- Peça do ponto de índice `index`: 0 = StartPad, k = checkpoint k, N+1 = chegada.
local function pointPart(map: Model, index: number, count: number): BasePart?
	if index <= 0 then
		return map.PrimaryPart
	end
	if index > count then
		return Respawn.finishPart(map)
	end
	local folder = map:FindFirstChild(MapContract.Folders.Checkpoints)
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("BasePart") and child:GetAttribute(MapContract.PartAttributes.CheckpointIndex) == index then
				return child
			end
		end
	end
	return nil
end

-- Onde o jogador reaparece, lendo só atributos do Player e o mapa em Workspace.Arena.
-- nil = fora da corrida (ou mapa ainda não disponível): `fall` não faz nada.
function Respawn.targetCFrame(player: Player): CFrame?
	if player:GetAttribute(State.PlayerAttr.InRace) ~= true then
		return nil
	end
	local map = currentMap()
	if not map then
		return nil
	end
	local countValue = roundAttr(State.RoundAttr.CheckpointCount)
	local count = if type(countValue) == "number" then countValue else 0

	local index: number
	if player:GetAttribute(State.PlayerAttr.Finished) == true then
		index = count + 1
	else
		local attr = player:GetAttribute(State.PlayerAttr.RespawnIndex)
		index = if type(attr) == "number" then attr else 0
	end
	local part = pointPart(map, index, count)
	if not part then
		return nil
	end

	local reach = math.max(part.Size.X / 2 - 4, 0)
	local offset = if reach > 0 then (math.random() * 2 - 1) * reach else 0
	local position = (part.CFrame * CFrame.new(offset, part.Size.Y / 2 + 3, 0)).Position

	-- Vira para o próximo ponto no plano XZ (no StartPad e na chegada, para +Z).
	local look = Vector3.zAxis
	local nextPart = if index <= count then pointPart(map, index + 1, count) else nil
	if nextPart then
		local flat = Vector3.new(nextPart.Position.X - position.X, 0, nextPart.Position.Z - position.Z)
		if flat.Magnitude > 0.5 then
			look = flat.Unit
		end
	end
	return CFrame.lookAt(position, position + look)
end

local function teleport(character: Model, target: CFrame)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Sit = false
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	character:PivotTo(target)
end

-- Fora de Racing e Results a queda não vale: no Countdown o corredor está preso, e no Loading ainda
-- está no lobby.
local function phaseAllowsFall(): boolean
	local phase = roundAttr(State.RoundAttr.Phase)
	return phase == State.Phase.Racing or phase == State.Phase.Results
end

local function fireLocal(reason: string)
	for _, callback in localCallbacks do
		local ok, err = pcall(callback, reason)
		if not ok then
			warn("[Gincana] erro em onLocalFall: " .. tostring(err))
		end
	end
end

local function clientFall(character: Model, reason: string)
	local player = Players.LocalPlayer
	if character ~= player.Character then
		return
	end
	local target = Respawn.targetCFrame(player)
	if not target or not phaseAllowsFall() then
		return
	end
	local now = os.clock()
	if now - lastLocalFall < COOLDOWN then
		return
	end
	lastLocalFall = now
	-- O cliente é dono da física do próprio personagem: o teleporte local é imediato.
	teleport(character, target)
	Remotes.get(State.Remote.Fell):FireServer(reason)
	fireLocal(reason)
end

local function fireServer(player: Player, reason: string)
	for _, callback in serverCallbacks do
		local ok, err = pcall(callback, player, reason)
		if not ok then
			warn("[Gincana] erro em onFall: " .. tostring(err))
		end
	end
end

local function serverFall(character: Model, reason: string)
	local player = Players:GetPlayerFromCharacter(character)
	if not player then
		return
	end
	local target = Respawn.targetCFrame(player)
	if not target or not phaseAllowsFall() then
		return
	end
	local now = os.clock()
	local last = lastFall[player]
	-- Personagem recarregado (reason "Respawn") nasceu no lobby: precisa voltar mesmo logo após uma queda.
	if reason ~= "Respawn" and last and now - last < COOLDOWN then
		return
	end
	lastFall[player] = now
	teleport(character, target)
	Remotes.get(State.Remote.Respawned):FireClient(player, reason)
	fireServer(player, reason)
end

-- Contrato: chamável no servidor e no cliente.
function Respawn.fall(character: Model, reason: string)
	if IS_SERVER then
		serverFall(character, reason)
	else
		clientFall(character, reason)
	end
end

-- Servidor: avisa quando um corredor caiu (inclusive por aviso do cliente). Devolve a função que desliga.
function Respawn.onFall(callback: (player: Player, reason: string) -> ()): () -> ()
	table.insert(serverCallbacks, callback)
	return function()
		local index = table.find(serverCallbacks, callback)
		if index then
			table.remove(serverCallbacks, index)
		end
	end
end

-- Cliente: a tela usa para o efeito de queda (vale para quedas do cliente e do servidor).
function Respawn.onLocalFall(callback: (reason: string) -> ()): () -> ()
	table.insert(localCallbacks, callback)
	return function()
		local index = table.find(localCallbacks, callback)
		if index then
			table.remove(localCallbacks, index)
		end
	end
end

-- Servidor: instante (os.clock) da última queda do jogador, ou nil. A varredura de reserva usa.
function Respawn.lastFallAt(player: Player): number?
	return lastFall[player]
end

function Respawn.initServer()
	local fell = Remotes.get(State.Remote.Fell)
	fell.OnServerEvent:Connect(function(player: Player, reason: any)
		if type(reason) ~= "string" or #reason > MAX_REASON_LENGTH then
			return
		end
		if player:GetAttribute(State.PlayerAttr.InRace) ~= true then
			return
		end
		local now = os.clock()
		local previous = lastFellMessage[player]
		if previous and now - previous < FELL_MIN_INTERVAL then
			return
		end
		lastFellMessage[player] = now
		-- O cliente já se teleportou: o servidor só registra e avisa os interessados.
		lastFall[player] = now
		fireServer(player, reason)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastFall[player] = nil
		lastFellMessage[player] = nil
	end)
end

function Respawn.initClient()
	local player = Players.LocalPlayer

	Remotes.get(State.Remote.Respawned).OnClientEvent:Connect(function(reason: any)
		fireLocal(if type(reason) == "string" then reason else "")
	end)

	-- Peças Kill: Touched filtrado para o próprio personagem, no cliente (instantâneo, sem peso no servidor).
	local touchConnections: { [Instance]: RBXScriptConnection } = {}
	local function watchKill(instance: Instance)
		if not instance:IsA("BasePart") or touchConnections[instance] then
			return
		end
		touchConnections[instance] = instance.Touched:Connect(function(other: BasePart)
			local character = player.Character
			if character and other:IsDescendantOf(character) then
				Respawn.fall(character, "Kill")
			end
		end)
	end
	local killTag = MapContract.Tags.Kill
	for _, instance in CollectionService:GetTagged(killTag) do
		watchKill(instance)
	end
	CollectionService:GetInstanceAddedSignal(killTag):Connect(watchKill)
	CollectionService:GetInstanceRemovedSignal(killTag):Connect(function(instance)
		local connection = touchConnections[instance]
		if connection then
			connection:Disconnect()
			touchConnections[instance] = nil
		end
	end)

	-- Botão "Redefinir" do menu do Roblox: na corrida volta ao checkpoint sem morrer; fora dela,
	-- comportamento padrão (outros modos). SetCore falha se chamado cedo demais: tenta de novo.
	local resetBindable = Instance.new("BindableEvent")
	resetBindable.Event:Connect(function()
		local character = player.Character
		if character then
			Respawn.fall(character, "Reset")
		end
	end)
	local resetVersion = 0
	local function applyResetButton()
		resetVersion += 1
		local version = resetVersion
		local value: any = if player:GetAttribute(State.PlayerAttr.InRace) == true then resetBindable else true
		task.spawn(function()
			for _ = 1, 20 do
				if version ~= resetVersion then
					return -- uma mudança mais nova assumiu
				end
				local ok = pcall(function()
					StarterGui:SetCore("ResetButtonCallback", value)
				end)
				if ok then
					return
				end
				task.wait(0.5)
			end
			warn("[Gincana] não foi possível configurar o botão Redefinir")
		end)
	end
	player:GetAttributeChangedSignal(State.PlayerAttr.InRace):Connect(applyResetButton)
	applyResetButton()

	-- Reserva da queda na água: o Touched pode falhar com o personagem rápido ou de pé numa peça fina, então a
	-- cada quadro de Racing uma consulta de esfera (raio KILL_PROBE_RADIUS) contra só as peças Kill do mapa.
	-- A lista é refeita quando o mapa muda.
	local killParams: OverlapParams? = nil
	local killParamsFor: Instance? = nil
	local killParamsBroken = false
	local function killProbe(map: Model, character: Model, root: BasePart)
		if killParamsBroken then
			return
		end
		if killParamsFor ~= map then
			killParamsFor = map
			local list: { Instance } = {}
			for _, instance in CollectionService:GetTagged(killTag) do
				if instance:IsDescendantOf(map) then
					table.insert(list, instance)
				end
			end
			if #list == 0 then
				killParams = nil
			else
				local params = OverlapParams.new()
				params.FilterType = Enum.RaycastFilterType.Include
				params.FilterDescendantsInstances = list
				killParams = params
			end
		end
		local params = killParams
		if params == nil then
			return
		end
		local ok, parts = pcall(function()
			return workspace:GetPartBoundsInRadius(root.Position, KILL_PROBE_RADIUS, params)
		end)
		if not ok then
			killParamsBroken = true -- um aviso só; o Touched continua valendo
			warn("[Gincana] reserva de queda na água desligada: " .. tostring(parts))
			return
		end
		if #parts > 0 then
			Respawn.fall(character, "Kill")
		end
	end

	-- KillY e aviso de mapa pronto, a cada quadro, só para quem corre.
	local mapReadySentFor = -1
	RunService.Heartbeat:Connect(function()
		if player:GetAttribute(State.PlayerAttr.InRace) ~= true then
			return
		end
		local phase = roundAttr(State.RoundAttr.Phase)
		local map = currentMap()
		if not map then
			return
		end

		if phase == State.Phase.Loading then
			local roundId = roundAttr(State.RoundAttr.RoundId)
			if type(roundId) == "number" and roundId ~= mapReadySentFor then
				local count = roundAttr(State.RoundAttr.CheckpointCount)
				local folder = map:FindFirstChild(MapContract.Folders.Checkpoints)
				if
					type(count) == "number"
					and map.PrimaryPart
					and Respawn.finishPart(map)
					and folder
					and #folder:GetChildren() >= count
				then
					mapReadySentFor = roundId
					Remotes.get(State.Remote.MapReady):FireServer(map.Name)
				end
			end
		elseif phase == State.Phase.Racing then
			local startPad = map.PrimaryPart
			local killY = map:GetAttribute(MapContract.MapAttributes.KillY)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if startPad and type(killY) == "number" and character and root and root:IsA("BasePart") then
				if root.Position.Y < startPad.Position.Y + killY then
					Respawn.fall(character, "KillY")
				end
			end
			if character and root and root:IsA("BasePart") then
				killProbe(map, character, root)
			end
		end
	end)
end

return Respawn
