--!strict
-- Pontos por colocação e ordem do placar.

export type BoardRow = { name: string, points: number, wins: number }

local Scoring = {}

-- place 0 (não chegou) não pontua. Depois da última posição da tabela, quem chegou ganha `anyFinish`.
function Scoring.pointsForPlace(place: number, byPlace: { number }, anyFinish: number): number
	if place < 1 then
		return 0
	end
	return byPlace[place] or anyFinish
end

-- Pontos ↓, vitórias ↓, nome ↑ (sem diferenciar maiúsculas). Devolve uma lista nova; não altera a original.
function Scoring.sortBoard<T>(rows: { T & BoardRow }): { T & BoardRow }
	local sorted = table.clone(rows)
	table.sort(sorted, function(a, b)
		if a.points ~= b.points then
			return a.points > b.points
		end
		if a.wins ~= b.wins then
			return a.wins > b.wins
		end
		local an, bn = string.lower(a.name), string.lower(b.name)
		if an ~= bn then
			return an < bn
		end
		return a.name < b.name
	end)
	return sorted
end

return Scoring
