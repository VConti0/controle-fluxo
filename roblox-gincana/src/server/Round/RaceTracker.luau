--!strict
-- Detecção de checkpoints e chegada no servidor, por varredura de posições (sem Touched), e reserva
-- contra quem ignora a queda. As regras (validação, classificação) ficam em Logic/Race; aqui só se lê a
-- posição dos corredores e se escrevem os atributos do Player.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared.Net.State)
local Race = require(Shared.Logic.Race)
local Geometry = require(Shared.Logic.Geometry)
local Respawn = require(Shared.Respawn)
local Settings = require(script.Parent.Settings)
local MapLoader = require(script.Parent.MapLoader)

export type Session = {
	race: Race.Race,
	map: MapLoader.MapInfo,
	players: { [number]: Player },
	lastPosition: { [number]: Vector3 },
	lastTime: { [number]: number },
	strikes: { [number]: number },
	suspectWarnedAt: { [number]: number },
	sampleAccumulator: number,
	checkAccumulator: number,
}

local RaceTracker = {}

local CHECK_INTERVAL = 0.5
local SUSPECT_WARN_INTERVAL = 5
local MIN_SECONDS_SINCE_FALL = 1

local session: Session? = nil
local heartbeat: RBXScriptConnection? = nil
local fallConnection: (() -> ())? = nil

local A = State.PlayerAttr

local function toLocal(cframe: CFrame, position: Vector3): Race.Vec3
	local p = cframe:PointToObjectSpace(position)
	return { x = p.X, y = p.Y, z = p.Z }
end

-- Escreve no Player os atributos de progresso de todos os membros da inscrição do jogador.
local function refreshEntry(s: Session, userId: number)
	local entry = Race.entryOf(s.race, userId)
	if not entry then
		return
	end
	for _, member in entry.members do
		local player = s.players[member.userId]
		if player then
			player:SetAttribute(A.Checkpoint, member.checkpoint)
			player:SetAttribute(A.RespawnIndex, Race.respawnIndex(s.race, member.userId))
			player:SetAttribute(A.Finished, member.finished)
			player:SetAttribute(A.FinishTime, if member.finished then member.finishTime else -1)
			player:SetAttribute(A.Place, Race.placeOf(s.race, member.userId))
			player:SetAttribute(A.Falls, member.falls)
		end
	end
end

local function sampleRacer(s: Session, userId: number, player: Player, now: number)
	local member = Race.memberOf(s.race, userId)
	if not member or member.left or member.finished then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		s.lastPosition[userId] = nil
		return
	end

	local position = root.Position
	local previous = s.lastPosition[userId]
	local previousTime = s.lastTime[userId] or now
	s.lastPosition[userId] = position
	s.lastTime[userId] = now

	local changed = false
	for index = member.checkpoint + 1, s.race.finishIndex do
		local zone = s.map.zones[index]
		-- Sem amostra anterior (primeira, ou logo após uma queda), testa só o ponto atual.
		local from = toLocal(zone.cframe, previous or position)
		local to = toLocal(zone.cframe, position)
		local fraction = Geometry.segmentHitsBox(from, to, zone.half)
		if fraction ~= nil then
			local crossedAt = previousTime + fraction * (now - previousTime)
			local result = Race.cross(s.race, userId, index, crossedAt)
			if result == "accepted" then
				changed = true
			elseif result == "suspect" then
				local lastWarn = s.suspectWarnedAt[userId]
				if not lastWarn or now - lastWarn >= SUSPECT_WARN_INTERVAL then
					s.suspectWarnedAt[userId] = now
					warn(
						`[Gincana] travessia suspeita de {player.Name}: ponto {index}, `
							.. `{string.format("%.2f", crossedAt - member.tRef)} s desde o ponto {member.checkpoint}`
					)
				end
			end
		end
	end
	if changed then
		refreshEntry(s, userId)
	end
end

local function insideKillBox(s: Session, position: Vector3): boolean
	for _, box in s.map.killBoxes do
		local p = box.cframe:PointToObjectSpace(position)
		if math.abs(p.X) <= box.half.x and math.abs(p.Y) <= box.half.y and math.abs(p.Z) <= box.half.z then
			return true
		end
	end
	return false
end

-- Reserva: quem fica abaixo do KillY ou dentro de uma peça Kill em duas verificações seguidas, sem queda
-- recente, é devolvido pelo servidor.
local function checkRacers(s: Session)
	local limitY = s.map.startPad.Position.Y + s.map.killY
	for userId, player in s.players do
		local member = Race.memberOf(s.race, userId)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if member and not member.left and not member.finished and character and root and root:IsA("BasePart") then
			local position = root.Position
			if position.Y < limitY or insideKillBox(s, position) then
				local strikes = (s.strikes[userId] or 0) + 1
				s.strikes[userId] = strikes
				if strikes >= 2 then
					local lastFall = Respawn.lastFallAt(player)
					if lastFall == nil or os.clock() - lastFall > MIN_SECONDS_SINCE_FALL then
						s.strikes[userId] = 0
						Respawn.fall(character, "ServerCheck")
					end
				end
			else
				s.strikes[userId] = 0
			end
		end
	end
end

local function onFall(player: Player, _reason: string)
	local s = session
	if not s then
		return
	end
	local userId = player.UserId
	if s.players[userId] ~= player then
		return
	end
	-- O personagem foi teleportado: a próxima amostra não pode formar segmento com a posição antiga.
	s.lastPosition[userId] = nil
	s.lastTime[userId] = nil
	s.strikes[userId] = 0
	local applied = Race.applyRespawn(s.race, userId, workspace:GetServerTimeNow())
	if applied ~= nil then
		refreshEntry(s, userId)
	end
end

local function onHeartbeat(dt: number)
	local s = session
	if not s then
		return
	end
	s.sampleAccumulator += dt
	s.checkAccumulator += dt
	local sampleStep = 1 / Settings.TRACK_HZ
	if s.sampleAccumulator >= sampleStep then
		s.sampleAccumulator = 0
		local now = workspace:GetServerTimeNow()
		for userId, player in s.players do
			sampleRacer(s, userId, player, now)
		end
	end
	if s.checkAccumulator >= CHECK_INTERVAL then
		s.checkAccumulator = 0
		checkRacers(s)
	end
end

-- Começa a acompanhar a corrida (chamado no instante da largada). `players` mapeia userId -> Player.
function RaceTracker.begin(race: Race.Race, map: MapLoader.MapInfo, players: { [number]: Player })
	RaceTracker.stop()
	local s: Session = {
		race = race,
		map = map,
		players = players,
		lastPosition = {},
		lastTime = {},
		strikes = {},
		suspectWarnedAt = {},
		sampleAccumulator = 0,
		checkAccumulator = 0,
	}
	session = s
	for userId in players do
		refreshEntry(s, userId)
	end
	fallConnection = Respawn.onFall(onFall)
	heartbeat = RunService.Heartbeat:Connect(onHeartbeat)
end

-- Jogador saiu do servidor no meio da corrida.
function RaceTracker.removePlayer(userId: number)
	local s = session
	if not s then
		return
	end
	Race.leave(s.race, userId)
	refreshEntry(s, userId)
	s.players[userId] = nil
	s.lastPosition[userId] = nil
	s.lastTime[userId] = nil
	s.strikes[userId] = nil
end

function RaceTracker.stop()
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
	if fallConnection then
		fallConnection()
		fallConnection = nil
	end
	session = nil
end

return RaceTracker
