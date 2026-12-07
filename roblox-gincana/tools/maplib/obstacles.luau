-- Construtores dos obstáculos da Etapa 1 (docs/equipe1-pista.md, seções 2, 3.1 e 6). Cada um grava
-- exatamente o que a tabela de interface da seção 6 manda, com todos os atributos explícitos,
-- mesmo os iguais ao padrão. Peças de obstáculo ficam Anchored; só o servidor solta as móveis.
-- Nenhuma peça Deco entra em obstáculo móvel (Sweeper, MovingPlatform): o servidor só move
-- as peças exigidas, então uma Deco ficaria para trás.

local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Enum = roblox.Enum

-- Velocidade máxima da ponta do Sweeper (studs/s): acima disso o empurrão vira arremesso.
local SWEEPER_MAX_TIP_SPEED = 35

local obstacles = {}

-- Peça dentro de um obstáculo. Deco* não tem consulta nem toque (CanQuery = CanTouch = false).
local function obstaclePart(self: any, root: any, spec: any): any
	spec.parent = root
	if spec.name:sub(1, 4) == "Deco" then
		spec.query = false
		spec.touch = false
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
		local root = self:_obstacle("Sweeper", "F", { Speed = speed })
		local floorY = o.at.Y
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
end

return obstacles
