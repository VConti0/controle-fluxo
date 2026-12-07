-- Cenário 3: ninguém chega (a rodada acaba no prazo do mapa e a próxima começa), jogador que sai no
-- meio da corrida, e o último corredor saindo (a rodada não pode ficar presa).

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")

return function()
	local h = Harness.new("3 · ninguém chega, saída no meio", { config = Harness.PIER })
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		local bia = w:addPlayer("Bia", 102)
		w:runFor(1)
		h:joinQueue(ana)
		h:joinQueue(bia)
		h:waitPhase("Racing", 30)
		local raceStart = w:now()
		h:equal(w:round("Racers"), 2, "dois corredores")
		local deadline = w:round("Deadline") - w.T0
		h:check(math.abs(deadline - raceStart - 180) < 0.2, "prazo = TimeLimit do Píer (180 s)", tostring(deadline - raceStart))

		h:walkMap(ana, Pier.toCheckpoint1)
		h:walkMap(ana, Pier.toCheckpoint2)
		w:runFor(0.3)
		h:equal(w:attr(ana, "Checkpoint"), 2, "Ana no CP2")
		w:removePlayer(bia)
		w:runFor(1)
		h:equal(w:phase(), "Racing", "a saída da Bia não encerra a corrida")
		h:note(string.format("Racers depois da saída: %s", tostring(w:round("Racers"))))

		local took = h:waitPhase("Results", 200)
		local endedAt = w:now()
		h:check(math.abs(endedAt - raceStart - 180) < 0.5, "Results no prazo de 180 s", string.format("%.2f", endedAt - raceStart))
		w:runFor(0.2)
		local payload
		for _, r in w.remoteLog do
			if r.remote == "RaceResults" then
				payload = r.args[1]
			end
		end
		h:check(payload ~= nil, "RaceResults enviado")
		local rows = payload and payload.rows or {}
		local summary = {}
		for _, row in rows do
			table.insert(summary, string.format("%d:%s t=%.2f cp=%d pts=%d", row.place, table.concat(row.names, "+"), row.time, row.checkpoint, row.points))
		end
		h:note("linhas: " .. table.concat(summary, " | "))
		local anaRow
		for _, row in rows do
			if row.userIds[1] == 101 then
				anaRow = row
			end
		end
		h:check(anaRow and anaRow.time == -1 and anaRow.checkpoint == 2 and anaRow.points == 0, "Ana: não chegou, CP 2, 0 pontos")
		local rowGui
		local list = w:findGui(ana, "GincanaHud.ResultsPanel.List")
		for _, child in (list and list:GetChildren() or {}) do
			if child.Name == "Row" and child.Cell2.Text == "Você" then
				rowGui = child
			end
		end
		h:equal(rowGui and rowGui.Cell3.Text, "não chegou · CP 2/3", "tela: 'não chegou · CP 2/3'")
		local stats = w:unwrap(ana):FindFirstChild("leaderstats")
		h:equal(stats.Gincana.Value, 0, "sem pontos para quem não chegou")
		h:equal(w:attr(ana, "Raced"), true, "Raced ligado (aparece no placar)")

		h:waitPhase("Intermission", 12)
		h:waitPhase("Racing", 30)
		h:equal(w:round("RoundId"), 2, "rodada 2 começou só com a Ana")
		h:equal(w:round("Racers"), 1, "um corredor na rodada 2")

		-- O último corredor sai: a rodada tem de terminar e voltar a Waiting (fila vazia).
		local dani = w:addPlayer("Dani", 104)
		w:runFor(2)
		local leftAt = w:now()
		w:removePlayer(ana)
		local t = h:waitPhase("Waiting", 30)
		h:check(t < 2, "último corredor saiu: volta a Waiting na hora", string.format("%.1f s", t))
		local phases = h:phasesSince(leftAt)
		h:check(table.find(phases, "Results") == nil, "sem tela de resultado vazia depois que todos saíram", table.concat(phases, ","))
		local resultsToDani = 0
		for _, r in w.remoteLog do
			if r.remote == "RaceResults" and r.player == "Dani" then
				resultsToDani += 1
			end
		end
		h:equal(resultsToDani, 0, "quem estava no lobby não recebe resultado sem linhas")
		w:runFor(1)
		local arena = w.workspaceRaw:FindFirstChild("Arena")
		h:equal(arena and #arena:GetChildren(), 0, "mapa descarregado")
		h:note(string.format("fases depois da saída: %s", table.concat(h:phasesSince(endedAt + 1), ", ")))
	end)
	return h:finish(if ok then nil else err)
end
