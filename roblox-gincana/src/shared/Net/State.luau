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
})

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
	PartnerUserId = "PartnerUserId", -- 0 = sem dupla
})

-- Nomes dos RemoteEvent dentro de ReplicatedStorage.Remotes.
State.Remote = table.freeze({
	SetQueued = "SetQueued",
	MapReady = "MapReady",
	Fell = "Fell",
	Respawned = "Respawned",
	RaceResults = "RaceResults",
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
}

export type ResultsPayload = {
	roundId: number,
	mapName: string,
	mapDisplayName: string,
	variantName: string,
	checkpointCount: number,
	rows: { ResultRow },
}

return table.freeze(State)
