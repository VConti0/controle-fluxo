-- Biblioteca de construção de mapas (docs/equipe1-pista.md, seção 3).
-- Roda no Lune, em tempo de build: cada maps/*.luau usa um construtor com cursor que anda em +Z
-- e devolve o Model pronto, no formato de docs/CONTRATO.md. Nomes de etiquetas, atributos e
-- pastas são escritos como texto porque MapContract usa Vector3 global e não carrega no Lune.

local roblox = require("@lune/roblox")
local themes = require("@self/themes")
local rng = require("@self/rng")
local obstacles = require("@self/obstacles")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Enum = roblox.Enum

-- Limites do contrato (seção "Limites") e do Roblox.
local MAX_PARTS = 1500
local MAX_PHYSICS = 40
local MAX_PART_SIZE = 2048
local KILL_MARGIN = 150
local KILL_THICKNESS = 2
local POST_EVERY = 12
local RAMP_MAX_SLOPE = 0.6

local maplib = {}
maplib.themes = themes

-- Gerador com semente fixa, para o mapa sair igual a cada build.
function maplib.rng(seed: number)
	return rng.new(seed)
end

--------------------------------------------------------------------------------
-- Section: o que cada função de trecho devolve.
--------------------------------------------------------------------------------

local Section = {}
Section.__index = Section

-- Ponto no topo do trecho, a `dz` do início (e `dx` do centro em X). Em rampa (top0 ~= nil) a
-- altura é interpolada entre a ponta de entrada (top0) e a de saída (top).
function Section.at(self: any, dz: number?, dx: number?): any
	local z = dz or 0
	local y = self.top
	if self.top0 ~= nil and self.z1 > self.z0 then
		local t = math.clamp(z / (self.z1 - self.z0), 0, 1)
		y = self.top0 + (self.top - self.top0) * t
	end
	return Vector3.new(self.x + (dx or 0), y, self.z0 + z)
end

local function newSection(parts: { any }, z0: number, z1: number, top: number, minX: number, maxX: number, step: number): any
	return setmetatable({
		parts = parts,
		part = parts[1],
		z0 = z0,
		z1 = z1,
		top = top,
		x = (minX + maxX) / 2,
		width = maxX - minX,
		step = step,
	}, Section)
end

--------------------------------------------------------------------------------
-- Map
--------------------------------------------------------------------------------

local Map = {}
Map.__index = Map

local function folder(name: string, parent: any): any
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

function maplib.new(opts: any): any
	assert(type(opts) == "table", "maplib.new precisa de uma tabela de opções")
	assert(opts.name and opts.displayName, "maplib.new: name e displayName são obrigatórios")
	assert(opts.order and opts.timeLimit and opts.difficulty and opts.killY, "maplib.new: order, timeLimit, difficulty e killY são obrigatórios")
	assert(opts.killY < 0, "killY deve ser negativo")
	assert(opts.theme, "maplib.new: theme é obrigatório (maplib.themes.<Nome>)")

	local model = Instance.new("Model")
	model.Name = opts.name
	model:SetAttribute("DisplayName", opts.displayName)
	model:SetAttribute("Order", opts.order)
	model:SetAttribute("TimeLimit", opts.timeLimit)
	model:SetAttribute("Difficulty", opts.difficulty)
	model:SetAttribute("KillY", opts.killY)
	if opts.gravity ~= nil then
		model:SetAttribute("Gravity", opts.gravity)
	end

	local self = setmetatable({
		model = model,
		theme = opts.theme,
		width = opts.width or 40,
		posts = opts.posts == true,
		geometry = folder("Geometry", model),
		checkpoints = folder("Checkpoints", model),
		obstacles = folder("Obstacles", model),
		killZones = folder("KillZones", model),
		z = 0,
		top = 0.5,
		step = 0,
		checkpointCount = 0,
		physicsCount = 0,
		typeCounters = {},
		partCounters = {},
		started = false,
		finished = false,
		-- caixa de tudo que foi construído, para dimensionar a água
		bounds = { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge },
		lastSection = nil,
	}, Map)
	return self
end

-- Contador por nome base ("Floor1", "Floor2", ...).
function Map:_nextName(base: string): string
	local n = (self.partCounters[base] or 0) + 1
	self.partCounters[base] = n
	return `{base}{n}`
end

function Map:_track(part: any)
	local cf, size = part.CFrame, part.Size
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			local p = cf:PointToWorldSpace(Vector3.new(sx * size.X / 2, 0, sz * size.Z / 2))
			local b = self.bounds
			b.minX, b.maxX = math.min(b.minX, p.X), math.max(b.maxX, p.X)
			b.minZ, b.maxZ = math.min(b.minZ, p.Z), math.max(b.maxZ, p.Z)
		end
	end
end

-- Cria uma peça ancorada com o visual do tema. spec: name, parent, size, cframe, color, material,
-- transparency?, collide? (true), touch? (false), query? (true), shape?, class?, step?, track? (true).
function Map:_makePart(spec: any): any
	local part = Instance.new(spec.class or "Part")
	part.Name = spec.name
	part.Anchored = true
	if spec.shape then
		part.Shape = spec.shape
	end
	part.Size = spec.size
	part.CFrame = spec.cframe
	part.Color = spec.color
	part.Material = spec.material or self.theme.trackMaterial
	part.Transparency = spec.transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = spec.collide ~= false
	part.CanTouch = spec.touch == true
	part.CanQuery = spec.query ~= false
	if spec.step ~= nil then
		part:SetAttribute("RouteStep", spec.step)
	end
	part.Parent = spec.parent
	if spec.track ~= false then
		self:_track(part)
	end
	return part
end

-- Cria a raiz de um obstáculo em Obstacles (etiqueta Obstacle, Type, Atomic). family "F" conta
-- no limite de montagens com física do servidor.
function Map:_obstacle(kind: string, family: string, attributes: { [string]: any }): any
	local n = (self.typeCounters[kind] or 0) + 1
	self.typeCounters[kind] = n
	local root = Instance.new("Model")
	root.Name = `{kind}_{n}`
	root:SetAttribute("Type", kind)
	for name, value in attributes do
		root:SetAttribute(name, value)
	end
	root.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	root:AddTag("Obstacle")
	root.Parent = self.obstacles
	if family == "F" then
		self.physicsCount += 1
	end
	return root
end

-- Postes de decoração das bordas da laje até abaixo da água: a cada 12 studs, nos dois lados.
function Map:_posts(x: number, z0: number, length: number, width: number, slabBottom: number)
	if not self.posts then
		return
	end
	local bottom = self.theme.kill.top - 2
	local height = slabBottom - bottom
	local count = math.max(1, math.floor(length / POST_EVERY))
	-- centraliza a fileira de postes no trecho
	local first = z0 + (length - (count - 1) * POST_EVERY) / 2
	for i = 0, count - 1 do
		for _, side in { -1, 1 } do
			self:_makePart({
				name = "Post",
				parent = self.geometry,
				size = Vector3.new(2, height, 2),
				cframe = CFrame.new(x + side * (width / 2 - 1.5), slabBottom - height / 2, first + i * POST_EVERY),
				color = self.theme.decor,
				material = self.theme.decorMaterial,
				collide = false,
				query = false,
				track = false,
			})
		end
	end
end

-- Laje de `z0` a `z0+length`, com o topo em `top`. Base de floor/checkpoint/finish.
function Map:_slab(spec: any): any
	local thickness = spec.thickness or 1
	local part = self:_makePart({
		name = spec.name,
		parent = spec.parent,
		size = Vector3.new(spec.width, thickness, spec.length),
		cframe = CFrame.new(spec.x, spec.top - thickness / 2, spec.z0 + spec.length / 2),
		color = spec.color,
		material = spec.material,
		step = spec.step,
	})
	if spec.posts ~= false then
		self:_posts(spec.x, spec.z0, spec.length, spec.width, spec.top - thickness)
	end
	return part
end

function Map:_section(part: any, z0: number, length: number, top: number, x: number, width: number): any
	local section = newSection({ part }, z0, z0 + length, top, x - width / 2, x + width / 2, self.step)
	self.lastSection = section
	return section
end

-- Faz de conta que a corrente de ar (fanLift) ainda espera o seu piso: nenhum outro trecho pode
-- vir antes dele (docs/equipe1-mapas.md, seção 1.1).
function Map:_noFan()
	assert(self.fanPending == nil, "fanLift: o próximo trecho tem de ser floor{rise = rise}, sem gap")
end

-- Peça inclinada de uma rampa (seção 2.1 do projeto dos mapas): tamanho e CFrame de uma Part de
-- espessura 1 cujo topo vai de `topStart` (em z0) a `topStart + rise` (em z0 + length). Não usa
-- WedgePart porque a orientação da cunha não dá para conferir fora do Studio.
-- As duas arestas da face de cima ficam EXATAMENTE em (z0, topStart) e (z0 + length, topStart + rise):
-- o centro desce meia espessura na perpendicular da face (não na vertical). Assim nada da peça passa
-- por cima do piso vizinho nem além das pontas acima dele; só as arestas de baixo avançam sin(a)
-- stud, abaixo do topo, por dentro da laje vizinha (ou no vão).
function Map:_slope(x: number, topStart: number, rise: number, z0: number, length: number, width: number): (any, any)
	local a = math.atan2(rise, length)
	local size = Vector3.new(width, 1, math.sqrt(length * length + rise * rise))
	local center = Vector3.new(x, topStart + rise / 2 - 0.5 * math.cos(a), z0 + length / 2 + 0.5 * math.sin(a))
	local cframe = CFrame.new(center) * CFrame.Angles(-a, 0, 0)
	return size, cframe
end

--------------------------------------------------------------------------------
-- Trechos
--------------------------------------------------------------------------------

-- StartPad centrado em (0,0,0) com topo em 0.5 e, se gate, o StartGate logo depois dele.
function Map:startPad(o: any?): any
	local opts = o or {}
	assert(not self.started, "startPad só pode ser chamado uma vez, e primeiro")
	self.started = true
	local width, depth = opts.width or 48, opts.depth or 28
	local part = self:_slab({
		name = "StartPad",
		parent = self.model,
		x = 0,
		z0 = -depth / 2,
		length = depth,
		width = width,
		top = 0.5,
		color = self.theme.start,
		step = 0,
	})
	part:AddTag("StartPad")
	self.model.PrimaryPart = part
	if opts.gate ~= false then
		local gate = self:_makePart({
			name = "StartGate",
			parent = self.model,
			size = Vector3.new(width, 10, 1),
			cframe = CFrame.new(0, 0.5 + 5, depth / 2 + 0.5),
			color = self.theme.hazard,
			material = Enum.Material.ForceField,
			transparency = 0.4,
		})
		gate:AddTag("StartGate")
	end
	self.z = depth / 2
	self.top = 0.5
	self.step = 0
	return self:_section(part, -depth / 2, depth, 0.5, 0, width)
end

function Map:gap(length: number)
	assert(length >= 0, "gap precisa de comprimento não negativo")
	self:_noFan()
	self.z += length
end

function Map:floor(o: any): any
	assert(self.started, "chame startPad antes")
	assert(o.length and o.length > 0, "floor precisa de length")
	local pending = self.fanPending
	if pending ~= nil then
		assert(o.rise == pending.rise, `fanLift: o piso seguinte precisa de rise = {pending.rise}`)
		self.fanPending = nil
	end
	local width, x, thickness = o.width or self.width, o.x or 0, o.thickness or 1
	local top = self.top + (o.rise or 0)
	local z0 = self.z
	self.step += 1
	local part = self:_slab({
		name = o.name or self:_nextName("Floor"),
		parent = self.geometry,
		x = x,
		z0 = z0,
		length = o.length,
		width = width,
		top = top,
		thickness = thickness,
		color = o.color or self.theme.track,
		material = o.material,
		step = self.step,
		posts = o.posts,
	})
	if o.rails then
		-- Grade de proteção nas laterais, com colisão: o cais de entrada não derruba ninguém.
		for _, side in { -1, 1 } do
			self:_makePart({
				name = "Rail",
				parent = self.geometry,
				size = Vector3.new(0.5, 3, o.length),
				cframe = CFrame.new(x + side * (width / 2 - 0.25), top + 1.5, z0 + o.length / 2),
				color = self.theme.edge,
				material = self.theme.decorMaterial,
			})
		end
	end
	self.z = z0 + o.length
	self.top = top
	return self:_section(part, z0, o.length, top, x, width)
end

-- Rampa: Part inclinada (ver Map:_slope), subindo no sentido +Z; rise negativo desce.
function Map:ramp(o: any): any
	assert(self.started, "chame startPad antes")
	assert(o.length and o.length > 0 and o.rise and o.rise ~= 0, "ramp precisa de length e rise")
	assert(math.abs(o.rise) / o.length <= RAMP_MAX_SLOPE + 1e-9, `rampa íngreme demais: {math.abs(o.rise) / o.length} (máx {RAMP_MAX_SLOPE})`)
	self:_noFan()
	local width, x = o.width or self.width, o.x or 0
	local z0 = self.z
	local topStart = self.top
	self.step += 1
	local size, cframe = self:_slope(x, topStart, o.rise, z0, o.length, width)
	local part = self:_makePart({
		name = o.name or self:_nextName("Ramp"),
		parent = self.geometry,
		size = size,
		cframe = cframe,
		color = o.color or self.theme.trackAlt,
		step = self.step,
	})
	part:SetAttribute("RouteRamp", true)
	self.z = z0 + o.length
	self.top = topStart + o.rise
	local section = self:_section(part, z0, o.length, self.top, x, width)
	section.top0 = topStart
	return section
end

-- Várias peças paralelas no mesmo passo (vigas, pedras). Cada entrada: x, width, length,
-- rise = 0, zOffset = 0. O cursor vai até o fim da peça mais comprida e m.top ao maior topo.
function Map:row(entries: { any }): any
	assert(self.started, "chame startPad antes")
	self:_noFan()
	assert(#entries > 0, "row precisa de ao menos uma peça")
	local z0 = self.z
	self.step += 1
	local parts: { any } = {}
	local zEnd, topMax, minX, maxX = z0, -math.huge, math.huge, -math.huge
	for i, e in entries do
		local top = self.top + (e.rise or 0)
		local pz0 = z0 + (e.zOffset or 0)
		local part = self:_slab({
			name = e.name or `Row{self.step}_{i}`,
			parent = self.geometry,
			x = e.x,
			z0 = pz0,
			length = e.length,
			width = e.width,
			top = top,
			color = e.color or if i % 2 == 0 then self.theme.trackAlt else self.theme.track,
			step = self.step,
			posts = false,
		})
		table.insert(parts, part)
		zEnd = math.max(zEnd, pz0 + e.length)
		topMax = math.max(topMax, top)
		minX, maxX = math.min(minX, e.x - e.width / 2), math.max(maxX, e.x + e.width / 2)
	end
	self.z = zEnd
	self.top = topMax
	local section = newSection(parts, z0, zEnd, topMax, minX, maxX, self.step)
	self.lastSection = section
	return section
end

-- Açúcar de row: `count` vigas centradas em x = 0, com `spacing` entre centros.
function Map:beams(o: any): any
	local beamWidth = o.beamWidth or 3
	assert(o.count and o.count >= 1 and o.length and o.spacing, "beams precisa de count, length e spacing")
	assert(o.spacing > beamWidth, "spacing menor que a largura da viga")
	local entries = {}
	for i = 1, o.count do
		table.insert(entries, { x = (i - (o.count + 1) / 2) * o.spacing, width = beamWidth, length = o.length })
	end
	return self:row(entries)
end

-- Pedras: uma fileira por passo, cada fileira começa depois de um vão gapZ.
function Map:stones(o: any): any
	local size, gapZ, gapX = o.size or 8, o.gapZ or 3, o.gapX or 2
	local section
	for _ = 1, o.rows do
		self:gap(gapZ)
		local entries = {}
		for c = 1, o.cols do
			table.insert(entries, { x = (c - (o.cols + 1) / 2) * (size + gapX), width = size, length = size })
		end
		section = self:row(entries)
	end
	return section
end

function Map:checkpoint(o: any?): any
	local opts = o or {}
	assert(self.started, "chame startPad antes")
	self:_noFan()
	local length = opts.length or 12
	local width = opts.width or math.max(self.width, 40)
	local top = self.top + (opts.rise or 0)
	local z0 = self.z
	self.step += 1
	self.checkpointCount += 1
	local part = self:_slab({
		name = `Checkpoint{self.checkpointCount}`,
		parent = self.checkpoints,
		x = 0,
		z0 = z0,
		length = length,
		width = width,
		top = top,
		color = self.theme.checkpoint,
		step = self.step,
	})
	part:AddTag("Checkpoint")
	part:SetAttribute("Index", self.checkpointCount)
	self.z = z0 + length
	self.top = top
	return self:_section(part, z0, length, top, 0, width)
end

function Map:finish(o: any?): any
	local opts = o or {}
	assert(self.started, "chame startPad antes")
	assert(not self.finished, "finish só pode ser chamado uma vez")
	self:_noFan()
	self.finished = true
	local length = opts.length or 16
	local width = opts.width or math.max(self.width, 40)
	local top = self.top + (opts.rise or 0)
	local z0 = self.z
	self.step += 1
	local part = self:_slab({
		name = "Finish",
		parent = self.model,
		x = 0,
		z0 = z0,
		length = length,
		width = width,
		top = top,
		color = self.theme.finish,
		step = self.step,
	})
	part:AddTag("Finish")
	self.z = z0 + length
	self.top = top
	return self:_section(part, z0, length, top, 0, width)
end

-- Decoração ou parede fora da rota: vai em Geometry, sem RouteStep.
function Map:part(o: any): any
	assert(o.size and o.cframe, "part precisa de size e cframe")
	return self:_makePart({
		name = o.name or self:_nextName("Part"),
		parent = self.geometry,
		size = o.size,
		cframe = o.cframe,
		color = o.color or self.theme.decor,
		material = o.material or self.theme.decorMaterial,
		transparency = o.transparency,
		collide = o.collide,
		query = o.query,
		shape = o.shape,
	})
end

--------------------------------------------------------------------------------
-- build
--------------------------------------------------------------------------------

function Map:_buildKillZones()
	local kill = self.theme.kill
	if kill.kind == "Void" then
		return -- só vale a altura KillY
	end
	local b = self.bounds
	local minX, maxX = b.minX - KILL_MARGIN, b.maxX + KILL_MARGIN
	local minZ, maxZ = b.minZ - KILL_MARGIN, b.maxZ + KILL_MARGIN
	-- A peça não passa de 2048 por lado: divide em blocos iguais quando necessário.
	local nx = math.ceil((maxX - minX) / MAX_PART_SIZE)
	local nz = math.ceil((maxZ - minZ) / MAX_PART_SIZE)
	local sx, sz = (maxX - minX) / nx, (maxZ - minZ) / nz
	local count = 0
	for ix = 0, nx - 1 do
		for iz = 0, nz - 1 do
			count += 1
			local part = Instance.new("Part")
			part.Name = `{kill.kind}{count}`
			part.Shape = Enum.PartType.Block
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = true
			part.CanQuery = false
			part.Size = Vector3.new(sx, KILL_THICKNESS, sz)
			part.CFrame = CFrame.new(minX + sx * (ix + 0.5), kill.top - KILL_THICKNESS / 2, minZ + sz * (iz + 0.5))
			part.Color = kill.color
			part.Material = kill.material
			part.Transparency = kill.transparency
			part:AddTag("Kill")
			part.Parent = self.killZones
		end
	end
end

-- Configuration "Theme" com os atributos de Lighting e, se houver, uma Atmosphere (seção 3.4).
function Map:_buildTheme()
	local theme = self.theme
	if theme.atmosphere then
		-- O Roblox ignora a névoa de Lighting quando há Atmosphere: só a Atmosphere vale.
		for _, name in { "FogStart", "FogEnd", "FogColor" } do
			assert(theme.lighting[name] == nil, `tema com Atmosphere não pode ter {name} (o Roblox o ignora)`)
		end
	end
	local config = Instance.new("Configuration")
	config.Name = "Theme"
	for name, value in theme.lighting do
		config:SetAttribute(name, value)
	end
	if theme.atmosphere then
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Name = "Atmosphere"
		for name, value in theme.atmosphere do
			(atmosphere :: any)[name] = value
		end
		atmosphere.Parent = config
	end
	config.Parent = self.model
end

function Map:build(): any
	assert(self.started, "mapa sem startPad")
	assert(self.finished, "mapa sem finish")
	assert(self.checkpointCount >= 1, "mapa sem checkpoint")
	self:_noFan()
	assert(
		self.physicsCount <= MAX_PHYSICS,
		`{self.physicsCount} obstáculos com física no servidor, o limite é {MAX_PHYSICS}`
	)
	self:_buildKillZones()
	self:_buildTheme()
	local parts = 0
	for _, inst in self.model:GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= MAX_PARTS, `{parts} peças, o limite é {MAX_PARTS}`)
	return self.model
end

obstacles.install(Map)

return maplib
