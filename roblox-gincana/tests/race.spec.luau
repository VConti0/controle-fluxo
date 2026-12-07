local Race = require("../src/shared/Logic/Race")
local DuoRule = require("../src/shared/Logic/DuoRule")

-- Pista reta em Z: StartPad 0, CP1 em 100, CP2 em 200, chegada em 300. Velocidade máxima 60, folga 1 s.
local POINTS = {
	{ x = 0, y = 0, z = 0 },
	{ x = 0, y = 0, z = 100 },
	{ x = 0, y = 0, z = 200 },
	{ x = 0, y = 0, z = 300 },
}

local function newRace(entries: any, variant: any?, extra: any?): any
	local config = {
		entries = entries,
		points = POINTS,
		variant = variant or { duoFinish = "SecondArrives", duoRespawn = "BestOfPair" },
		duoRule = DuoRule,
		maxSpeed = 60,
		lagSeconds = 1,
		startAt = 1000,
		timeLimit = 120,
		graceSeconds = 40,
	}
	if extra then
		for k, v in extra do
			config[k] = v
		end
	end
	return Race.new(config :: any)
end

local tests = {}

tests["solo chega em 1º"] = function()
	local race = newRace({ { userIds = { 1 } } })
	assert(Race.cross(race, 1, 3, 1030) == "accepted")
	assert(Race.placeOf(race, 1) == 1)
	local rows = Race.ranking(race)
	assert(#rows == 1 and rows[1].place == 1 and rows[1].time == 30 and rows[1].finished)
	assert(Race.isOver(race))
end

tests["checkpoints em ordem"] = function()
	local race = newRace({ { userIds = { 1 } } })
	assert(Race.cross(race, 1, 1, 1010) == "accepted")
	assert(Race.memberOf(race, 1).checkpoint == 1)
	assert(Race.cross(race, 1, 2, 1020) == "accepted")
	assert(Race.cross(race, 1, 3, 1030) == "accepted")
	assert(Race.memberOf(race, 1).finished)
end

tests["cruzar ponto já superado é ignorado"] = function()
	local race = newRace({ { userIds = { 1 } } })
	assert(Race.cross(race, 1, 2, 1020) == "accepted")
	assert(Race.cross(race, 1, 1, 1030) == "ignored")
	assert(Race.cross(race, 1, 2, 1031) == "ignored")
	assert(Race.cross(race, 99, 1, 1031) == "ignored")
end

tests["pular checkpoint com tempo plausível é aceito"] = function()
	local race = newRace({ { userIds = { 1 } } })
	-- 200 studs em 5 s: 40 studs/s
	assert(Race.cross(race, 1, 2, 1005) == "accepted")
	assert(Race.memberOf(race, 1).checkpoint == 2)
end

tests["chegada rápida demais é suspeita e depois aceita"] = function()
	local race = newRace({ { userIds = { 1 } } })
	-- 300 studs em 2 s: mínimo é 300/60 - 1 = 4 s
	assert(Race.cross(race, 1, 3, 1002) == "suspect")
	assert(not Race.memberOf(race, 1).finished)
	assert(Race.memberOf(race, 1).checkpoint == 0)
	assert(Race.cross(race, 1, 3, 1004.5) == "accepted")
	assert(Race.memberOf(race, 1).finished)
end

tests["antes da largada ignora"] = function()
	local race = newRace({ { userIds = { 1 } } })
	assert(Race.cross(race, 1, 1, 999) == "ignored")
	assert(Race.memberOf(race, 1).checkpoint == 0)
end

tests["dupla SecondArrives classifica no segundo a chegar"] = function()
	local race = newRace({ { userIds = { 1, 2 } }, { userIds = { 3 } } })
	assert(Race.cross(race, 1, 3, 1030) == "accepted")
	assert(Race.placeOf(race, 1) == 0, "um da dupla não completa a inscrição")
	assert(not Race.isOver(race))
	assert(Race.cross(race, 3, 3, 1040) == "accepted")
	assert(Race.placeOf(race, 3) == 1)
	assert(Race.cross(race, 2, 3, 1050) == "accepted")
	assert(Race.placeOf(race, 1) == 2 and Race.placeOf(race, 2) == 2)
	local rows = Race.ranking(race)
	assert(rows[1].userIds[1] == 3 and rows[2].time == 50)
	assert(Race.isOver(race))
end

tests["dupla FirstArrives classifica no primeiro a chegar"] = function()
	local race = newRace({ { userIds = { 1, 2 } } }, { duoFinish = "FirstArrives", duoRespawn = "Own" })
	assert(Race.cross(race, 1, 3, 1030) == "accepted")
	assert(Race.placeOf(race, 2) == 1)
	assert(Race.ranking(race)[1].time == 30)
end

tests["parceiro que sai completa a inscrição de quem já chegou"] = function()
	local race = newRace({ { userIds = { 1, 2 } } })
	assert(Race.cross(race, 1, 3, 1030) == "accepted")
	assert(Race.placeOf(race, 1) == 0)
	Race.leave(race, 2)
	assert(Race.placeOf(race, 1) == 1)
	assert(Race.isOver(race))
end

tests["applyRespawn dá crédito do checkpoint do parceiro"] = function()
	local race = newRace({ { userIds = { 1, 2 } } })
	assert(Race.cross(race, 2, 2, 1030) == "accepted")
	assert(Race.respawnIndex(race, 1) == 2)
	assert(Race.applyRespawn(race, 1, 1040) == 2)
	local m = Race.memberOf(race, 1)
	assert(m.checkpoint == 2 and m.tRef == 1040 and m.falls == 1)
	-- a validação parte do checkpoint 2: 100 studs em 2 s é plausível
	assert(Race.cross(race, 1, 3, 1042) == "accepted")
end

tests["applyRespawn com regra Own não dá crédito"] = function()
	local race = newRace({ { userIds = { 1, 2 } } }, { duoFinish = "SecondArrives", duoRespawn = "Own" })
	Race.cross(race, 2, 2, 1030)
	assert(Race.applyRespawn(race, 1, 1040) == 0)
	assert(Race.memberOf(race, 1).checkpoint == 0)
end

tests["applyRespawn nunca manda para a chegada sem ter chegado"] = function()
	local race = newRace({ { userIds = { 1, 2 } } })
	Race.cross(race, 2, 3, 1030)
	assert(Race.applyRespawn(race, 1, 1040) == 2)
	assert(not Race.memberOf(race, 1).finished)
end

tests["leave do único corredor encerra a corrida"] = function()
	local race = newRace({ { userIds = { 1 } } })
	assert(not Race.isOver(race))
	Race.leave(race, 1)
	assert(Race.isOver(race))
	assert(Race.cross(race, 1, 1, 1010) == "ignored")
end

tests["deadline é o menor dos dois prazos"] = function()
	local race = newRace({ { userIds = { 1 } }, { userIds = { 2 } } })
	assert(Race.deadline(race) == 1120)
	Race.cross(race, 1, 3, 1030)
	assert(Race.deadline(race) == 1070)
	-- primeira chegada tardia: vale o limite do mapa
	local late = newRace({ { userIds = { 1 } } })
	Race.cross(late, 1, 3, 1100)
	assert(Race.deadline(late) == 1120)
end

tests["ranking: chegados, depois não chegados por checkpoint; quem saiu fica fora"] = function()
	local race = newRace({
		{ userIds = { 1 } },
		{ userIds = { 2 } },
		{ userIds = { 3 } },
		{ userIds = { 4 } },
		{ userIds = { 5 } },
	})
	Race.cross(race, 2, 3, 1040) -- chegou
	Race.cross(race, 3, 1, 1020) -- checkpoint 1 mais cedo
	Race.cross(race, 1, 1, 1030) -- checkpoint 1 depois
	Race.cross(race, 4, 2, 1030) -- checkpoint 2
	Race.leave(race, 5) -- saiu sem chegar
	local rows = Race.ranking(race)
	assert(#rows == 4)
	assert(rows[1].userIds[1] == 2 and rows[1].place == 1)
	assert(rows[2].userIds[1] == 4 and rows[2].place == 0 and rows[2].checkpoint == 2)
	assert(rows[3].userIds[1] == 3 and rows[4].userIds[1] == 1)
end

tests["ranking: empate exato de tempo vale a ordem de detecção"] = function()
	local race = newRace({ { userIds = { 1 } }, { userIds = { 2 } } })
	Race.cross(race, 2, 3, 1030)
	Race.cross(race, 1, 3, 1030)
	local rows = Race.ranking(race)
	assert(rows[1].userIds[1] == 2 and rows[2].userIds[1] == 1)
	assert(Race.placeOf(race, 2) == 1 and Race.placeOf(race, 1) == 2)
end

tests["toRecord: participants, left e time = -1"] = function()
	local race = newRace({ { userIds = { 1 } }, { userIds = { 2 } }, { userIds = { 3, 4 } } })
	Race.cross(race, 1, 3, 1030)
	Race.leave(race, 2)
	local record = Race.toRecord(race, {
		mode = "Gincana",
		variantId = "Classica",
		mapName = "Teste",
		roundId = 7,
		endedAt = 1090,
	})
	assert(record.v == 1 and record.mode == "Gincana" and record.roundId == 7)
	assert(record.startedAt == 1000 and record.endedAt == 1090)
	assert(record.participants == 3 and #record.entries == 3)
	local byFirst = {}
	for _, e in record.entries do
		byFirst[e.userIds[1]] = e
	end
	assert(byFirst[1].place == 1 and byFirst[1].time == 30 and byFirst[1].finished and not byFirst[1].left)
	assert(byFirst[2].left and byFirst[2].time == -1 and byFirst[2].place == 0)
	assert(not byFirst[3].left and byFirst[3].time == -1 and #byFirst[3].userIds == 2)
	assert(#byFirst[1].memberTimes == 1 and byFirst[1].memberTimes[1] == 30)
	assert(#byFirst[2].memberTimes == 1 and byFirst[2].memberTimes[1] == -1)
	assert(#byFirst[3].memberTimes == 2 and byFirst[3].memberTimes[1] == -1 and byFirst[3].memberTimes[2] == -1)
end

tests["memberTimes: dupla na ordem de userIds, -1 para quem não chegou"] = function()
	local race = newRace({ { userIds = { 5, 6 } } })
	Race.cross(race, 6, 3, 1020)
	local ranking = Race.ranking(race)
	assert(#ranking[1].memberTimes == 2 and ranking[1].memberTimes[1] == -1 and ranking[1].memberTimes[2] == 20)
	Race.cross(race, 5, 3, 1045)
	local row = Race.ranking(race)[1]
	assert(row.time == 45 and row.memberTimes[1] == 45 and row.memberTimes[2] == 20)
	local record = Race.toRecord(race, { mode = "Gincana", variantId = "Classica", mapName = "T", roundId = 1, endedAt = 1100 })
	assert(record.entries[1].memberTimes[1] == 45 and record.entries[1].memberTimes[2] == 20)
end

tests["counts"] = function()
	local race = newRace({ { userIds = { 1 } }, { userIds = { 2 } }, { userIds = { 3 } } })
	Race.cross(race, 1, 3, 1030)
	Race.leave(race, 2)
	local racers, finished = Race.counts(race)
	assert(racers == 2 and finished == 1)
end

return tests
