local PlayerData = require("../src/shared/Logic/PlayerData")

local tests = {}

local function record(variantId: string, mapName: string, entries: any): any
	return { variantId = variantId, mapName = mapName, entries = entries }
end

local function solo(userId: number, time: number): any
	return { userIds = { userId }, time = time, finished = time > 0, left = false, memberTimes = { time } }
end

tests["migrate: nil, texto e número viram vazio gravável"] = function()
	for _, raw in { "lixo", 12, true } do
		local data, canWrite = PlayerData.migrate(raw)
		assert(canWrite and data.v == 1 and next(data.variants) == nil)
	end
	local data, canWrite = PlayerData.migrate(nil)
	assert(canWrite and data.v == 1 and next(data.variants) == nil)
	data, canWrite = PlayerData.migrate({ variants = {} }) -- sem versão
	assert(canWrite and next(data.variants) == nil)
end

tests["migrate: v=1 válido preserva os dados"] = function()
	local raw = { v = 1, variants = { Classica = { best = { Pier = 61.5, Castle = 90 }, rounds = 5, finishes = 3 } } }
	local data, canWrite = PlayerData.migrate(raw)
	assert(canWrite and data.v == 1)
	local c = data.variants.Classica
	assert(c.best.Pier == 61.5 and c.best.Castle == 90 and c.rounds == 5 and c.finishes == 3)
	assert(PlayerData.bestFor(data, "Classica", "Pier") == 61.5)
end

tests["migrate: v=1 com lixo descarta só o lixo"] = function()
	local raw = {
		v = 1,
		variants = {
			Classica = {
				best = { Pier = 61.5, A = "x", B = -3, C = 0, D = 0 / 0, E = math.huge, [5] = 10 },
				rounds = -2,
				finishes = "muitos",
			},
			Ruim = "texto",
			[7] = { best = {} },
		},
	}
	local data, canWrite = PlayerData.migrate(raw)
	assert(canWrite)
	local c = data.variants.Classica
	assert(c.best.Pier == 61.5)
	assert(c.best.A == nil and c.best.B == nil and c.best.C == nil and c.best.D == nil and c.best.E == nil)
	assert(c.rounds == 0 and c.finishes == 0)
	assert(data.variants.Ruim == nil and data.variants[7] == nil)
end

tests["migrate: v=2 é lido saneado e somente leitura"] = function()
	local raw = { v = 2, variants = { Classica = { best = { Pier = 50 }, rounds = 1, finishes = 1 } }, extra = 1 }
	local data, canWrite = PlayerData.migrate(raw)
	assert(not canWrite)
	assert(data.v == 2 and PlayerData.bestFor(data, "Classica", "Pier") == 50)
end

tests["applyRecord: primeiro tempo é recorde, sem anterior"] = function()
	local data, pending = PlayerData.empty(), PlayerData.empty()
	local result = PlayerData.applyRecord(data, pending, record("Classica", "Pier", { solo(1, 70) }), 1, 5)
	assert(result and result.time == 70 and result.previous == nil and result.mapName == "Pier")
	assert(result.variantId == "Classica")
	assert(PlayerData.bestFor(data, "Classica", "Pier") == 70)
	assert(PlayerData.bestFor(pending, "Classica", "Pier") == 70)
	assert(data.variants.Classica.rounds == 1 and data.variants.Classica.finishes == 1)
	assert(pending.variants.Classica.rounds == 1 and pending.variants.Classica.finishes == 1)
end

tests["applyRecord: melhora e não melhora"] = function()
	local data, pending = PlayerData.empty(), PlayerData.empty()
	PlayerData.applyRecord(data, pending, record("Classica", "Pier", { solo(1, 70) }), 1, 5)
	local better = PlayerData.applyRecord(data, pending, record("Classica", "Pier", { solo(1, 65.5) }), 1, 5)
	assert(better and better.time == 65.5 and better.previous == 70)
	local worse = PlayerData.applyRecord(data, pending, record("Classica", "Pier", { solo(1, 80) }), 1, 5)
	assert(worse == nil)
	local equal = PlayerData.applyRecord(data, pending, record("Classica", "Pier", { solo(1, 65.5) }), 1, 5)
	assert(equal == nil)
	assert(PlayerData.bestFor(data, "Classica", "Pier") == 65.5)
	assert(PlayerData.bestFor(pending, "Classica", "Pier") == 65.5)
	assert(data.variants.Classica.rounds == 4 and data.variants.Classica.finishes == 4)
end

tests["applyRecord: recorde é por variação e por mapa"] = function()
	local data, pending = PlayerData.empty(), PlayerData.empty()
	PlayerData.applyRecord(data, pending, record("Classica", "Pier", { solo(1, 70) }), 1, 5)
	local other = PlayerData.applyRecord(data, pending, record("Empurra", "Pier", { solo(1, 90) }), 1, 5)
	assert(other and other.previous == nil)
	local map2 = PlayerData.applyRecord(data, pending, record("Classica", "Castle", { solo(1, 95) }), 1, 5)
	assert(map2 and map2.previous == nil)
