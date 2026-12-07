-- Mapa 2: Fábrica (docs/equipe1-mapas.md, seção 3). Mapa fácil de ritmo industrial: uma linha de
-- montagem que leva para baixo das prensas, pistões que empurram para o outro lado e esteiras
-- contra o avanço. Aperta em T4 e T12 (prensas) e descansa em T5 e nas esteiras de saída.

local roblox = require("@lune/roblox")
local maplib = require("../tools/maplib")

local Vector3 = roblox.Vector3

return function(): any
	local m = maplib.new({
		name = "Factory",
		displayName = "Fábrica",
		order = 2,
		timeLimit = 210,
		difficulty = 2,
		killY = -40,
		theme = maplib.themes.Factory,
		width = 36,
		posts = true,
	})

	-- T0 Largada (z -14..14)
	m:startPad({ width = 48, depth = 28 })

	-- T1 Pátio de carga (14..44): a largura do StartPad, para a largada não afunilar.
	m:floor({ length = 30, width = 48 })

	-- T2 Varredor da doca (44..92): ponta a 16,8 studs/s.
	local dock = m:floor({ length = 48 })
	m:sweeper({ at = dock:at(24), radius = 16, speed = 60 })

	-- T3 CP1 (95..107)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T4 Linha de montagem (107..155): a esteira leva para as prensas; contra ela anda-se a 8.
	local line = m:conveyor({ length = 48, speed = 8, dir = "forward" })
	for i, x in { -12, 0, 12 } do
		m:press({
			at = line:at(24, x),
			size = Vector3.new(11, 8, 11),
			drop = 8,
			period = 3,
			phase = ({ 0, 0.33, 0.66 })[i],
		})
	end

	-- T5 Patamar (155..167): descanso depois das prensas.
	m:floor({ length = 12 })

	-- T6 Pistões (167..211): empurram para o outro lado da pista, nunca para fora.
	local pistons = m:floor({ length = 44 })
	for i, dz in { 10, 22, 34 } do
		m:pushWall({
			at = pistons:at(dz),
			side = ({ -1, 1, -1 })[i],
			reach = 22,
			outSpeed = 20,
			backSpeed = 6,
			wait = 2,
			holdOut = 0.5,
			phase = ({ 0, 0.33, 0.66 })[i],
		})
	end

	-- T7 CP2 (214..226)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T8 e T9 Esteiras contrárias (226..252, 255..281): anda-se a 10 contra elas; vão 3 <= 4,06.
	m:conveyor({ length = 26, speed = 6, dir = "back" })
	m:gap(3)
	m:conveyor({ length = 26, speed = 6, dir = "back" })

	-- T10 Varredores cruzados (284..324): giram em sentidos opostos, ponta a 11,2 studs/s.
	m:gap(3)
	local cross = m:floor({ length = 40 })
	m:sweeper({ at = cross:at(10, -9), radius = 8, speed = 80 })
	m:sweeper({ at = cross:at(28, 9), radius = 8, speed = -80 })

	-- T11 CP3 (327..339)
	m:gap(3)
	m:checkpoint({ length = 12 })

	-- T12 Estampagem (339..399): duas fileiras de prensas defasadas.
	local stamping = m:floor({ length = 60 })
	local phases = { { 0, 0.5, 0.25 }, { 0.5, 0, 0.75 } }
	for row, dz in { 16, 40 } do
		for col, x in { -12, 0, 12 } do
			m:press({
				at = stamping:at(dz, x),
				size = Vector3.new(11, 8, 11),
				drop = 8,
				period = 2.5,
				phase = phases[row][col],
			})
		end
	end

	-- T13 Esteira de saída (402..422): a favor, um alívio depois das prensas.
	m:gap(3)
	m:conveyor({ length = 20, speed = 8, dir = "forward" })

	-- T14 CP4 (422..434)
	m:checkpoint({ length = 12 })

	-- T15 Doca final (434..474)
	local yard = m:floor({ length = 40 })
	m:sweeper({ at = yard:at(22), radius = 16, speed = 60 })

	-- T16 Chegada (477..493)
	m:gap(3)
	m:finish({ length = 16 })

	return m:build()
end
