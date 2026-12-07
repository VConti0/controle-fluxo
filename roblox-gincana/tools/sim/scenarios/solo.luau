-- Cenário 1: um jogador, caminho feliz no Píer, e o começo da rodada seguinte.

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")

return function()
	local h = Harness.new("1 · solo, caminho feliz", { config = Harness.PIER })
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		w:runFor(1)
		h:equal(w:phase(), "Waiting", "sem ninguém na fila: Waiting")
		h:joinQueue(ana)
		h:waitPhase("Intermission", 2)
		h:check(w:round("PhaseEndsAt") > 0, "Intermission com prazo")

		local loadingAt = w:now() + h:waitPhase("Loading", 25)
		h:equal(w:round("MapName"), "Pier", "mapa da rodada = Pier (menor Order)")
		h:equal(w:attr(ana, "InRace"), true, "InRace ligado no Loading")
		h:waitPhase("Countdown", 7)
		local loadingSeconds = w:now() - loadingAt
		h:check(loadingSeconds < 1, "Loading termina pelo MapReady, sem esperar os 6 s", string.format("%.2f s", loadingSeconds))
		local mapReady = 0
		for _, r in w.remoteLog do
			if r.remote == "MapReady" and r.player == "Ana" then
				mapReady += 1
			end
		end
		h:equal(mapReady, 1, "um MapReady enviado pelo cliente")
		local root = w:rootOf(ana)
		h:check(root.Anchored, "no Countdown o corredor fica ancorado na vaga")
		local start = h:rootMapPosition(ana)
		h:check(math.abs(start.Z) < 14 and math.abs(start.X) < 24, "vaga dentro do StartPad", tostring(start))

		h:waitPhase("Racing", 4)
		h:check(not root.Anchored, "largada solta o corredor")
		local raceStart = w:now()
		local checkpoints = {}
		table.insert(w.attrHooks, function(raw, name, value)
			if raw == w:unwrap(ana) and name == "Checkpoint" and value > 0 then
				table.insert(checkpoints, { k = value, t = w:now() - raceStart })
			end
		end)
		h:equal(h:walkMap(ana, Pier.toCheckpoint1), "arrived", "caminhada até o CP1")
		w:runFor(0.3)
		h:equal(w:attr(ana, "Checkpoint"), 1, "Checkpoint 1 registrado")
		h:equal(h:walkMap(ana, Pier.toCheckpoint2), "arrived", "caminhada até o CP2 (pela faixa entre as prensas)")
		w:runFor(0.3)
		h:equal(w:attr(ana, "Checkpoint"), 2, "Checkpoint 2 registrado")
		h:equal(h:walkMap(ana, Pier.toCheckpoint3), "arrived", "caminhada até o CP3")
		w:runFor(0.3)
		h:equal(w:attr(ana, "Checkpoint"), 3, "Checkpoint 3 registrado")
		h:equal(h:walkMap(ana, Pier.toTrampoline), "arrived", "caminhada até o trampolim")
		w:runFor(0.2)
		local velocity = w:rootOf(ana).AssemblyLinearVelocity
		h:check(velocity.Y > 80, "trampolim deu impulso vertical", tostring(velocity))
		h:equal(h:walkMap(ana, Pier.toFinish), "arrived", "caminhada até a chegada")
		local finishedIn = w:runUntil(function()
			return w:attr(ana, "Finished") == true
		end, 2, "Finished")
		h:check(finishedIn < 0.5, "chegada registrada em menos de 0,5 s")
		local list = {}
		for _, c in checkpoints do
			table.insert(list, string.format("CP%d %.1fs", c.k, c.t))
		end
		h:note("checkpoints: " .. table.concat(list, ", "))
		h:equal(w:attr(ana, "Place"), 1, "colocação 1")
		local finishTime = w:attr(ana, "FinishTime")
		h:check(finishTime > 20 and finishTime < 40, "tempo de chegada plausível", tostring(finishTime))
		h:note(string.format("tempo de chegada %.2f s, quedas %d", finishTime, w:attr(ana, "Falls")))
		h:equal(w:attr(ana, "Falls"), 0, "nenhuma queda no caminho feliz")

		h:waitPhase("Results", 2)
		w:runFor(0.2)
		local results
		for _, r in w.remoteLog do
			if r.remote == "RaceResults" then
				results = r
			end
		end
		h:check(results ~= nil, "RaceResults enviado")
		local row = results and results.args[1].rows[1]
		h:check(row and row.place == 1 and row.points == 10 and row.userIds[1] == 101, "linha do resultado: 1º, +10, Ana")
		local stats = w:unwrap(ana):FindFirstChild("leaderstats")
		h:equal(stats and stats.Gincana.Value, 10, "leaderstats Gincana = 10")
		h:equal(stats and stats["Vitórias"].Value, 1, "leaderstats Vitórias = 1")
		local panel = w:findGui(ana, "GincanaHud.ResultsPanel")
		h:check(panel and w:guiShown(panel), "painel de resultado aberto")
		local rowGui = w:findGui(ana, "GincanaHud.ResultsPanel.List.Row")
		h:equal(rowGui and rowGui.Cell2.Text, "Você", "linha do resultado mostra 'Você'")
		h:equal(rowGui and rowGui.Cell1.Text, "1º", "linha do resultado mostra 1º")
		h:equal(rowGui and rowGui.Cell4.Text, "+10", "linha do resultado mostra +10")
		h:note("resultado: " .. (rowGui and `{rowGui.Cell1.Text} | {rowGui.Cell2.Text} | {rowGui.Cell3.Text} | {rowGui.Cell4.Text}` or "?"))

		h:waitPhase("Intermission", 12)
		w:runFor(0.5)
		local arena = w.workspaceRaw:FindFirstChild("Arena")
		h:equal(arena and #arena:GetChildren(), 0, "mapa descarregado depois do resultado")
		h:equal(w:attr(ana, "InRace"), false, "InRace desligado de volta ao lobby")
		local lobby = w:rootOf(ana).CFrame.Position
		h:check(lobby.Magnitude < 30, "personagem de volta ao lobby", tostring(lobby))
		h:equal(w:attr(ana, "Queued"), true, "continua na fila para a próxima")
		h:waitPhase("Loading", 25)
		h:equal(w:round("RoundId"), 2, "segunda rodada começou (RoundId 2)")
	end)
	return h:finish(if ok then nil else err)
end