end

tests["applyRecord: dupla usa o tempo do próprio membro"] = function()
	local entry = { userIds = { 1, 2 }, time = 61, finished = true, left = false, memberTimes = { 58.1, 61 } }
	local d1, p1 = PlayerData.empty(), PlayerData.empty()
	local d2, p2 = PlayerData.empty(), PlayerData.empty()
	local r1 = PlayerData.applyRecord(d1, p1, record("Classica", "Pier", { entry }), 1, 5)
	local r2 = PlayerData.applyRecord(d2, p2, record("Classica", "Pier", { entry }), 2, 5)
	assert(r1 and r1.time == 58.1)
	assert(r2 and r2.time == 61)
end

tests["applyRecord: não chegou só conta rounds"] = function()
	local data, pending = PlayerData.empty(), PlayerData.empty()
	local entry = { userIds = { 1, 2 }, time = -1, finished = false, left = false, memberTimes = { -1, -1 } }
	assert(PlayerData.applyRecord(data, pending, record("Classica", "Pier", { entry }), 1, 5) == nil)
	assert(data.variants.Classica.rounds == 1 and data.variants.Classica.finishes == 0)
	assert(next(data.variants.Classica.best) == nil)
	assert(pending.variants.Classica.rounds == 1)
end

tests["applyRecord: parceiro que não chegou não ganha o tempo da dupla"] = function()
	local entry = { userIds = { 1, 2 }, time = 61, finished = true, left = false, memberTimes = { -1, 61 } }
	local data, pending = PlayerData.empty(), PlayerData.empty()
	assert(PlayerData.applyRecord(data, pending, record("Classica", "Pier", { entry }), 1, 5) == nil)
	assert(data.variants.Classica.finishes == 0)
end

tests["applyRecord: sem memberTimes usa o tempo da inscrição"] = function()
	local entry = { userIds = { 1 }, time = 44, finished = true, left = false }
	local data, pending = PlayerData.empty(), PlayerData.empty()
	local result = PlayerData.applyRecord(data, pending, record("Classica", "Pier", { entry }), 1, 5)
	assert(result and result.time == 44)
end

tests["applyRecord: tempo abaixo do mínimo, entrada left e jogador ausente são ignorados"] = function()
	local data, pending = PlayerData.empty(), PlayerData.empty()
	assert(PlayerData.applyRecord(data, pending, record("Classica", "Pier", { solo(1, 3) }), 1, 5) == nil)
	assert(data.variants.Classica.finishes == 0 and data.variants.Classica.rounds == 1)
	assert(next(data.variants.Classica.best) == nil)

	local gone = { userIds = { 2 }, time = 50, finished = true, left = true, memberTimes = { 50 } }
	local d2, p2 = PlayerData.empty(), PlayerData.empty()
	assert(PlayerData.applyRecord(d2, p2, record("Classica", "Pier", { gone }), 2, 5) == nil)
	assert(next(d2.variants) == nil and PlayerData.isEmpty(d2))
	assert(PlayerData.applyRecord(d2, p2, record("Classica", "Pier", { solo(1, 50) }), 9, 5) == nil)
	assert(PlayerData.isEmpty(p2))
end

tests["merge: mapas diferentes e iguais"] = function()
	local stored: any = { v = 1, variants = { Classica = { best = { Pier = 70, Castle = 100 }, rounds = 4, finishes = 3 } } }
	local pending: any = {
		v = 1,
		variants = {
			Classica = { best = { Pier = 65, Glacier = 80 }, rounds = 2, finishes = 2 },
			Empurra = { best = { Pier = 90 }, rounds = 1, finishes = 1 },
		},
	}
	local merged = PlayerData.merge(stored, pending)
	local c = merged.variants.Classica
	assert(c.best.Pier == 65 and c.best.Castle == 100 and c.best.Glacier == 80)
	assert(c.rounds == 6 and c.finishes == 5)
	assert(merged.variants.Empurra.best.Pier == 90 and merged.v == 1)
	-- não altera as entradas
	assert(stored.variants.Classica.best.Pier == 70 and pending.variants.Classica.rounds == 2)

	local worse: any = { v = 1, variants = { Classica = { best = { Pier = 99 }, rounds = 1, finishes = 1 } } }
	assert(PlayerData.merge(stored, worse).variants.Classica.best.Pier == 70)
end

tests["bestFor"] = function()
	local data = PlayerData.empty()
	assert(PlayerData.bestFor(data, "Classica", "Pier") == nil)
	local d2: any = { v = 1, variants = { Classica = { best = { Pier = 12 }, rounds = 0, finishes = 0 } } }
	assert(PlayerData.bestFor(d2, "Classica", "Pier") == 12)
	assert(PlayerData.bestFor(d2, "Classica", "Castle") == nil)
	assert(PlayerData.bestFor(d2, "Empurra", "Pier") == nil)
end

return tests
