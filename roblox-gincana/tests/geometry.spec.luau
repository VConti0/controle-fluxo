local Geometry = require("../src/shared/Logic/Geometry")

local function v(x: number, y: number, z: number)
	return { x = x, y = y, z = z }
end

local HALF = v(2, 2, 2)
local tests = {}

tests["atravessa a caixa e devolve a fração certa"] = function()
	local frac = Geometry.segmentHitsBox(v(-6, 0, 0), v(6, 0, 0), HALF)
	assert(frac ~= nil and math.abs(frac - (4 / 12)) < 1e-9, tostring(frac))
end

tests["segmento que passa fora não toca"] = function()
	assert(Geometry.segmentHitsBox(v(-6, 5, 0), v(6, 5, 0), HALF) == nil)
	assert(Geometry.segmentHitsBox(v(-6, 0, 0), v(-3, 0, 0), HALF) == nil)
end

tests["começa dentro devolve 0"] = function()
	assert(Geometry.segmentHitsBox(v(0, 0, 0), v(10, 0, 0), HALF) == 0)
	assert(Geometry.segmentHitsBox(v(1, 1, 1), v(1, 1, 1), HALF) == 0)
end

tests["rente à face conta como toque"] = function()
	local frac = Geometry.segmentHitsBox(v(2, -5, 0), v(2, 5, 0), HALF)
	assert(frac ~= nil and math.abs(frac - 0.3) < 1e-9, tostring(frac))
	assert(Geometry.segmentHitsBox(v(2.001, -5, 0), v(2.001, 5, 0), HALF) == nil)
end

tests["termina dentro e passa na diagonal"] = function()
	local frac = Geometry.segmentHitsBox(v(-4, 0, 0), v(0, 0, 0), HALF)
	assert(frac ~= nil and math.abs(frac - 0.5) < 1e-9)
	assert(Geometry.segmentHitsBox(v(-3, -3, 0), v(3, 3, 0), HALF) ~= nil)
	-- diagonal que erra o canto
	assert(Geometry.segmentHitsBox(v(-6, 0, 0), v(0, 6, 0), HALF) == nil)
end

tests["distance"] = function()
	assert(Geometry.distance(v(0, 0, 0), v(3, 4, 0)) == 5)
	assert(Geometry.distance(v(1, 2, 3), v(1, 2, 3)) == 0)
end

return tests
