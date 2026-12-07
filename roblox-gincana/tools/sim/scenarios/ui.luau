-- Cenário 5: a tela (Hud) em cada fase — partes montadas, textos principais, botões e tamanhos num
-- computador (1280x720) e num celular deitado (667x375). Nenhuma parte pode ser desligada por erro
-- (o Hud avisa "HUD: X parou"; aviso inesperado já é falha).

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")
local roblox = require("@lune/roblox")

local PARTS = {
	"TopBar", "CheckpointLine", "DeadlineLine", "AnnounceLine", "WaitingLine", "Countdown",
	"ResultsPanel", "QueueButton", "ScoreboardButton", "ScoreboardPanel", "FallFlash", "FallText",
}

return function()
	local h = Harness.new("5 · interface por fase", { config = Harness.PIER })
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		local bia = w:addPlayer("Bia", 102, { viewport = roblox.Vector2.new(667, 375) })
		w:runFor(1)

		local function text(player, path)
			local g = w:findGui(player, path)
			return g and g.Text
		end
		local function shown(player, path)
			local g = w:findGui(player, path)
			return g ~= nil and w:guiShown(g)
		end

		local missing = {}
		for _, name in PARTS do
			if not w:findGui(ana, "GincanaHud." .. name) then
				table.insert(missing, name)
			end
		end
		h:check(#missing == 0, "todas as partes da tela montadas", table.concat(missing, ", "))
		local hud = w:findGui(ana, "GincanaHud")
		h:check(hud and hud.ResetOnSpawn == false, "ScreenGui não reinicia ao renascer")

		-- Waiting
		h:equal(text(ana, "GincanaHud.TopBar.Text"), "Ninguém na gincana — aperte Entrar", "Waiting: barra do topo")
		h:check(shown(ana, "GincanaHud.QueueButton"), "Waiting: botão da fila visível")
		h:equal(text(ana, "GincanaHud.QueueButton"), "Entrar na gincana", "Waiting: 'Entrar na gincana'")
		h:check(shown(ana, "GincanaHud.ScoreboardButton"), "Waiting: botão Placar visível")
		h:check(not shown(ana, "GincanaHud.Countdown"), "Waiting: contagem escondida")

		-- Tamanhos no celular
		for _, path in { "GincanaHud.QueueButton", "GincanaHud.ScoreboardButton" } do
			local g = w:wrap(w:findGui(bia, path))
			local size, pos = g.AbsoluteSize, g.AbsolutePosition
			h:check(size.Y >= 44, `celular: {path} com altura de toque >= 44`, tostring(size))
			h:check(pos.X >= 0 and pos.Y >= 0 and pos.X + size.X <= 667 and pos.Y + size.Y <= 375, `celular: {path} dentro da tela`, `{pos} {size}`)
		end
		local barSize = w:wrap(w:findGui(bia, "GincanaHud.TopBar")).AbsoluteSize
		h:check(barSize.X >= 240 and barSize.X <= 667, "celular: barra do topo cabe", tostring(barSize))

		-- Intermission (só a Ana entra)
		h:joinQueue(ana)
		h:waitPhase("Intermission", 2)
		w:runFor(0.2)
		local line = text(ana, "GincanaHud.TopBar.Text")
		h:check(string.match(line, "^Próxima rodada em 0:%d%d · Clássica$") ~= nil, "Intermission (na fila): 'Próxima rodada em 0:SS · Clássica'", line)
		local outside = text(bia, "GincanaHud.TopBar.Text")
		h:check(string.match(outside, "^Gincana: próxima rodada em 0:%d%d$") ~= nil, "Intermission (fora): 'Gincana: próxima rodada em …'", outside)
		h:equal(text(ana, "GincanaHud.QueueButton"), "Sair da gincana", "na fila: 'Sair da gincana'")

		-- Placar aberto no lobby fecha ao entrar na corrida
		h:check(w:click(ana, "GincanaHud.ScoreboardButton"), "toque no Placar")
		w:runFor(0.1)
		h:check(shown(ana, "GincanaHud.ScoreboardPanel"), "painel do placar abre")
		h:check(shown(ana, "GincanaHud.ScoreboardPanel.List.Empty"), "placar vazio: 'Ninguém correu ainda.'")

		-- Loading / Countdown
		h:waitPhase("Countdown", 25)
		w:runFor(0.1)
		h:check(not shown(ana, "GincanaHud.ScoreboardPanel"), "placar fecha quando a rodada começa")
		h:check(not shown(ana, "GincanaHud.ScoreboardButton"), "botão Placar some para quem corre")
		h:check(not shown(ana, "GincanaHud.QueueButton"), "botão da fila some para quem corre")
		h:equal(text(ana, "GincanaHud.TopBar.Text"), "Píer · Clássica", "Countdown: mapa e variação no topo")
		local seen = {}
		w:runUntil(function()
			if shown(ana, "GincanaHud.Countdown") then
				seen[text(ana, "GincanaHud.Countdown")] = true
			end
			return w:phase() == "Racing"
		end, 5, "Racing")
		h:check(seen["3"] and seen["2"] and seen["1"], "contagem mostrou 3, 2 e 1")
		h:check(not shown(bia, "GincanaHud.Countdown"), "quem não corre não vê a contagem")
		w:runFor(0.1)
		h:equal(text(ana, "GincanaHud.Countdown"), "VAI!", "'VAI!' na largada")
		h:check(shown(ana, "GincanaHud.Countdown"), "'VAI!' visível")
		h:equal(text(ana, "GincanaHud.CheckpointLine"), "Checkpoint 0/3", "Racing: 'Checkpoint 0/3'")
		w:runFor(1.5)
		h:check(not shown(ana, "GincanaHud.Countdown"), "'VAI!' some depois de 1 s")
		local clock = text(ana, "GincanaHud.TopBar.Text")
		h:check(string.match(clock, "^0:01%.%d$") ~= nil, "relógio da corrida no topo (décimos)", clock)

		h:walkMap(ana, Pier.toCheckpoint1)
		w:runFor(0.3)
		h:equal(text(ana, "GincanaHud.CheckpointLine"), "Checkpoint 1/3", "'Checkpoint 1/3' depois do CP1")

		-- Queda: efeito e texto
		w:teleport(ana, h:mapPoint(6.5, -50, 110))
		w:runFor(0.15)
		h:check(shown(ana, "GincanaHud.FallFlash"), "queda: tela pisca")
		h:check(shown(ana, "GincanaHud.FallText"), "queda: aviso visível")
		h:equal(text(ana, "GincanaHud.FallText"), "Voltando ao checkpoint 1", "queda: 'Voltando ao checkpoint 1'")
		w:runFor(1.2)
		h:check(not shown(ana, "GincanaHud.FallText"), "aviso de queda some")

		-- Chegada e resultado
		h:walkMap(ana, { { 6.5, 3.5, 140 }, { 6.5, 3.5, 189 } })
		h:walkMap(ana, Pier.toCheckpoint3)
		h:walkMap(ana, Pier.toTrampoline)
		h:walkMap(ana, Pier.toFinish)
		h:waitPhase("Results", 3)
		w:runFor(0.2)
		h:equal(text(ana, "GincanaHud.TopBar.Text"), "Resultado — Píer", "Results: 'Resultado — Píer'")
		h:equal(text(ana, "GincanaHud.ResultsPanel.Title"), "Resultado — Píer · Clássica", "título do painel")
		h:check(not shown(ana, "GincanaHud.QueueButton"), "botão da fila escondido atrás do resultado")
		local panel = w:findGui(bia, "GincanaHud.ResultsPanel")
		local size = w:wrap(panel).AbsoluteSize
		h:check(size.X <= 667 and size.Y <= 375, "celular: painel de resultado cabe na tela", tostring(size))
		h:check(w:click(ana, "GincanaHud.ResultsPanel.Close"), "toque em Fechar")
		w:runFor(0.1)
		h:check(not shown(ana, "GincanaHud.ResultsPanel"), "Fechar esconde o resultado")
		h:check(shown(ana, "GincanaHud.QueueButton"), "corredor que fecha o resultado vê o botão da fila (pode sair antes da próxima)")
		h:check(w:click(bia, "GincanaHud.ResultsPanel.Close"), "Bia fecha o resultado")
		w:runFor(0.1)
		h:check(shown(bia, "GincanaHud.QueueButton"), "quem não correu vê o botão da fila depois de fechar")

		-- Placar com a pontuação
		h:check(w:click(bia, "GincanaHud.ScoreboardButton"), "Bia abre o placar")
		w:runFor(0.6)
		local row = w:findGui(bia, "GincanaHud.ScoreboardPanel.List.Row")
		h:check(row and w:guiShown(row) and row.Cell2.Text == "Ana" and row.Cell3.Text == "10 pts" and row.Cell4.Text == "1 vit", "placar: Ana 10 pts 1 vit", row and `{row.Cell2.Text} {row.Cell3.Text} {row.Cell4.Text}`)
		h:check(not shown(bia, "GincanaHud.ScoreboardPanel.List.Empty"), "placar sem o aviso de vazio")

		-- Sair da fila
		h:waitPhase("Intermission", 12)
		w:runFor(0.7)
		h:check(w:click(ana, "GincanaHud.QueueButton"), "toque em Sair da gincana")
		w:runFor(0.3)
		h:equal(w:attr(ana, "Queued"), false, "saiu da fila")
		h:waitPhase("Waiting", 2)
		w:runFor(0.1)
		h:equal(text(ana, "GincanaHud.TopBar.Text"), "Ninguém na gincana — aperte Entrar", "de volta a Waiting")
	end)
	return h:finish(if ok then nil else err)
end
