--!strict
-- Única porta de leitura dos valores de configuração do servidor da Equipe 2: se algum valor sumir
-- do Config, vale o padrão daqui (os mesmos de docs/equipe2-sistemas.md, seção 7).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config) :: any

local Settings = table.freeze({
	MAX_PLAYERS = Config.MAX_PLAYERS or 50,
	FINISH_GRACE_SECONDS = Config.FINISH_GRACE_SECONDS or 40,
	MAP_ORIGIN = Config.MAP_ORIGIN or Vector3.new(0, 200, 4000),
	MIN_PLAYERS = Config.MIN_PLAYERS or 1,
	INTERMISSION_SECONDS = Config.INTERMISSION_SECONDS or 20,
	MAP_READY_TIMEOUT = Config.MAP_READY_TIMEOUT or 6,
	COUNTDOWN_SECONDS = Config.COUNTDOWN_SECONDS or 3,
	RESULTS_SECONDS = Config.RESULTS_SECONDS or 10,
	TRACK_HZ = Config.TRACK_HZ or 10,
	CHECKPOINT_ZONE_HEIGHT = Config.CHECKPOINT_ZONE_HEIGHT or 14,
	FALL_COOLDOWN_SECONDS = Config.FALL_COOLDOWN_SECONDS or 1,
	ANTI_CHEAT_MAX_SPEED = Config.ANTI_CHEAT_MAX_SPEED or 60,
	ANTI_CHEAT_LAG_SECONDS = Config.ANTI_CHEAT_LAG_SECONDS or 1,
	START_SPACING = Config.START_SPACING or 4,
	START_MIN_SPACING = Config.START_MIN_SPACING or 3,
	POINTS_BY_PLACE = Config.POINTS_BY_PLACE or table.freeze({ 10, 8, 6, 5, 4, 3, 2, 1 }),
	POINTS_ANY_FINISH = Config.POINTS_ANY_FINISH or 1,
	DEFAULT_VARIANT = Config.DEFAULT_VARIANT or "Classica",
	FIXED_MAP = Config.FIXED_MAP or "",
	DUO_INVITE_SECONDS = Config.DUO_INVITE_SECONDS or 30,
	DUO_INVITE_COOLDOWN = Config.DUO_INVITE_COOLDOWN or 2,
	VOTE_OPTIONS = Config.VOTE_OPTIONS or 3,
	VARIANT_WEIGHTS = Config.VARIANT_WEIGHTS or table.freeze({ Classica = 2, Empurra = 1 }),
	DATA_STORE_NAME = Config.DATA_STORE_NAME or "Gincana",
	DATA_SAVE_INTERVAL = Config.DATA_SAVE_INTERVAL or 60,
	DATA_LOAD_RETRIES = Config.DATA_LOAD_RETRIES or 3,
	DATA_MIN_RECORD_SECONDS = Config.DATA_MIN_RECORD_SECONDS or 5,
	MAP_TIME_LIMIT_MIN = Config.MAP_TIME_LIMIT_MIN or 30,
	MAP_TIME_LIMIT_MAX = Config.MAP_TIME_LIMIT_MAX or 900,
	START_FREEZE = Config.START_FREEZE or "Anchor",
}) :: {
	MAX_PLAYERS: number,
	FINISH_GRACE_SECONDS: number,
	MAP_ORIGIN: Vector3,
	MIN_PLAYERS: number,
	INTERMISSION_SECONDS: number,
	MAP_READY_TIMEOUT: number,
	COUNTDOWN_SECONDS: number,
	RESULTS_SECONDS: number,
	TRACK_HZ: number,
	CHECKPOINT_ZONE_HEIGHT: number,
	FALL_COOLDOWN_SECONDS: number,
	ANTI_CHEAT_MAX_SPEED: number,
	ANTI_CHEAT_LAG_SECONDS: number,
	START_SPACING: number,
	START_MIN_SPACING: number,
	POINTS_BY_PLACE: { number },
	POINTS_ANY_FINISH: number,
	DEFAULT_VARIANT: string,
	FIXED_MAP: string,
	DUO_INVITE_SECONDS: number,
	DUO_INVITE_COOLDOWN: number,
	VOTE_OPTIONS: number,
	VARIANT_WEIGHTS: { [string]: number },
	DATA_STORE_NAME: string,
	DATA_SAVE_INTERVAL: number,
	DATA_LOAD_RETRIES: number,
	DATA_MIN_RECORD_SECONDS: number,
	MAP_TIME_LIMIT_MIN: number,
	MAP_TIME_LIMIT_MAX: number,
	START_FREEZE: string, -- "Anchor" ou "WalkSpeed"
}

return Settings
