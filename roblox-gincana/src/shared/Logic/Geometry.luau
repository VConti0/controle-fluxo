--!strict
-- Geometria da detecção de checkpoints, sem depender do Roblox.

export type Vec3 = { x: number, y: number, z: number }

local Geometry = {}

function Geometry.distance(a: Vec3, b: Vec3): number
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Estreita o intervalo [lo, hi] do parâmetro do segmento para uma laje de um eixo.
-- Devolve nil se o segmento nunca está dentro dela.
local function clipAxis(a: number, b: number, half: number, lo: number, hi: number): (number?, number?)
	local d = b - a
	if math.abs(d) < 1e-12 then
		if a < -half or a > half then
			return nil, nil
		end
		return lo, hi
	end
	local t1 = (-half - a) / d
	local t2 = (half - a) / d
	if t1 > t2 then
		t1, t2 = t2, t1
	end
	lo = math.max(lo, t1)
	hi = math.min(hi, t2)
	if lo > hi then
		return nil, nil
	end
	return lo, hi
end

-- Segmento a -> b contra a caixa centrada na origem com meias-medidas `half` (espaço local da caixa).
-- Devolve a fração (0 a 1) do segmento em que ele entra na caixa, ou nil se não toca.
-- Começar dentro devolve 0; encostar na face conta como toque.
function Geometry.segmentHitsBox(a: Vec3, b: Vec3, half: Vec3): number?
	local lo: number?, hi: number? = 0, 1
	lo, hi = clipAxis(a.x, b.x, half.x, lo :: number, hi :: number)
	if lo == nil then
		return nil
	end
	lo, hi = clipAxis(a.y, b.y, half.y, lo, hi :: number)
	if lo == nil then
		return nil
	end
	lo, hi = clipAxis(a.z, b.z, half.z, lo, hi :: number)
	if lo == nil then
		return nil
	end
	return lo
end

return Geometry
