-- Desenha cada mapa de build/maps em SVG: vista de cima (XZ) e de lado (ZY), em build/views/<Nome>.svg.
-- É a única forma de "ver" o mapa sem o Roblox Studio, então o desenho prioriza ser lido:
--   * a corrida vai da esquerda para a direita (eixo Z); na vista de cima, +X fica para cima;
--   * cada peça é um retângulo na cor real dela; obstáculos têm contorno vermelho;
--   * o curso de plataformas móveis, a prensa baixada e o raio do varredor saem tracejados;
--   * checkpoints numerados (CP1, CP2...), LARGADA e CHEGADA escritas; água em faixa azul.
-- Uso: lune run tools/maplib/topview.luau   (depois de tools/build.sh)

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local IN_DIR = "build/maps"
local OUT_DIR = "build/views"
local MAX_WIDTH = 2400 -- largura máxima do desenho da pista em pixels
local MAX_SCALE = 6 -- pixels por stud
local MARGIN_LEFT, MARGIN_RIGHT = 64, 36
local PAD = 8 -- folga em studs em volta do mapa
local LANE_HEIGHT = 16
local RED = "#e0102a"
local BLUE = "#1565c0"

local TYPE_NAMES: { [string]: string } = {
	Sweeper = "Varredor",
	MovingPlatform = "Plataforma móvel",
	FallingPlatform = "Tábua que cai",
	DisappearingFloor = "Piso que some",
	Trampoline = "Trampolim",
	Press = "Bate-estaca",
	Conveyor = "Esteira",
	Pendulum = "Pêndulo",
	Ice = "Gelo",
	RollingLog = "Tronco rolante",
	PushWall = "Parede que empurra",
	Fan = "Ventilador",
	Laser = "Laser",
	RotatingDisc = "Disco giratório",
}

type Rect = { minX: number, maxX: number, minY: number, maxY: number, minZ: number, maxZ: number }

