--!strict
-- Votação do intervalo: sorteio das opções (mapa + variação) e contagem dos votos. Módulo puro:
-- o sorteio entra por parâmetro (`rng(min, max)` devolve inteiro entre min e max, como na Etapa 1).

export type MapEntry = { name: string, order: number }
export type Weight = { id: string, weight: number }
export type Option = { mapName: string, variantId: string }

type Rng = (min: number, max: number) -> number

local Vote = {}

-- Resolução do sorteio ponderado: o rng devolve de 1 a SCALE e a posição vira fração do peso total.
local SCALE = 1000000

local function isPositive(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

-- Lista de pesos ordenada por id (o sorteio fica reprodutível). Ignora id desconhecido e peso inválido.
function Vote.weightList(weights: { [string]: number }, known: { [string]: boolean }): { Weight }
	local list: { Weight } = {}
	for id, weight in weights do
		if type(id) == "string" and known[id] == true and isPositive(weight) then
			table.insert(list, { id = id, weight = weight })
		end
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

-- Variação sorteada pelos pesos; lista vazia devolve `fallback`.
function Vote.pickVariant(weights: { Weight }, fallback: string, rng: Rng): string
	local total = 0
	for _, entry in weights do
		total += entry.weight
	end
	if #weights == 0 or total <= 0 then
		return fallback
	end
	local threshold = rng(1, SCALE) / SCALE * total
	local cumulative = 0
	for _, entry in weights do
		cumulative += entry.weight
		if threshold <= cumulative then
			return entry.id
		end
	end
	return weights[#weights].id
end

-- Até `n` opções com mapas diferentes, cada uma com a sua variação. `Order 0` nunca entra. O último mapa
-- jogado só sai da lista se, sem ele, ainda sobrarem `n` mapas ou mais.
function Vote.pickOptions(
	maps: { MapEntry },
	last: string?,
	n: number,
	weights: { Weight },
	fallbackVariant: string,
	rng: Rng
): { Option }
	local seen: { [string]: boolean } = {}
	local pool: { string } = {}
	for _, map in maps do
		if map.order >= 1 and not seen[map.name] then
			seen[map.name] = true
			table.insert(pool, map.name)
		end
	end
	table.sort(pool)
	if last ~= nil and seen[last] and #pool - 1 >= n then
		table.remove(pool, table.find(pool, last))
	end
	-- Fisher-Yates
	for i = #pool, 2, -1 do
		local j = rng(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end
	local options: { Option } = {}
	for i = 1, math.min(n, #pool) do
		table.insert(options, { mapName = pool[i], variantId = Vote.pickVariant(weights, fallbackVariant, rng) })
	end
	return options
end

-- Votos por opção (índices 1..optionCount); voto fora da faixa ou não inteiro é ignorado.
function Vote.counts(votes: { [number]: number }, optionCount: number): { number }
	local counts: { number } = {}
	for i = 1, optionCount do
		counts[i] = 0
	end
	for _, index in votes do
		if type(index) == "number" and index == math.floor(index) and index >= 1 and index <= optionCount then
			counts[index] += 1
		end
	end
	return counts
end

-- Opção vencedora: mais votos; empate sorteia entre os empatados; zero votos sorteia entre todas.
-- 0 se não há opções.
function Vote.tally(votes: { [number]: number }, optionCount: number, rng: Rng): number
	if optionCount < 1 then
		return 0
	end
	local counts = Vote.counts(votes, optionCount)
	local best = 0
	for _, count in counts do
		best = math.max(best, count)
	end
	local tied: { number } = {}
	for index, count in counts do
		if count == best then
			table.insert(tied, index)
		end
	end
	if #tied == 1 then
		return tied[1]
	end
	return tied[rng(1, #tied)]
end

return Vote
