-- Mapa 1: Píer (docs/equipe1-pista.md, seção 5.1). Mapa fácil, de propósito: vãos de 2 a 4
-- (o validador aceita até 6,5), com todos os obstáculos da Etapa 1.
-- Mecânica marcante: barcos que vão e voltam, e bate-estacas.

local roblox = require("@lune/roblox")
local maplib = require("../tools/maplib")

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Enum = roblox.Enum

return function(): any
	local theme = maplib.themes.Pier
	local m = maplib.new({
		name = "Pier",
		displayName = "Píer",
		order = 1,
		timeLimit = 180,
		difficulty = 1,
		killY = -40,
		theme = theme,
		width = 40,
		posts = true,
	})

	-- T0 Largada (z -14..14): 50 jogadores cabem folgados.
	m:startPad({ width = 48, depth = 28 })

	-- T1 Cais de entrada (14..54): as grades só existem aqui. Mesma largura do StartPad (48): com 40,
	-- quem larga nas faixas laterais do StartPad (|x| > 20) dava de cara com a ponta da grade ou
	-- caía na água logo na saída, empurrado pela multidão.
	m:floor({ length = 40, width = 48, rails = true })

	-- T2 Pontões (57..69, 73..85): ensinam o pulo, vãos de 3 e 4.
	m:gap(3)
	m:floor({ length = 12 })
	m:gap(4)
	m:floor({ length = 12 })

	-- T3 CP1 (89..101)
	m:gap(4)
	m:checkpoint({ length = 12 })

	-- T4 Varredor (101..141): ponta a 21 studs/s; sem grade, quem é varrido cai na água. O braço vai
	-- de 107 a 141, a 6 studs do checkpoint, para ninguém reaparecer já dentro do alcance.
	local sweepDeck = m:floor({ length = 40 })
	m:sweeper({ at = sweepDeck:at(23), radius = 17, speed = 70 })

	-- T5 Bate-estacas (141..181)
	local pressDeck = m:floor({ length = 40 })
	for i, x in { -13, 0, 13 } do
		m:press({
			at = pressDeck:at(20, x),
			size = Vector3.new(12, 8, 12),
			drop = 8,
			period = 3,
			phase = ({ 0, 0.33, 0.66 })[i],
		})
	end
	-- Pórtico de enfeite acima das prensas: dois pilares fora da pista e uma viga.
	local gantryZ = pressDeck:at(20).Z
	for _, side in { -1, 1 } do
		m:part({
			name = "DecoGantryPost",
			size = Vector3.new(2, 24, 4),
			cframe = CFrame.new(side * 22, 11.5, gantryZ),
			color = theme.edge,
			collide = false,
		})
	end
	m:part({
		name = "DecoGantryBeam",
		size = Vector3.new(46, 2, 4),
		cframe = CFrame.new(0, 23.5, gantryZ),
		color = theme.edge,
		collide = false,
	})

	-- T6 CP2 (181..193)
	m:checkpoint({ length = 12 })

	-- T7 Vigas (193..223): 5 caminhos paralelos em x = -16, -8, 0, 8, 16.
	m:beams({ count = 5, beamWidth = 3, length = 30, spacing = 8 })

	-- T8 Patamar (223..235): descanso antes dos barcos.
	m:floor({ length = 12 })

	-- T9 Barcos (235..265): vão de 1 stud nas duas pontas.
	m:shuttles({ length = 30, size = 12, xs = { -14, 0, 14 }, speed = 6, wait = 1.5, phases = { 0, 0.33, 0.66 } })

	-- T10 CP3 (265..277)
	m:checkpoint({ length = 12 })

	-- T11 Tábuas podres (279..317)
	m:fallingTiles({ rows = 4, cols = 4, tile = 8, gapZ = 2, gapX = 2 })

	-- T11b Tábuas que afundam (319..357): fileiras alternam.
	m:vanishingTiles({ rows = 4, cols = 4, tile = 8, gapZ = 2, gapX = 2, period = 4, slots = 2, onFraction = 0.65 })

	-- T12 Plataforma dos trampolins (359..371)
	m:gap(2)
	m:floor({ length = 12 })
	m:trampolines({ xs = { -12, 0, 12 }, size = 8, power = 90 })

	-- T13 Píer alto (375..395): só se chega pelo trampolim (subida de 9 > 5 do piso).
	m:gap(4)
	m:floor({ length = 20, rise = 9 })

	-- T14 Farol (395..411), chegada com o topo em 9,5.
	local finish = m:finish({ length = 16 })

	-- Farol de enfeite ao lado da chegada, fora da área de detecção.
	local lightX, lightZ, lightBase = 30, finish:at(8).Z, finish.top
	m:part({
		name = "DecoLighthouseBase",
		size = Vector3.new(10, 30, 10),
		cframe = CFrame.new(lightX, lightBase + 15, lightZ),
		color = theme.finish,
		material = Enum.Material.Concrete,
	})
	m:part({
		name = "DecoLighthouseLamp",
		size = Vector3.new(6, 5, 6),
		cframe = CFrame.new(lightX, lightBase + 32.5, lightZ),
		color = theme.checkpoint,
		material = Enum.Material.Neon,
		collide = false,
	})

	return m:build()
end