local function escape(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

local function hex(color: any): string
	local function channel(v: number): number
		return math.clamp(math.floor(v * 255 + 0.5), 0, 255)
	end
	return string.format("#%02x%02x%02x", channel(color.R), channel(color.G), channel(color.B))
end

local function n(value: number): string
	return string.format("%.1f", value)
end

local function aabbOf(part: any): Rect
	local cf, size = part.CFrame, part.Size
	local r = { minX = math.huge, maxX = -math.huge, minY = math.huge, maxY = -math.huge, minZ = math.huge, maxZ = -math.huge }
	for sx = -1, 1, 2 do
		for sy = -1, 1, 2 do
			for sz = -1, 1, 2 do
				local p = cf:PointToWorldSpace(roblox.Vector3.new(sx * size.X / 2, sy * size.Y / 2, sz * size.Z / 2))
				r.minX, r.maxX = math.min(r.minX, p.X), math.max(r.maxX, p.X)
				r.minY, r.maxY = math.min(r.minY, p.Y), math.max(r.maxY, p.Y)
				r.minZ, r.maxZ = math.min(r.minZ, p.Z), math.max(r.maxZ, p.Z)
			end
		end
	end
	return r
end

local function obstacleRootOf(part: any): any?
	local current = part.Parent
	while current do
		if current:HasTag("Obstacle") then
			return current
		end
		current = current.Parent
	end
	return nil
end

type Item = { part: any, rect: Rect, root: any?, color: string, opacity: number }

local function render(map: any): string
	local items: { Item } = {}
	local kills: { any } = {}
	local bounds = { minX = math.huge, maxX = -math.huge, minY = math.huge, maxY = -math.huge, minZ = math.huge, maxZ = -math.huge }
	for _, inst in map:GetDescendants() do
		if not inst:IsA("BasePart") then
			continue
		end
		if inst:HasTag("Kill") then
			table.insert(kills, inst)
			continue
		end
		local rect = aabbOf(inst)
		table.insert(items, {
			part = inst,
			rect = rect,
			root = obstacleRootOf(inst),
			color = hex(inst.Color),
			opacity = math.max(0.18, 1 - inst.Transparency),
		})
		bounds.minX, bounds.maxX = math.min(bounds.minX, rect.minX), math.max(bounds.maxX, rect.maxX)
		bounds.minY, bounds.maxY = math.min(bounds.minY, rect.minY), math.max(bounds.maxY, rect.maxY)
		bounds.minZ, bounds.maxZ = math.min(bounds.minZ, rect.minZ), math.max(bounds.maxZ, rect.maxZ)
	end
	assert(#items > 0, `mapa {map.Name} sem peças`)

	-- Peças móveis também entram nos limites (o curso pode passar do desenho estático).
	for _, item in items do
		local sweep = item.part:GetAttribute("RouteSweep")
		if typeof(sweep) == "Vector3" then
			bounds.maxZ = math.max(bounds.maxZ, item.rect.maxZ + sweep.Z)
		end
	end

	local killTop: number? = nil
	local killColor = "#3b9cdc"
	local killName = "água"
	-- nome da peça Kill do maplib: Water1, Lava1, Goo1...
	local KILL_NAMES = { Water = "água", Lava = "lava", Goo = "lodo" }
	for _, kill in kills do
		killTop = math.max(killTop or -math.huge, aabbOf(kill).maxY)
		killColor = hex(kill.Color)
		killName = KILL_NAMES[(kill.Name:gsub("%d+$", ""))] or "zona de queda"
	end

	local xMin, xMax = bounds.minX - PAD, bounds.maxX + PAD
	local zMin, zMax = bounds.minZ - PAD, bounds.maxZ + PAD
	local yMax = bounds.maxY + 4
	local yMin = math.min(bounds.minY, if killTop then killTop - 4 else bounds.minY) - 2
	local scale = math.min(MAX_SCALE, MAX_WIDTH / (zMax - zMin))
	local viewWidth = (zMax - zMin) * scale
	local totalWidth = MARGIN_LEFT + viewWidth + MARGIN_RIGHT

	local function sx(z: number): number
		return MARGIN_LEFT + (z - zMin) * scale
	end

	-- Grupos de obstáculos por tipo (para os rótulos), vizinhos em Z viram um só.
	local roots: { any } = {}
	local rootRect: { [any]: Rect } = {}
	for _, item in items do
		local root = item.root
		if root then
			local sweep = item.part:GetAttribute("RouteSweep")
			local r = item.rect
			if typeof(sweep) == "Vector3" then
				r = {
					minX = math.min(r.minX, r.minX + sweep.X), maxX = math.max(r.maxX, r.maxX + sweep.X),
					minY = r.minY, maxY = r.maxY,
					minZ = math.min(r.minZ, r.minZ + sweep.Z), maxZ = math.max(r.maxZ, r.maxZ + sweep.Z),
				}
			end
			local current = rootRect[root]
			if not current then
				rootRect[root] = { minX = r.minX, maxX = r.maxX, minY = r.minY, maxY = r.maxY, minZ = r.minZ, maxZ = r.maxZ }
				table.insert(roots, root)
			else
				current.minX, current.maxX = math.min(current.minX, r.minX), math.max(current.maxX, r.maxX)
				current.minZ, current.maxZ = math.min(current.minZ, r.minZ), math.max(current.maxZ, r.maxZ)
				current.minY, current.maxY = math.min(current.minY, r.minY), math.max(current.maxY, r.maxY)
			end
		end
	end
	local groups: { { kind: string, count: number, rect: Rect } } = {}
	do
		local byKind: { [string]: { any } } = {}
		for _, root in roots do
			local kind = tostring(root:GetAttribute("Type"))
			byKind[kind] = byKind[kind] or {}
			table.insert(byKind[kind], root)
		end
		for kind, list in byKind do
			table.sort(list, function(a, b)
				return rootRect[a].minZ < rootRect[b].minZ
			end)
			local current: any = nil
			for _, root in list do
				local r = rootRect[root]
				if current and r.minZ <= current.rect.maxZ + 12 then
					current.count += 1
					current.rect.minX, current.rect.maxX = math.min(current.rect.minX, r.minX), math.max(current.rect.maxX, r.maxX)
					current.rect.maxZ = math.max(current.rect.maxZ, r.maxZ)
					current.rect.minZ = math.min(current.rect.minZ, r.minZ)
					current.rect.maxY = math.max(current.rect.maxY, r.maxY)
				else
					current = {
						kind = kind,
						count = 1,
						rect = { minX = r.minX, maxX = r.maxX, minY = r.minY, maxY = r.maxY, minZ = r.minZ, maxZ = r.maxZ },
					}
					table.insert(groups, current)
				end
			end
		end
		table.sort(groups, function(a, b)
			return a.rect.minZ < b.rect.minZ
		end)
	end

	-- Posição dos rótulos em até 3 faixas acima da vista de cima, sem sobrepor texto.
	local LANES = 3
	local laneEnd = { 0, 0, 0 }
	local placed: { { text: string, x: number, lane: number, group: any } } = {}
	for _, group in groups do
		local text = `{TYPE_NAMES[group.kind] or group.kind}{if group.count > 1 then ` x{group.count}` else ""}`
		local center = sx((group.rect.minZ + group.rect.maxZ) / 2)
		local width = #text * 6.4
		local left = center - width / 2
		local lane = 1
		for i = 1, LANES do
			if laneEnd[i] + 8 <= left then
				lane = i
				break
			end
			lane = if laneEnd[i] < laneEnd[lane] then i else lane
		end
		laneEnd[lane] = math.max(laneEnd[lane], left + width)
		table.insert(placed, { text = text, x = center, lane = lane, group = group })
	end

	-- Layout vertical.
	local titleH = 56
	local lanesH = LANES * LANE_HEIGHT + 8
	local topY0 = titleH + lanesH
	local topH = (xMax - xMin) * scale
	local rulerH = 22
	local sideTitleY = topY0 + topH + rulerH + 14
	local sideY0 = sideTitleY + 12
	local sideH = (yMax - yMin) * scale
	local legendY = sideY0 + sideH + 26
	local totalHeight = legendY + 64

	local function tx(x: number): number -- X do mundo -> y na vista de cima (+X para cima)
		return topY0 + (xMax - x) * scale
	end
	local function sy(y: number): number
		return sideY0 + (yMax - y) * scale
	end

	local out: { string } = {}
	local function add(line: string)
		table.insert(out, line)
	end

	local function text(x: number, y: number, size: number, content: string, anchor: string?, fill: string?, weight: string?, halo: boolean?)
		local halo_attr = if halo then ` stroke="#ffffff" stroke-width="3" paint-order="stroke" stroke-linejoin="round"` else ""
		add(
			`<text x="{n(x)}" y="{n(y)}" font-size="{size}" text-anchor="{anchor or "start"}" fill="{fill or "#222"}"`
				.. ` font-weight="{weight or "normal"}"{halo_attr}>{escape(content)}</text>`
		)
	end

	add(`<svg xmlns="http://www.w3.org/2000/svg" width="{n(totalWidth)}" height="{n(totalHeight)}" viewBox="0 0 {n(totalWidth)} {n(totalHeight)}" font-family="Helvetica, Arial, sans-serif">`)
	add(`<rect width="100%" height="100%" fill="#f7f7f4"/>`)

	-- Título e números.
	local partCount, obstacleCount, checkpointCount = 0, #roots, 0
	for _, item in items do
		partCount += 1
		if item.part:HasTag("Checkpoint") then
			checkpointCount += 1
		end
	end
	local pad = map.PrimaryPart
	local padZ0 = if pad then aabbOf(pad).minZ else zMin
	local finishMaxZ = bounds.maxZ
	for _, item in items do
		if item.part:HasTag("Finish") then
			finishMaxZ = item.rect.maxZ
		end
	end
	text(MARGIN_LEFT, 24, 18, `{map:GetAttribute("DisplayName")} ({map.Name})`, "start", "#111", "bold")
	text(
		MARGIN_LEFT,
		44,
		12,
		`Ordem {map:GetAttribute("Order")} | dificuldade {map:GetAttribute("Difficulty")} | tempo {map:GetAttribute("TimeLimit")} s | `
			.. `comprimento {math.floor(finishMaxZ - padZ0 + 0.5)} studs | {partCount} peças | {obstacleCount} obstáculos | `
			.. `{checkpointCount} checkpoints | KillY {map:GetAttribute("KillY")} | gravidade {map:GetAttribute("Gravity") or 196.2}`,
		"start",
		"#444"
	)

	-- ===== Vista de cima =====
	add(`<g id="top">`)
	add(`<rect x="{MARGIN_LEFT}" y="{n(topY0)}" width="{n(viewWidth)}" height="{n(topH)}" fill="#eceae3" stroke="#bbb"/>`)
	if killTop then
		add(`<rect x="{MARGIN_LEFT}" y="{n(topY0)}" width="{n(viewWidth)}" height="{n(topH)}" fill="{killColor}" fill-opacity="0.22"/>`)
	end

	-- Peças da pista antes, obstáculos por cima.
	table.sort(items, function(a, b)
		local ao, bo = a.root ~= nil, b.root ~= nil
		if ao ~= bo then
			return bo
		end
		return a.rect.maxY < b.rect.maxY
	end)
	for _, item in items do
		local r = item.rect
		local w, h = (r.maxZ - r.minZ) * scale, (r.maxX - r.minX) * scale
		local stroke = if item.root then `stroke="{RED}" stroke-width="1.8"` else `stroke="#000" stroke-opacity="0.35" stroke-width="0.6"`
		add(
			`<rect x="{n(sx(r.minZ))}" y="{n(tx(r.maxX))}" width="{n(math.max(w, 0.8))}" height="{n(math.max(h, 0.8))}"`
				.. ` fill="{item.color}" fill-opacity="{n(item.opacity)}" {stroke}/>`
		)
		local sweep = item.part:GetAttribute("RouteSweep")
		if typeof(sweep) == "Vector3" then
			add(
				`<rect x="{n(sx(r.minZ + sweep.Z))}" y="{n(tx(r.maxX + sweep.X))}" width="{n(w)}" height="{n(h)}"`
					.. ` fill="none" stroke="{BLUE}" stroke-width="1.5" stroke-dasharray="5 3"/>`
			)
			add(
				`<line x1="{n(sx((r.minZ + r.maxZ) / 2))}" y1="{n(tx((r.minX + r.maxX) / 2))}"`
					.. ` x2="{n(sx((r.minZ + r.maxZ) / 2 + sweep.Z))}" y2="{n(tx((r.minX + r.maxX) / 2 + sweep.X))}"`
					.. ` stroke="{BLUE}" stroke-width="1.2" stroke-dasharray="2 3"/>`
			)
		end
		-- Curso da parede que empurra e varredura do laser: o retângulo deslocado por Offset (local à peça).
		local kind = if item.root then item.root:GetAttribute("Type") else nil
		local offset = if item.root then item.root:GetAttribute("Offset") else nil
		if (kind == "PushWall" and item.part.Name == "Block") or (kind == "Laser" and item.part.Name == "Beam") then
			if typeof(offset) == "Vector3" then
				local d = item.part.CFrame:VectorToWorldSpace(offset)
				add(
					`<rect x="{n(sx(math.min(r.minZ, r.minZ + d.Z)))}" y="{n(tx(math.max(r.maxX, r.maxX + d.X)))}"`
						.. ` width="{n(w + math.abs(d.Z) * scale)}" height="{n(h + math.abs(d.X) * scale)}"`
						.. ` fill="{RED}" fill-opacity="0.08" stroke="{RED}" stroke-width="1.2" stroke-dasharray="6 4"/>`
				)
			end
		end
		-- Pêndulo: faixa em X que o Bob varre (de -Angle a +Angle), na largura do Bob em Z.
		if kind == "Pendulum" and item.part.Name == "Bob" then
			local pivot = item.root:FindFirstChild("Pivot")
			local angle = item.root:GetAttribute("Angle")
			if pivot and typeof(angle) == "number" then
				local p, b = pivot.CFrame.Position, item.part.CFrame.Position
				local lateral = (p.Y - b.Y) * math.sin(math.rad(angle)) + item.part.Size.X / 2
				add(
					`<rect x="{n(sx(r.minZ))}" y="{n(tx(p.X + lateral))}" width="{n(w)}" height="{n(2 * lateral * scale)}"`
						.. ` fill="{RED}" fill-opacity="0.08" stroke="{RED}" stroke-width="1.2" stroke-dasharray="6 4"/>`
				)
			end
		end
		-- Varredor: círculo tracejado com o alcance da ponta do braço.
		if item.root and item.root:GetAttribute("Type") == "Sweeper" and item.part.Name == "Arm" then
			local hub = item.root:FindFirstChild("Hub")
			if hub then
				local c = hub.CFrame.Position
				add(
					`<circle cx="{n(sx(c.Z))}" cy="{n(tx(c.X))}" r="{n(item.part.Size.X / 2 * scale)}" fill="{RED}" fill-opacity="0.08"`
						.. ` stroke="{RED}" stroke-width="1.2" stroke-dasharray="6 4"/>`
				)
			end
		end
	end

	-- Números dos checkpoints, largada e chegada.
	for _, item in items do
		local r = item.rect
		local cz, cx = sx((r.minZ + r.maxZ) / 2), tx((r.minX + r.maxX) / 2)
		if item.part:HasTag("Checkpoint") then
			text(cz, cx + 5, 15, `CP{item.part:GetAttribute("Index")}`, "middle", "#1b1b1b", "bold", true)
		elseif item.part:HasTag("StartPad") then
			text(cz, cx + 4, 12, "LARGADA", "middle", "#1b1b1b", "bold", true)
		elseif item.part:HasTag("Finish") then
			text(cz, cx + 4, 12, "CHEGADA", "middle", "#1b1b1b", "bold", true)
		end
	end

	-- Rótulos de obstáculos nas faixas acima, ligados ao grupo por uma linha.
	for _, label in placed do
		local y = titleH + label.lane * LANE_HEIGHT - 4
		local g = label.group.rect
		add(
			`<line x1="{n(label.x)}" y1="{n(y + 3)}" x2="{n(sx((g.minZ + g.maxZ) / 2))}" y2="{n(tx(g.maxX))}"`
				.. ` stroke="{RED}" stroke-width="0.8" stroke-opacity="0.6"/>`
		)
		text(label.x, y, 11, label.text, "middle", RED, "bold")
	end

	-- Régua em Z (a cada 50 studs, ou 100 se o mapa for muito longo).
	local step = if zMax - zMin > 700 then 100 else 50
	local rulerY = topY0 + topH
	local firstTick = math.ceil(zMin / step) * step
	for z = firstTick, zMax, step do
		add(`<line x1="{n(sx(z))}" y1="{n(topY0)}" x2="{n(sx(z))}" y2="{n(rulerY + 5)}" stroke="#888" stroke-width="0.6" stroke-opacity="0.5"/>`)
		text(sx(z), rulerY + 17, 10, `z={z}`, "middle", "#555")
	end
	for x = math.ceil(xMin / 10) * 10, xMax, 10 do
		if x % 20 == 0 then
			text(MARGIN_LEFT - 6, tx(x) + 3, 10, `x={x}`, "end", "#555")
			add(`<line x1="{MARGIN_LEFT - 3}" y1="{n(tx(x))}" x2="{MARGIN_LEFT}" y2="{n(tx(x))}" stroke="#888"/>`)
		end
	end
	if not killTop then
		text(MARGIN_LEFT + 6, topY0 + 14, 11, "sem água: abaixo da pista é vazio (cai até KillY)", "start", "#555")
	end
	add(`</g>`)

	-- ===== Vista de lado =====
	add(`<g id="side">`)
	text(MARGIN_LEFT, sideTitleY, 12, "Vista de lado (Z para a direita, Y para cima)", "start", "#333", "bold")
	add(`<rect x="{MARGIN_LEFT}" y="{n(sideY0)}" width="{n(viewWidth)}" height="{n(sideH)}" fill="#f1f0ea" stroke="#bbb"/>`)
	if killTop then
		add(
			`<rect x="{MARGIN_LEFT}" y="{n(sy(killTop))}" width="{n(viewWidth)}" height="{n(sy(yMin) - sy(killTop))}"`
				.. ` fill="{killColor}" fill-opacity="0.35"/>`
		)
		text(MARGIN_LEFT + 6, sy(killTop) + 13, 11, `{killName} (Kill) topo y={killTop}`, "start", "#0d4f78")
	end
	for y = math.ceil(yMin / 10) * 10, yMax, 10 do
		add(`<line x1="{MARGIN_LEFT}" y1="{n(sy(y))}" x2="{n(MARGIN_LEFT + viewWidth)}" y2="{n(sy(y))}" stroke="#000" stroke-opacity="{if y == 0 then "0.35" else "0.08"}"/>`)
		text(MARGIN_LEFT - 6, sy(y) + 3, 10, `y={y}`, "end", "#555")
	end
	local sideItems = table.clone(items)
	table.sort(sideItems, function(a, b)
		-- decoração solta (postes) primeiro, depois pista, depois obstáculos
		local function rank(item: Item): number
			if item.part.Name == "Post" then
				return 0
			end
			return if item.root then 2 else 1
		end
		if rank(a) ~= rank(b) then
			return rank(a) < rank(b)
		end
		return a.rect.minX < b.rect.minX
	end)
	for _, item in sideItems do
		local r = item.rect
		local stroke = if item.root then `stroke="{RED}" stroke-width="1.6"` else `stroke="#000" stroke-opacity="0.35" stroke-width="0.6"`
		local opacity = if item.part.Name == "Post" then 0.45 else item.opacity
		add(
			`<rect x="{n(sx(r.minZ))}" y="{n(sy(r.maxY))}" width="{n(math.max((r.maxZ - r.minZ) * scale, 0.8))}"`
				.. ` height="{n(math.max((r.maxY - r.minY) * scale, 0.8))}" fill="{item.color}" fill-opacity="{n(opacity)}" {stroke}/>`
		)
		-- Curso de plataformas móveis, prensa baixada e lançamento do trampolim.
		local sweep = item.part:GetAttribute("RouteSweep")
		if typeof(sweep) == "Vector3" then
			add(
				`<rect x="{n(sx(r.minZ + sweep.Z))}" y="{n(sy(r.maxY + sweep.Y))}" width="{n((r.maxZ - r.minZ) * scale)}"`
					.. ` height="{n((r.maxY - r.minY) * scale)}" fill="none" stroke="{BLUE}" stroke-width="1.4" stroke-dasharray="5 3"/>`
			)
		end
		if item.root and item.root:GetAttribute("Type") == "Press" and item.part.Name == "Head" then
			local drop = item.root:GetAttribute("Drop") or 0
			add(
				`<rect x="{n(sx(r.minZ))}" y="{n(sy(r.maxY - drop))}" width="{n((r.maxZ - r.minZ) * scale)}"`
					.. ` height="{n((r.maxY - r.minY) * scale)}" fill="none" stroke="{RED}" stroke-width="1.2" stroke-dasharray="5 3"/>`
			)
		end
		local launch = item.part:GetAttribute("RouteLaunch")
		if type(launch) == "number" then
			local zc = sx((r.minZ + r.maxZ) / 2)
			add(`<path d="M {n(zc)} {n(sy(r.maxY))} L {n(zc)} {n(sy(r.maxY) - 22)} M {n(zc - 4)} {n(sy(r.maxY) - 17)} L {n(zc)} {n(sy(r.maxY) - 23)} L {n(zc + 4)} {n(sy(r.maxY) - 17)}" stroke="{RED}" stroke-width="1.5" fill="none"/>`)
		end
	end
	for _, item in items do
		if item.part:HasTag("Checkpoint") then
			local r = item.rect
			text(sx((r.minZ + r.maxZ) / 2), sy(r.maxY) - 5, 12, `CP{item.part:GetAttribute("Index")}`, "middle", "#1b1b1b", "bold", true)
		end
	end
	add(`</g>`)

	-- ===== Legenda =====
	add(`<g id="legend" font-size="11">`)
	local lx, ly = MARGIN_LEFT, legendY
	add(`<rect x="{lx}" y="{ly - 12}" width="16" height="11" fill="#c9a26b" stroke="#000" stroke-opacity="0.35"/>`)
	text(lx + 22, ly - 3, 11, "peça da pista (cor real)")
	add(`<rect x="{lx + 190}" y="{ly - 12}" width="16" height="11" fill="#e8b94a" stroke="{RED}" stroke-width="1.8"/>`)
	text(lx + 212, ly - 3, 11, "obstáculo (contorno vermelho)")
	add(`<rect x="{lx + 420}" y="{ly - 12}" width="16" height="11" fill="none" stroke="{BLUE}" stroke-width="1.5" stroke-dasharray="4 2"/>`)
	text(lx + 442, ly - 3, 11, "curso da plataforma móvel")
	add(`<rect x="{lx + 620}" y="{ly - 12}" width="16" height="11" fill="none" stroke="{RED}" stroke-width="1.2" stroke-dasharray="4 2"/>`)
	text(lx + 642, ly - 3, 11, "alcance dos perigos / prensa baixada")
	add(`<rect x="{lx + 900}" y="{ly - 12}" width="16" height="11" fill="{killColor}" fill-opacity="0.4"/>`)
	text(lx + 922, ly - 3, 11, "zona de queda (Kill)")
	text(lx, ly + 18, 11, "CPn = checkpoint n | seta vermelha para cima = trampolim | escala: " .. n(scale) .. " px por stud | régua em studs", "start", "#444")
	text(lx, ly + 36, 11, "Gerado por tools/maplib/topview.luau a partir de build/maps/" .. map.Name .. ".rbxm", "start", "#888")
	add(`</g>`)
	add(`</svg>`)
	return table.concat(out, "\n") .. "\n"
end

if not fs.isDir(IN_DIR) then
	print(`pasta {IN_DIR} não existe: rode tools/build.sh antes`)
	process.exit(1)
end
if not fs.isDir(OUT_DIR) then
	fs.writeDir(OUT_DIR)
end

local names = fs.readDir(IN_DIR)
table.sort(names)
local written = 0
for _, name in names do
	if not name:match("%.rbxm$") then
		continue
	end
	local roots = roblox.deserializeModel(fs.readFile(`{IN_DIR}/{name}`))
	local map = roots[1]
	local path = `{OUT_DIR}/{map.Name}.svg`
	fs.writeFile(path, render(map))
	written += 1
	print(`vista {path}`)
end
print(`{written} vista(s) gerada(s) em {OUT_DIR}`)
if written == 0 then
	process.exit(1)
end
