-- Cenário 4: dois corredores e um de fora. Rodada 1: os dois chegam em tempos diferentes. Quem não
-- entrou na fila não é teleportado nem classificado, e entra na fila no meio da corrida. Rodada 2:
-- só a Ana chega e a rodada acaba 40 s depois (prazo de graça).

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")

local function lastResults(w)
	local payload
	for _, r in w.remoteLog do
		if r.remote == "RaceResults" and r.player == "Ana" then
			payload = r.args[1]
		end
	end
	return payload
end

local function rowsText(payload): string
	local out = {}
	for _, row in payload.rows do
		table.insert(out, string.format("%d:%s %s +%d", row.place, table.concat(row.names, "+"), if row.time >= 0 then string.format("%.2fs", row.time) else "--", row.points))
	end
	return table.concat(out, " | ")
end

local function groupsOf(w, player): string
	local character = w:unwrap(player).Character
	local groups = {}
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			groups[d.CollisionGroup] = true
		end
	end
	local list = {}
	for g in groups do
		table.insert(list, g)
	end
	table.sort(list)
	return table.concat(list, ",")
end

return function()
	local h = Harness.new("4 · dois corredores e um de fora", { config = Harness.PIER })
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		local bia = w:addPlayer("Bia", 102)
		local caio = w:addPlayer("Caio", 103)
		w:runFor(1)
		h:joinQueue(ana)
		h:joinQueue(bia)
		h:waitPhase("Countdown", 30)
		h:equal(w:attr(caio, "InRace"), false, "Caio (fora da fila) não corre")
		local caioLobby = w:rootOf(caio).CFrame.Position
		h:check(caioLobby.Magnitude < 30, "Caio continua no lobby", tostring(caioLobby))
		h:equal(groupsOf(w, ana), "RacersGhost", "corredor no grupo RacersGhost (Clássica: atravessam)")
		h:equal(groupsOf(w, caio), "PlayersGhost", "quem não corre fica em PlayersGhost")
		local a, b = h:rootMapPosition(ana), h:rootMapPosition(bia)
		h:check((a - b).Magnitude >= 3, "vagas diferentes na largada", string.format("%.1f studs", (a - b).Magnitude))

		h:waitPhase("Racing", 5)
		local raceStart = w:now()
		local top = w:findGui(caio, "GincanaHud.TopBar.Text")
		w:runFor(0.2)
		h:equal(top and top.Text, "Corrida em andamento", "barra do Caio durante a corrida")
		h:joinQueue(caio)
		w:runFor(0.2)
		h:check(top and string.find(top.Text, "você entra na próxima", 1, true) ~= nil, "Caio na fila: 'você entra na próxima'", top and top.Text)
		h:equal(w:attr(caio, "InRace"), false, "entrar na fila no meio não põe na corrida atual")

		local results = h:walkTogether({ { ana, Pier.fullRoute(), 16 }, { bia, Pier.fullRoute(), 13 } }, 60)
		h:check(results[1] == "arrived" and results[2] == "arrived", "os dois chegaram ao fim da rota")
		w:runFor(0.3)
		h:equal(w:attr(ana, "Place"), 1, "Ana 1ª")
		h:equal(w:attr(bia, "Place"), 2, "Bia 2ª")
		h:waitPhase("Results", 2)
		w:runFor(0.2)
		local payload = lastResults(w)
		h:note("rodada 1: " .. rowsText(payload))
		h:check(#payload.rows == 2, "resultado só com os dois corredores")
		h:check(payload.rows[1].points == 10 and payload.rows[2].points == 8, "pontos 10 e 8")
		h:check(payload.rows[2].time > payload.rows[1].time, "tempo da Bia maior")
		h:equal(w:attr(caio, "Raced"), false, "Caio não correu (Raced falso)")
		local caioPanel = w:findGui(caio, "GincanaHud.ResultsPanel")
		h:check(caioPanel and w:guiShown(caioPanel), "Caio também vê o resultado")

		-- Rodada 2: três corredores; só a Ana chega; prazo = primeira chegada + 40 s.
		h:waitPhase("Racing", 40)
		h:equal(w:round("Racers"), 3, "rodada 2 com três corredores (Caio entrou)")
		h:walkMap(ana, Pier.fullRoute())
		w:runUntil(function()
			return w:attr(ana, "Finished") == true
		end, 2, "Ana chegar")
		local firstFinish = w:round("FirstFinishAt")
		local deadline = w:round("Deadline")
		h:check(math.abs(deadline - firstFinish - 40) < 0.2, "prazo = 1ª chegada + 40 s", tostring(deadline - firstFinish))
		local deadlineLine = w:findGui(bia, "GincanaHud.DeadlineLine")
		w:runFor(0.3)
		h:check(deadlineLine and w:guiShown(deadlineLine) and string.find(deadlineLine.Text, "Restam", 1, true) ~= nil, "Bia vê 'Restam …!'", deadlineLine and deadlineLine.Text)
		local announce = w:findGui(bia, "GincanaHud.AnnounceLine")
		h:check(announce and w:guiShown(announce) and string.find(announce.Text, "Ana chegou em 1º", 1, true) ~= nil, "Bia vê o aviso da chegada da Ana", announce and announce.Text)
		local arrived = w:findGui(ana, "GincanaHud.TopBar.Text").Text
		h:check(string.find(arrived, "^Você chegou! 1º · 0:%d%d%.%d%d$") ~= nil, "topo da Ana: 'Você chegou! 1º · tempo'", arrived)
		local waiting = w:findGui(ana, "GincanaHud.WaitingLine")
		h:check(waiting and w:guiShown(waiting), "Ana vê 'Aguardando os outros'", waiting and waiting.Text)
		local finishedAt = w:now()
		h:waitPhase("Results", 45)
		h:check(math.abs((w:now() + w.T0) - deadline) < 0.3, "rodada acaba no prazo de graça", string.format("%.2f s depois da chegada", w:now() - finishedAt))
		w:runFor(0.2)
		payload = lastResults(w)
		h:note("rodada 2: " .. rowsText(payload))
		h:check(payload.rows[1].userIds[1] == 101 and payload.rows[1].points == 10, "Ana 1ª com 10")
		h:check(#payload.rows == 3 and payload.rows[2].time == -1 and payload.rows[3].time == -1, "Bia e Caio sem chegada")
		local stats = w:unwrap(ana):FindFirstChild("leaderstats")
		h:equal(stats.Gincana.Value, 20, "Ana soma 20 pontos em duas rodadas")
		h:equal(stats["Vitórias"].Value, 2, "Ana com 2 vitórias")
		h:equal(w:unwrap(bia).leaderstats.Gincana.Value, 8, "Bia com 8")
		h:equal(w:attr(caio, "Raced"), true, "Caio agora tem Raced")
		h:waitPhase("Intermission", 12)
		w:runFor(0.2)
		h:equal(groupsOf(w, ana), "PlayersGhost", "de volta a PlayersGhost depois da rodada")
	end)
	return h:finish(if ok then nil else err)
end
