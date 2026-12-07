-- Cenário 9: votação do intervalo, sem mapa fixo. Opções sorteadas (sem o mapa de teste), voto de quem não
-- está na fila e voto inválido recusados, troca de voto, empate, quem sai da fila perde o voto, o mapa e a
-- variação da rodada são os da opção vencedora, a rodada seguinte não repete o mapa, e ninguém votando
-- sorteia uma das opções.

local Harness = require("../lib/Harness")

local function options(w, count: number): { { map: string, variant: string, mapName: string, variantName: string, votes: number } }
	local list = {}
	for i = 1, count do
		table.insert(list, {
			map = w:round(`VoteMap{i}`),
			variant = w:round(`VoteVariant{i}`),
			mapName = w:round(`VoteMapName{i}`),
			variantName = w:round(`VoteVariantName{i}`),
			votes = w:round(`VoteCount{i}`),
		})
	end
	return list
end

local function mapsOf(list): { [string]: boolean }
	local set = {}
	for _, o in list do
		set[o.map] = true
	end
	return set
end

return function()
	local h = Harness.new("9 · votação no intervalo")
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		local bia = w:addPlayer("Bia", 102)
		local caio = w:addPlayer("Caio", 103)
		w:runFor(1)
		h:equal(w:round("VoteOptionCount"), 0, "sem intervalo: VoteOptionCount 0")
		h:equal(w:attr(ana, "VotedOption"), 0, "VotedOption começa em 0")
		h:joinQueue(ana)
		h:joinQueue(bia)
		h:waitPhase("Intermission", 3)
		w:runFor(0.2)

		h:equal(w:round("VoteOptionCount"), 3, "3 opções no intervalo")
		local list = options(w, 3)
		local distinct = {}
		for _, o in list do
			distinct[o.map] = true
			h:check(o.map ~= "Teste" and o.mapName ~= "" and o.variantName ~= "" and o.votes == 0, `opção {o.map}/{o.variant}: mapa de jogo, nomes e 0 votos`)
			h:check(o.variant == "Classica" or o.variant == "Empurra", `variação {o.variant} conhecida`)
		end
		local n = 0
		for _ in distinct do
			n += 1
		end
		h:equal(n, 3, "as 3 opções têm mapas diferentes")
		h:equal(w:round("VoteMap4"), nil, "não existe opção 4")
		h:equal(w:round("VariantId"), "", "durante a votação a variação ainda não está decidida")

		-- Quem não está na fila e votos inválidos não contam.
		h:fire(caio, "Vote", 1)
		h:equal(w:attr(caio, "VotedOption"), 0, "Caio (fora da fila) não vota")
		for _, bad in { 0, 4, 1.5, -1, "1", true } do
			h:fire(ana, "Vote", bad)
		end
		h:equal(w:attr(ana, "VotedOption"), 0, "voto fora de 1..3 ou de outro tipo é ignorado")
		w:runFor(0.5)

		h:fire(ana, "Vote", 2)
		h:fire(bia, "Vote", 3)
		h:equal(w:attr(ana, "VotedOption"), 2, "Ana votou na 2")
		h:equal(w:round("VoteCount2"), 1, "2 com 1 voto")
		h:equal(w:round("VoteCount3"), 1, "3 com 1 voto")
		w:runFor(0.5)
		h:fire(ana, "Vote", 3) -- troca o voto
		h:equal(w:round("VoteCount2"), 0, "troca de voto tira da antiga")
		h:equal(w:round("VoteCount3"), 2, "e põe na nova")
		-- Mais de 4 pedidos por segundo: o excedente é ignorado, o estado continua coerente.
		for i = 1, 8 do
			h:fire(ana, "Vote", (i % 3) + 1)
		end
		w:runFor(1.2)
		h:fire(ana, "Vote", 1)
		h:fire(bia, "Vote", 2)
		local total = w:round("VoteCount1") + w:round("VoteCount2") + w:round("VoteCount3")
		h:equal(total, 2, "a soma dos votos é igual ao número de votantes")

		-- Empate 1 x 1; Bia sai da fila e perde o voto, sobra o da Ana.
		local before = options(w, 3)
		h:fire(bia, "SetQueued", false)
		w:runFor(0.3)
		h:equal(w:attr(bia, "VotedOption"), 0, "quem sai da fila perde o voto")
		h:equal(w:round("VoteCount2"), 0, "contagem da opção da Bia volta a 0")
		h:equal(w:round("VoteCount1"), 1, "o voto da Ana segue")
		h:fire(caio, "SetQueued", true)
		h:fire(caio, "Vote", 1)
		h:equal(w:attr(caio, "VotedOption"), 1, "quem entra na fila no meio do intervalo pode votar")
		h:equal(w:round("VoteCount1"), 2, "opção 1 com 2 votos")

		h:waitPhase("Loading", 25)
		w:runFor(0.3)
		h:equal(w:round("MapName"), before[1].map, "mapa da rodada = opção mais votada (1)")
		h:equal(w:round("VariantId"), before[1].variant, "variação da rodada = a da opção votada")
		h:equal(w:round("VariantName"), before[1].variantName, "nome da variação publicado")
		h:equal(w:round("PlayersCollide"), before[1].variant == "Empurra", "PlayersCollide segue a variação")
		local firstMap = w:round("MapName")
		-- Todos saem: a rodada vai direto à limpeza e a gravidade volta ao padrão.
		w:removePlayer(ana)
		w:removePlayer(caio)
		w:runFor(2)
		h:check(math.abs(w.workspaceRaw.Gravity - 196.2) < 0.01, "gravidade padrão depois da rodada", tostring(w.workspaceRaw.Gravity))
		h:equal(w:phase(), "Waiting", "sem ninguém: Waiting")
		h:equal(w:round("VoteOptionCount"), 0, "sem fila, sem opções")

		-- Segunda rodada: não repete o mapa anterior; ninguém vota e uma das opções vence.
		local dani = w:addPlayer("Dani", 104)
		w:runFor(0.5)
		h:joinQueue(dani)
		h:waitPhase("Intermission", 3)
		w:runFor(0.2)
		local second = options(w, 3)
		h:check(not mapsOf(second)[firstMap], "a rodada seguinte não oferece o mapa jogado", firstMap)
		h:fire(bia, "SetQueued", true)
		h:waitPhase("Loading", 25)
		w:runFor(0.3)
		local found = false
		for _, o in second do
			if o.map == w:round("MapName") and o.variant == w:round("VariantId") then
				found = true
			end
		end
		h:check(found, "sem votos, o par vencedor é uma das opções", `{w:round("MapName")}/{w:round("VariantId")}`)
		w:removePlayer(dani)
		w:removePlayer(bia)
		w:runFor(2)
	end)
	return h:finish(if ok then nil else err)
end
