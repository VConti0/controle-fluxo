-- Mapa 8: Estação (docs/equipe1-mapas.md, seção 3). Gravidade 80: os vãos de 7 a 8 só se vencem
-- porque o pulo fica mais longo (limite 10,2). Lasers que piscam ou varrem rente ao chão, sem
-- trampolim nem ventilador. Flutua no vazio: sem pilares.

local roblox = require("@lune/roblox")
local maplib = require("../tools/maplib")

local Vector3 = roblox.Vector3

return function(): any
	local m = maplib.new({
		name = "Station",
		displayName = "Estação",
		order = 8,
		timeLimit = 270,
		difficulty = 4,
		killY = -40,
		gravity = 80,
		theme = maplib.themes.Station,
		width = 36,
		posts = false,
	})

	-- T0 Largada (z -14..14)
	m:startPad({ width = 48, depth = 28 })

	-- T1 Hangar (14..38)
	m:floor({ length = 24, width = 48 })

	-- T2 Placas flutuantes (38..89): vão 7.
	m:stones({ rows = 3, cols = 3, size = 10, gapZ = 7, gapX = 3 })

	-- T3 CP1 (96..108)
	m:gap(7)
	m:checkpoint({ length = 12 })

	-- T4 Corredor de lasers (108..156): três feixes que piscam em onda.
	local corridor = m:floor({ length = 48 })
	for i, dz in { 10, 22, 34 } do
		m:laser({
			at = corridor:at(dz),
			mode = "Blink",
			height = 2.5,
			period = 3,
			onFraction = 0.5,
			phase = ({ 0, 0.33, 0.66 })[i],
		})
	end

	-- T5 Varredura baixa (163..203): pula-se o feixe.
	m:gap(7)
	local low = m:floor({ length = 40 })
	for i, dz in { 8, 24 } do
		m:laser({
			at = low:at(dz),
			mode = "Sweep",
			height = 0.8,
			offset = Vector3.new(0, 0, 12),
			period = 4,
			phase = ({ 0, 0.5 })[i],
		})
	end

	-- T6 CP2 (210..222)
	m:gap(7)
	m:checkpoint({ length = 12 })

	-- T7 Eclusa (222..256)
	m:shuttles({ length = 34, size = 12, xs = { -12, 0, 12 }, speed = 7, wait = 1.5, phases = { 0, 0.33, 0.66 } })

	-- T8 Anéis (256..318): do barco em B ao primeiro anel, 8.
	m:discs({ count = 2, diameter = 24, gap = 7, speeds = { 30, -30 } })

	-- T9 CP3 (325..337)
	m:gap(7)
	m:checkpoint({ length = 12 })

	-- T10 Painéis (337..405)
	m:vanishingTiles({ rows = 4, cols = 3, tile = 10, gapZ = 7, gapX = 3, period = 4, slots = 2, onFraction = 0.65 })

	-- T11 Plataforma (412..424)
	m:gap(7)
	m:floor({ length = 12 })

	-- T12 CP4 (424..436)
	m:checkpoint({ length = 12 })

	-- T13 Placas 2 (436..487)
	m:stones({ rows = 3, cols = 3, size = 10, gapZ = 7, gapX = 3 })

	-- T14 Última varredura (495..535)
	m:gap(8)
	local last = m:floor({ length = 40 })
	m:laser({ at = last:at(8), mode = "Sweep", height = 0.8, offset = Vector3.new(0, 0, 14) })
	m:laser({ at = last:at(32), mode = "Blink", height = 2.5 })

	-- T15 CP5 (542..554)
	m:gap(7)
	m:checkpoint({ length = 12 })

	-- T16 Eclusa final (554..588)
	m:shuttles({ length = 34, size = 12, xs = { -12, 0, 12 }, speed = 7 })

	-- T17 Chegada (588..604)
	m:finish({ length = 16 })

	return m:build()
end
