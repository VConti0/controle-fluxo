-- Construtores dos obstáculos da Etapa 1 (docs/equipe1-pista.md, seções 2, 3.1 e 6). Cada um grava
-- exatamente o que a tabela de interface da seção 6 manda, com todos os atributos explícitos,
-- mesmo os iguais ao padrão. Peças de obstáculo ficam Anchored; só o servidor solta as móveis.
-- Nenhuma peça Deco entra em obstáculo móvel (Sweeper, MovingPlatform): o servidor só move
-- as peças exigidas, então uma Deco ficaria para trás.

local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Enum = roblox.Enum
local Color3 = roblox.Color3

-- Velocidade máxima da ponta do Sweeper (studs/s): acima disso o empurrão vira arremesso.
local SWEEPER_MAX_TIP_SPEED = 35
-- Limites de velocidade de esteira por direção (studs/s): contra o avanço o jogador anda a 16 - v.
local CONVEYOR_MAX_SPEED = { back = 10, forward = 12, left = 6, right = 6 }
local WALK_SPEED = 16
-- Velocidade máxima da superfície de tronco e da borda de disco (studs/s).
local LOG_MAX_SURFACE_SPEED = 8
local DISC_MAX_EDGE_SPEED = 12
local PENDULUM_FRAME_MARGIN = 2

local obstacles = {}

-- Peça dentro de um obstáculo. Deco* não tem consulta nem toque (CanQuery = CanTouch = false).
local function obstaclePart(self: any, root: any, spec: any): any
	spec.parent = root
	if spec.name:sub(1, 4) == "Deco" then
		spec.query = false
		spec.touch = false
		spec.collide = false
	end
	return self:_makePart(spec)
end

-- Fileira de centros em X, centrada em 0, para `cols` peças de largura `size` e vão `gapX`.
local function columnX(col: number, cols: number, size: number, gapX: number): number
	return (col - (cols + 1) / 2) * (size + gapX)
end

local function sectionOf(self: any, parts: { any }, z0: number, z1: number, step: number): any
	local minX, maxX = math.huge, -math.huge
	for _, part in parts do
		minX = math.min(minX, part.CFrame.Position.X - part.Size.X / 2)
		maxX = math.max(maxX, part.CFrame.Position.X + part.Size.X / 2)
	end
	local section = self:_section(parts[1], z0, z1 - z0, self.top, (minX + maxX) / 2, maxX - minX)
	section.parts = parts
	section.step = step
	return section
end

