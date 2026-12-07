local Entries = require("../src/shared/Logic/Entries")

local tests = {}

tests["sem pares todos correm solo"] = function()
	local e = Entries.build({ 1, 2, 3 }, {}, true)
	assert(#e == 3)
	for i, entry in e do
		assert(#entry.userIds == 1 and entry.userIds[1] == i)
	end
end

tests["par presente vira dupla"] = function()
	local e = Entries.build({ 1, 2, 3 }, { [1] = 3, [3] = 1 }, true)
	assert(#e == 2)
	assert(#e[1].userIds == 2 and e[1].userIds[1] == 1 and e[1].userIds[2] == 3)
	assert(#e[2].userIds == 1 and e[2].userIds[1] == 2)
end

tests["par com um ausente corre solo"] = function()
	local e = Entries.build({ 1, 2 }, { [1] = 9, [9] = 1 }, true)
	assert(#e == 2 and #e[1].userIds == 1 and #e[2].userIds == 1)
end

tests["variação sem duplas corre solo"] = function()
	local e = Entries.build({ 1, 2 }, { [1] = 2, [2] = 1 }, false)
	assert(#e == 2 and #e[1].userIds == 1)
end

tests["jogador repetido na lista entra uma vez"] = function()
	local e = Entries.build({ 1, 1, 2 }, {}, true)
	assert(#e == 2)
end

return tests
