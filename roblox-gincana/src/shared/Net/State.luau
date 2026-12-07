--!strict
-- Interface entre o servidor (Equipe 2, sistemas) e a tela do jogador: nomes de fases, atributos,
-- remotes e tipos. Módulo puro (sem acesso ao Roblox); mudar um nome aqui exige mudar docs/equipe2-sistemas.md, seção 4.

local State = {}

-- Fases da rodada (valor = nome).
State.Phase = table.freeze({
	Waiting = "Waiting",
	Intermission = "Intermission",
	Loading = "Loading",
	Countdown = "Countdown",
	Racing = "Racing",
	Results = "Results",
})

-- Atributos da pasta RoundState (chave = valor = nome do atributo).
State.RoundAttr = table.freeze({
	Phase = "Phase",
	PhaseEndsAt = "PhaseEndsAt", -- 0 = sem prazo
	RoundId = "RoundId",
	MapName = "MapName",
	MapDisplayName = "MapDisplayName", -- "" no lobby
	CheckpointCount = "CheckpointCount",
	RaceStartAt = "RaceStartAt",
	FirstFinishAt = "FirstFinishAt", -- 0 = ninguém chegou
	Deadline = "Deadline",
	Racers = "Racers",
	FinishedCount = "FinishedCount",
	QueuedCount = "QueuedCount",
	VariantId = "VariantId",
	VariantName = "VariantName",
	PlayersCollide = "PlayersCollide",
	DuosAllowed = "DuosAllowed",
	VoteOptionCount = "VoteOptionCount", -- 0 = sem votação
})

-- Nome dos atributos de cada opção da votação (em RoundState). kind: Map, MapName, Variant, VariantName, Count.
-- Ex.: voteAttr("Map", 1) -> "VoteMap1".
function State.voteAttr(kind: string, index: number): string
	return `Vote{kind}{index}`
end

-- Atributos do Player (chave = valor = nome do atributo).
State.PlayerAttr = table.freeze({
	Queued = "Queued",
	InRace = "InRace",
	Raced = "Raced",
	Finished = "Finished",
	Checkpoint = "Checkpoint",
	RespawnIndex = "RespawnIndex",
	FinishTime = "FinishTime", -- segundos desde a largada; -1 = não chegou
	Place = "Place", -- 0 = ainda sem colocação
	Falls = "Falls",
	PartnerUserId = "PartnerUserId", -- parceiro DESTA corrida (escrito só pelo RoundService); 0 = sem dupla
	VotedOption = "VotedOption", -- 0 = não votou
	DuoPartnerId = "DuoPartnerId", -- dupla formada no lobby (escrito só por Duos); 0 = sem dupla
	PersonalBest = "PersonalBest", -- segundos; -1 = sem recorde (mapa + variação da rodada)
	PreviousBest = "PreviousBest", -- recorde antes desta rodada; -1 = não havia
	NewRecord = "NewRecord", -- bool; vale da fase Results até o próximo Loading
	DataStatus = "DataStatus", -- "loading" | "ok" | "off"
})

-- Nomes dos RemoteEvent dentro de ReplicatedStorage.Remotes.
State.Remote = table.freeze({
	SetQueued = "SetQueued",
	MapReady = "MapReady",
	Fell = "Fell",
	Respawned = "Respawned",
	RaceResults = "RaceResults",
	Vote = "Vote",
	DuoRequest = "DuoRequest",
	DuoUpdate = "DuoUpdate",
})

State.ROUND_STATE_FOLDER = "RoundState"
State.REMOTES_FOLDER = "Remotes"
State.ARENA_FOLDER = "Arena"

-- time = -1 se a inscrição não chegou; place = 0 também.
export type ResultRow = {
	place: number,
	userIds: { number },
	names: { string },
	time: number,
	checkpoint: number,
	points: number,
	memberTimes: { number }?, -- mesma ordem de userIds; -1 = não chegou
}

-- Aviso de dupla enviado ao cliente. kind: invited, sent, formed, declined, disbanded, expired,
-- cancelled, error. Em "invited", userId = quem convidou e expiresAt = instante (relógio do servidor).
export type DuoUpdate = { kind: string, userId: number, text: string, expiresAt: number? }

export type ResultsPayload = {
	roundId: number,
	mapName: string,
	mapDisplayName: string,
	variantName: string,
	checkpointCount: number,
	rows: { ResultRow },
}

return table.freeze(State)
