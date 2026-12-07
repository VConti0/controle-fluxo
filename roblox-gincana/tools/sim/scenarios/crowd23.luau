-- Cenário 17: doze corredores com votação, duas duplas na mesma rodada e a variação Empurra sorteada numa
-- opção e escolhida pelo voto (tudo pelo servidor de verdade). Mais um jogador no lobby assiste à corrida
-- e a câmera dele volta sozinha quando a fase passa a Results. Confere: a variação vencedora na tela
-- ("· Empurra" no cartão e na barra do topo), PlayersCollide, os parceiros desta corrida e vagas vizinhas
-- na largada, a dupla que chega inteira (1 linha, dois tempos) e a dupla em que só um chega (sem
-- colocação, "não chegou" na sublinha), e a volta de todos ao lobby.

local Harness = require("../lib/Harness")
local Route = require("../lib/Route")

return function()
	-- Semente em que uma das três opções sorteadas é Empurra (peso 1 contra 2 da Clássica).
	local h = Harness.new("17 · doze corredores, duas duplas e Empurra pelo voto", { seed = 7 })
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local racers = {}
		for i = 1, 12 do
			table.insert(racers, (w:addPlayer(`J{i}`, 200 + i)))
		end
		local watcher = w:addPlayer("Zoe", 300)
		w:runFor(1)
		local function text(player, path)
			local g = w:findGui(player, path)
			return g and g.Text
		end
		local function shown(player, path)
			local g = w:findGui(player, path)
			return g ~= nil and w:guiShown(g)
		end

		-- Duas duplas: J1 + J2 e J3 + J4.
		h:fire(racers[1], "DuoRequest", { action = "invite", userId = 202 })
		h:fire(racers[2], "DuoRequest", { action = "accept", userId = 201 })
		h:fire(racers[3], "DuoRequest", { action = "invite", userId = 204 })
		h:fire(racers[4], "DuoRequest", { action = "accept", userId = 203 })
		h:check(w:attr(racers[1], "DuoPartnerId") == 202 and w:attr(racers[4], "DuoPartnerId") == 203, "duas duplas formadas")

		for _, p in racers do
			h:joinQueue(p)
		end
		h:waitPhase("Intermission", 3)
		w:runFor(0.3)
		h:equal(w:round("QueuedCount"), 12, "12 na fila")
		local empurra = nil
		for i = 1, w:round("VoteOptionCount") do
			if w:round(`VoteVariant{i}`) == "Empurra" then
				empurra = i
			end
		end
		assert(empurra, "nenhuma opção com Empurra nesta semente: troque a semente do cenário")
		h:check(string.find(text(racers[1], `GincanaHud.VotePanel.Card{empurra}`), "\nEmpurra\n", 1, true) ~= nil, "cartão mostra a variação Empurra")
		for _, p in racers do
			h:check(w:click(p, `GincanaHud.VotePanel.Card{empurra}`), `{w:unwrap(p).Name} vota`)
		end
		w:runFor(0.3)
		h:equal(w:round(`VoteCount{empurra}`), 12, "12 votos na opção com Empurra")
		local votedMap = w:round(`VoteMap{empurra}`)

		h:waitPhase("Countdown", 25)
		w:runFor(0.2)
		h:equal(w:round("MapName"), votedMap, "mapa votado")
		h:equal(w:round("VariantId"), "Empurra", "variação da rodada: Empurra")
		h:equal(w:round("PlayersCollide"), true, "PlayersCollide ligado")
		h:equal(text(racers[5], "GincanaHud.TopBar.Text"), `{w:round("MapDisplayName")} · Empurra`, "barra do topo: mapa · Empurra")
		h:equal(w:attr(racers[1], "PartnerUserId"), 202, "J1 corre com J2")
		h:equal(w:attr(racers[3], "PartnerUserId"), 204, "J3 corre com J4")
		local solo = 0
		for i = 5, 12 do
			if w:attr(racers[i], "PartnerUserId") == 0 then
				solo += 1
			end
		end
		h:equal(solo, 8, "os outros 8 correm solo")
		local function gap(a, b)
			return (w:wrap(w:rootOf(a)).Position - w:wrap(w:rootOf(b)).Position).Magnitude
		end
		h:check(gap(racers[1], racers[2]) <= 6.5 and gap(racers[3], racers[4]) <= 6.5, "dupla em vagas vizinhas na largada", `{gap(racers[1], racers[2])} {gap(racers[3], racers[4])}`)

		-- Corrida: a dupla 1 chega inteira, da dupla 2 só J3 chega, J5..J8 chegam, J9..J12 ficam.
		h:waitPhase("Racing", 6)
		w:runFor(0.5)
		h:check(w:click(watcher, "GincanaHud.SpectateButton"), "Zoe (lobby) assiste")
		w:runFor(0.2)
		local n = w:round("CheckpointCount")
		local jobs = {}
		for _, i in { 1, 2, 3, 5, 6, 7, 8 } do
			table.insert(jobs, { player = racers[i], to = n + 1 })
		end
		local outcomes = Route.run(h, jobs)
		local all = true
		for _, o in outcomes do
			all = all and o.done
		end
		h:check(all, "7 corredores percorreram até a chegada")
		w:runFor(0.4)
		h:equal(w:attr(racers[3], "Finished"), true, "J3 chegou")
		h:equal(w:attr(racers[3], "Place"), 0, "J3 sem colocação: o parceiro não chegou")
		h:check(shown(watcher, "GincanaHud.SpectateBar"), "Zoe ainda assiste (há quem corra)")
		local camBefore = w:cameraOf(watcher)
		h:check(camBefore.subject ~= nil and camBefore.subject.Parent ~= w:unwrap(watcher).Character, "Zoe com a câmera em outro corredor antes do fim")
		h:waitPhase("Results", 60)
		w:runFor(0.5)
		local cam = w:cameraOf(watcher)
		h:check(cam.subject ~= nil and cam.subject.Parent == w:unwrap(watcher).Character, "fase Results: a câmera de Zoe volta sozinha para ela")
		h:check(not shown(watcher, "GincanaHud.SpectateBar"), "fase Results: barra do espectador some")

		local rows = {}
		for _, row in w:findGui(racers[1], "GincanaHud.ResultsPanel.List"):GetChildren() do
			if row:IsA("Frame") then
				table.insert(rows, row)
			end
		end
		table.sort(rows, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		h:equal(#rows, 10, "10 linhas: 2 duplas e 8 solos")
		local duoRows = {}
		for _, row in rows do
			if row:FindFirstChild("MemberTimes") then
				table.insert(duoRows, row)
			end
		end
		h:equal(#duoRows, 2, "duas linhas de dupla")
		h:check(string.find(duoRows[1].MemberTimes.Text, "não chegou", 1, true) == nil, "dupla 1: dois tempos", duoRows[1].MemberTimes.Text)
		h:check(duoRows[2] ~= nil and string.find(duoRows[2].MemberTimes.Text, "J4 não chegou", 1, true) ~= nil, "dupla 2: 'J4 não chegou'", duoRows[2] and duoRows[2].MemberTimes.Text)
		h:waitPhase("Intermission", 15)
		w:runFor(0.3)
		local inRace = 0
		for _, p in racers do
			if w:attr(p, "InRace") then
				inRace += 1
			end
		end
		h:equal(inRace, 0, "todos de volta ao lobby")
	end)
	return h:finish(if ok then nil else err)
end
