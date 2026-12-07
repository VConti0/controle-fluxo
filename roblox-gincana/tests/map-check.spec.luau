local MapCheck = require("../src/shared/Logic/MapCheck")

local tests = {}

local function summary(override: { [string]: any }?): any
	local base: any = {
		name = "Pier",
		isModel = true,
		hasPrimary = true,
		finishCount = 1,
		checkpointIndexes = { 1, 2, 3 },
		timeLimit = 120,
		killY = -80,
		order = 1,
		gravity = nil,
	}
	if override then
		for key, value in override do
			base[key] = value
		end
	end
	return base
end

local function invalid(override: { [string]: any }): { string }
	local ok, problems = MapCheck.check(summary(override))
	assert(not ok and #problems >= 1)
	return problems
end

tests["resumo válido"] = function()
	local ok, problems = MapCheck.check(summary())
	assert(ok and #problems == 0)
	assert((MapCheck.check(summary({ order = 0 }))))
	assert((MapCheck.check(summary({ order = 10, gravity = 80 }))))
end

tests["sem PrimaryPart"] = function()
	invalid({ hasPrimary = false })
end

tests["não é um modelo"] = function()
	invalid({ isModel = false })
end

tests["0 ou 2 Finish"] = function()
	invalid({ finishCount = 0 })
	invalid({ finishCount = 2 })
end

tests["checkpoints: nenhum, com buraco, repetidos, fora de ordem aceita"] = function()
	invalid({ checkpointIndexes = {} })
	invalid({ checkpointIndexes = { 1, 3 } })
	invalid({ checkpointIndexes = { 1, 2, 2 } })
	invalid({ checkpointIndexes = { 2, 3, 4 } })
	assert((MapCheck.check(summary({ checkpointIndexes = { 3, 1, 2 } }))))
end

tests["Order fora de 0..10 ou ausente"] = function()
	invalid({ order = 11 })
	invalid({ order = -1 })
	invalid({ order = "1" })
	invalid({ order = 0 / 0 })
end

tests["Gravity <= 0 ou não numérica"] = function()
	invalid({ gravity = 0 })
	invalid({ gravity = -5 })
	invalid({ gravity = "baixa" })
end

tests["timeLimit: dentro, fora, não numérico, 0, 5000"] = function()
	assert(MapCheck.timeLimit(120, 30, 900, 120) == 120)
	assert(MapCheck.timeLimit(0, 30, 900, 120) == 30)
	assert(MapCheck.timeLimit(5000, 30, 900, 120) == 900)
	assert(MapCheck.timeLimit("rápido", 30, 900, 120) == 120)
	assert(MapCheck.timeLimit(nil, 30, 900, 120) == 120)
	assert(MapCheck.timeLimit(0 / 0, 30, 900, 120) == 120)
	assert(MapCheck.timeLimit(math.huge, 30, 900, 120) == 120)
end

tests["TimeLimit ruim não invalida o mapa (o carregador limita)"] = function()
	assert((MapCheck.check(summary({ timeLimit = "x", killY = nil }))))
end

return tests
