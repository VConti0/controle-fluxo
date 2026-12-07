-- Mapa 10: Final (docs/equipe1-mapas.md, seção 3). Os 14 tipos de obstáculo em sequência, um trecho
-- de cada mapa, e uma subida final de dois andares por correntes de ar até a chegada no alto (33,5).

local roblox = require("@lune/roblox")
local maplib = require("../tools/maplib")

local Vector3 = roblox.Vector3

return function(): any
	local m = maplib.new({
		name = "Finale",
		displayName = "Final",
		order = 10,
		timeLimit = 360,
		difficulty = 5,
		killY = -40,
		theme = maplib.themes.Finale,
		width = 40,
		posts = true,
	})

	-- T0 Largada (z -14..14)
	m:startPad({ width = 48, depth = 28 })

	-- T1 Arena (14..38)
	m:floor({ length = 24, width = 48 })

	-- T2 Esteira de entrada (38..68)
	m:conveyor({ length = 30, speed = 8, dir = "forward" })

	-- T3 Varredor (68..104)
	local sweep1 = m:floor({ length = 36 })
	m:sweeper({ at = sweep1:at(16), radius = 16, speed = 60 })

	-- T4 CP1 (107..119)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T5 Barcos (119..149)
	m:shuttles({ length = 30, size = 12, xs = { -14, 0, 14 }, speed = 6, wait = 1.5 })

	-- T6 Patamar (149..161)
	m:floor({ length = 12 })

	-- T7 Tábuas (161..191)
	m:fallingTiles({ rows = 3, cols = 4, tile = 8 })

	-- T8 Patamar (193..205)
	m:gap(2)
	m:floor({ length = 12 })

	-- T9 CP2 (207..219)
	m:gap(2)
	m:checkpoint({ length = 12 })

	-- T10 Prensas (219..259): duas fileiras defasadas.
	local presses = m:floor({ length = 40 })
	local phases = { { 0, 0.33, 0.66 }, { 0.5, 0.83, 0.16 } }
	for row, dz in { 14, 30 } do
		for col, x in { -13, 0, 13 } do
			m:press({
				at = presses:at(dz, x),
				size = Vector3.new(12, 8, 12),
				drop = 8,
				period = 3,
				phase = phases[row][col],
			})
		end
	end

	-- T11 Troncos (259..286)
	m:logs({ count = 3, diameter = 7, gap = 1.5, speed = 120 })

	-- T12 Patamar (286..298)
	m:floor({ length = 12 })

	-- T13 CP3 (298..310)
	m:checkpoint({ length = 12 })

	-- T14 Gelo e pêndulos (310..358)
	-- Gelo de 24: os pêndulos cobrem a largura toda (acertam até uns 10,5 do eixo).
	local ice = m:ice({ length = 48, width = 24 })
	for i, dz in { 20, 34 } do
		m:pendulum({ at = ice:at(dz), width = 24, length = 14, angle = 45, period = 3, phase = ({ 0, 0.5 })[i] })
	end

	-- T15 Margem (358..370)
	m:floor({ length = 12 })

	-- T16 Piso que some (370..400)
	m:vanishingTiles({ rows = 3, cols = 4, tile = 8, period = 4, slots = 2, onFraction = 0.65 })

	-- T17 CP4 (402..414)
	m:gap(2)
	m:checkpoint({ length = 12 })

	-- T18 Aríetes (414..454)
	local rams = m:floor({ length = 40 })
	for i, dz in { 12, 23, 34 } do
		m:pushWall({
			at = rams:at(dz),
			side = ({ -1, 1, -1 })[i],
			reach = 22,
			outSpeed = 20,
			backSpeed = 6,
			wait = 2,
			holdOut = 0.5,
			phase = ({ 0, 0.33, 0.66 })[i],
		})
	end

	-- T19 Carrosséis (454..510): sem varredor. Vãos de 4 até, entre e depois dos discos (o z do CP5 não
	-- muda); antes era 6 até o primeiro disco, o vão mais apertado do jogo, pulando num disco que gira.
	m:discs({ count = 2, diameter = 24, gap = 4, speeds = { 30, -30 } })

	-- T20 CP5 (514..526)
	m:gap(4)
	m:checkpoint({ length = 12 })

	-- T21 Lasers (526..566)
	local lasers = m:floor({ length = 40 })
	for i, dz in { 10, 28 } do
		m:laser({ at = lasers:at(dz), mode = "Blink", height = 2.5, period = 3, phase = ({ 0, 0.5 })[i] })
	end

	-- T22 Pula-pula (566..580)
	m:floor({ length = 14 })
	m:trampolines({ xs = { -14, 0, 14 }, size = 8, power = 90 })

	-- T23 Plataforma alta (584..604): topo 9,5.
	m:gap(4)
	m:floor({ length = 20, rise = 9 })

	-- T24 CP6 (604..616)
	m:checkpoint({ length = 12 })

	-- T25 Corrente 1 (616..632)
	m:floor({ length = 16 })
	m:fanLift({ xs = { -14, 0, 14 }, rise = 12 })

	-- T26 Andar 2 (632..652): topo 21,5.
	m:floor({ length = 20, rise = 12 })

	-- T27 Tábuas altas (652..672)
	m:fallingTiles({ rows = 2, cols = 4, tile = 8 })

	-- T28 Corrente 2 (674..688)
	m:gap(2)
	m:floor({ length = 14 })
	m:fanLift({ xs = { -14, 0, 14 }, rise = 12 })

	-- T29 Andar 3 (688..708): topo 33,5.
	m:floor({ length = 20, rise = 12 })

	-- T30 CP7 (708..720)
	m:checkpoint({ length = 12 })

	-- T31 Varredor final (720..760): ponta a 19,5 studs/s.
	local sweep2 = m:floor({ length = 40 })
	m:sweeper({ at = sweep2:at(22), radius = 16, speed = 70 })

	-- T32 Chegada (763..779)
	m:gap(3)
	m:finish({ length = 16 })

	return m:build()
end
