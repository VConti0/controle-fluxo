-- Mapa 4: Geleira (docs/equipe1-mapas.md, seção 3). Gelo sem freio com pêndulos atravessando: a
-- hora de entrar se escolhe antes. Rampas de neve sobem, tobogãs de gelo descem.

local maplib = require("../tools/maplib")

return function(): any
	local m = maplib.new({
		name = "Glacier",
		displayName = "Geleira",
		order = 4,
		timeLimit = 240,
		difficulty = 3,
		killY = -40,
		theme = maplib.themes.Glacier,
		width = 36,
		posts = true,
	})

	-- T0 Largada (z -14..14)
	m:startPad({ width = 48, depth = 28 })

	-- T1 Acampamento (14..34)
	m:floor({ length = 20, width = 48 })

	-- T2 Subida de neve (34..50): topo 4,5.
	m:ramp({ length = 16, rise = 4 })

	-- T3 Tobogã (50..80): rampa de gelo que desce; topo 0,5.
	-- Já com a largura do lago (28): no gelo não dá para desviar a tempo de uma borda que estreita.
	m:ice({ length = 30, rise = -4, accel = 12, width = 28 })

	-- T4 Lago com pêndulos (80..116): sem freio, escolha a hora antes de entrar.
	-- Trechos com pêndulo têm 28 de largura: o Bob só acerta até uns 10,5 do eixo, e numa pista de 36
	-- sobrariam faixas livres de 7 nas bordas.
	local lake = m:ice({ length = 36, accel = 12, width = 28 })
	for i, dz in { 12, 26 } do
		m:pendulum({ at = lake:at(dz), width = 28, length = 14, angle = 40, period = 3, phase = ({ 0, 0.5 })[i] })
	end

	-- T5 Parada (116..128)
	m:floor({ length = 12 })

	-- T6 CP1 (128..140)
	m:checkpoint({ length = 12 })

	-- T7 Gelo fino (140..180)
	m:vanishingTiles({ rows = 4, cols = 4, tile = 8, gapZ = 2, gapX = 2, period = 5, slots = 2, onFraction = 0.65 })

	-- T8 Margem (182..194)
	m:gap(2)
	m:floor({ length = 12 })

	-- T9 Lago do varredor (194..234): ponta a 12,2 studs/s.
	local sweepLake = m:ice({ length = 40, accel = 12 })
	m:sweeper({ at = sweepLake:at(20), radius = 14, speed = 50 })

	-- T10 Margem (234..244)
	m:floor({ length = 10 })

	-- T11 CP2 (244..256)
	m:checkpoint({ length = 12 })

	-- T12 Subida (256..276): topo 5,5.
	m:ramp({ length = 20, rise = 5 })

	-- T13 Descida vigiada (276..312)
	local slide = m:ice({ length = 36, rise = -5, width = 28 })
	m:pendulum({ at = slide:at(18), width = 28, length = 14, angle = 45, period = 3 })

	-- T14 Planície (312..332)
	m:ice({ length = 20 })

	-- T15 Parada (332..344)
	m:floor({ length = 12 })

	-- T16 CP3 (344..356)
	m:checkpoint({ length = 12 })

	-- T17 Ponte de gelo (359..383): vigas de neve, não de gelo.
	m:gap(3)
	m:beams({ count = 5, beamWidth = 3, length = 24, spacing = 8 })

	-- T18 Patamar (386..398)
	m:gap(3)
	m:floor({ length = 12 })

	-- T19 Corredor gelado (398..428)
	local corridor = m:ice({ length = 30, width = 28 })
	for i, dz in { 8, 22 } do
		m:pendulum({ at = corridor:at(dz), width = 28, length = 14, angle = 45, period = 3, phase = ({ 0, 0.5 })[i] })
	end

	-- T20 Margem (428..444)
	m:floor({ length = 16 })

	-- T21 CP4 (444..456)
	m:checkpoint({ length = 12 })

	-- T22 Último gelo fino (456..486)
	m:vanishingTiles({ rows = 3, cols = 4, tile = 8, gapZ = 2, gapX = 2, period = 4, slots = 3, onFraction = 0.5 })

	-- T23 Chegada (488..504)
	m:gap(2)
	m:finish({ length = 16 })

	return m:build()
end
