-- Cenário 7: doze corredores. Um morre e outro sai durante o Countdown; dez chegam em
-- tempos diferentes (pontos além do 8º lugar), vagas distintas dentro do StartPad.

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")

local NAMES = { "Ana", "Bia", "Caio", "Davi", "Eva", "Fabi", "Gil", "Hugo", "Iara", "Juca", "Kiko", "Lia" }

return function()
	local h = Harness.new("7 · doze corredores", { config = Harness.PIER })
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local players = {}
		for i, name in NAMES do
			players[i] = w:addPlayer(name, 200 + i)
		end
		w:runFor(1)
		for _, p in players do
			h:joinQueue(p)
		end
		h:waitPhase("Countdown", 30)
		w:runFor(0.1)
		h:equal(w:round("Racers"), 12, "doze corredores na foto")

		local positions = {}
		local inside = true
		for i, p in players do
			local pos = h:rootMapPosition(p)
			positions[i] = pos
			if math.abs(pos.X) > 24 or math.abs(pos.Z) > 14 then
				inside = false
			end
		end
		local minDistance = math.huge
		for i = 1, #positions do
			for j = i + 1, #positions do
				local a, b = positions[i], positions[j]
				minDistance = math.min(minDistance, ((a - b) * h.Vector3.new(1, 0, 1)).Magnitude)
			end
		end
		h:check(inside, "todas as vagas dentro do StartPad")
		h:check(minDistance >= 3, "vagas a pelo menos 3 studs", string.format("%.2f", minDistance))

		-- Kiko morre no Countdown: o personagem novo volta para a vaga, ancorado.
		local kiko = players[11]
		local slot = w:rootOf(kiko).CFrame.Position
		local old = w:unwrap(kiko).Character
		w:setHealth(old:FindFirstChildOfClass("Humanoid"), 0)
		-- Lia sai no Countdown.
		w:removePlayer(players[12])
		w:runFor(0.5)
		h:equal(w:phase(), "Countdown", "saída no Countdown não derruba a rodada")
		h:waitPhase("Racing", 4)
		h:equal(w:round("Racers"), 11, "Racers = 11 depois da saída da Lia")

		-- Dez correm, cada um um pouco mais devagar.
		local walks = {}
		for i = 1, 10 do
			table.insert(walks, { players[i], Pier.fullRoute(), 16 - (i - 1) * 0.5 })
		end
		h:walkTogether(walks, 80)
		w:runUntil(function()
			return w:unwrap(kiko).Character ~= old
		end, 10, "Kiko renascer")
		w:runFor(0.5)
		local back = w:rootOf(kiko)
		h:note(string.format("Kiko renasceu em %s (vaga era %s)", tostring(h:rootMapPosition(kiko)), tostring(h:map().PrimaryPart.CFrame:PointToObjectSpace(slot))))
		local kikoPos = h:rootMapPosition(kiko)
		h:check(math.abs(kikoPos.Z) <= 14, "Kiko (morreu no Countdown) volta à largada", tostring(kikoPos))
		h:check(not back.Anchored, "Kiko não fica preso ancorado depois da largada")
		w:runFor(0.5)
		local places = {}
		for i = 1, 10 do
			places[i] = w:attr(players[i], "Place")
		end
		h:note("colocações: " .. table.concat(places, ","))
		local ordered = true
		for i = 1, 10 do
			if places[i] ~= i then
				ordered = false
			end
		end
		h:check(ordered, "colocações 1..10 na ordem de velocidade")
		h:check(w:phase() == "Racing", "Kiko ainda correndo: a rodada continua")
		h:waitPhase("Results", 45)
		w:runFor(0.2)
		local payload
		for _, r in w.remoteLog do
			if r.remote == "RaceResults" then
				payload = r.args[1]
			end
		end
		local points = {}
		for _, row in payload.rows do
			table.insert(points, tostring(row.points))
		end
		h:note("pontos por linha: " .. table.concat(points, ","))
		h:equal(table.concat(points, ","), "10,8,6,5,4,3,2,1,1,1,0", "pontos 10,8,6,5,4,3,2,1, depois 1, e 0 para quem não chegou")
	end)
	return h:finish(if ok then nil else err)
end
