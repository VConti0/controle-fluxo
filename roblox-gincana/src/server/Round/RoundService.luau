--!strict
-- Máquina de rodada da gincana: Waiting -> Intermission -> Loading -> Countdown -> Racing -> Results -> limpeza.
-- Laço sequencial numa linha de execução própria; as contas (classificação, validação, pontos, grade de
-- largada) ficam nos módulos puros de src/shared/Logic. Cada rodada roda em pcall: erro vira aviso,
-- limpeza e nova tentativa depois de 5 s.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared.Net.State)
local Remotes = require(Shared.Net.Remotes)
local Variants = require(Shared.Logic.Variants)
local DuoRule = require(Shared.Logic.DuoRule)
local Race = require(Shared.Logic.Race)
local Scoring = require(Shared.Logic.Scoring)
local StartGrid = require(Shared.Logic.StartGrid)
local Entries = require(Shared.Logic.Entries)
local Respawn = require(Shared.Respawn)
local StarterPlayer = game:GetService("StarterPlayer")

local Settings = require(script.Parent.Settings)
local VariantSelector = require(script.Parent.VariantSelector)
local MapSelector = require(script.Parent.MapSelector)
local MapLoader = require(script.Parent.MapLoader)
local RaceTracker = require(script.Parent.RaceTracker)
local Queue = require(script.Parent.Parent.Players.Queue)
local Collision = require(script.Parent.Parent.Players.Collision)
local Scoreboard = require(script.Parent.Parent.Players.Scoreboard)

local RoundService = {}

local P = State.Phase
local R = State.RoundAttr
local A = State.PlayerAttr

local MODE = "Gincana"
local RETRY_DELAY_SECONDS = 5
local SLOT_MARGIN = 2
local POLL_SECONDS = 0.1
local NO_MAP_WARN_SECONDS = 60

type RoundSession = {
	roundId: number,
	variant: Variants.Variant,
	mapName: string,
	info: MapLoader.MapInfo?,
	racers: { Player },
	racerSet: { [Player]: boolean },
	names: { [number]: string },
	groups: { { number } }, -- inscrições da largada (userIds)
	ready: { [Player]: boolean },
	slots: { [Player]: CFrame },
	race: Race.Race?,
	connections: { RBXScriptConnection },
}

local session: RoundSession? = nil
local lastMapName: string? = nil -- último mapa que carregou com sucesso (a votação o evita)
local phase: string = P.Waiting
local roundCounter = 0
local started = false
local stateFolder: Folder? = nil
local finishedCallbacks: { (record: any) -> () } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rng(min: number, max: number): number
	return math.random(min, max)
end

