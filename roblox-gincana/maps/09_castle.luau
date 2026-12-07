-- Mapa 9: Castelo (docs/equipe1-mapas.md, seção 3). Um corredor de 5 machados (pêndulos) em onda,
-- com fases 0,2 de diferença, e um salão de aríetes que empurram de lados alternados. Entre eles,
-- grades que descem, alçapões e uma torre que sobe e desce.

local roblox = require("@lune/roblox")
local maplib = require("../tools/maplib")

local Vector3 = roblox.Vector3

return function(): any
	local m = maplib.new({
		name = "Castle",
		displayName = "Castelo",
		order = 9,
		timeLimit = 270,
		difficulty = 4,
		killY = -40,
		theme = maplib.themes.Castle,
		width = 32,
		posts = true,
	})

	-- T0 Largada (z -14..14)
	m:startPad({ width = 48, depth = 28 })

	-- T1 Ponte levadiça (14..38)
	m:floor({ length = 24, width = 48 })

	-- T2 Grades (38..82): três prensas.
	local gates = m:floor({ length = 44 })
	for i, x in { -11, 0, 11 } do
		m:press({
			at = gates:at(14, x),
			size = Vector3.new(10, 8, 10),
			drop = 8,
			period = 2.5,
			phase = ({ 0, 0.33, 0.66 })[i],
		})
	end

	-- T3 Alçapões (82..104)
	m:vanishingTiles({ rows = 2, cols = 3, tile = 9, gapZ = 2, gapX = 2, period = 4, slots = 2, onFraction = 0.65 })

	-- T4 CP1 (106..118)
	m:gap(2)
	m:checkpoint({ length = 12 })

	-- T5 Corredor dos machados (118..206): cinco pêndulos em onda.
	local axes = m:floor({ length = 88 })
	for i, dz in { 20, 32, 44, 56, 68 } do
		m:pendulum({ at = axes:at(dz), length = 14, angle = 50, period = 2.5, phase = ({ 0, 0.2, 0.4, 0.6, 0.8 })[i] })
	end

	-- T6 CP2 (209..221)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T7 Salão dos aríetes (221..273): quatro paredes de lados alternados.
	local hall = m:floor({ length = 52 })
	for i, dz in { 11, 23, 35, 47 } do
		m:pushWall({
			at = hall:at(dz),
			side = ({ -1, 1, -1, 1 })[i],
			size = Vector3.new(4, 6, 8),
			reach = 18,
			outSpeed = 22,
			backSpeed = 6,
			wait = 1.5,
			holdOut = 0.5,
			phase = ({ 0, 0.25, 0.5, 0.75 })[i],
		})
	end

	-- T8 Alçapões 2 (273..306)
	m:vanishingTiles({ rows = 3, cols = 3, tile = 9, gapZ = 2, gapX = 2, period = 4.5, slots = 3, onFraction = 0.5 })

	-- T9 CP3 (308..320)
	m:gap(2)
	m:checkpoint({ length = 12 })

	-- T10 Escada da torre (320..340). A caixa de colisão da rampa inclinada, no validador, passa
	-- 0,12 da ponta e invadiria a área do checkpoint: 0,15 de folga na ponta baixa e a rampa 0,15
	-- mais curta mantêm os z da tabela.
	m:gap(0.15)
	m:ramp({ length = 19.85, rise = 5 })

	-- T11 Grades da torre (340..384)
	local tower = m:floor({ length = 44 })
	for _, x in { -11, 0, 11 } do
		m:press({ at = tower:at(22, x), size = Vector3.new(10, 8, 10), period = 2.5 })
	end

	-- T12 Descida (384..404): a mesma folga de 0,15, agora antes do checkpoint.
	m:ramp({ length = 19.85, rise = -5 })
	m:gap(0.15)

	-- T13 CP4 (404..416)
	m:checkpoint({ length = 12 })

	-- T14 Ameias (419..443)
	m:gap(3)
	m:beams({ count = 4, beamWidth = 3, length = 24, spacing = 8 })

	-- T15 Ponte dos machados (446..502)
	m:gap(3)
	local bridge = m:floor({ length = 56 })
	for i, dz in { 14, 26, 38 } do
		m:pendulum({ at = bridge:at(dz), length = 14, angle = 55, period = 2.5, phase = ({ 0, 0.33, 0.66 })[i] })
	end

	-- T16 CP5 (505..517)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T17 Sala do trono (517..550)
	m:vanishingTiles({ rows = 3, cols = 3, tile = 9, period = 4, slots = 3, onFraction = 0.5 })

	-- T18 Chegada (552..568)
	m:gap(2)
	m:finish({ length = 16 })

	return m:build()
end
