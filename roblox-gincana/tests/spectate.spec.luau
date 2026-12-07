-- Espectador: escolha circular do alvo.

local Spectate = require("../src/shared/Logic/Spectate")

local tests = {}

tests["lista vazia devolve nil"] = function()
	assert(Spectate.step({}, nil, 1) == nil)
	assert(Spectate.step({}, 5, -1) == nil)
end

tests["sem atual: avanca no primeiro, volta no ultimo"] = function()
	assert(Spectate.step({ 3, 7, 9 }, nil, 1) == 3)
	assert(Spectate.step({ 3, 7, 9 }, nil, -1) == 9)
end

tests["avanca"] = function()
	assert(Spectate.step({ 3, 7, 9 }, 3, 1) == 7)
	assert(Spectate.step({ 3, 7, 9 }, 7, 1) == 9)
end

tests["volta"] = function()
	assert(Spectate.step({ 3, 7, 9 }, 9, -1) == 7)
	assert(Spectate.step({ 3, 7, 9 }, 7, -1) == 3)
end

tests["volta circular"] = function()
	assert(Spectate.step({ 3, 7, 9 }, 9, 1) == 3)
	assert(Spectate.step({ 3, 7, 9 }, 3, -1) == 9)
end

tests["um so alvo: fica nele"] = function()
	assert(Spectate.step({ 4 }, 4, 1) == 4)
	assert(Spectate.step({ 4 }, 4, -1) == 4)
end

tests["alvo sumiu: o mais proximo seguinte"] = function()
	assert(Spectate.step({ 3, 9 }, 7, 1) == 9)
	assert(Spectate.step({ 3, 9 }, 7, 0) == 9)
	assert(Spectate.step({ 3, 7 }, 9, 1) == 3, "da a volta")
	assert(Spectate.step({ 5, 9 }, 1, 1) == 5)
end

tests["alvo sumiu ao voltar: o anterior mais proximo"] = function()
	assert(Spectate.step({ 3, 9 }, 7, -1) == 3)
	assert(Spectate.step({ 5, 9 }, 1, -1) == 9, "da a volta")
end

tests["direcao zero mantem o atual que existe"] = function()
	assert(Spectate.step({ 3, 7, 9 }, 7, 0) == 7)
	assert(Spectate.step({ 3, 7, 9 }, nil, 0) == 3)
end

tests["lista fora de ordem e repetida e tratada"] = function()
	assert(Spectate.step({ 9, 3, 7, 3 }, 3, 1) == 7)
	assert(Spectate.step({ 9, 3, 7, 3 }, 9, 1) == 3)
end

tests["nao altera a lista recebida"] = function()
	local list = { 9, 3, 7 }
	Spectate.step(list, 3, 1)
	assert(list[1] == 9 and list[2] == 3 and list[3] == 7)
end

return tests
