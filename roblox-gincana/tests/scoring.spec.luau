local Scoring = require("../src/shared/Logic/Scoring")

local BY_PLACE = { 10, 8, 6, 5, 4, 3, 2, 1 }
local tests = {}

tests["1º ao 8º seguem a tabela"] = function()
	for place, expected in BY_PLACE do
		assert(Scoring.pointsForPlace(place, BY_PLACE, 1) == expected, `place {place}`)
	end
end

tests["9º em diante ganha o ponto de chegada"] = function()
	assert(Scoring.pointsForPlace(9, BY_PLACE, 1) == 1)
	assert(Scoring.pointsForPlace(50, BY_PLACE, 2) == 2)
end

tests["place 0 não pontua"] = function()
	assert(Scoring.pointsForPlace(0, BY_PLACE, 1) == 0)
end

tests["sortBoard: pontos, vitórias, nome"] = function()
	local rows = {
		{ name = "Zeca", points = 10, wins = 1 },
		{ name = "ana", points = 10, wins = 1 },
		{ name = "Bia", points = 10, wins = 2 },
		{ name = "Caio", points = 12, wins = 0 },
		{ name = "Davi", points = 3, wins = 0 },
	}
	local sorted = Scoring.sortBoard(rows)
	local names = {}
	for _, r in sorted do
		table.insert(names, r.name)
	end
	assert(table.concat(names, ",") == "Caio,Bia,ana,Zeca,Davi", table.concat(names, ","))
	assert(rows[1].name == "Zeca", "não pode alterar a lista original")
end

return tests
