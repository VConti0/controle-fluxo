local StartGrid = require("../src/shared/Logic/StartGrid")

local tests = {}

tests["50 jogadores em 40 x 24: sem repetir, dentro da margem, a 4 studs ou mais"] = function()
	local slots = StartGrid.slots(40, 24, 50, 4, 3, 2)
	assert(#slots == 50)
	for i, a in slots do
		assert(math.abs(a.x) <= 20 - 2 + 1e-9 and math.abs(a.z) <= 12 - 2 + 1e-9, `fora da margem: {a.x},{a.z}`)
		assert(a.dy == 0)
		for j = i + 1, #slots do
			local b = slots[j]
			local d = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
			assert(d >= 4 - 1e-9, `vagas {i} e {j} a {d}`)
		end
	end
end

tests["pad grande: grade centrada"] = function()
	local slots = StartGrid.slots(100, 100, 4, 4, 3, 2)
	local sx, sz = 0, 0
	for _, s in slots do
		sx += s.x
		sz += s.z
	end
	assert(math.abs(sx) < 1e-9 and math.abs(sz) < 1e-9)
end

tests["pad pequeno reduz o espaçamento mas respeita o mínimo"] = function()
	local slots = StartGrid.slots(30, 20, 50, 4, 3, 2)
	assert(#slots == 50)
	local minDist = math.huge
	for i, a in slots do
		assert(a.dy == 0)
		for j = i + 1, #slots do
			local b = slots[j]
			minDist = math.min(minDist, math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2))
		end
	end
	assert(minDist >= 3 - 1e-9 and minDist < 4, tostring(minDist))
end

tests["1 jogador no centro da primeira linha"] = function()
	local slots = StartGrid.slots(40, 24, 1, 4, 3, 2)
	assert(#slots == 1 and slots[1].x == 0 and slots[1].z == 0)
end

tests["primeira linha fica mais perto de +Z"] = function()
	local slots = StartGrid.slots(40, 24, 15, 4, 3, 2)
	assert(slots[1].z > slots[#slots].z)
end

tests["pad pequeno demais repete vagas em camadas mais altas"] = function()
	local slots = StartGrid.slots(10, 10, 20, 4, 3, 2)
	assert(#slots == 20)
	local high = false
	for _, s in slots do
		if s.dy > 0 then
			high = true
		end
	end
	assert(high)
end

return tests
