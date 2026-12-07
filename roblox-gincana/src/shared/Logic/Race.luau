--!strict
-- Estado e regras de uma corrida: progresso por checkpoint, validação contra trapaça, chegada de
-- inscrições (solo ou dupla), classificação e registro da rodada.
-- Tempos recebidos por parâmetro (`t`, `now`) são do relógio do servidor; tempos guardados em
-- `finishTime` são segundos desde a largada.

export type Vec3 = { x: number, y: number, z: number }

export type Member = {
	userId: number,
	checkpoint: number, -- ponto atual: 0 = StartPad, k = checkpoint k, N+1 = chegada
	tRef: number, -- referência da validação de velocidade (instante em que "estava" no ponto atual)
	cpTime: number, -- instante em que alcançou o checkpoint atual (desempate de quem não chegou)
	finished: boolean,
	finishTime: number,
	left: boolean,
	falls: number,
}

export type Entry = {
	id: number,
	members: { Member },
	finished: boolean,
	finishTime: number,
	seq: number, -- ordem de detecção da chegada da inscrição (desempate exato)
}

type FinishRule = (members: { { finished: boolean, finishTime: number, left: boolean } }) -> number?
type RespawnRule = (own: number, partners: { number }) -> number

export type Config = {
	entries: { { userIds: { number } } },
	points: { Vec3 }, -- StartPad, CP1..N, chegada (posição no mundo)
	variant: { duoFinish: string, duoRespawn: string },
	duoRule: { finish: { [string]: FinishRule }, respawn: { [string]: RespawnRule } },
	maxSpeed: number,
	lagSeconds: number,
	startAt: number,
	timeLimit: number,
	graceSeconds: number,
}

export type Race = {
	entries: { Entry },
	byUser: { [number]: Member },
	entryByUser: { [number]: Entry },
	points: { Vec3 },
	finishIndex: number,
	finishRule: FinishRule,
	respawnRule: RespawnRule,
	maxSpeed: number,
	lagSeconds: number,
	startAt: number,
	timeLimit: number,
	graceSeconds: number,
	firstFinishAt: number, -- 0 = ninguém chegou ainda
	seqCounter: number,
}

export type Row = {
	entryId: number,
	userIds: { number },
	place: number, -- 0 = não chegou
	time: number, -- -1 = não chegou
	checkpoint: number,
	finished: boolean,
	left: boolean, -- todos os membros saíram do servidor
	memberTimes: { number }, -- mesma ordem de userIds; -1 = o membro não chegou
}

export type RecordEntry = {
	userIds: { number },
	place: number,
	time: number,
	finished: boolean,
	checkpoint: number,
	left: boolean,
	memberTimes: { number }, -- mesma ordem de userIds; -1 = o membro não chegou
}

export type RoundRecord = {
	v: number,
	mode: string,
	variantId: string,
	mapName: string,
	roundId: number,
	startedAt: number,
	endedAt: number,
	participants: number,
	entries: { RecordEntry },
}

export type RecordInfo = {
	mode: string,
	variantId: string,
	mapName: string,
	roundId: number,
	endedAt: number,
}

local Race = {}

