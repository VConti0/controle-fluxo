-- Cenário 8: bordas — quem entra no servidor no meio da corrida, quem sai no Loading antes do
-- MapReady, toques repetidos no botão da fila e no Redefinir.

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")

return function()
	local h = Harness.new("8 · bordas", { config = Harness.PIER })
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		local bia = w:addPlayer("Bia", 102)
		w:runFor(1)

		-- Toques repetidos no botão da fila: cada toque vale (0,6 s entre eles) e o servidor aceita.
		local toggles = 0
		local last = w:attr(ana, "Queued")
		for _ = 1, 12 do
			w:click(ana, "GincanaHud.QueueButton")
			w:runFor(0.25)
			if w:attr(ana, "Queued") ~= last then
				toggles += 1
				last = w:attr(ana, "Queued")
			end
		end
		h:note(`12 toques em 3 s mudaram a fila {toggles} vez(es)`)
		h:check(toggles >= 4 and toggles <= 6, "toques rápidos: o botão segura o ritmo e o servidor aceita", toggles)
		if w:attr(ana, "Queued") ~= true then
			w:runFor(0.7)
			h:joinQueue(ana)
		end
		h:joinQueue(bia)

		-- Bia sai no Loading antes de o cliente dela mandar o MapReady.
		h:waitPhase("Loading", 30)
		w:removePlayer(bia)
		local loading = h:waitPhase("Countdown", 8)
		h:check(loading < 1, "saída no Loading não faz a Ana esperar o prazo de 6 s", string.format("%.2f s", loading))
		h:waitPhase("Racing", 4)

		-- Caio entra no servidor no meio da corrida.
		local caio = w:addPlayer("Caio", 103)
		w:runFor(2)
		local top = w:findGui(caio, "GincanaHud.TopBar.Text")
		h:equal(top and top.Text, "Corrida em andamento", "quem entra no meio vê 'Corrida em andamento'")
		h:equal(w:attr(caio, "InRace"), false, "quem entra no meio não corre")
		h:check(w:findGui(caio, "GincanaHud.QueueButton") and w:guiShown(w:findGui(caio, "GincanaHud.QueueButton")), "e pode entrar na fila")

		-- Redefinir repetido: uma queda por segundo no máximo.
		h:walkMap(ana, Pier.toCheckpoint1)
		w:runFor(1.2)
		local before = w:attr(ana, "Falls")
		for _ = 1, 10 do
			w:pressReset(ana)
			w:runFor(0.1)
		end
		w:runFor(0.5)
		local resets = w:attr(ana, "Falls") - before
		h:check(resets >= 1 and resets <= 2, "10 Redefinir em 1 s contam 1 ou 2 quedas", resets)

		-- Queda depois de chegar (no Results): volta para a chegada.
		h:walkMap(ana, Pier.toCheckpoint2)
		h:walkMap(ana, Pier.toCheckpoint3)
		h:walkMap(ana, Pier.toTrampoline)
		h:walkMap(ana, Pier.toFinish)
		h:waitPhase("Results", 2)
		w:runFor(1.2)
		w:teleport(ana, h:mapPoint(30, -8.5, 300))
		w:runFor(0.5)
		local p = h:rootMapPosition(ana)
		h:check(p.Z >= 395 and p.Z <= 411, "queda na água durante o Results: volta à chegada", tostring(p))
		h:waitPhase("Intermission", 12)
		w:runFor(0.5)
		h:equal(w:attr(caio, "Raced"), false, "Caio não correu")
	end)
	return h:finish(if ok then nil else err)
end
