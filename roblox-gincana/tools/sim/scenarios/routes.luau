-- Cenário 15: uma corrida inteira em cada um dos 10 mapas, com o código real (Config.FIXED_MAP = o mapa).
-- Um jogador falso anda em linha reta a 16 studs/s (lib/Route) do StartPad ao centro de cada checkpoint, na
-- ordem, e à chegada, com a raiz 3 studs acima do topo de cada peça (de pé sobre ela), sem física: anda no ar
-- por cima dos buracos e a linha sobe junto nos mapas com subida. Confere que o servidor reconhece cada
-- checkpoint na ordem (zonas de 14 studs, anti-trapaça, KillY e caixas Kill), a chegada, o tempo dentro do
-- TimeLimit, a gravidade do mapa, o resultado e a volta ao lobby, sem aviso nem erro. Obstáculo que derruba
-- no caminho não é falha do mapa: o jogador volta a andar do ponto de retorno e, da 3ª tentativa em diante,
-- "pula" (a queda e o trecho pulado vão para as notas).

local Harness = require("../lib/Harness")
local Route = require("../lib/Route")

local MAPS = { "Pier", "Factory", "Volcano", "Glacier", "Temple", "Sky", "Carnival", "Station", "Castle", "Finale" }

local function raceOn(mapName: string): boolean
	local h = Harness.new(`15 · percurso em linha reta: {mapName}`, {
		config = { FIXED_MAP = `"{mapName}"`, INTERMISSION_SECONDS = "2" },
	})
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		w:runFor(1)

		-- Sequência de checkpoints que o servidor grava em Ana (atributo replicado).
		local seen = {}
		table.insert(w.attrHooks, function(raw, attr, value)
			if raw == w:unwrap(ana) and attr == "Checkpoint" and type(value) == "number" and value > 0 and value <= (w:round("CheckpointCount") or 0) then
				table.insert(seen, value)
			end
		end)

		h:joinQueue(ana)
		h:waitPhase("Racing", 15)
		h:equal(w:round("MapName"), mapName, "mapa da rodada")
		local map = h:map()
		local count = w:round("CheckpointCount")
		local limit = map:GetAttribute("TimeLimit")
		local gravity = map:GetAttribute("Gravity") or 196.2
		h:check(math.abs(w.workspaceRaw.Gravity - gravity) < 0.01, `gravidade do mapa aplicada ({gravity})`)

		local targets, start = Route.targets(h)
		h:equal(#targets, count + 1, "metas: checkpoints do RoundState + chegada")
		local length = 0
		local from = start
		local rise = 0
		for _, t in targets do
			length += (t.point - from).Magnitude
			from = t.point
			rise = math.max(rise, t.point.Y - start.Y)
		end

		local outcome = Route.run(h, { { player = ana, to = count + 1 } })[1]
		h:check(outcome.done, "percorreu até a chegada", `parou no checkpoint {outcome.reached}`)
		local falls = outcome.falls
		local jumps = outcome.jumped

		w:runUntil(function()
			return w:attr(ana, "Finished") == true
		end, 3, "Finished")
		local expected = {}
		for i = 1, count do
			table.insert(expected, i)
		end
		-- Uma queda faz o servidor regravar o mesmo checkpoint; a sequência sem repetições tem de ser 1..N.
		local distinct = {}
		for _, v in seen do
			if distinct[#distinct] ~= v then
				table.insert(distinct, v)
			end
		end
		h:equal(table.concat(distinct, ","), table.concat(expected, ","), `servidor reconheceu os {count} checkpoints na ordem`)
		h:equal(w:attr(ana, "Finished"), true, "servidor reconheceu a chegada")
		local finishTime = w:attr(ana, "FinishTime")
		h:check(type(finishTime) == "number" and finishTime > 0 and finishTime <= limit, `tempo dentro do TimeLimit`, `{finishTime} s de {limit} s`)
		h:note(string.format(
			"%s: %d checkpoints, linha reta de %.0f studs, subida máxima %.0f studs (KillY %s), chegada em %.2f s (TimeLimit %d s, gravidade %.1f)%s",
			mapName,
			count,
			length,
			rise,
			tostring(map:GetAttribute("KillY")),
			finishTime or -1,
			limit,
			gravity,
			if #falls > 0 then `; quedas no caminho: {table.concat(falls, ", ")}` else "; sem quedas"
		))
		if #jumps > 0 then
			h:note(`  trechos feitos "pulando" ({Route.JUMP_LIFT} studs acima): até {table.concat(jumps, ", ")}`)
		end

		h:waitPhase("Results", 5)
		w:runFor(0.5)
		local payload = nil
		for _, r in w.remoteLog do
			if r.remote == "RaceResults" and r.player == "Ana" then
				payload = r.args[1]
			end
		end
		local row = payload and payload.rows[1]
		h:check(row ~= nil and row.place == 1 and row.userIds[1] == 101 and math.abs(row.time - finishTime) < 1e-6, "resultado: Ana em 1º com o tempo da chegada")
		h:check(payload ~= nil and payload.mapName == mapName and payload.checkpointCount == count, "resultado com o mapa e o número de checkpoints")
		h:waitPhase("Intermission", 15)
		w:runFor(0.3)
		h:equal(w:attr(ana, "InRace"), false, "fora da corrida depois do resultado")
		local lobby = w.workspaceRaw:FindFirstChild("Lobby")
		local spawn = lobby and lobby:FindFirstChild("Spawn")
		local root = w:wrap(w:rootOf(ana))
		h:check(spawn ~= nil and (root.Position - w:wrap(spawn).Position).Magnitude < 20, "de volta ao lobby")
		h:equal(#w.workspaceRaw.Arena:GetChildren(), 0, "mapa descarregado")
		h:check(math.abs(w.workspaceRaw.Gravity - 196.2) < 0.01, "gravidade padrão de volta")
		w:removePlayer(ana)
		w:runFor(0.5)
	end)
	return h:finish(if ok then nil else err)
end

return function()
	local allOk = true
	for _, name in MAPS do
		if not raceOn(name) then
			allOk = false
		end
	end
	return allOk
end