function obstacles.install(Map: any)
	-- Varredor: Hub em pé e Arm giratório; vai em `at` (topo do piso), não avança o cursor.
	function Map:sweeper(o: any): any
		assert(o.at and o.radius, "sweeper precisa de at e radius")
		local speed = o.speed or 90
		local armHeight = o.armHeight or 2
		assert(math.abs(speed) >= 20, `sweeper: |speed| deve ser pelo menos 20 graus/s, veio {speed}`)
		local tip = o.radius * math.rad(math.abs(speed))
		assert(
			tip <= SWEEPER_MAX_TIP_SPEED + 1e-9,
			`sweeper: ponta a {string.format("%.1f", tip)} studs/s, o máximo é {SWEEPER_MAX_TIP_SPEED}`
		)
		local lift = o.lift or 0
		assert(lift >= 0, "sweeper: lift não pode ser negativo")
		local root = self:_obstacle("Sweeper", "F", { Speed = speed })
		-- lift sobe Hub e Arm (0,2 sobre disco que gira, para o Hub não raspar nele)
		local floorY = o.at.Y + lift
		-- Hub não gira em Y e é bloco (não cilindro) para que seu UpVector seja o eixo vertical.
		local hubHeight = armHeight + 1.5
		obstaclePart(self, root, {
			name = "Hub",
			size = Vector3.new(2, hubHeight, 2),
			cframe = CFrame.new(o.at.X, floorY + hubHeight / 2, o.at.Z),
			color = self.theme.edge,
			material = self.theme.decorMaterial,
		})
		-- Fundo do braço a 0,75 do piso: dá para pular por cima.
		obstaclePart(self, root, {
			name = "Arm",
			size = Vector3.new(2 * o.radius, armHeight, 1.5),
			cframe = CFrame.new(o.at.X, floorY + 0.75 + armHeight / 2, o.at.Z),
			color = self.theme.hazard,
			material = Enum.Material.SmoothPlastic,
		})
		return root
	end

	-- Bate-estaca: Head começa no alto, com o fundo em at.Y + drop (at.Y = topo do piso).
	function Map:press(o: any): any
		assert(o.at, "press precisa de at")
		local size = o.size or Vector3.new(12, 8, 12)
		local drop = o.drop or 8
		assert(size.Y >= 8, `press: a cabeça precisa de altura >= 8, veio {size.Y}`)
		local root = self:_obstacle("Press", "C", {
			Drop = drop,
			Period = o.period or 3,
			Phase = o.phase or 0,
		})
		obstaclePart(self, root, {
			name = "Head",
			size = size,
			cframe = CFrame.new(o.at.X, o.at.Y + drop + size.Y / 2, o.at.Z),
			color = self.theme.hazard,
			material = Enum.Material.Metal,
		})
		-- Marca de perigo no piso, sob a cabeça.
		obstaclePart(self, root, {
			name = "DecoMark",
			size = Vector3.new(size.X, 0.1, size.Z),
			cframe = CFrame.new(o.at.X, o.at.Y + 0.05, o.at.Z),
			color = self.theme.accent,
			material = Enum.Material.SmoothPlastic,
			collide = false,
		})
		return root
	end

	-- Barcos: uma MovingPlatform por x, ida e volta ao longo do trecho. Avança `length`.
	function Map:shuttles(o: any): any
		assert(self.started, "chame startPad antes")
		self:_noFan()
		local length, size = o.length, o.size or 12
		local speed, wait = o.speed or 6, o.wait or 1.5
		assert(length and o.xs and #o.xs > 0, "shuttles precisa de length e xs")
		assert(size >= 12, `shuttles: o topo precisa de pelo menos 12x12, veio {size}`)
		local travel = length - size - 2
		assert(travel >= 4, `shuttles: curso de {travel} é menor que 4 (aumente length)`)
		local z0 = self.z
		self.step += 1
		local parts = {}
		for i, x in o.xs do
			local offset = Vector3.new(0, 0, travel)
			local root = self:_obstacle("MovingPlatform", "F", {
				Offset = offset,
				Speed = speed,
				Wait = wait,
				Phase = if o.phases then o.phases[i] or 0 else 0,
			})
			local platform = obstaclePart(self, root, {
				name = "Platform",
				size = Vector3.new(size, 1, size),
				-- borda próxima a 1 stud do trecho anterior; na outra ponta sobra 1 até o próximo
				cframe = CFrame.new(x, self.top - 0.5, z0 + 1 + size / 2),
				color = self.theme.accent,
				material = self.theme.decorMaterial,
				step = self.step,
			})
			platform:SetAttribute("RouteSweep", offset)
			table.insert(parts, platform)
		end
		self.z = z0 + length
		return sectionOf(self, parts, z0, z0 + length, self.step)
	end

	-- Tábuas podres: um FallingPlatform por ladrilho, uma fileira por passo, começando com vão gapZ.
	function Map:fallingTiles(o: any): any
		assert(self.started, "chame startPad antes")
		local tile, gapZ, gapX = o.tile or 8, o.gapZ or 2, o.gapX or 2
		assert(tile >= 8, `fallingTiles: ladrilho mínimo 8x8, veio {tile}`)
		local z0 = self.z
		local parts = {}
		for _ = 1, o.rows do
			self:gap(gapZ)
			self.step += 1
			for c = 1, o.cols do
				local root = self:_obstacle("FallingPlatform", "S", {
					Delay = o.delay or 0.8,
					Respawn = o.respawn or 4,
				})
				table.insert(parts, obstaclePart(self, root, {
					name = "Tile",
					size = Vector3.new(tile, 1, tile),
					cframe = CFrame.new(columnX(c, o.cols, tile, gapX), self.top - 0.5, self.z + tile / 2),
					color = self.theme.trackAlt,
					material = self.theme.decorMaterial,
					touch = true,
					step = self.step,
				}))
			end
			self.z += tile
		end
		return sectionOf(self, parts, z0, self.z, self.step)
	end

	-- Piso que some: um único DisappearingFloor; Slot = fileira % slots, uma fileira por passo.
	function Map:vanishingTiles(o: any): any
		assert(self.started, "chame startPad antes")
		local tile, gapZ, gapX = o.tile or 8, o.gapZ or 2, o.gapX or 2
		local slots, onFraction = o.slots or 2, o.onFraction or 0.65
		assert(onFraction >= 1 / slots + 0.1 - 1e-9, `vanishingTiles: onFraction {onFraction} < 1/slots + 0.1`)
		local z0 = self.z
		local root = self:_obstacle("DisappearingFloor", "C", {
			Period = o.period or 4,
			Slots = slots,
			OnFraction = onFraction,
			Phase = 0,
		})
		local parts = {}
		for r = 0, o.rows - 1 do
			self:gap(gapZ)
			self.step += 1
			for c = 1, o.cols do
				local part = obstaclePart(self, root, {
					name = "Tile",
					size = Vector3.new(tile, 1, tile),
					cframe = CFrame.new(columnX(c, o.cols, tile, gapX), self.top - 0.5, self.z + tile / 2),
					color = self.theme.accent,
					material = self.theme.trackMaterial,
					step = self.step,
				})
				part:SetAttribute("Slot", r % slots)
				table.insert(parts, part)
			end
			self.z += tile
		end
		return sectionOf(self, parts, z0, self.z, self.step)
	end

	-- Trampolins apoiados na faixa final do trecho atual; um passo com RouteLaunch. Não avança o cursor.
	function Map:trampolines(o: any): any
		assert(self.started and self.lastSection, "trampolines precisa de um trecho antes")
		self:_noFan()
		local size, power = o.size or 8, o.power or 90
		assert(size >= 8, `trampolines: pad mínimo 8x8, veio {size}`)
		local pz0 = self.z - size - 1
		assert(pz0 >= self.lastSection.z0, "trampolines: o trecho atual é curto demais para os pads")
		self.step += 1
		local parts = {}
		for _, x in o.xs do
			local root = self:_obstacle("Trampoline", "P", { Power = power })
			local pad = obstaclePart(self, root, {
				name = "Pad",
				size = Vector3.new(size, 1, size),
				cframe = CFrame.new(x, self.top + 0.5, pz0 + size / 2),
				color = self.theme.accent,
				material = Enum.Material.SmoothPlastic,
				step = self.step,
			})
			pad:SetAttribute("RouteLaunch", power)
			table.insert(parts, pad)
		end
		local section = sectionOf(self, parts, pz0, pz0 + size, self.step)
		section.top = self.top + 1
		return section
	end
	----------------------------------------------------------------------------
	-- Obstáculos das Etapas 2 e 3 (docs/equipe1-mapas.md, seções 1.1 e 1.2)
	----------------------------------------------------------------------------

	-- Seta em "V" no piso: duas barras de 3 studs que se encontram na ponta (tipX, tipZ) e abrem para
	-- trás; `yaw` é a direção para onde a seta aponta (0 = +Z).
	local function arrow(self: any, root: any, tipX: number, tipZ: number, y: number, yaw: number)
		for _, sign in { -1, 1 } do
			local a = yaw + sign * math.rad(40)
			local ux, uz = math.sin(a), math.cos(a)
			obstaclePart(self, root, {
				name = "DecoArrow",
				size = Vector3.new(0.6, 0.1, 3),
				cframe = CFrame.new(tipX - ux * 1.5, y, tipZ - uz * 1.5) * CFrame.Angles(0, a, 0),
				color = self.theme.edge,
				material = Enum.Material.SmoothPlastic,
			})
		end
	end

	-- Esteira: um Belt de `length` com a velocidade no atributo Velocity. Avança `length`.
	function Map:conveyor(o: any): any
		assert(self.started, "chame startPad antes")
		self:_noFan()
		assert(o.length and o.length > 0, "conveyor precisa de length")
		local speed, dir = o.speed or 8, o.dir or "back"
		local limit = CONVEYOR_MAX_SPEED[dir]
		assert(limit ~= nil, `conveyor: dir deve ser back, forward, left ou right, veio {dir}`)
		assert(speed > 0 and speed <= limit, `conveyor: speed {speed} fora de 0..{limit} para dir {dir}`)
		local width, x = o.width or self.width, o.x or 0
		local top = self.top + (o.rise or 0)
		local z0 = self.z
		self.step += 1
		local velocity = if dir == "back" then Vector3.new(0, 0, -speed)
			elseif dir == "forward" then Vector3.new(0, 0, speed)
			elseif dir == "left" then Vector3.new(-speed, 0, 0)
			else Vector3.new(speed, 0, 0)
		local root = self:_obstacle("Conveyor", "S", { Velocity = velocity })
		local belt = self:_slab({
			name = "Belt",
			parent = root,
			x = x,
			z0 = z0,
			length = o.length,
			width = width,
			top = top,
			color = self.theme.trackAlt,
			material = Enum.Material.DiamondPlate,
			step = self.step,
		})
		belt:SetAttribute("RouteDrift", velocity)
		-- Setas a cada 8 studs no eixo da esteira, centradas no trecho.
		local yaw = if dir == "forward" then 0 elseif dir == "back" then math.pi elseif dir == "right" then math.pi / 2 else -math.pi / 2
		local alongZ = dir == "forward" or dir == "back"
		local axisLength = if alongZ then o.length else width
		local count = math.max(1, math.floor(axisLength / 8))
		for i = 1, count do
			local offset = (i - (count + 1) / 2) * 8
			if alongZ then
				arrow(self, root, x, z0 + o.length / 2 + offset, top + 0.05, yaw)
			else
				arrow(self, root, x + offset, z0 + o.length / 2, top + 0.05, yaw)
			end
		end
		self.z = z0 + o.length
		self.top = top
		local section = self:_section(belt, z0, o.length, top, x, width)
		return section
	end

	-- Gelo: Surface de gelo (plano ou rampa), com Accel e RouteSlippery. Avança `length`.
	function Map:ice(o: any): any
		assert(self.started, "chame startPad antes")
		self:_noFan()
		assert(o.length and o.length > 0, "ice precisa de length")
		local accel, rise = o.accel or 12, o.rise or 0
		assert(math.abs(rise) / o.length <= 0.6 + 1e-9, `ice: rampa íngreme demais ({math.abs(rise) / o.length}, máx 0.6)`)
		local slippery = WALK_SPEED * WALK_SPEED / (2 * accel) + 2
		assert(o.length >= slippery - 1e-9, `ice: length {o.length} menor que o espaço de frenagem {slippery} (accel {accel})`)
		local width, x = o.width or self.width, o.x or 0
		local topStart = self.top
		local top = topStart + rise
		local z0 = self.z
		self.step += 1
		local root = self:_obstacle("Ice", "P", { Accel = accel })
		local surface
		if rise == 0 then
			surface = self:_slab({
				name = "Surface",
				parent = root,
				x = x,
				z0 = z0,
				length = o.length,
				width = width,
				top = top,
				color = self.theme.accent,
				material = Enum.Material.Ice,
				step = self.step,
			})
		else
			local size, cframe = self:_slope(x, topStart, rise, z0, o.length, width)
			surface = self:_makePart({
				name = "Surface",
				parent = root,
				size = size,
				cframe = cframe,
				color = self.theme.accent,
				material = Enum.Material.Ice,
				step = self.step,
			})
			surface:SetAttribute("RouteRamp", true)
		end
		surface:SetAttribute("RouteSlippery", slippery)
		self.z = z0 + o.length
		self.top = top
		local section = self:_section(surface, z0, o.length, top, x, width)
		if rise ~= 0 then
			section.top0 = topStart
		end
		return section
	end

	-- Troncos rolantes: `count` troncos em fila, cada um com `gap` antes e um `gap` no fim.
	function Map:logs(o: any): any
		assert(self.started, "chame startPad antes")
		self:_noFan()
		assert(o.count and o.count >= 1, "logs precisa de count")
		local d, gap, speed = o.diameter or 7, o.gap or 1.5, o.speed or 90
		local riseEach, width = o.riseEach or 0, o.width or self.width
		assert(d >= 6 and d <= 8, `logs: diâmetro {d} fora de 6..8`)
		assert(math.abs(riseEach) <= 1.5, `logs: |riseEach| {math.abs(riseEach)} acima de 1.5`)
		local surface = math.rad(math.abs(speed)) * d / 2
		assert(surface <= LOG_MAX_SURFACE_SPEED + 1e-9, `logs: superfície a {string.format("%.1f", surface)} studs/s, o máximo é {LOG_MAX_SURFACE_SPEED}`)
		local z0 = self.z
		local base = self.top
		local parts = {}
		for i = 1, o.count do
			self:gap(gap)
			self.step += 1
			local zc = self.z + d / 2
			local top = base + i * riseEach
			local root = self:_obstacle("RollingLog", "F", { Speed = speed })
			local log = obstaclePart(self, root, {
				name = "Log",
				shape = Enum.PartType.Cylinder,
				size = Vector3.new(width, d, d),
				cframe = CFrame.new(0, top - d / 2, zc),
				color = self.theme.trackAlt,
				material = Enum.Material.Wood,
				step = self.step,
			})
			-- o topo anda para -Z (contra o avanço) quando Speed > 0
			log:SetAttribute("RouteDrift", Vector3.new(0, 0, -math.rad(speed) * d / 2))
			for _, side in { -1, 1 } do
				obstaclePart(self, root, {
					name = "DecoAxle",
					size = Vector3.new(1, 1, 1),
					cframe = CFrame.new(side * (width / 2 + 1), top - d / 2, zc),
					color = self.theme.edge,
					material = self.theme.decorMaterial,
				})
			end
			table.insert(parts, log)
			self.z += d
			self.top = top
		end
		self:gap(gap)
		return sectionOf(self, parts, z0, self.z, self.step)
	end

	-- Carrosséis: `count` discos giratórios em fila, cada um com `gap` antes. Avança até o fim do último.
	function Map:discs(o: any): any
		assert(self.started, "chame startPad antes")
		self:_noFan()
		assert(o.count and o.count >= 1, "discs precisa de count")
		local d, gap, x = o.diameter or 24, o.gap or 3, o.x or 0
		assert(d >= 24, `discs: diâmetro {d} menor que 24 (largura para 50 jogadores)`)
		local z0 = self.z
		local parts = {}
		for i = 1, o.count do
			local speed = if o.speeds then o.speeds[i] else 30
			assert(speed ~= nil, `discs: falta a velocidade do disco {i}`)
			local edge = math.rad(math.abs(speed)) * d / 2
			assert(edge <= DISC_MAX_EDGE_SPEED + 1e-9, `discs: borda a {string.format("%.1f", edge)} studs/s, o máximo é {DISC_MAX_EDGE_SPEED}`)
			self:gap(gap)
			self.step += 1
			local zc = self.z + d / 2
			local root = self:_obstacle("RotatingDisc", "F", { Speed = speed })
			table.insert(parts, obstaclePart(self, root, {
				name = "Disc",
				shape = Enum.PartType.Cylinder,
				size = Vector3.new(1, d, d),
				-- eixo do cilindro vertical, topo em self.top
				cframe = CFrame.new(x, self.top - 0.5, zc) * CFrame.Angles(0, 0, math.pi / 2),
				color = if i % 2 == 1 then self.theme.accent else self.theme.hazard,
				material = self.theme.trackMaterial,
				step = self.step,
			}))
			self.z += d
		end
		return sectionOf(self, parts, z0, self.z, self.step)
	end

	-- Correntes de ar: uma zona por x, de `depth` studs, nos últimos studs do trecho atual. Não avança o
	-- cursor; o próximo trecho tem de ser floor{rise = rise}, sem gap, e a zona sobra 4 acima dele.
	function Map:fanLift(o: any): any
		assert(self.started and self.lastSection, "fanLift precisa de um trecho antes")
		self:_noFan()
		assert(o.xs and #o.xs > 0 and o.rise, "fanLift precisa de xs e rise")
		local width, depth, rise = o.width or 10, o.depth or 10, o.rise
		assert(rise >= 6 and rise <= 14, `fanLift: rise {rise} fora de 6..14`)
		local section = self.lastSection
		assert(section.z1 - section.z0 >= depth + 2, "fanLift: o trecho atual é curto demais para as zonas")
		self.step += 1
		local parts = {}
		for _, x in o.xs do
			local root = self:_obstacle("Fan", "P", { Strength = o.strength or 40, Accel = o.accel or 120 })
			local zone = obstaclePart(self, root, {
				name = "Zone",
				size = Vector3.new(width, rise + 4, depth),
				cframe = CFrame.new(x, self.top + (rise + 4) / 2, self.z - depth / 2),
				color = Color3.new(1, 1, 1),
				material = Enum.Material.SmoothPlastic,
				transparency = 0.9,
				collide = false,
				query = false,
				step = self.step,
			})
			zone:SetAttribute("RouteVolume", true)
			obstaclePart(self, root, {
				name = "DecoBlades",
				size = Vector3.new(width - 1, 0.4, depth - 1),
				cframe = CFrame.new(x, self.top + 0.2, self.z - depth / 2),
				color = self.theme.edge,
				material = Enum.Material.Metal,
			})
			table.insert(parts, zone)
		end
		local zones = sectionOf(self, parts, self.z - depth, self.z, self.step)
		self.lastSection = section
		self.fanPending = { rise = rise }
		return zones
	end

	-- Pêndulo: Pivot no alto, Arm e Bob; balança em X, atravessando a pista. Vai em `at`, não avança.
	-- `width` = largura do trecho embaixo (padrão: a do mapa); vale para o alcance e para a moldura.
	function Map:pendulum(o: any): any
		assert(o.at, "pendulum precisa de at")
		local length, angle = o.length or 14, o.angle or 45
		local bob = o.bob or Vector3.new(4, 4, 4)
		local width = o.width or self.width
		assert(length >= bob.Y + 8, `pendulum: length {length} menor que bob.Y + 8 ({bob.Y + 8})`)
		local lateral = (length - 1) * math.sin(math.rad(angle)) + bob.X / 2
		assert(lateral <= width / 2 + 1e-9, `pendulum: alcance lateral {string.format("%.1f", lateral)} passa da meia pista ({width / 2})`)
		local root = self:_obstacle("Pendulum", "F", {
			Angle = angle,
			Period = o.period or 3,
			Phase = o.phase or 0,
		})
		local t = o.at.Y
		obstaclePart(self, root, {
			name = "Pivot",
			size = Vector3.new(2, 2, 2),
			cframe = CFrame.new(o.at.X, t + length, o.at.Z),
			color = self.theme.edge,
			material = self.theme.decorMaterial,
		})
		local armLength = length - 1 - bob.Y
		obstaclePart(self, root, {
			name = "Arm",
			size = Vector3.new(0.8, armLength, 0.8),
			cframe = CFrame.new(o.at.X, t + (length + 1 + bob.Y) / 2, o.at.Z),
			color = self.theme.edge,
			material = self.theme.decorMaterial,
		})
		obstaclePart(self, root, {
			name = "Bob",
			size = bob,
			cframe = CFrame.new(o.at.X, t + 1 + bob.Y / 2, o.at.Z),
			color = self.theme.hazard,
			material = Enum.Material.Metal,
		})
		if o.frame ~= false then
			-- Os postes ficam fora da borda do trecho: descem até abaixo da superfície de queda (como os
			-- postes do piso), para não flutuar. No vazio (Void) não há onde apoiar: descem 20 studs.
			local kill = self.theme.kill
			local bottom = if kill.kind == "Void" then t - 20 else kill.top - 2
			local top = t + length + 1
			for _, side in { -1, 1 } do
				self:part({
					name = "DecoPendulumPost",
					size = Vector3.new(1.5, top - bottom, 1.5),
					cframe = CFrame.new(o.at.X + side * (width / 2 + PENDULUM_FRAME_MARGIN), (top + bottom) / 2, o.at.Z),
					collide = false,
					query = false,
				})
			end
			self:part({
				name = "DecoPendulumBeam",
				size = Vector3.new(width + 6, 1.5, 1.5),
				cframe = CFrame.new(o.at.X, t + length + 1.5, o.at.Z),
				collide = false,
				query = false,
			})
		end
		return root
	end

	-- Parede que empurra: Block recolhido fora da pista, no lado `side`, que avança `reach` em direção ao
	-- outro lado. Vai em `at` (ponto no eixo da pista), não avança.
	function Map:pushWall(o: any): any
		assert(o.at, "pushWall precisa de at")
		local side = o.side or -1
		assert(side == -1 or side == 1, "pushWall: side deve ser -1 ou 1")
		local size = o.size or Vector3.new(4, 6, 10)
		local reach = o.reach or 20
		assert(reach >= 4 and reach <= 30, `pushWall: reach {reach} fora de 4..30`)
		assert(reach <= self.width / 2 + 6, `pushWall: reach {reach} passa de meia pista + 6 ({self.width / 2 + 6})`)
		local root = self:_obstacle("PushWall", "F", {
			Offset = Vector3.new(-side * reach, 0, 0),
			OutSpeed = o.outSpeed or 20,
			BackSpeed = o.backSpeed or 6,
			Wait = o.wait or 2,
			HoldOut = o.holdOut or 0.5,
			Phase = o.phase or 0,
		})
		obstaclePart(self, root, {
			name = "Block",
			size = size,
			-- 0,25 acima do piso para não arrastar nele
			cframe = CFrame.new(side * (self.width / 2 + size.X / 2 + 0.5), o.at.Y + 0.25 + size.Y / 2, o.at.Z),
			color = self.theme.hazard,
			material = self.theme.decorMaterial,
		})
		return root
	end

	-- Laser: feixe Neon sem colisão, que pisca (Blink) ou varre (Sweep, com `offset` em Z). Vai em `at`.
	function Map:laser(o: any): any
		assert(o.at, "laser precisa de at")
		local mode, height = o.mode or "Blink", o.height or 2.5
		assert(mode == "Blink" or mode == "Sweep", `laser: mode deve ser Blink ou Sweep, veio {mode}`)
		assert(height >= 0.6 and height <= 4, `laser: height {height} fora de 0.6..4`)
		local offset = o.offset
		if mode == "Sweep" then
			assert(offset ~= nil, "laser: o modo Sweep exige offset")
			assert(offset.X == 0 and offset.Y == 0, "laser: o curso do Sweep é só em Z")
		end
		-- O feixe vai de borda a borda; com a margem de acerto do cliente (0,8) pega também quem anda
		-- na beirada. Emissores e trilhos ficam em cima do piso, na borda: nada flutua fora da pista.
		local span = o.span or self.width
		local attributes: { [string]: any } = {
			Mode = mode,
			Period = o.period or 3,
			OnFraction = o.onFraction or 0.5,
			Phase = o.phase or 0,
		}
		if mode == "Sweep" then
			attributes.Offset = offset
		end
		local root = self:_obstacle("Laser", "C", attributes)
		local y = o.at.Y + height
		obstaclePart(self, root, {
			name = "Beam",
			size = Vector3.new(span, 0.4, 0.4),
			cframe = CFrame.new(o.at.X, y, o.at.Z),
			color = self.theme.hazard,
			material = Enum.Material.Neon,
			collide = false,
			query = false,
		})
		for _, side in { -1, 1 } do
			if mode == "Blink" then
				obstaclePart(self, root, {
					name = "DecoEmitter",
					-- coluna do piso até 0,75 acima do feixe
					size = Vector3.new(1.5, height + 0.75, 1.5),
					cframe = CFrame.new(o.at.X + side * (span / 2 - 0.75), o.at.Y + (height + 0.75) / 2, o.at.Z),
					color = self.theme.edge,
					material = self.theme.decorMaterial,
				})
			else
				obstaclePart(self, root, {
					name = "DecoTrack",
					size = Vector3.new(0.5, 0.2, math.abs(offset.Z) + 1),
					cframe = CFrame.new(o.at.X + side * (span / 2 - 0.25), o.at.Y + 0.1, o.at.Z + offset.Z / 2),
					color = self.theme.edge,
					material = Enum.Material.SmoothPlastic,
				})
			end
		end
		return root
	end
end

return obstacles
