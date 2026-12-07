-- Mapa 6: Nuvens (docs/equipe1-mapas.md, seção 3). Subida vertical de 0,5 a 52,5 por trampolins e
-- correntes de ar; cada ilha é um andar. O tema é Void: só vale a altura KillY.

local maplib = require("../tools/maplib")

return function(): any
	local m = maplib.new({
		name = "Sky",
		displayName = "Nuvens",
		order = 6,
		timeLimit = 270,
		difficulty = 3,
		killY = -40,
		theme = maplib.themes.Sky,
		width = 36,
		posts = false,
	})

	-- T0 Largada (z -14..14)
	m:startPad({ width = 48, depth = 28 })

	-- T1 Nuvem de partida (14..38)
	m:floor({ length = 24, width = 48 })

	-- T2 Pula-pula 1 (38..54)
	m:floor({ length = 16 })
	m:trampolines({ xs = { -12, 0, 12 }, size = 8, power = 90 })

	-- T3 Ilha 1 (58..78): topo 9,5.
	m:gap(4)
	m:floor({ length = 20, rise = 9 })

	-- T4 Nuvens que somem (78..108)
	m:fallingTiles({ rows = 3, cols = 4, tile = 8, gapZ = 2, gapX = 2, delay = 0.8, respawn = 4 })

	-- T5 CP1 (110..122)
	m:gap(2)
	m:checkpoint({ length = 12 })

	-- T6 Corrente de ar 1 (122..138): zonas nos últimos 10 studs.
	m:floor({ length = 16 })
	m:fanLift({ xs = { -12, 0, 12 }, width = 10, depth = 10, rise = 12, strength = 40, accel = 120 })

	-- T7 Ilha 2 (138..162): topo 21,5.
	m:floor({ length = 24, rise = 12 })

	-- T8 Balsas de nuvem (162..192)
	m:shuttles({ length = 30, size = 12, xs = { -12, 0, 12 }, speed = 6, wait = 1.5, phases = { 0, 0.33, 0.66 } })

	-- T9 Pula-pula 2 (192..206)
	m:floor({ length = 14 })
	m:trampolines({ xs = { -12, 0, 12 }, size = 8, power = 90 })

	-- T10 Ilha 3 (210..226): topo 30,5.
	m:gap(4)
	m:floor({ length = 16, rise = 9 })

	-- T11 CP2 (226..238)
	m:checkpoint({ length = 12 })

	-- T12 Nuvens que somem 2 (238..268)
	m:fallingTiles({ rows = 3, cols = 4, tile = 8, gapZ = 2, gapX = 2, delay = 0.8, respawn = 4 })

	-- T13 Corrente de ar 2 (270..286)
	m:gap(2)
	m:floor({ length = 16 })
	m:fanLift({ xs = { -12, 0, 12 }, width = 10, depth = 10, rise = 12, strength = 40, accel = 120 })

	-- T14 Ilha 4 (286..306): topo 42,5.
	m:floor({ length = 20, rise = 12 })

	-- T15 CP3 (306..318)
	m:checkpoint({ length = 12 })

	-- T16 Céu que pisca (318..358)
	m:vanishingTiles({ rows = 4, cols = 4, tile = 8, gapZ = 2, gapX = 2, period = 4, slots = 2, onFraction = 0.65 })

	-- T17 Ilhota (360..372)
	m:gap(2)
	m:floor({ length = 12 })

	-- T18 Balsas 2 (372..402)
	m:shuttles({ length = 30, size = 12, xs = { -12, 0, 12 }, speed = 7, wait = 1.5, phases = { 0, 0.33, 0.66 } })

	-- T19 CP4 (402..414)
	m:checkpoint({ length = 12 })

	-- T20 Fios de nuvem (414..438)
	m:beams({ count = 4, beamWidth = 3, length = 24, spacing = 9 })

	-- T21 Corrente de ar 3 (438..450)
	m:floor({ length = 12 })
	m:fanLift({ xs = { -10, 0, 10 }, width = 10, depth = 10, rise = 10, strength = 40, accel = 120 })

	-- T22 Ilha do topo (450..470): topo 52,5.
	m:floor({ length = 20, rise = 10 })

	-- T23 Nuvens finais (470..490)
	m:fallingTiles({ rows = 2, cols = 4, tile = 8, gapZ = 2, gapX = 2, delay = 0.7, respawn = 4 })

	-- T24 CP5 (492..504)
	m:gap(2)
	m:checkpoint({ length = 12 })

	-- T25 Mirante (504..524)
	m:vanishingTiles({ rows = 2, cols = 4, tile = 8, gapZ = 2, gapX = 2, period = 4, slots = 2, onFraction = 0.65 })

	-- T26 Chegada (526..542)
	m:gap(2)
	m:finish({ length = 16 })

	return m:build()
end
