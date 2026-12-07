local DuoRule = require("../src/shared/Logic/DuoRule")

local function m(finished: boolean, time: number, left: boolean?)
	return { finished = finished, finishTime = time, left = left or false }
end

local tests = {}

tests["SecondArrives: nenhum chegou"] = function()
	assert(DuoRule.finish.SecondArrives({ m(false, -1), m(false, -1) }) == nil)
end

tests["SecondArrives: só um chegou"] = function()
	assert(DuoRule.finish.SecondArrives({ m(true, 50), m(false, -1) }) == nil)
end

tests["SecondArrives: os dois chegaram, vale o maior tempo"] = function()
	assert(DuoRule.finish.SecondArrives({ m(true, 50), m(true, 70) }) == 70)
	assert(DuoRule.finish.SecondArrives({ m(true, 80), m(true, 70) }) == 80)
end

tests["SecondArrives: parceiro saiu, vale quem ficou"] = function()
	assert(DuoRule.finish.SecondArrives({ m(true, 50), m(false, -1, true) }) == 50)
	assert(DuoRule.finish.SecondArrives({ m(false, -1), m(false, -1, true) }) == nil)
	assert(DuoRule.finish.SecondArrives({ m(false, -1, true), m(false, -1, true) }) == nil)
end

tests["SecondArrives: solo"] = function()
	assert(DuoRule.finish.SecondArrives({ m(true, 42) }) == 42)
	assert(DuoRule.finish.SecondArrives({ m(false, -1) }) == nil)
end

tests["FirstArrives: menor tempo dos que chegaram"] = function()
	assert(DuoRule.finish.FirstArrives({ m(false, -1), m(false, -1) }) == nil)
	assert(DuoRule.finish.FirstArrives({ m(true, 70), m(false, -1) }) == 70)
	assert(DuoRule.finish.FirstArrives({ m(true, 70), m(true, 50) }) == 50)
end

tests["BestOfPair: parceiro à frente, atrás e que saiu"] = function()
	assert(DuoRule.respawn.BestOfPair(2, { 4 }) == 4)
	assert(DuoRule.respawn.BestOfPair(3, { 1 }) == 3)
	-- quem saiu não é passado em `partners`
	assert(DuoRule.respawn.BestOfPair(3, {}) == 3)
	assert(DuoRule.respawn.BestOfPair(0, { 2, 5 }) == 5)
end

tests["Own: sempre o próprio"] = function()
	assert(DuoRule.respawn.Own(2, { 4 }) == 2)
	assert(DuoRule.respawn.Own(2, {}) == 2)
end

return tests
