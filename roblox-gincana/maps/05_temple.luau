-- Mapa 5: Templo (docs/equipe1-mapas.md, seção 3). Escadas de troncos rolantes: sobe-se ao terraço
-- por trampolim e desce-se por rampa.

local roblox = require("@lune/roblox")
local maplib = require("../tools/maplib")

local Vector3 = roblox.Vector3

return function(): any
	local m = maplib.new({
		name = "Temple",
		displayName = "Templo",
		order = 5,
		timeLimit = 240,
		difficulty = 3,
		killY = -40,
		theme = maplib.themes.Temple,
		width = 32,
		posts = true,
	})

	-- T0 Largada (z -14..14)
	m:startPad({ width = 48, depth = 28 })

	-- T1 Escadaria (14..38)
	m:floor({ length = 24, width = 48 })

	-- T2 Pátio (38..58)
	m:floor({ length = 20 })

	-- T3 Troncos 1 (58..93,5): superfície a 5,5 contra; topo final 4,5.
	m:logs({ count = 4, diameter = 7, gap = 1.5, speed = 90, riseEach = 1 })

	-- T4 Altar (93,5..107,5)
	m:floor({ length = 14 })

	-- T5 CP1 (107,5..119,5)
	m:checkpoint({ length = 12 })

	-- T6 Pedras que afundam (119,5..163,5)
	m:vanishingTiles({ rows = 4, cols = 3, tile = 9, gapZ = 2, gapX = 2, period = 4.5, slots = 3, onFraction = 0.5 })

	-- T7 Patamar (165,5..177,5)
	m:gap(2)
	m:floor({ length = 12 })

	-- T8 Blocos de pedra (177,5..221,5): empurram para o outro lado, nunca para fora.
	local blocks = m:floor({ length = 44 })
	for i, dz in { 10, 22, 34 } do
		m:pushWall({
			at = blocks:at(dz),
			side = ({ -1, 1, -1 })[i],
			size = Vector3.new(4, 6, 8),
			reach = 18,
			outSpeed = 18,
			backSpeed = 6,
			wait = 2,
			holdOut = 0.5,
			phase = ({ 0, 0.33, 0.66 })[i],
		})
	end

	-- T9 CP2 (224,5..236,5)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T10 Troncos 2 (236,5..280,5): superfície a 7,3.
	m:logs({ count = 5, diameter = 7, gap = 1.5, speed = 120 })

	-- T11 Pátio dos trampolins (280,5..294,5)
	m:floor({ length = 14 })
	m:trampolines({ xs = { -10, 0, 10 }, size = 8, power = 90 })

	-- T12 Terraço (298,5..318,5): topo 13,5.
	m:gap(4)
	m:floor({ length = 20, rise = 9 })

	-- T13 CP3 (318,5..330,5)
	m:checkpoint({ length = 12 })

	-- T14 Terraço dos blocos (330,5..370,5)
	local terrace = m:floor({ length = 40 })
	for i, dz in { 10, 24 } do
		m:pushWall({
			at = terrace:at(dz),
			side = ({ 1, -1 })[i],
			size = Vector3.new(4, 6, 8),
			reach = 18,
			outSpeed = 18,
			backSpeed = 6,
			wait = 2,
			holdOut = 0.5,
			phase = ({ 0, 0.5 })[i],
		})
	end

	-- T15 Escada abaixo (370,5..394,5): topo 4,5.
	m:ramp({ length = 24, rise = -9 })

	-- T16 Troncos 3 (394,5..421,5)
	m:logs({ count = 3, diameter = 7, gap = 1.5, speed = 120 })

	-- T17 Patamar (421,5..433,5)
	m:floor({ length = 12 })

	-- T18 CP4 (433,5..445,5)
	m:checkpoint({ length = 12 })

	-- T19 Santuário (445,5..478,5)
	m:vanishingTiles({ rows = 3, cols = 3, tile = 9, gapZ = 2, gapX = 2, period = 4.5, slots = 3, onFraction = 0.5 })

	-- T20 Chegada (480,5..496,5)
	m:gap(2)
	m:finish({ length = 16 })

	return m:build()
end
