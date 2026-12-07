-- Mapa 3: Vulcão (docs/equipe1-mapas.md, seção 3). Campos de rocha que desaba (40 tábuas), rios de
-- lava atravessados em barcos e pontes de caçambas (pêndulos). O ritmo se repete mais rápido na
-- segunda metade: desabamento, rio de lava, caçambas.

local maplib = require("../tools/maplib")

return function(): any
	local m = maplib.new({
		name = "Volcano",
		displayName = "Vulcão",
		order = 3,
		timeLimit = 210,
		difficulty = 3,
		killY = -40,
		theme = maplib.themes.Volcano,
		width = 36,
		posts = true,
	})

	-- T0 Largada (z -14..14)
	m:startPad({ width = 48, depth = 28 })

	-- T1 Borda da cratera (14..44)
	m:floor({ length = 30, width = 48 })

	-- T2 Rocha que desaba 1 (44..74)
	m:fallingTiles({ rows = 3, cols = 4, tile = 8, gapZ = 2, gapX = 2, delay = 0.8, respawn = 5 })

	-- T3 Rocha firme (76..92)
	m:gap(2)
	m:floor({ length = 16 })

	-- T4 CP1 (94..106)
	m:gap(2)
	m:checkpoint({ length = 12 })

	-- T5 Rio de lava 1 (106..136): barcos de ida e volta.
	m:shuttles({ length = 30, size = 12, xs = { -12, 0, 12 }, speed = 6, wait = 1.5, phases = { 0, 0.33, 0.66 } })

	-- T6 Margem (136..148)
	m:floor({ length = 12 })

	-- T7 Caçambas (148..196): ponte de 28 e dois pêndulos. O Bob só acerta quem está em pé até uns
	-- 10,5 studs do eixo (mais longe ele já passa acima da cabeça); numa ponte de 36 sobrariam faixas
	-- livres de 7 studs nas bordas. Com 28 sobra só a beirada, rente à lava.
	local bridge1 = m:floor({ length = 48, width = 28 })
	for i, dz in { 14, 30 } do
		m:pendulum({ at = bridge1:at(dz), width = 28, length = 14, angle = 40, period = 3.5, phase = ({ 0, 0.5 })[i] })
	end

	-- T8 CP2 (199..211)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T9 Crosta (211..251): fileiras que afundam em sequência.
	m:vanishingTiles({ rows = 4, cols = 4, tile = 8, gapZ = 2, gapX = 2, period = 4, slots = 2, onFraction = 0.65 })

	-- T10 Ilhota (253..263)
	m:gap(2)
	m:floor({ length = 10 })

	-- T11 Rocha que desaba 2 (263..303)
	m:fallingTiles({ rows = 4, cols = 4, tile = 8, gapZ = 2, gapX = 2, delay = 0.7, respawn = 5 })

	-- T12 CP3 (305..317)
	m:gap(2)
	m:checkpoint({ length = 12 })

	-- T13 Rio de lava 2 (317..351): mais longo e mais rápido.
	m:shuttles({ length = 34, size = 12, xs = { -12, 0, 12 }, speed = 7, wait = 1.5, phases = { 0, 0.5, 0.25 } })

	-- T14 Margem (351..363)
	m:floor({ length = 12 })

	-- T15 Ponte das caçambas (363..411)
	local bridge2 = m:floor({ length = 48, width = 28 })
	for i, dz in { 14, 30 } do
		m:pendulum({ at = bridge2:at(dz), width = 28, length = 14, angle = 45, period = 3, phase = ({ 0, 0.5 })[i] })
	end

	-- T16 CP4 (414..426)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T17 Último desabamento (426..456)
	m:fallingTiles({ rows = 3, cols = 4, tile = 8, gapZ = 2, gapX = 2, delay = 0.6, respawn = 5 })

	-- T18 Chegada (458..474)
	m:gap(2)
	m:finish({ length = 16 })

	return m:build()
end