-- Módulos das Etapas 2 e 3 são opcionais: carregam e rodam em pcall, e qualquer falha volta ao comportamento
-- da Etapa 1 (docs/equipe2-etapas2-3.md, seção 0).
local function optional(label: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warn(`[Gincana] {label} falhou: {err}`)
	end
end

local function mapVote(): any
	return require(script.Parent.MapVote)
end

local function mapCatalog(): any
	return require(script.Parent.MapCatalog)
end

-- Estado replicado ---------------------------------------------------------------------------------

local function setRound(name: string, value: any)
	if stateFolder then
		stateFolder:SetAttribute(name, value)
	end
end

local function setPhase(newPhase: string, endsAt: number)
	phase = newPhase
	setRound(R.PhaseEndsAt, endsAt)
	setRound(R.Phase, newPhase)
end

local function createStateFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(State.ROUND_STATE_FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = State.ROUND_STATE_FOLDER
	folder.Parent = ReplicatedStorage
	return folder
end

local function publishVariant(variant: Variants.Variant)
	setRound(R.VariantId, variant.id)
	setRound(R.VariantName, variant.displayName)
	setRound(R.PlayersCollide, variant.playersCollide)
	setRound(R.DuosAllowed, variant.duosAllowed)
end

local function getRound(name: string): any
	if stateFolder then
		return stateFolder:GetAttribute(name)
	end
	return nil
end

local function clearRoundState()
	setRound(R.MapName, "")
	setRound(R.MapDisplayName, "")
	setRound(R.CheckpointCount, 0)
	setRound(R.RaceStartAt, 0)
	setRound(R.FirstFinishAt, 0)
	setRound(R.Deadline, 0)
	setRound(R.Racers, 0)
	setRound(R.FinishedCount, 0)
end

local function updateQueuedCount()
	setRound(R.QueuedCount, Queue.count())
end

-- Atributos do jogador ------------------------------------------------------------------------------

local function resetRaceAttributes(player: Player)
	player:SetAttribute(A.InRace, false)
	player:SetAttribute(A.Finished, false)
	player:SetAttribute(A.Checkpoint, 0)
	player:SetAttribute(A.RespawnIndex, 0)
	player:SetAttribute(A.FinishTime, -1)
	player:SetAttribute(A.Place, 0)
	player:SetAttribute(A.Falls, 0)
	player:SetAttribute(A.PartnerUserId, 0)
end

local function initPlayer(player: Player)
	resetRaceAttributes(player)
	player:SetAttribute(A.Raced, false)
end

-- Personagens ----------------------------------------------------------------------------------------

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Como o corredor fica parado na contagem (Config.START_FREEZE): "Anchor" prende a raiz; "WalkSpeed" (plano B)
-- zera WalkSpeed e JumpHeight e devolve os valores de StarterPlayer ao soltar.
local function setFrozen(player: Player, frozen: boolean)
	local root = rootOf(player)
	if not root then
		return
	end
	if Settings.START_FREEZE == "WalkSpeed" then
		root.Anchored = false
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.WalkSpeed = if frozen then 0 else StarterPlayer.CharacterWalkSpeed
			humanoid.JumpHeight = if frozen then 0 else StarterPlayer.CharacterJumpHeight
		end
	else
		root.Anchored = frozen
	end
end

local function placeCharacter(player: Player, target: CFrame, frozen: boolean)
	local character = player.Character
	local root = rootOf(player)
	if not character or not root then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Sit = false
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	setFrozen(player, frozen)
	character:PivotTo(target)
end

local function lobbyCFrame(): CFrame
	local lobby = workspace:FindFirstChild("Lobby")
	local spawn = lobby and lobby:FindFirstChild("Spawn")
	local base = Vector3.new(0, 0.5, 0)
	if spawn and spawn:IsA("BasePart") then
		base = spawn.Position
	end
	return CFrame.new(base + Vector3.new(math.random() * 16 - 8, 4, math.random() * 16 - 8))
end

local function shuffle<T>(list: { T })
	-- Fisher-Yates
	for i = #list, 2, -1 do
		local j = rng(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

-- Esperas --------------------------------------------------------------------------------------------

-- Espera até `untilTime` (relógio do servidor). Devolve false se `abort` pediu para parar antes.
local function waitUntil(untilTime: number, abort: (() -> boolean)?): boolean
	while now() < untilTime do
		if abort and abort() then
			return false
		end
		task.wait(POLL_SECONDS)
	end
	return true
end

-- Rodada ---------------------------------------------------------------------------------------------

local function takePhoto(s: RoundSession)
	local candidates = Queue.getQueued()
	table.sort(candidates, function(a, b)
		return a.UserId < b.UserId
	end)
	for _, player in candidates do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if #s.racers < Settings.MAX_PLAYERS and humanoid and humanoid.Health > 0 and rootOf(player) then
			table.insert(s.racers, player)
			s.racerSet[player] = true
			s.names[player.UserId] = player.DisplayName
		end
	end
end

local function onRacerCharacter(s: RoundSession, player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 5)
	if not root or session ~= s or not s.racerSet[player] or player.Character ~= character then
		return
	end
	if phase == P.Countdown then
		local target = s.slots[player]
		if target then
			placeCharacter(player, target, true)
		end
	elseif phase == P.Racing then
		Respawn.fall(character, "Respawn")
	end
end

local function watchRacer(s: RoundSession, player: Player)
	table.insert(
		s.connections,
		player.CharacterAdded:Connect(function(character)
			-- CharacterAdded roda antes de o personagem estar pronto: o trabalho espera numa linha própria.
			task.spawn(onRacerCharacter, s, player, character)
		end)
	)
end

local function groupPlayers(s: RoundSession): { { Player } }
	local groups: { { Player } } = {}
	for _, ids in s.groups do
		local members: { Player } = {}
		for _, userId in ids do
			local player = Players:GetPlayerByUserId(userId)
			if player and s.racerSet[player] then
				table.insert(members, player)
			end
		end
		if #members > 0 then
			table.insert(groups, members)
		end
	end
	return groups
end

-- Vagas na grade do StartPad: ordem sorteada, dupla em vagas vizinhas; corredor preso na vaga.
local function placeAtStart(s: RoundSession, info: MapLoader.MapInfo)
	local groups = groupPlayers(s)
	shuffle(groups)
	local ordered: { Player } = {}
	for _, members in groups do
		for _, player in members do
			table.insert(ordered, player)
		end
	end
	local pad = info.startPad
	local slots = StartGrid.slots(
		pad.Size.X,
		pad.Size.Z,
		#ordered,
		Settings.START_SPACING,
		Settings.START_MIN_SPACING,
		SLOT_MARGIN
	)
	for i, player in ordered do
		local slot = slots[i]
		local position = (pad.CFrame * CFrame.new(slot.x, pad.Size.Y / 2 + 3 + slot.dy, slot.z)).Position
		local target = CFrame.lookAt(position, position + Vector3.zAxis)
		s.slots[player] = target
		placeCharacter(player, target, true)
	end
end

local function release(s: RoundSession, info: MapLoader.MapInfo)
	for _, gate in info.gates do
		gate.CanCollide = false
		gate.Transparency = 1
	end
	for _, player in s.racers do
		setFrozen(player, false)
	end
end

local function buildPayload(
	s: RoundSession,
	info: MapLoader.MapInfo,
	variant: Variants.Variant,
	race: Race.Race
): (State.ResultsPayload, { { player: Player, points: number, win: boolean } })
	local rows: { State.ResultRow } = {}
	local awards: { { player: Player, points: number, win: boolean } } = {}
	for _, row in Race.ranking(race) do
		local points = Scoring.pointsForPlace(row.place, Settings.POINTS_BY_PLACE, Settings.POINTS_ANY_FINISH)
		local names: { string } = {}
		for _, userId in row.userIds do
			table.insert(names, s.names[userId] or tostring(userId))
			local player = Players:GetPlayerByUserId(userId)
			if player and points > 0 then
				table.insert(awards, { player = player, points = points, win = row.place == 1 })
			end
		end
		table.insert(rows, {
			place = row.place,
			userIds = row.userIds,
			names = names,
			time = row.time,
			checkpoint = row.checkpoint,
			points = points,
			memberTimes = row.memberTimes,
		})
	end
	local payload: State.ResultsPayload = {
		roundId = s.roundId,
		mapName = s.mapName,
		mapDisplayName = info.displayName,
		variantName = variant.displayName,
		checkpointCount = info.checkpointCount,
		rows = rows,
	}
	return payload, awards
end

local function runResults(s: RoundSession, info: MapLoader.MapInfo, race: Race.Race)
	RaceTracker.stop()
	local endedAt = now()
	local payload, awards = buildPayload(s, info, s.variant, race)
	for _, award in awards do
		Scoreboard.award(award.player, award.points, award.win)
	end

	-- O registro e os ganchos (recordes salvos) vêm antes de a fase mudar e de o resultado seguir para a
	-- tela: assim NewRecord e PersonalBest já estão gravados quando o resultado chega.
	local record = Race.toRecord(race, {
		mode = MODE,
		variantId = s.variant.id,
		mapName = s.mapName,
		roundId = s.roundId,
		endedAt = endedAt,
	})
	for _, callback in finishedCallbacks do
		local ok, err = pcall(callback, record)
		if not ok then
			warn("[Gincana] erro em onRoundFinished: " .. tostring(err))
		end
	end
	setPhase(P.Results, endedAt + Settings.RESULTS_SECONDS)
	Remotes.get(State.Remote.RaceResults):FireAllClients(payload)
	waitUntil(endedAt + Settings.RESULTS_SECONDS)
end

local function runRacing(s: RoundSession, info: MapLoader.MapInfo)
	local entries: { { userIds: { number } } } = {}
	local players: { [number]: Player } = {}
	for _, ids in s.groups do
		local present: { number } = {}
		for _, userId in ids do
			local player = Players:GetPlayerByUserId(userId)
			if player and s.racerSet[player] then
				table.insert(present, userId)
				players[userId] = player
			end
		end
		if #present > 0 then
			table.insert(entries, { userIds = present })
		end
	end
	if #entries == 0 then
		return
	end

	local startAt = now()
	local race = Race.new({
		entries = entries,
		points = info.points,
		variant = s.variant,
		duoRule = DuoRule,
		maxSpeed = Settings.ANTI_CHEAT_MAX_SPEED,
		lagSeconds = Settings.ANTI_CHEAT_LAG_SECONDS,
		startAt = startAt,
		timeLimit = info.timeLimit,
		graceSeconds = Settings.FINISH_GRACE_SECONDS,
	})
	s.race = race
	RaceTracker.begin(race, info, players)

	release(s, info)
	setRound(R.RaceStartAt, startAt)
	setRound(R.Deadline, Race.deadline(race))
	setPhase(P.Racing, Race.deadline(race))

	while true do
		local racers, finished = Race.counts(race)
		local deadline = Race.deadline(race)
		setRound(R.Racers, racers)
		setRound(R.FinishedCount, finished)
		setRound(R.FirstFinishAt, race.firstFinishAt)
		setRound(R.Deadline, deadline)
		setRound(R.PhaseEndsAt, deadline)
		if now() >= deadline or Race.isOver(race) then
			break
		end
		task.wait(POLL_SECONDS)
	end

	-- Todos saíram do servidor: não há a quem mostrar resultado (seria um painel vazio de 10 s para o
	-- lobby). A limpeza roda em seguida e o ciclo volta a Waiting ou ao próximo Intermission.
	if #s.racers == 0 then
		RaceTracker.stop()
		return
	end
	runResults(s, info, race)
end

local function playRound(s: RoundSession)
	takePhoto(s)
	if #s.racers == 0 then
		return
	end

	-- Loading: mapa, inscrições, colisão e confirmação dos clientes. Antes, a gravidade volta ao padrão e
	-- qualquer resto de mapa em Workspace.Arena é apagado.
	optional("varredura da Arena", MapLoader.sweepArena)
	local loaded, loadResult = pcall(MapLoader.load, s.mapName)
	if not loaded then
		-- Mapa quebrado: sai do catálogo e a próxima rodada vota sem ele.
		optional("catálogo de mapas", function()
			mapCatalog().markBad(s.mapName, tostring(loadResult))
		end)
		error(loadResult, 0)
	end
	local info = loadResult :: MapLoader.MapInfo
	s.info = info
	lastMapName = s.mapName
	setRound(R.RoundId, s.roundId)
	setRound(R.MapName, s.mapName)
	setRound(R.MapDisplayName, info.displayName)
	setRound(R.CheckpointCount, info.checkpointCount)
	setRound(R.RaceStartAt, 0)
	setRound(R.FirstFinishAt, 0)
	setRound(R.Deadline, 0)
	setRound(R.FinishedCount, 0)
	setRound(R.Racers, #s.racers)

	-- Inscrições: dupla só se a variação permite e os dois estão na foto (Entries.build decide). As duplas
	-- formadas no lobby vêm de Duos.snapshot; se ele falhar, todos correm solo.
	local ids: { number } = {}
	local pairsMap: { [number]: number } = {}
	local duoSnapshot: { [number]: number } = {}
	optional("duplas", function()
		duoSnapshot = require(script.Parent.Parent.Players.Duos).snapshot()
	end)
	for _, player in s.racers do
		table.insert(ids, player.UserId)
		local partner = duoSnapshot[player.UserId]
		if partner ~= nil then
			pairsMap[player.UserId] = partner
		end
	end
	local partnerOf: { [number]: number } = {}
	for _, group in Entries.build(ids, pairsMap, s.variant.duosAllowed) do
		table.insert(s.groups, group.userIds)
		if #group.userIds == 2 then
			partnerOf[group.userIds[1]] = group.userIds[2]
			partnerOf[group.userIds[2]] = group.userIds[1]
		end
	end

	local loadingEndsAt = now() + Settings.MAP_READY_TIMEOUT
	for _, player in s.racers do
		resetRaceAttributes(player)
		player:SetAttribute(A.PartnerUserId, partnerOf[player.UserId] or 0)
		player:SetAttribute(A.Raced, true)
		player:SetAttribute(A.InRace, true)
		watchRacer(s, player)
	end
	Collision.apply(s.racers, s.variant.playersCollide)
	setPhase(P.Loading, loadingEndsAt)
	-- A decisão já foi tomada: as opções e os votos saem do RoundState.
	optional("votação (limpar)", function()
		mapVote().cancel()
	end)

	waitUntil(loadingEndsAt, function()
		for _, player in s.racers do
			if not s.ready[player] then
				return #s.racers == 0
			end
		end
		return true
	end)
	if #s.racers == 0 then
		return
	end

	-- Countdown: corredores presos nas vagas.
	local countdownEndsAt = now() + Settings.COUNTDOWN_SECONDS
	setPhase(P.Countdown, countdownEndsAt)
	placeAtStart(s, info)
	waitUntil(countdownEndsAt, function()
		return #s.racers == 0
	end)
	if #s.racers == 0 then
		return
	end

	runRacing(s, info)
end

-- Devolve os corredores ao lobby e destrói o mapa. Seguro de chamar com a rodada em qualquer ponto.
local function cleanup(s: RoundSession)
	RaceTracker.stop()
	for _, connection in s.connections do
		connection:Disconnect()
	end
	table.clear(s.connections)

	for _, player in s.racers do
		if player.Parent == Players then
			-- Um personagem estranho não pode impedir a limpeza dos outros nem a descarga do mapa.
			local ok, err = pcall(function()
				placeCharacter(player, lobbyCFrame(), false)
				resetRaceAttributes(player)
			end)
			if not ok then
				warn(`[Gincana] erro ao devolver {player.Name} ao lobby: {err}`)
			end
		end
	end
	local okReset, errReset = pcall(Collision.reset, s.racers)
	if not okReset then
		warn("[Gincana] erro ao restaurar a colisão: " .. tostring(errReset))
	end

	local info = s.info
	if info then
		local ok, err = pcall(MapLoader.unload, info)
		if not ok then
			warn("[Gincana] erro ao descarregar o mapa: " .. tostring(err))
		end
	end
	clearRoundState()
	optional("votação (limpar)", function()
		mapVote().cancel()
	end)
	if session == s then
		session = nil
	end
end

local function runRound(variant: Variants.Variant, mapName: string)
	roundCounter += 1
	local s: RoundSession = {
		roundId = roundCounter,
		variant = variant,
		mapName = mapName,
		info = nil,
		racers = {},
		racerSet = {},
		names = {},
		groups = {},
		ready = {},
		slots = {},
		race = nil,
		connections = {},
	}
	session = s
	local ok, err = pcall(playRound, s)
	-- A limpeza roda mesmo com erro; o erro segue para o laço principal.
	cleanup(s)
	if not ok then
		error(err, 0)
	end
end

-- Sem nenhum mapa válido não há o que jogar: fica em Waiting e avisa a cada 60 s (sem laço de erro).
local function waitForPlayableMap()
	local lastWarn = -math.huge
	while true do
		local ok, count = pcall(function(): number
			return #mapCatalog().list()
		end)
		if not ok or count > 0 then
			return -- catálogo com defeito: segue o caminho da Etapa 1 (MapSelector lê a pasta direto)
		end
		setPhase(P.Waiting, 0)
		if os.clock() - lastWarn >= NO_MAP_WARN_SECONDS then
			lastWarn = os.clock()
			warn("[Gincana] nenhum mapa válido em ServerStorage.Maps; aguardando")
		end
		task.wait(NO_MAP_WARN_SECONDS)
		optional("catálogo de mapas", function()
			mapCatalog().scan() -- mapas podem ter sido acrescentados no Studio
		end)
	end
end

local function runCycle()
	if Queue.count() < Settings.MIN_PLAYERS then
		setPhase(P.Waiting, 0)
		while Queue.count() < Settings.MIN_PLAYERS do
			task.wait(POLL_SECONDS)
		end
	end
	waitForPlayableMap()

	-- Intermission: a votação sorteia as opções; no fim do intervalo, variação e mapa são decididos e ficam
	-- congelados até a limpeza.
	setRound(R.VoteOptionCount, 0)
	optional("votação (abrir)", function()
		mapVote().open(lastMapName)
	end)
	local voting = getRound(R.VoteOptionCount) ~= 0
	local variantId: string? = nil
	if voting then
		-- A variação é a da opção vencedora: até o fim do intervalo não há uma só, e a da rodada anterior
		-- não pode ficar à vista.
		setRound(R.VariantId, "")
		setRound(R.VariantName, "")
	else
		-- Sem votação (FIXED_MAP, sem mapas de Order >= 1 ou falha): como na Etapa 1, a variação já vale agora.
		local early = VariantSelector.chooseVariant()
		variantId = early
		publishVariant(Variants.get(early))
	end
	local endsAt = now() + Settings.INTERMISSION_SECONDS
	setPhase(P.Intermission, endsAt)
	local completed = waitUntil(endsAt, function()
		return Queue.count() < Settings.MIN_PLAYERS
	end)
	if not completed then
		-- a fila esvaziou: o próximo ciclo cai em Waiting
		optional("votação (cancelar)", function()
			mapVote().cancel()
		end)
		return
	end

	optional("votação (apurar)", function()
		mapVote().close()
	end)
	local chosenVariant = variantId or VariantSelector.chooseVariant()
	if Variants.all[chosenVariant] == nil then
		warn(`[Gincana] variação "{chosenVariant}" desconhecida; usando a padrão`)
	end
	local variant = Variants.get(chosenVariant)
	local mapName = MapSelector.chooseMap()
	publishVariant(variant)

	runRound(variant, mapName)
end

local function mainLoop()
	while true do
		local ok, err = pcall(runCycle)
		if not ok then
			warn("[Gincana] erro na rodada: " .. tostring(err))
			setPhase(P.Waiting, 0)
			-- Rede de segurança: sem votação aberta, sem resto de mapa e com a gravidade padrão.
			optional("votação (cancelar)", function()
				mapVote().cancel()
			end)
			optional("varredura da Arena", MapLoader.sweepArena)
			task.wait(RETRY_DELAY_SECONDS)
		end
	end
end

local function onPlayerRemoving(player: Player)
	local s = session
	if not s or not s.racerSet[player] then
		return
	end
	s.racerSet[player] = nil
	local index = table.find(s.racers, player)
	if index then
		table.remove(s.racers, index)
	end
	if s.race then
		RaceTracker.removePlayer(player.UserId)
	end
end

-- Registra um gancho chamado ao fim de cada rodada com o registro puro (RoundRecord). Cada gancho roda em pcall.
function RoundService.onRoundFinished(callback: (record: any) -> ()): () -> ()
	table.insert(finishedCallbacks, callback)
	return function()
		local index = table.find(finishedCallbacks, callback)
		if index then
			table.remove(finishedCallbacks, index)
		end
	end
end

-- Não bloqueia: o laço da rodada roda em linha própria.
function RoundService.start()
	if started then
		return
	end
	started = true

	local folder = createStateFolder()
	stateFolder = folder
	setRound(R.Phase, P.Waiting)
	setRound(R.PhaseEndsAt, 0)
	setRound(R.RoundId, 0)
	setRound(R.QueuedCount, 0)
	setRound(R.VariantId, "")
	setRound(R.VariantName, "")
	setRound(R.PlayersCollide, false)
	setRound(R.DuosAllowed, false)
	setRound(R.VoteOptionCount, 0)
	clearRoundState()
	optional("catálogo de mapas", function()
		mapCatalog().scan()
	end)

	Players.PlayerAdded:Connect(initPlayer)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do -- só para dar atributos iniciais a quem já entrou
		initPlayer(player)
	end
	Queue.onChanged(updateQueuedCount)
	updateQueuedCount()

	Remotes.get(State.Remote.MapReady).OnServerEvent:Connect(function(player: Player, mapName: any)
		if type(mapName) ~= "string" or #mapName > 64 then
			return
		end
		local s = session
		if not s or phase ~= P.Loading or not s.racerSet[player] or s.ready[player] then
			return
		end
		if player:GetAttribute(A.InRace) ~= true or mapName ~= s.mapName then
			return
		end
		s.ready[player] = true
	end)

	task.spawn(mainLoop)
end

return RoundService