local function dist(a: Vec3, b: Vec3): number
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function Race.new(config: Config): Race
	local finishRule = config.duoRule.finish[config.variant.duoFinish]
	local respawnRule = config.duoRule.respawn[config.variant.duoRespawn]
	assert(finishRule ~= nil, `regra de chegada desconhecida: {config.variant.duoFinish}`)
	assert(respawnRule ~= nil, `regra de retorno desconhecida: {config.variant.duoRespawn}`)
	assert(#config.points >= 2, "a corrida precisa de ao menos StartPad e chegada")

	local race: Race = {
		entries = {},
		byUser = {},
		entryByUser = {},
		points = config.points,
		finishIndex = #config.points - 1,
		finishRule = finishRule,
		respawnRule = respawnRule,
		maxSpeed = config.maxSpeed,
		lagSeconds = config.lagSeconds,
		startAt = config.startAt,
		timeLimit = config.timeLimit,
		graceSeconds = config.graceSeconds,
		firstFinishAt = 0,
		seqCounter = 0,
	}

	for _, spec in config.entries do
		local entry: Entry = { id = #race.entries + 1, members = {}, finished = false, finishTime = -1, seq = 0 }
		for _, userId in spec.userIds do
			if race.byUser[userId] == nil then
				local member: Member = {
					userId = userId,
					checkpoint = 0,
					tRef = config.startAt,
					cpTime = config.startAt,
					finished = false,
					finishTime = -1,
					left = false,
					falls = 0,
				}
				table.insert(entry.members, member)
				race.byUser[userId] = member
				race.entryByUser[userId] = entry
			end
		end
		if #entry.members > 0 then
			table.insert(race.entries, entry)
		end
	end
	return race
end

-- Marca a inscrição como chegada quando a regra da dupla passa a devolver um tempo.
local function evaluate(race: Race, entry: Entry)
	if entry.finished then
		return
	end
	-- Cast: Member tem mais campos que a regra lê; tabelas são invariantes para o verificador.
	local finishTime = race.finishRule(entry.members :: any)
	if finishTime ~= nil then
		entry.finished = true
		entry.finishTime = finishTime
		race.seqCounter += 1
		entry.seq = race.seqCounter
	end
end

function Race.memberOf(race: Race, userId: number): Member?
	return race.byUser[userId]
end

function Race.entryOf(race: Race, userId: number): Entry?
	return race.entryByUser[userId]
end

-- Cruzou o ponto `index` no instante `t` (já interpolado pelo chamador).
-- "accepted": vale; "suspect": rápido demais para ser possível (ignorado, sem punição);
-- "ignored": não vale (antes da largada, ponto já superado, jogador desconhecido, saiu ou já chegou).
function Race.cross(race: Race, userId: number, index: number, t: number): string
	local member = race.byUser[userId]
	if member == nil or member.left or member.finished then
		return "ignored"
	end
	if t < race.startAt then
		return "ignored"
	end
	if index <= member.checkpoint or index > race.finishIndex then
		return "ignored"
	end
	-- Linha reta é o caminho mais curto possível; a folga cobre atraso de rede.
	local needed = dist(race.points[member.checkpoint + 1], race.points[index + 1]) / race.maxSpeed
		- race.lagSeconds
	if t - member.tRef < needed then
		return "suspect"
	end

	member.checkpoint = index
	member.cpTime = t
	member.tRef = t
	if index == race.finishIndex then
		member.finished = true
		member.finishTime = t - race.startAt
		if race.firstFinishAt == 0 then
			race.firstFinishAt = t
		end
		local entry = race.entryByUser[userId]
		if entry then
			evaluate(race, entry)
		end
	end
	return "accepted"
end

-- Checkpoint em que o jogador reaparece numa queda, segundo a regra da variação.
-- Limitado ao último checkpoint: reaparecer "na chegada" sem ter cruzado impediria de chegar.
function Race.respawnIndex(race: Race, userId: number): number
	local member = race.byUser[userId]
	if member == nil then
		return 0
	end
	if member.finished then
		return member.checkpoint
	end
	local partners: { number } = {}
	local entry = race.entryByUser[userId]
	if entry then
		for _, other in entry.members do
			if other ~= member and not other.left then
				table.insert(partners, other.checkpoint)
			end
		end
	end
	local index = race.respawnRule(member.checkpoint, partners)
	return math.min(index, race.finishIndex - 1)
end

-- Registra uma queda: dá o crédito do checkpoint de volta e reinicia a referência da validação.
-- Devolve o checkpoint de retorno, ou nil se a queda não conta (desconhecido, saiu, já chegou).
function Race.applyRespawn(race: Race, userId: number, t: number): number?
	local member = race.byUser[userId]
	if member == nil or member.left or member.finished then
		return nil
	end
	local index = Race.respawnIndex(race, userId)
	member.falls += 1
	if index > member.checkpoint then
		member.checkpoint = index
		member.cpTime = t
	end
	member.tRef = t
	return index
end

function Race.leave(race: Race, userId: number)
	local member = race.byUser[userId]
	if member == nil or member.left then
		return
	end
	member.left = true
	local entry = race.entryByUser[userId]
	if entry then
		-- A saída pode completar a inscrição (parceiro já tinha chegado).
		evaluate(race, entry)
	end
end

-- Termina antes do prazo: todas as inscrições chegaram, ou não sobrou ninguém conectado sem chegar.
function Race.isOver(race: Race): boolean
	if #race.entries == 0 then
		return true
	end
	local allFinished = true
	local anyActive = false
	for _, entry in race.entries do
		if not entry.finished then
			allFinished = false
		end
		for _, member in entry.members do
			if not member.left and not member.finished then
				anyActive = true
			end
		end
	end
	return allFinished or not anyActive
end

-- Fim da corrida: o menor entre o limite do mapa e a tolerância depois do primeiro jogador a chegar.
function Race.deadline(race: Race): number
	local limit = race.startAt + race.timeLimit
	if race.firstFinishAt > 0 then
		return math.min(limit, race.firstFinishAt + race.graceSeconds)
	end
	return limit
end

-- (corredores que não saíram, corredores que chegaram)
function Race.counts(race: Race): (number, number)
	local racers, finished = 0, 0
	for _, member in race.byUser do
		if not member.left then
			racers += 1
		end
		if member.finished then
			finished += 1
		end
	end
	return racers, finished
end

-- Progresso de uma inscrição que não chegou: o membro mais adiantado (e, no empate, o que chegou antes).
local function progress(entry: Entry): (number, number)
	local bestCp, bestT = -1, math.huge
	for _, member in entry.members do
		if member.checkpoint > bestCp or (member.checkpoint == bestCp and member.cpTime < bestT) then
			bestCp, bestT = member.checkpoint, member.cpTime
		end
	end
	return bestCp, bestT
end

local function allLeft(entry: Entry): boolean
	for _, member in entry.members do
		if not member.left then
			return false
		end
	end
	return true
end

local function userIdsOf(entry: Entry): { number }
	local ids: { number } = {}
	for _, member in entry.members do
		table.insert(ids, member.userId)
	end
	return ids
end

local function memberTimesOf(entry: Entry): { number }
	local times: { number } = {}
	for _, member in entry.members do
		table.insert(times, if member.finished then member.finishTime else -1)
	end
	return times
end

-- Chegadas por tempo (empate exato -> ordem de detecção), depois as que não chegaram por checkpoint
-- (e menor tempo nele). Inscrição que saiu inteira sem chegar só entra com includeGone, no fim.
local function buildRows(race: Race, includeGone: boolean): { Row }
	local arrived: { Entry } = {}
	local pending: { Entry } = {}
	local gone: { Entry } = {}
	for _, entry in race.entries do
		if entry.finished then
			table.insert(arrived, entry)
		elseif allLeft(entry) then
			table.insert(gone, entry)
		else
			table.insert(pending, entry)
		end
	end
	table.sort(arrived, function(a, b)
		if a.finishTime ~= b.finishTime then
			return a.finishTime < b.finishTime
		end
		return a.seq < b.seq
	end)
	table.sort(pending, function(a, b)
		local ac, at = progress(a)
		local bc, bt = progress(b)
		if ac ~= bc then
			return ac > bc
		end
		if at ~= bt then
			return at < bt
		end
		return a.id < b.id
	end)

	local rows: { Row } = {}
	for place, entry in arrived do
		local cp = progress(entry)
		table.insert(rows, {
			entryId = entry.id,
			userIds = userIdsOf(entry),
			place = place,
			time = entry.finishTime,
			checkpoint = cp,
			finished = true,
			left = allLeft(entry),
			memberTimes = memberTimesOf(entry),
		})
	end
	local function addUnfinished(entry: Entry)
		local cp = progress(entry)
		table.insert(rows, {
			entryId = entry.id,
			userIds = userIdsOf(entry),
			place = 0,
			time = -1,
			checkpoint = cp,
			finished = false,
			left = allLeft(entry),
			memberTimes = memberTimesOf(entry),
		})
	end
	for _, entry in pending do
		addUnfinished(entry)
	end
	if includeGone then
		table.sort(gone, function(a, b)
			return a.id < b.id
		end)
		for _, entry in gone do
			addUnfinished(entry)
		end
	end
	return rows
end

-- Classificação para a tela (sem quem saiu sem chegar).
function Race.ranking(race: Race): { Row }
	return buildRows(race, false)
end

-- Colocação provisória da inscrição do jogador (0 se ainda não chegou).
function Race.placeOf(race: Race, userId: number): number
	local entry = race.entryByUser[userId]
	if entry == nil or not entry.finished then
		return 0
	end
	local place = 1
	for _, other in race.entries do
		if other ~= entry and other.finished then
			if other.finishTime < entry.finishTime or (other.finishTime == entry.finishTime and other.seq < entry.seq) then
				place += 1
			end
		end
	end
	return place
end

-- Registro da rodada: só números, textos e booleanos. Todas as inscrições entram, inclusive as que saíram.
function Race.toRecord(race: Race, info: RecordInfo): RoundRecord
	local entries: { RecordEntry } = {}
	for _, row in buildRows(race, true) do
		table.insert(entries, {
			userIds = row.userIds,
			place = row.place,
			time = row.time,
			finished = row.finished,
			checkpoint = row.checkpoint,
			left = row.left,
			memberTimes = row.memberTimes,
		})
	end
	return {
		v = 1,
		mode = info.mode,
		variantId = info.variantId,
		mapName = info.mapName,
		roundId = info.roundId,
		startedAt = race.startAt,
		endedAt = info.endedAt,
		participants = #race.entries,
		entries = entries,
	}
end

return Race
