local Vote = require("../src/shared/Logic/Vote")

local tests = {}

local function maps(n: number): { any }
	local list = {}
	for i = 1, n do
		table.insert(list, { name = `Mapa{i}`, order = i })
	end
	return list
end

-- rng reprodutível simples (congruencial); devolve inteiro em [min, max].
local function seeded(seed: number)
	local state = seed
	return function(min: number, max: number): number
		state = (state * 1103515245 + 12345) % 2147483648
		return min + state % (max - min + 1)
	end
end

local lo = function(min: number, _max: number): number
	return min
end
local hi = function(_min: number, max: number): number
	return max
end

local WEIGHTS = { { id = "Classica", weight = 2 }, { id = "Empurra", weight = 1 } }

tests["weightList: ignora desconhecidos e pesos inválidos, ordena por id"] = function()
	local list = Vote.weightList(
		{ Empurra = 1, Classica = 2, Fantasma = 5, Zero = 0, Negativo = -1 },
		{ Empurra = true, Classica = true, Zero = true, Negativo = true }
	)
	assert(#list == 2, #list)
	assert(list[1].id == "Classica" and list[1].weight == 2)
	assert(list[2].id == "Empurra" and list[2].weight == 1)
	assert(#Vote.weightList({}, { A = true }) == 0)
end

tests["pickVariant: extremos do rng respeitam os pesos"] = function()
	assert(Vote.pickVariant(WEIGHTS, "X", lo) == "Classica")
	assert(Vote.pickVariant(WEIGHTS, "X", hi) == "Empurra")
end

tests["pickVariant: proporção aproximada dos pesos"] = function()
	local rng = seeded(7)
	local counts = { Classica = 0, Empurra = 0 }
	for _ = 1, 3000 do
		local id = Vote.pickVariant(WEIGHTS, "X", rng)
		counts[id] += 1
	end
	assert(counts.Classica > 1800 and counts.Classica < 2200, counts.Classica)
end

tests["pickVariant: lista vazia cai no fallback"] = function()
	assert(Vote.pickVariant({}, "Padrao", lo) == "Padrao")
end

tests["pickOptions: 10 mapas, 3 opções sem repetir e sem o último"] = function()
	local rng = seeded(42)
	for _ = 1, 50 do
		local options = Vote.pickOptions(maps(10), "Mapa4", 3, WEIGHTS, "Classica", rng)
		assert(#options == 3)
		local seen = {}
		for _, option in options do
			assert(option.mapName ~= "Mapa4")
			assert(not seen[option.mapName])
			seen[option.mapName] = true
			assert(option.variantId == "Classica" or option.variantId == "Empurra")
		end
	end
end

tests["pickOptions: regra do último mapa com 3 e com 4 mapas"] = function()
	local three = Vote.pickOptions(maps(3), "Mapa1", 3, WEIGHTS, "Classica", seeded(1))
	assert(#three == 3)
	local names = {}
	for _, option in three do
		names[option.mapName] = true
	end
	assert(names.Mapa1 and names.Mapa2 and names.Mapa3)

	local four = Vote.pickOptions(maps(4), "Mapa1", 3, WEIGHTS, "Classica", seeded(1))
	assert(#four == 3)
	for _, option in four do
		assert(option.mapName ~= "Mapa1")
	end
end

tests["pickOptions: 1 mapa traz 1 opção, mesmo sendo o último"] = function()
	local options = Vote.pickOptions(maps(1), "Mapa1", 3, WEIGHTS, "Classica", seeded(1))
	assert(#options == 1 and options[1].mapName == "Mapa1")
end

tests["pickOptions: Order 0 nunca entra; sem mapas, sem opções"] = function()
	local list = { { name = "Teste", order = 0 }, { name = "A", order = 1 } }
	for seed = 1, 20 do
		local options = Vote.pickOptions(list, nil, 3, WEIGHTS, "Classica", seeded(seed))
		assert(#options == 1 and options[1].mapName == "A")
	end
	assert(#Vote.pickOptions({ { name = "Teste", order = 0 } }, nil, 3, WEIGHTS, "Classica", lo) == 0)
	assert(#Vote.pickOptions({}, nil, 3, WEIGHTS, "Classica", lo) == 0)
end

tests["pickOptions: sem pesos usa a variação padrão"] = function()
	local options = Vote.pickOptions(maps(5), nil, 3, {}, "Classica", seeded(3))
	for _, option in options do
		assert(option.variantId == "Classica")
	end
end

tests["pickOptions: mapa repetido na lista não repete opção"] = function()
	local list = { { name = "A", order = 1 }, { name = "A", order = 1 } }
	assert(#Vote.pickOptions(list, nil, 3, WEIGHTS, "Classica", lo) == 1)
end

tests["tally: maioria vence"] = function()
	assert(Vote.tally({ [1] = 2, [2] = 2, [3] = 1 }, 3, lo) == 2)
end

tests["tally: empate sorteia só entre os empatados"] = function()
	local votes = { [1] = 1, [2] = 3, [3] = 2, [4] = 2, [5] = 3 } -- opção 1: 1, opção 2: 2, opção 3: 2
	assert(Vote.tally(votes, 3, lo) == 2)
	assert(Vote.tally(votes, 3, hi) == 3)
	local rng = seeded(5)
	for _ = 1, 100 do
		local winner = Vote.tally(votes, 3, rng)
		assert(winner == 2 or winner == 3)
	end
end

tests["tally: zero votos sorteia entre todas"] = function()
	assert(Vote.tally({}, 3, lo) == 1)
	assert(Vote.tally({}, 3, hi) == 3)
	assert(Vote.tally({}, 0, lo) == 0)
end

tests["tally: voto fora de 1..optionCount é ignorado"] = function()
	local votes = { [1] = 0, [2] = 4, [3] = -1, [4] = 1.5, [5] = 2 }
	assert(Vote.tally(votes, 3, lo) == 2)
	assert(Vote.tally({ [1] = 9 }, 3, hi) == 3) -- só voto inválido: vira zero votos
end

tests["counts"] = function()
	local counts = Vote.counts({ [1] = 1, [2] = 3, [3] = 3, [4] = 9 }, 3)
	assert(#counts == 3 and counts[1] == 1 and counts[2] == 0 and counts[3] == 2)
	assert(#Vote.counts({}, 0) == 0)
end

return tests
