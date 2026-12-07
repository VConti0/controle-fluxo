-- Cenário 11: variação Empurra com uma dupla e um solo. Grupos de colisão (RacersSolid), a dupla formada no
-- lobby entra na corrida (PartnerUserId escrito pelo RoundService), regra de chegada SecondArrives (quem
-- chega primeiro fica com Place 0 até o parceiro chegar), retorno BestOfPair (quem cai volta ao checkpoint do
-- parceiro), linha única da dupla no resultado com memberTimes, e a dupla continua para a rodada seguinte.

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")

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

local function concat(...)
	local out = {}
	for _, part in { ... } do
		for _, p in part do
			table.insert(out, p)
		end
	end
	return out
end

return function()
	local h = Harness.new("11 · Empurra, dupla e solo", {
		config = { FIXED_MAP = '"Pier"', DEFAULT_VARIANT = '"Empurra"' },
	})
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		local bia = w:addPlayer("Bia", 102)
		local caio = w:addPlayer("Caio", 103)
		w:runFor(1)
		h:fire(ana, "DuoRequest", { action = "invite", userId = 102 })
		h:fire(bia, "DuoRequest", { action = "accept", userId = 101 })
		h:equal(w:attr(ana, "DuoPartnerId"), 102, "dupla formada no lobby")
		h:joinQueue(ana)
		h:joinQueue(bia)
		h:joinQueue(caio)
		h:waitPhase("Intermission", 3)
		h:equal(w:round("VariantId"), "Empurra", "sem votação, a variação é a padrão da Config (Empurra)")
		h:waitPhase("Countdown", 30)
		h:equal(w:round("PlayersCollide"), true, "PlayersCollide ligado")
		h:equal(w:round("DuosAllowed"), true, "DuosAllowed ligado")
		h:equal(w:round("VariantName"), "Empurra", "nome da variação")
		for _, p in { ana, bia, caio } do
			h:equal(groupsOf(w, p), "RacersSolid", `{w:unwrap(p).Name} em RacersSolid`)
		end
		local solidSolid, solidGhost, solidDefault = w:runAs(nil, function()
			local physics = w.game:GetService("PhysicsService")
			return physics:CollisionGroupsAreCollidable("RacersSolid", "RacersSolid"),
				physics:CollisionGroupsAreCollidable("RacersSolid", "PlayersGhost"),
				physics:CollisionGroupsAreCollidable("RacersSolid", "Default")
		end)
		h:equal(solidSolid, true, "RacersSolid colide consigo mesmo")
		h:equal(solidGhost, false, "RacersSolid não colide com PlayersGhost")
		h:equal(solidDefault, true, "RacersSolid colide com Default (pista)")
		h:equal(w:attr(ana, "PartnerUserId"), 102, "PartnerUserId da Ana = Bia (parceiro desta corrida)")
		h:equal(w:attr(bia, "PartnerUserId"), 101, "PartnerUserId da Bia = Ana")
		h:equal(w:attr(caio, "PartnerUserId"), 0, "Caio corre solo")
		h:equal(w:round("Racers"), 3, "3 corredores, 2 inscrições")
		local a, b, c = h:rootMapPosition(ana), h:rootMapPosition(bia), h:rootMapPosition(caio)
		h:check((a - b).Magnitude >= 3.9 and (a - c).Magnitude >= 3.9 and (b - c).Magnitude >= 3.9, "vagas a 4 studs ou mais (colisão ligada)")

		h:waitPhase("Racing", 5)
		-- Caio caminha a rota inteira em paralelo.
		local caioPoints = {}
		for i, p in Pier.fullRoute() do
			caioPoints[i] = h:mapPoint(p[1], p[2], p[3])
		end
		w:walk(caio, caioPoints, 15)

		h:equal(h:walkMap(ana, concat(Pier.toCheckpoint1, Pier.toCheckpoint2)), "arrived", "Ana até o CP2")
		w:runFor(0.4)
		h:equal(w:attr(ana, "Checkpoint"), 2, "Ana no CP2")
		h:equal(w:attr(bia, "Checkpoint"), 0, "Bia ainda na largada")
		h:equal(w:attr(bia, "RespawnIndex"), 2, "RespawnIndex da Bia = melhor da dupla (2)")
		w:pressReset(bia)
		w:runFor(0.6)
		local biaPos = h:rootMapPosition(bia)
		h:check(biaPos.Z > 140, "Bia caiu e voltou ao checkpoint 2 da Ana (BestOfPair)", tostring(biaPos))
		h:equal(w:attr(bia, "Falls"), 1, "queda da Bia contada")
		h:equal(w:attr(ana, "Falls"), 0, "a da Ana não")

		local rest = concat(Pier.toCheckpoint3, Pier.toTrampoline, Pier.toFinish)
		h:equal(h:walkMap(ana, rest), "arrived", "Ana até a chegada")
		w:runUntil(function()
			return w:attr(ana, "Finished") == true
		end, 2, "Ana Finished")
		h:equal(w:attr(ana, "Place"), 0, "Ana chegou, mas a dupla não: Place 0")
		h:check(w:attr(ana, "FinishTime") > 0, "tempo da Ana registrado", tostring(w:attr(ana, "FinishTime")))
		h:equal(w:attr(bia, "Finished"), false, "Bia ainda não")
		h:equal(w:phase(), "Racing", "a corrida segue")

		h:equal(h:walkMap(bia, rest), "arrived", "Bia até a chegada")
		w:runUntil(function()
			return w:attr(bia, "Finished") == true
		end, 2, "Bia Finished")
		w:runFor(0.3)
		h:equal(w:attr(ana, "Place"), w:attr(bia, "Place"), "a dupla tem a mesma colocação")
		h:check(w:attr(bia, "Place") >= 1, "com colocação", tostring(w:attr(bia, "Place")))

		h:waitPhase("Results", 40)
		w:runFor(0.3)
		local payload
		for _, r in w.remoteLog do
			if r.remote == "RaceResults" and r.player == "Ana" then
				payload = r.args[1]
			end
		end
		h:check(payload ~= nil, "resultado enviado")
		h:equal(#payload.rows, 2, "duas linhas: a dupla e o Caio")
		local duoRow
		for _, row in payload.rows do
			if #row.userIds == 2 then
				duoRow = row
			end
		end
		h:check(duoRow ~= nil, "uma linha para a dupla")
		h:equal(duoRow.userIds[1] .. "," .. duoRow.userIds[2], "101,102", "userIds da dupla na ordem da inscrição")
		h:check(#duoRow.memberTimes == 2 and duoRow.memberTimes[1] > 0 and duoRow.memberTimes[2] > 0, "memberTimes com os dois tempos")
		h:check(math.abs(duoRow.time - math.max(duoRow.memberTimes[1], duoRow.memberTimes[2])) < 0.001, "tempo da dupla = o do último a chegar")
		h:check(duoRow.memberTimes[1] < duoRow.memberTimes[2], "Ana (1º membro) chegou antes da Bia")
		for _, row in payload.rows do
			if #row.userIds == 1 then
				h:check(#row.memberTimes == 1 and row.memberTimes[1] == row.time, "solo: memberTimes = {time}")
			end
		end

		h:waitPhase("Intermission", 12)
		w:runFor(0.3)
		h:equal(w:attr(ana, "PartnerUserId"), 0, "depois da rodada PartnerUserId volta a 0")
		h:equal(w:attr(ana, "DuoPartnerId"), 102, "mas a dupla do lobby continua")
		h:equal(groupsOf(w, ana), "PlayersGhost", "Ana de volta a PlayersGhost")
		h:waitPhase("Loading", 25)
		w:runFor(0.2)
		h:equal(w:attr(ana, "PartnerUserId"), 102, "a dupla corre de novo na rodada seguinte")
	end)
	return h:finish(if ok then nil else err)
end
