-- Mapa 7: Parque (docs/equipe1-mapas.md, seção 3). Carrosséis (discos que giram) com varredor em
-- cima girando ao contrário e um barco-pêndulo gigante.

local roblox = require("@lune/roblox")
local maplib = require("../tools/maplib")

local Vector3 = roblox.Vector3

return function(): any
	local m = maplib.new({
		name = "Carnival",
		displayName = "Parque",
		order = 7,
		timeLimit = 240,
		difficulty = 4,
		killY = -40,
		theme = maplib.themes.Carnival,
		width = 36,
		posts = true,
	})

	-- Varredor no centro de cada disco de uma seção de discs (gap 3, diâmetro 24).
	local function sweepDiscs(section: any, radius: number, speeds: { number })
		for i, speed in speeds do
			local dz = i * 3 + (i - 1) * 24 + 12
			m:sweeper({ at = section:at(dz), radius = radius, speed = speed, lift = 0.2 })
		end
	end

	-- T0 Largada (z -14..14)
	m:startPad({ width = 48, depth = 28 })

	-- T1 Bilheteria (14..38)
	m:floor({ length = 24, width = 48 })

	-- T2 Xícaras (38..94): ponta a 12,6 studs/s.
	local cups = m:floor({ length = 56 })
	m:sweeper({ at = cups:at(18, -9), radius = 9, speed = 80 })
	m:sweeper({ at = cups:at(38, 9), radius = 9, speed = -80 })

	-- T3 CP1 (97..109)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T4 Carrosséis (111..165): cada disco leva um varredor que gira ao contrário.
	m:gap(2)
	local carousels = m:discs({ count = 2, diameter = 24, gap = 3, speeds = { 30, -30 } })
	sweepDiscs(carousels, 10, { -60, 60 })

	-- T5 Barco (168..212): pêndulo gigante, alcance de 17,5.
	m:gap(3)
	local boat = m:floor({ length = 44 })
	m:pendulum({ at = boat:at(22), length = 18, bob = Vector3.new(6, 6, 6), angle = 55, period = 4 })

	-- T6 CP2 (215..227)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T7 Rodas (227..308)
	m:discs({ count = 3, diameter = 24, gap = 3, speeds = { 30, -40, 30 } })

	-- T8 Plataforma (311..323)
	m:gap(3)
	m:floor({ length = 12 })

	-- T9 CP3 (323..335)
	m:checkpoint({ length = 12 })

	-- T10 Pula-pula (335..349)
	m:floor({ length = 14 })
	m:trampolines({ xs = { -12, 0, 12 }, size = 8, power = 90 })

	-- T11 Montanha (353..393): topo 9,5.
	m:gap(4)
	local mountain = m:floor({ length = 40, rise = 9 })
	m:sweeper({ at = mountain:at(20), radius = 16, speed = 60 })

	-- T12 Descida (393..413): a caixa da rampa avança 0,2 studs além das pontas; rampa de 19,6 e 0,4
	-- de folga antes do CP4 a mantêm fora dos 14 studs acima dele.
	m:ramp({ length = 19.6, rise = -9 })
	m:gap(0.4)

	-- T13 CP4 (413..425)
	m:checkpoint({ length = 12 })

	-- T14 Carrosséis finais (427..481)
	m:gap(2)
	local finals = m:discs({ count = 2, diameter = 24, gap = 3, speeds = { -40, 40 } })
	sweepDiscs(finals, 10, { 70, -70 })

	-- T15 Chegada (484..500)
	m:gap(3)
	m:finish({ length = 16 })

	return m:build()
end
