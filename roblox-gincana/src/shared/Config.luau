--!strict
-- Valores de jogo que as duas equipes leem. Regras ainda em aberto ficam em docs/PLANO.md.

return table.freeze({
	-- Máximo de jogadores por partida (também precisa ser configurado na página do jogo no Roblox).
	MAX_PLAYERS = 50,
	-- Depois que o primeiro cruza a chegada, quanto tempo os demais ainda têm.
	FINISH_GRACE_SECONDS = 40,
	-- Quantos mapas sorteados entram na votação do intervalo.
	VOTE_OPTIONS = 3,
	-- Onde o início (StartPad) do mapa da rodada é posicionado no mundo.
	MAP_ORIGIN = Vector3.new(0, 200, 4000),

	-- Rodada (Equipe 2; explicação de cada valor em docs/equipe2-sistemas.md)
	MIN_PLAYERS = 1,
	INTERMISSION_SECONDS = 20,
	MAP_READY_TIMEOUT = 6,
	COUNTDOWN_SECONDS = 3,
	RESULTS_SECONDS = 10,
	-- Mapa fixo para teste; vazio = escolha normal.
	FIXED_MAP = "",
	DEFAULT_VARIANT = "Classica",

	-- Detecção de checkpoint, queda e validação
	TRACK_HZ = 10,
	CHECKPOINT_ZONE_HEIGHT = 14,
	FALL_COOLDOWN_SECONDS = 1,
	ANTI_CHEAT_MAX_SPEED = 60,
	ANTI_CHEAT_LAG_SECONDS = 1,

	-- Largada
	START_SPACING = 4,
	START_MIN_SPACING = 3,

	-- Pontuação: pontos do 1º ao 8º; quem chega depois ganha POINTS_ANY_FINISH.
	POINTS_BY_PLACE = table.freeze({ 10, 8, 6, 5, 4, 3, 2, 1 }),
	POINTS_ANY_FINISH = 1,

	-- Duplas
	DUO_INVITE_SECONDS = 30,
})
