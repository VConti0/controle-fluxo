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
})
