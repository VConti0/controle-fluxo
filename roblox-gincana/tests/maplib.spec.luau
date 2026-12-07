-- Testes da biblioteca de mapas: cursor, trechos, limites, zonas de queda, tema e o que cada
-- construtor de obstáculo grava (tabela de interface de docs/equipe1-pista.md, seção 6).

local roblox = require("@lune/roblox")
local maplib = require("../tools/maplib")
local contractCheck = require("../tools/lib/contract-check")

local Vector3 = roblox.Vector3
local Enum = roblox.Enum

-- O Schema é do outro implementador; sem ele os testes que o usam são pulados.
local loaded, Schema = pcall(require, "../src/shared/Obstacles/Schema")
if not loaded then
	Schema = nil
end

local function newMap(extra: any?): any
	local opts = {
		name = "Lib",
		displayName = "Lib",
		order = 1,
		timeLimit = 60,
		difficulty = 1,
		killY = -40,
		theme = maplib.themes.Pier,
	}
	for key, value in extra or {} do
		opts[key] = value
	end
	local m = maplib.new(opts)
	m:startPad({})
	return m
end

local function expectError(fn: () -> (), fragment: string)
	local ok, err = pcall(fn)
	assert(not ok, `esperava erro contendo "{fragment}", mas não houve erro`)
	assert(tostring(err):find(fragment, 1, true), `esperava erro contendo "{fragment}", veio: {err}`)
end

local function near(a: number, b: number, label: string)
	assert(math.abs(a - b) < 1e-6, `{label}: esperava {b}, veio {a}`)
end

local function obstaclesOf(map: any, kind: string): { any }
	local list = {}
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == kind then
			table.insert(list, root)
		end
	end
	return list
end

local tests = {}

tests["startPad: centrado, topo 0.5, etiqueta, PrimaryPart e passo 0"] = function()
	local m = newMap()
	local pad = m.model.StartPad
	assert(pad:HasTag("StartPad") and m.model.PrimaryPart == pad)
	near(pad.Size.X, 48, "largura")
	near(pad.Size.Z, 28, "profundidade")
	near(pad.CFrame.Position.Y + pad.Size.Y / 2, 0.5, "topo")
	assert(pad:GetAttribute("RouteStep") == 0)
	near(m.z, 14, "cursor depois do pad")
	local gate = m.model.StartGate
	assert(gate:HasTag("StartGate"))
	near(gate.CFrame.Position.Z, 14.5, "portão em z = depth/2 (+ meia espessura)")
end

tests["floor, gap e Section.at andam com o cursor"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	near(deck.z0, 14, "z0")
	near(deck.z1, 54, "z1")
	near(m.z, 54, "cursor")
	local p = deck:at(20)
	near(p.Z, 34, "at.Z")
	near(p.Y, 0.5, "at.Y")
	near(deck:at(5, 3).X, 3, "at.X com dx")
	m:gap(3)
	near(m.z, 57, "cursor depois de gap")
	local second = m:floor({ length = 12, rise = 2 })
	near(second.top, 2.5, "topo com rise")
	near(m.top, 2.5, "m.top")
	assert(second.step == 2 and m.step == 2)
end

tests["floor grava RouteStep na peca e coloca em Geometry"] = function()
	local m = newMap()
	m:floor({ length = 10 })
	local part = m.model.Geometry.Floor1
	assert(part:GetAttribute("RouteStep") == 1)
	assert(part.Anchored and part.CanCollide)
end

tests["checkpoint numera sozinho e fica em Checkpoints"] = function()
	local m = newMap()
	m:checkpoint({})
	m:gap(2)
	m:checkpoint({ length = 14 })
	local cps = m.model.Checkpoints
	assert(cps.Checkpoint1:GetAttribute("Index") == 1 and cps.Checkpoint2:GetAttribute("Index") == 2)
	assert(cps.Checkpoint1:HasTag("Checkpoint"))
	near(cps.Checkpoint1.Size.X, 40, "largura mínima 40")
	near(cps.Checkpoint2.Size.Z, 14, "profundidade")
end

tests["beams: cinco vigas em x = -16, -8, 0, 8, 16 no mesmo passo"] = function()
	local m = newMap()
	local section = m:beams({ count = 5, beamWidth = 3, length = 30, spacing = 8 })
	assert(#section.parts == 5)
	local xs = {}
	for _, part in section.parts do
		table.insert(xs, part.CFrame.Position.X)
		assert(part:GetAttribute("RouteStep") == 1)
		near(part.Size.X, 3, "largura da viga")
	end
	table.sort(xs)
	for i, expected in { -16, -8, 0, 8, 16 } do
		near(xs[i], expected, `viga {i}`)
	end
	near(m.z, 14 + 30, "cursor")
end

tests["row: m.top fica no maior topo e o cursor no fim da peca mais longa"] = function()
	local m = newMap()
	m:row({ { x = -10, width = 8, length = 5, rise = 1 }, { x = 10, width = 8, length = 9, zOffset = 2 } })
	near(m.top, 1.5, "topo")
	near(m.z, 14 + 11, "cursor")
end

tests["stones: uma fileira por passo, comecando com vao"] = function()
	local m = newMap()
	m:stones({ rows = 3, cols = 2, size = 8, gapZ = 3, gapX = 2 })
	assert(m.step == 3)
	near(m.z, 14 + 3 * 11, "cursor")
end

tests["ramp: marca RouteRamp e recusa inclinacao acima de 0,6"] = function()
	local m = newMap()
	local up = m:ramp({ length = 20, rise = 8 })
	assert(up.part.ClassName == "Part" and up.part:GetAttribute("RouteRamp") == true)
	near(m.top, 8.5, "topo depois da rampa")
	expectError(function()
		m:ramp({ length = 10, rise = 7 })
	end, "íngreme")
end

tests["part: decoracao em Geometry, fora da rota"] = function()
	local m = newMap()
	local part = m:part({ size = Vector3.new(2, 2, 2), cframe = roblox.CFrame.new(50, 0, 0), collide = false })
	assert(part.Parent == m.model.Geometry and part:GetAttribute("RouteStep") == nil and not part.CanCollide)
end

tests["build: recusa mapa sem chegada, sem checkpoint e com mais de 40 fisicos"] = function()
	local noFinish = newMap()
	noFinish:checkpoint({})
	expectError(function()
		noFinish:build()
	end, "sem finish")

	local noCheckpoint = newMap()
	noCheckpoint:finish({})
	expectError(function()
		noCheckpoint:build()
	end, "sem checkpoint")

	local many = newMap()
	local deck = many:floor({ length = 20 })
	for _ = 1, 41 do
		many:sweeper({ at = deck:at(10), radius = 4, speed = 40 })
	end
	many:checkpoint({})
	many:finish({})
	expectError(function()
		many:build()
	end, "41 obstáculos com física")
end

tests["build: agua vira Kill com CanTouch, sem colisao, no topo do tema"] = function()
	local m = newMap()
	m:checkpoint({})
	m:finish({})
	local map = m:build()
	local kills = map.KillZones:GetChildren()
	assert(#kills == 1)
	local kill = kills[1]
	assert(kill:HasTag("Kill") and kill.CanTouch and not kill.CanCollide and kill.Anchored)
	assert(kill.Shape == Enum.PartType.Block)
	near(kill.CFrame.Position.Y + kill.Size.Y / 2, -8, "topo da água")
	-- cobre a pista com 150 de margem
	assert(kill.Size.Z >= 28 + 150 * 2 and kill.Size.X >= 48 + 150 * 2)
end

tests["build: tema Void nao cria peca Kill"] = function()
	local m = newMap({ theme = maplib.themes.Sky })
	m:checkpoint({})
	m:finish({})
	assert(#m:build().KillZones:GetChildren() == 0)
end

tests["build: divide a agua em blocos de no maximo 2048"] = function()
	local m = newMap()
	for _ = 1, 5 do
		m:floor({ length = 1000 })
	end
	m:checkpoint({})
	m:finish({})
	local kills = m:build().KillZones:GetChildren()
	assert(#kills > 1, "esperava vários blocos")
	for _, kill in kills do
		assert(kill.Size.X <= 2048 and kill.Size.Z <= 2048, "bloco maior que 2048")
	end
end

tests["build: cria Configuration Theme com Lighting e Atmosphere"] = function()
	local m = newMap()
	m:checkpoint({})
	m:finish({})
	local theme = m:build().Theme
	assert(theme.ClassName == "Configuration")
	-- com Atmosphere o Roblox ignora a névoa de Lighting: o tema não carrega Fog*
	assert(theme:GetAttribute("ClockTime") == 13 and theme:GetAttribute("FogEnd") == nil)
	assert(theme.Atmosphere:IsA("Atmosphere") and theme.Atmosphere.Density == 0.25)
end

tests["mapa gerado pelo maplib passa no validador do contrato"] = function()
	local m = newMap()
	m:floor({ length = 20 })
	m:checkpoint({})
	m:finish({})
	local problems = contractCheck(m:build())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["rng: mesma semente, mesma sequencia, valores em [0,1)"] = function()
	local a, b = maplib.rng(42), maplib.rng(42)
	for _ = 1, 100 do
		local x = a:next()
		assert(x == b:next() and x >= 0 and x < 1)
	end
	assert(maplib.rng(1):next() ~= maplib.rng(2):next())
	local r = maplib.rng(7)
	for _ = 1, 100 do
		local v = r:int(3, 5)
		assert(v >= 3 and v <= 5 and v % 1 == 0)
	end
end

-- Obstáculos ------------------------------------------------------------------

tests["sweeper grava Type e Speed, Hub e Arm, e conta como fisico"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	m:sweeper({ at = deck:at(20), radius = 18, speed = 70 })
	local root = obstaclesOf(m.model, "Sweeper")[1]
	assert(root.Name == "Sweeper_1" and root:HasTag("Obstacle"))
	assert(root.ModelStreamingMode == Enum.ModelStreamingMode.Atomic)
	assert(root:GetAttribute("Speed") == 70)
	near(root.Arm.Size.X, 36, "Arm 2*radius")
	near(root.Arm.CFrame.Position.Y - root.Arm.Size.Y / 2, 0.5 + 0.75, "fundo do Arm a 0,75 do piso")
	near(root.Hub.CFrame.Position.Y - root.Hub.Size.Y / 2, 0.5, "Hub apoiado no piso")
	-- UpVector do Hub é o eixo vertical lido pelo servidor
	near(root.Hub.CFrame.UpVector.Y, 1, "UpVector do Hub")
	assert(m.physicsCount == 1)
	assert(root.Hub.Anchored and root.Arm.Anchored and not root.Arm.CanTouch)
end

tests["sweeper recusa ponta acima de 35 studs/s e velocidade abaixo de 20"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	expectError(function()
		m:sweeper({ at = deck:at(20), radius = 18, speed = 120 })
	end, "ponta")
	expectError(function()
		m:sweeper({ at = deck:at(20), radius = 18, speed = 10 })
	end, "pelo menos 20")
end

tests["press: Head com fundo em at.Y + drop e Deco sem consulta nem toque"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	m:press({ at = deck:at(20, 13), drop = 8, period = 3, phase = 0.33 })
	local root = obstaclesOf(m.model, "Press")[1]
	assert(root:GetAttribute("Drop") == 8 and root:GetAttribute("Period") == 3 and root:GetAttribute("Phase") == 0.33)
	near(root.Head.CFrame.Position.Y - root.Head.Size.Y / 2, 0.5 + 8, "fundo da cabeça")
	near(root.Head.CFrame.Position.X, 13, "x")
	assert(root.Head.CanCollide and not root.Head.CanTouch)
	for _, child in root:GetChildren() do
		if child.Name:sub(1, 4) == "Deco" then
			assert(not child.CanQuery and not child.CanTouch, "Deco deve ter CanQuery e CanTouch falsos")
		end
	end
	assert(m.physicsCount == 0)
	expectError(function()
		m:press({ at = deck:at(20), size = Vector3.new(12, 6, 12) })
	end, "altura >= 8")
end

tests["shuttles: um MovingPlatform por x, Offset, vao de 1 e cursor avanca length"] = function()
	local m = newMap()
	m:floor({ length = 12 })
	local startZ = m.z
	m:shuttles({ length = 30, size = 12, xs = { -14, 0, 14 }, speed = 6, wait = 1.5, phases = { 0, 0.33, 0.66 } })
	local list = obstaclesOf(m.model, "MovingPlatform")
	assert(#list == 3 and m.physicsCount == 3)
	for i, root in list do
		local p = root.Platform
		assert(root.Name == `MovingPlatform_{i}`)
		assert(root:GetAttribute("Offset") == Vector3.new(0, 0, 16))
		assert(root:GetAttribute("Speed") == 6 and root:GetAttribute("Wait") == 1.5)
		assert(root:GetAttribute("Phase") == ({ 0, 0.33, 0.66 })[i])
		assert(p:GetAttribute("RouteSweep") == Vector3.new(0, 0, 16))
		assert(p:GetAttribute("RouteStep") == 2)
		near(p.CFrame.Position.Z - p.Size.Z / 2, startZ + 1, "borda próxima a 1 do trecho anterior")
		near(p.CFrame.Position.Y + p.Size.Y / 2, 0.5, "topo = m.top")
		assert(p.Size.X == 12 and p.Size.Z == 12)
	end
	near(m.z, startZ + 30, "cursor")
	-- na outra ponta sobra 1 stud até o próximo trecho
	near(startZ + 1 + 16 + 12, startZ + 30 - 1, "ponta final a 1 do fim")
	expectError(function()
		m:shuttles({ length = 30, size = 10, xs = { 0 } })
	end, "12x12")
end

tests["fallingTiles: um FallingPlatform por ladrilho, quatro fileiras, Tile com CanTouch"] = function()
	local m = newMap()
	m:checkpoint({})
	local z0 = m.z
	m:fallingTiles({ rows = 4, cols = 4, tile = 8, gapZ = 2, gapX = 2 })
	local list = obstaclesOf(m.model, "FallingPlatform")
	assert(#list == 16)
	near(m.z, z0 + 4 * 8 + 4 * 2, "cursor")
	assert(m.step == 1 + 4, "checkpoint + um passo por fileira")
	local xs = {}
	for _, root in list do
		assert(root:GetAttribute("Delay") == 0.8 and root:GetAttribute("Respawn") == 4)
		assert(root.Tile.CanTouch and root.Tile.CanCollide)
		xs[root.Tile.CFrame.Position.X] = true
	end
	for _, x in { -15, -5, 5, 15 } do
		assert(xs[x], `faltou coluna em x={x}`)
	end
	assert(m.physicsCount == 0)
end

tests["vanishingTiles: um unico DisappearingFloor com Slot alternando por fileira"] = function()
	local m = newMap()
	m:vanishingTiles({ rows = 4, cols = 4, tile = 8, gapZ = 2, gapX = 2, period = 4, slots = 2, onFraction = 0.65 })
	local list = obstaclesOf(m.model, "DisappearingFloor")
	assert(#list == 1)
	local root = list[1]
	assert(root:GetAttribute("Period") == 4 and root:GetAttribute("Slots") == 2 and root:GetAttribute("OnFraction") == 0.65)
	assert(root:GetAttribute("Phase") == 0)
	local tiles = root:GetChildren()
	assert(#tiles == 16)
	for _, tile in tiles do
		assert(tile.Name == "Tile")
		assert(tile:GetAttribute("Slot") == (tile:GetAttribute("RouteStep") - 1) % 2, "Slot = fileira % slots")
	end
	-- fileiras vizinhas têm Slots diferentes
	local slotByStep = {}
	for _, tile in tiles do
		slotByStep[tile:GetAttribute("RouteStep")] = tile:GetAttribute("Slot")
	end
	for step = 1, 3 do
		assert(slotByStep[step] ~= slotByStep[step + 1], "fileiras vizinhas com o mesmo Slot")
	end
	expectError(function()
		m:vanishingTiles({ rows = 1, cols = 1, slots = 4, onFraction = 0.3 })
	end, "onFraction")
end

tests["trampolines: pads na faixa final, RouteLaunch, passo proprio, cursor parado"] = function()
	local m = newMap()
	m:gap(2)
	m:floor({ length = 12 })
	local z = m.z
	m:trampolines({ xs = { -12, 0, 12 }, size = 8, power = 90 })
	near(m.z, z, "cursor não avança")
	local list = obstaclesOf(m.model, "Trampoline")
	assert(#list == 3)
	for _, root in list do
		local pad = root.Pad
		assert(root:GetAttribute("Power") == 90 and pad:GetAttribute("RouteLaunch") == 90)
		near(pad.CFrame.Position.Z + pad.Size.Z / 2, z - 1, "pad termina 1 antes do fim")
		near(pad.CFrame.Position.Y + pad.Size.Y / 2, 1.5, "topo do pad")
		assert(pad.Size.X == 8 and pad.Size.Z == 8)
	end
	assert(m.step == 2, "floor (1) + pads (2)")
end

tests["todo obstaculo passa no Schema do Sonnet 1 (se existir)"] = function()
	if not Schema then
		return
	end
	local m = newMap()
	local deck = m:floor({ length = 40 })
	m:sweeper({ at = deck:at(20), radius = 18, speed = 70 })
	m:press({ at = deck:at(30, 5) })
	m:shuttles({ length = 30, size = 12, xs = { -14, 14 } })
	m:fallingTiles({ rows = 2, cols = 2 })
	m:vanishingTiles({ rows = 2, cols = 2 })
	m:trampolines({ xs = { 0 } })
	local count = 0
	for _, root in m.model.Obstacles:GetChildren() do
		local problems = Schema.validate(root)
		assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		count += 1
	end
	assert(count > 6)
end

tests["o mesmo mapa gera a mesma estrutura duas vezes"] = function()
	local function dump(map: any): string
		local lines = {}
		for _, inst in map:GetDescendants() do
			local line = `{inst:GetFullName()}`
			if inst:IsA("BasePart") then
				line ..= ` {inst.Size} {inst.CFrame.Position}`
			end
			table.insert(lines, line)
		end
		return table.concat(lines, "\n")
	end
	local build = require("../maps/01_pier")
	assert(dump(build()) == dump(build()), "o Píer mudou entre dois builds")
end

--------------------------------------------------------------------------------
-- Rodada A do projeto dos mapas (docs/equipe1-mapas.md, seções 1 e 2)
--------------------------------------------------------------------------------

local function sizeEq(a: any, b: any): boolean
	return math.abs(a.X - b.X) < 1e-3 and math.abs(a.Y - b.Y) < 1e-3 and math.abs(a.Z - b.Z) < 1e-3
end

-- float32: as posições e tamanhos das peças voltam arredondados.
local function nearf(a: number, b: number, label: string)
	assert(math.abs(a - b) < 1e-3, `{label}: esperava {b}, veio {a}`)
end

local function pointY(part: any, local_: any): number
	return part.CFrame:PointToWorldSpace(local_).Y
end

local function first(map: any, kind: string): any
	local list = obstaclesOf(map, kind)
	assert(#list >= 1, `sem obstáculo {kind}`)
	return list[1]
end

tests["ramp: Part inclinada com o topo em T e T + rise nas duas pontas (subindo e descendo)"] = function()
	local m = newMap()
	local up = m:ramp({ length = 20, rise = 5 })
	local size = up.part.Size
	nearf(size.X, 40, "largura")
	nearf(size.Y, 1, "espessura")
	nearf(size.Z, math.sqrt(20 * 20 + 25), "comprimento inclinado")
	assert(math.abs(pointY(up.part, Vector3.new(0, 0.5, -size.Z / 2)) - 0.5) < 0.05, "ponta baixa")
	assert(math.abs(pointY(up.part, Vector3.new(0, 0.5, size.Z / 2)) - 5.5) < 0.05, "ponta alta")
	nearf(m.top, 5.5, "topo depois da rampa")
	local down = m:ramp({ length = 20, rise = -5 })
	local dsize = down.part.Size
	assert(math.abs(pointY(down.part, Vector3.new(0, 0.5, -dsize.Z / 2)) - 5.5) < 0.05, "ponta alta da descida")
	assert(math.abs(pointY(down.part, Vector3.new(0, 0.5, dsize.Z / 2)) - 0.5) < 0.05, "ponta baixa da descida")
	nearf(m.top, 0.5, "topo depois da descida")
end

tests["ramp: arestas de cima exatamente nas pontas e nenhum canto acima do piso vizinho fora delas"] = function()
	for _, rise in { 5, -5, 9, -9 } do
		local m = newMap()
		m:floor({ length = 10, rise = if rise < 0 then -rise else 0 })
		local z0, t0 = m.z, m.top
		local r = m:ramp({ length = 20, rise = rise })
		local part = r.part
		local back = part.CFrame:PointToWorldSpace(Vector3.new(0, 0.5, -part.Size.Z / 2))
		local front = part.CFrame:PointToWorldSpace(Vector3.new(0, 0.5, part.Size.Z / 2))
		assert(math.abs(back.Z - z0) < 1e-3 and math.abs(back.Y - t0) < 1e-3, `rise {rise}: aresta de trás em {back}`)
		assert(math.abs(front.Z - (z0 + 20)) < 1e-3 and math.abs(front.Y - (t0 + rise)) < 1e-3, `rise {rise}: aresta da frente em {front}`)
		-- Fora de [z0, z0+20] nenhum canto passa do topo do piso daquela ponta (a área de 14 studs acima de
		-- um checkpoint encostado fica livre).
		for sy = -1, 1, 2 do
			for sz = -1, 1, 2 do
				local p = part.CFrame:PointToWorldSpace(Vector3.new(0, sy * 0.5, sz * part.Size.Z / 2))
				if p.Z < z0 - 1e-3 then
					assert(p.Y <= t0 + 1e-3, `rise {rise}: canto {p} acima do piso de trás`)
				elseif p.Z > z0 + 20 + 1e-3 then
					assert(p.Y <= t0 + rise + 1e-3, `rise {rise}: canto {p} acima do piso da frente`)
				end
			end
		end
	end
end

tests["ramp: aceita x e Section:at devolve a altura interpolada"] = function()
	local m = newMap()
	local r = m:ramp({ length = 20, rise = 5, width = 24, x = 6 })
	nearf(r.part.CFrame.Position.X, 6, "x da rampa")
	nearf(r:at(0).Y, 0.5, "at(0)")
	nearf(r:at(10).Y, 3, "at(10)")
	nearf(r:at(20).Y, 5.5, "at(20)")
	nearf(r:at(5, 3).X, 9, "at com dx")
	local flat = m:floor({ length = 10 })
	nearf(flat:at(5).Y, 5.5, "piso plano segue igual")
end

tests["sweeper: lift sobe Hub e Arm"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	m:sweeper({ at = deck:at(20), radius = 10, speed = 60 })
	m:sweeper({ at = deck:at(30), radius = 10, speed = 60, lift = 0.2 })
	local plain, lifted = obstaclesOf(m.model, "Sweeper")[1], obstaclesOf(m.model, "Sweeper")[2]
	nearf(lifted.Hub.CFrame.Position.Y - plain.Hub.CFrame.Position.Y, 0.2, "Hub")
	nearf(lifted.Arm.CFrame.Position.Y - plain.Arm.CFrame.Position.Y, 0.2, "Arm")
end

tests["temas: nenhum com Atmosphere guarda Fog*, e a combinacao e recusada"] = function()
	for name, theme in maplib.themes do
		if theme.atmosphere then
			for _, key in { "FogStart", "FogEnd", "FogColor" } do
				assert(theme.lighting[key] == nil, `{name} ainda tem {key}`)
			end
		end
	end
	local bad = table.clone(maplib.themes.Pier)
	bad.lighting = table.clone(bad.lighting)
	bad.lighting.FogEnd = 500
	local m = newMap({ theme = bad })
	m:checkpoint({})
	m:finish({})
	expectError(function()
		m:build()
	end, "FogEnd")
end

tests["conveyor: Belt, Velocity por direcao, RouteDrift e setas em V"] = function()
	local m = newMap()
	m:floor({ length = 20 })
	local z0 = m.z
	local s = m:conveyor({ length = 24, speed = 6, dir = "back", rise = 0 })
	local root = first(m.model, "Conveyor")
	assert(root.Name == "Conveyor_1" and root:HasTag("Obstacle") and root:GetAttribute("Velocity") == Vector3.new(0, 0, -6))
	local belt = root.Belt
	assert(belt.ClassName == "Part" and belt.Shape == Enum.PartType.Block and belt.Material == Enum.Material.DiamondPlate)
	assert(sizeEq(belt.Size, Vector3.new(40, 1, 24)) and belt.Anchored and belt.CanCollide and not belt.CanTouch)
	nearf(belt.CFrame.Position.Y, 0, "Belt.Y = T - 0.5")
	nearf(belt.CFrame.Position.Z, z0 + 12, "Belt.Z")
	assert(belt.Color == m.theme.trackAlt)
	assert(belt:GetAttribute("RouteDrift") == Vector3.new(0, 0, -6) and belt:GetAttribute("RouteStep") == m.step)
	assert(s.part == belt)
	nearf(m.z, z0 + 24, "cursor avança length")
	local arrows = 0
	for _, child in root:GetChildren() do
		if child.Name == "DecoArrow" then
			arrows += 1
			assert(sizeEq(child.Size, Vector3.new(0.6, 0.1, 3)))
			assert(not child.CanCollide and not child.CanQuery and not child.CanTouch)
			nearf(child.CFrame.Position.Y, 0.55, "seta em T + 0.05")
		end
	end
	assert(arrows == 6, `esperava 6 DecoArrow (3 setas), veio {arrows}`)
	assert(m.physicsCount == 0, "esteira não conta como física")
	local velocities = { forward = Vector3.new(0, 0, 8), left = Vector3.new(-5, 0, 0), right = Vector3.new(5, 0, 0) }
	for dir, expected in velocities do
		local mm = newMap()
		mm:conveyor({ length = 12, speed = math.abs(expected.X + expected.Z), dir = dir })
		assert(first(mm.model, "Conveyor"):GetAttribute("Velocity") == expected, dir)
	end
end

tests["conveyor: a ponta do V aponta para onde a esteira leva"] = function()
	local function tipSide(dir: string): { x: number, z: number }
		local m = newMap()
		m:floor({ length = 20 })
		local cx, cz = 0, m.z + 6
		m:conveyor({ length = 12, speed = 5, dir = dir })
		local root = first(m.model, "Conveyor")
		local sx, sz, n = 0, 0, 0
		for _, child in root:GetChildren() do
			if child.Name == "DecoArrow" then
				sx += child.CFrame.Position.X - cx
				sz += child.CFrame.Position.Z - cz
				n += 1
			end
		end
		assert(n >= 2 and n % 2 == 0, `{dir}: esperava barras aos pares, veio {n}`)
		return { x = sx / n, z = sz / n }
	end
	-- o centro das barras fica atrás da ponta (a ponta está no centro do trecho)
	assert(tipSide("forward").z < -1, "forward")
	assert(tipSide("back").z > 1, "back")
	assert(tipSide("right").x < -1, "right")
	assert(tipSide("left").x > 1, "left")
end

tests["conveyor: recusa velocidade acima do limite por direcao"] = function()
	expectError(function()
		newMap():conveyor({ length = 12, speed = 11, dir = "back" })
	end, "speed")
	expectError(function()
		newMap():conveyor({ length = 12, speed = 7, dir = "left" })
	end, "speed")
	expectError(function()
		newMap():conveyor({ length = 12, speed = 13, dir = "forward" })
	end, "speed")
	expectError(function()
		newMap():conveyor({ length = 12, dir = "up" })
	end, "dir")
end

tests["ice: Surface de gelo com Accel, RouteSlippery e rampa opcional"] = function()
	local m = newMap()
	m:floor({ length = 20 })
	local z0 = m.z
	m:ice({ length = 30, accel = 12 })
	local root = first(m.model, "Ice")
	assert(root:GetAttribute("Accel") == 12 and root.Name == "Ice_1")
	local surface = root.Surface
	assert(surface.Material == Enum.Material.Ice and surface.Color == m.theme.accent)
	assert(sizeEq(surface.Size, Vector3.new(40, 1, 30)) and surface.Shape == Enum.PartType.Block)
	nearf(surface.CFrame.Position.Z, z0 + 15, "Z")
	nearf(surface.CFrame.Position.Y, 0, "Y")
	nearf(surface:GetAttribute("RouteSlippery") :: number, 16 * 16 / 24 + 2, "RouteSlippery")
	assert(surface:GetAttribute("RouteRamp") == nil and surface:GetAttribute("RouteStep") == m.step)
	assert(m.physicsCount == 0)
	nearf(m.z, z0 + 30, "cursor")
	-- rampa de gelo (tobogã)
	local mm = newMap()
	mm:floor({ length = 6, rise = 4 })
	local slide = mm:ice({ length = 30, rise = -4 })
	local part = first(mm.model, "Ice").Surface
	assert(part:GetAttribute("RouteRamp") == true and part.ClassName == "Part" and part.Material == Enum.Material.Ice)
	nearf(mm.top, 0.5, "topo depois do tobogã")
	nearf(slide:at(0).Y, 4.5, "at(0) do tobogã")
	nearf(slide:at(30).Y, 0.5, "at(30) do tobogã")
end

tests["ice: recusa rampa acima de 0,6 e pista curta demais para frear"] = function()
	expectError(function()
		newMap():ice({ length = 20, rise = 13 })
	end, "íngreme")
	expectError(function()
		newMap():ice({ length = 12, accel = 12 })
	end, "frenagem")
	newMap():ice({ length = 12.7, accel = 12 })
	newMap():ice({ length = 8.4, accel = 20 })
end

tests["logs: um RollingLog por tronco, cilindro cruzando a pista, deriva contra o avanço"] = function()
	local m = newMap()
	m:floor({ length = 20 })
	local z0, top0 = m.z, m.top
	local s = m:logs({ count = 3, diameter = 7, gap = 1.5, speed = 90, riseEach = 1 })
	local list = obstaclesOf(m.model, "RollingLog")
	assert(#list == 3 and m.physicsCount == 3)
	for i, root in list do
		local log = root.Log
		assert(log.Shape == Enum.PartType.Cylinder and log.Material == Enum.Material.Wood)
		assert(sizeEq(log.Size, Vector3.new(40, 7, 7)), tostring(log.Size))
		nearf(log.CFrame.Position.X, 0, "x")
		nearf(log.CFrame.Position.Z, z0 + 1.5 + 3.5 + (i - 1) * 8.5, `z do tronco {i}`)
		nearf(log.CFrame.Position.Y + 3.5, top0 + i, `topo do tronco {i}`)
		assert(root:GetAttribute("Speed") == 90)
		local drift = log:GetAttribute("RouteDrift")
		nearf(drift.Z, -math.rad(90) * 3.5, "RouteDrift.Z")
		nearf(drift.X, 0, "RouteDrift.X")
		assert(log:GetAttribute("RouteStep") == m.step - 3 + i)
		local axles = 0
		for _, child in root:GetChildren() do
			if child.Name == "DecoAxle" then
				axles += 1
				assert(sizeEq(child.Size, Vector3.new(1, 1, 1)) and not child.CanCollide and not child.CanQuery and not child.CanTouch)
				nearf(math.abs(child.CFrame.Position.X), 21, "DecoAxle.x")
			end
		end
		assert(axles == 2)
	end
	nearf(m.z, z0 + 3 * 8.5 + 1.5, "cursor com vão final")
	nearf(m.top, top0 + 3, "topo do último tronco")
	assert(#s.parts == 3 and s.step == m.step)
end

tests["logs: recusa diametro, subida por tronco e velocidade de superficie"] = function()
	expectError(function()
		newMap():logs({ count = 2, diameter = 5 })
	end, "diâmetro")
	expectError(function()
		newMap():logs({ count = 2, diameter = 9 })
	end, "diâmetro")
	expectError(function()
		newMap():logs({ count = 2, riseEach = 2 })
	end, "riseEach")
	expectError(function()
		newMap():logs({ count = 2, speed = 150 })
	end, "superfície")
	newMap():logs({ count = 2, speed = 120, diameter = 7 })
end

tests["discs: cilindro de eixo vertical, topo em m.top, cores alternadas e cursor"] = function()
	local m = newMap()
	m:floor({ length = 20 })
	local z0 = m.z
	m:gap(3)
	local s = m:discs({ count = 2, diameter = 24, gap = 3, speeds = { 30, -30 } })
	local list = obstaclesOf(m.model, "RotatingDisc")
	assert(#list == 2 and m.physicsCount == 2)
	for i, root in list do
		local disc = root.Disc
		assert(disc.Shape == Enum.PartType.Cylinder and sizeEq(disc.Size, Vector3.new(1, 24, 24)))
		nearf(disc.CFrame.Position.Y, 0, "centro em top - 0.5")
		nearf(disc.CFrame.Position.Z, z0 + 3 + 3 + 12 + (i - 1) * 27, `z do disco {i}`)
		-- o eixo do cilindro (X local) fica vertical
		nearf(math.abs(disc.CFrame:VectorToWorldSpace(Vector3.new(1, 0, 0)).Y), 1, "eixo vertical")
		assert(root:GetAttribute("Speed") == ({ 30, -30 })[i])
		assert(disc:GetAttribute("RouteStep") == m.step - 2 + i)
	end
	assert(list[1].Disc.Color == m.theme.accent and list[2].Disc.Color == m.theme.hazard)
	nearf(m.z, z0 + 3 + 2 * 27, "cursor")
	assert(#s.parts == 2)
end

tests["discs: recusa diametro menor que 24 e borda acima de 12 studs/s"] = function()
	expectError(function()
		newMap():discs({ count = 1, diameter = 20 })
	end, "diâmetro")
	expectError(function()
		newMap():discs({ count = 1, speeds = { 60 } })
	end, "borda")
	newMap():discs({ count = 1, speeds = { 45 } })
end

tests["fanLift: uma zona invisivel por x, nos ultimos studs, sem avancar o cursor"] = function()
	local m = newMap()
	m:floor({ length = 16 })
	local zEnd, top0, step0 = m.z, m.top, m.step
	local s = m:fanLift({ xs = { -12, 0, 12 }, width = 10, depth = 10, rise = 12, strength = 40, accel = 120 })
	local list = obstaclesOf(m.model, "Fan")
	assert(#list == 3 and m.step == step0 + 1)
	nearf(m.z, zEnd, "cursor parado")
	nearf(m.top, top0, "topo parado")
	for i, root in list do
		local zone = root.Zone
		assert(sizeEq(zone.Size, Vector3.new(10, 16, 10)) and zone.Shape == Enum.PartType.Block)
		nearf(zone.CFrame.Position.Y, top0 + 8, "base da zona em m.top")
		nearf(zone.CFrame.Position.Z, zEnd - 5, "zona nos últimos 10 studs")
		nearf(zone.CFrame.Position.X, ({ -12, 0, 12 })[i], "x")
		nearf(zone.Transparency, 0.9, "transparência")
		assert(not zone.CanCollide and not zone.CanQuery and not zone.CanTouch)
		assert(zone:GetAttribute("RouteVolume") == true and zone:GetAttribute("RouteStep") == step0 + 1)
		assert(root:GetAttribute("Strength") == 40 and root:GetAttribute("Accel") == 120)
		local blades = root.DecoBlades
		assert(sizeEq(blades.Size, Vector3.new(9, 0.4, 9)) and blades.Material == Enum.Material.Metal and not blades.CanCollide)
		nearf(blades.CFrame.Position.Y, top0 + 0.2, "pás")
	end
	assert(#s.parts == 3)
	assert(m.physicsCount == 0)
	-- depois da zona: floor{rise = 12} sem vão
	m:floor({ length = 20, rise = 12 })
	nearf(m.top, top0 + 12, "andar de cima")
end

tests["fanLift: recusa rise fora de 6..14, trecho curto e o que nao for floor{rise} em seguida"] = function()
	local function prepared(length: number): any
		local m = newMap()
		m:floor({ length = length })
		return m
	end
	expectError(function()
		prepared(16):fanLift({ xs = { 0 }, rise = 5 })
	end, "rise")
	expectError(function()
		prepared(16):fanLift({ xs = { 0 }, rise = 15 })
	end, "rise")
	expectError(function()
		prepared(11):fanLift({ xs = { 0 }, rise = 10 })
	end, "curto")
	prepared(12):fanLift({ xs = { 0 }, rise = 10 })
	local withGap = prepared(16)
	withGap:fanLift({ xs = { 0 }, rise = 12 })
	expectError(function()
		withGap:gap(2)
	end, "fanLift")
	local wrongRise = prepared(16)
	wrongRise:fanLift({ xs = { 0 }, rise = 12 })
	expectError(function()
		wrongRise:floor({ length = 12, rise = 9 })
	end, "rise = 12")
end

tests["pendulum: Pivot, Arm e Bob nas medidas da tabela, moldura em Geometry"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	local at = deck:at(14)
	m:pendulum({ at = at, length = 14, angle = 40, period = 3.5, phase = 0.5 })
	local root = first(m.model, "Pendulum")
	assert(root.Name == "Pendulum_1" and m.physicsCount == 1)
	assert(root:GetAttribute("Angle") == 40 and root:GetAttribute("Period") == 3.5 and root:GetAttribute("Phase") == 0.5)
	local t = at.Y
	assert(sizeEq(root.Pivot.Size, Vector3.new(2, 2, 2)))
	assert(root.Pivot.CFrame.Position == Vector3.new(0, t + 14, at.Z))
	assert(root.Pivot.CFrame.LookVector == Vector3.new(0, 0, -1), "o Pivot não gira: balança em X")
	assert(sizeEq(root.Bob.Size, Vector3.new(4, 4, 4)))
	nearf(root.Bob.CFrame.Position.Y - 2, t + 1, "fundo do Bob em T + 1")
	assert(sizeEq(root.Arm.Size, Vector3.new(0.8, 9, 0.8)))
	nearf(root.Arm.CFrame.Position.Y + 4.5, t + 14, "Arm sai do centro do Pivot")
	nearf(root.Arm.CFrame.Position.Y - 4.5, t + 5, "Arm termina no topo do Bob")
	local posts, beam = 0, nil
	for _, child in m.model.Geometry:GetChildren() do
		if child.Name == "DecoPendulumPost" then
			posts += 1
			assert(not child.CanCollide and not child.CanQuery)
			-- do topo da moldura (T + 15) até 2 abaixo da água do tema (não flutua fora da borda)
			nearf(child.CFrame.Position.Y + child.Size.Y / 2, t + 15, "topo do poste")
			nearf(child.CFrame.Position.Y - child.Size.Y / 2, m.theme.kill.top - 2, "pé do poste")
			nearf(math.abs(child.CFrame.Position.X), 22, "poste em ±(W/2+2)")
		elseif child.Name == "DecoPendulumBeam" then
			beam = child
		end
	end
	assert(posts == 2 and beam ~= nil)
	assert(sizeEq(beam.Size, Vector3.new(46, 1.5, 1.5)) and not beam.CanCollide)
	nearf(beam.CFrame.Position.Y, t + 15.5, "viga")
	local bare = newMap()
	local d2 = bare:floor({ length = 40 })
	bare:pendulum({ at = d2:at(14), frame = false })
	for _, child in bare.model.Geometry:GetChildren() do
		assert(not child.Name:find("DecoPendulum"), "frame = false não cria moldura")
	end
end

tests["pendulum: recusa pivo baixo e alcance lateral maior que a meia pista"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	expectError(function()
		m:pendulum({ at = deck:at(10), length = 11 })
	end, "length")
	local narrow = newMap({ width = 24 })
	local d2 = narrow:floor({ length = 40 })
	expectError(function()
		narrow:pendulum({ at = d2:at(10), length = 14, angle = 60 })
	end, "alcance")
	narrow:pendulum({ at = d2:at(10), length = 14, angle = 40 })
	-- `width` = trecho mais estreito que o mapa: o alcance e a moldura seguem o trecho
	local wide = newMap()
	local bridge = wide:floor({ length = 40, width = 24 })
	expectError(function()
		wide:pendulum({ at = bridge:at(10), length = 14, angle = 60, width = 24 })
	end, "alcance")
	wide:pendulum({ at = bridge:at(10), length = 14, angle = 45, width = 24 })
	for _, child in wide.model.Geometry:GetChildren() do
		if child.Name == "DecoPendulumPost" then
			nearf(math.abs(child.CFrame.Position.X), 14, "poste em ±(24/2+2)")
		elseif child.Name == "DecoPendulumBeam" then
			nearf(child.Size.X, 30, "viga com a largura do trecho + 6")
		end
	end
end

tests["pushWall: Block recolhido fora da pista, Offset contra o lado e atributos"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	m:pushWall({ at = deck:at(10), side = -1, reach = 22, outSpeed = 20, backSpeed = 6, wait = 2, holdOut = 0.5, phase = 0.33 })
	m:pushWall({ at = deck:at(22), side = 1 })
	local walls = obstaclesOf(m.model, "PushWall")
	assert(#walls == 2 and m.physicsCount == 2)
	local a, b = walls[1], walls[2]
	assert(a:GetAttribute("Offset") == Vector3.new(22, 0, 0))
	assert(a:GetAttribute("OutSpeed") == 20 and a:GetAttribute("BackSpeed") == 6 and a:GetAttribute("Wait") == 2)
	assert(a:GetAttribute("HoldOut") == 0.5 and a:GetAttribute("Phase") == 0.33)
	assert(sizeEq(a.Block.Size, Vector3.new(4, 6, 10)))
	nearf(a.Block.CFrame.Position.X, -22.5, "x recolhido (lado -1)")
	nearf(a.Block.CFrame.Position.Y, 0.5 + 0.25 + 3, "0,25 acima do piso")
	nearf(a.Block.CFrame.Position.Z, deck:at(10).Z, "z")
	assert(a.Block.Color == m.theme.hazard and a.Block.Material == m.theme.decorMaterial)
	nearf(b.Block.CFrame.Position.X, 22.5, "x recolhido (lado 1)")
	assert(b:GetAttribute("Offset") == Vector3.new(-20, 0, 0))
	assert(b:GetAttribute("OutSpeed") == 20 and b:GetAttribute("Wait") == 2 and b:GetAttribute("Phase") == 0)
end

tests["pushWall: recusa reach fora de 4..30 ou acima de meia pista + 6"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	expectError(function()
		m:pushWall({ at = deck:at(10), reach = 3 })
	end, "reach")
	expectError(function()
		m:pushWall({ at = deck:at(10), reach = 27 })
	end, "reach")
	m:pushWall({ at = deck:at(10), reach = 26 })
end

tests["laser Blink: Beam Neon sem colisao, emissores nas pontas e sem Offset"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	m:laser({ at = deck:at(10), mode = "Blink", height = 2.5, period = 3, onFraction = 0.5, phase = 0.33 })
	local root = first(m.model, "Laser")
	assert(root.Name == "Laser_1" and m.physicsCount == 0)
	assert(root:GetAttribute("Mode") == "Blink" and root:GetAttribute("Period") == 3)
	assert(root:GetAttribute("OnFraction") == 0.5 and root:GetAttribute("Phase") == 0.33 and root:GetAttribute("Offset") == nil)
	local beam = root.Beam
	assert(sizeEq(beam.Size, Vector3.new(40, 0.4, 0.4)) and beam.Material == Enum.Material.Neon and beam.Color == m.theme.hazard)
	assert(not beam.CanCollide and not beam.CanQuery and not beam.CanTouch)
	nearf(beam.CFrame.Position.Y, 0.5 + 2.5, "altura do feixe")
	local emitters = 0
	for _, child in root:GetChildren() do
		if child.Name == "DecoEmitter" then
			emitters += 1
			-- coluna na borda do piso (não flutua), do topo do piso até 0,75 acima do feixe
			assert(sizeEq(child.Size, Vector3.new(1.5, 3.25, 1.5)) and not child.CanCollide and not child.CanQuery)
			nearf(math.abs(child.CFrame.Position.X), 19.25, "na borda")
			nearf(child.CFrame.Position.Y - child.Size.Y / 2, 0.5, "pé no piso")
		end
		assert(child.Name ~= "DecoTrack")
	end
	assert(emitters == 2)
end

tests["laser Sweep: Offset gravado e dois DecoTrack marcando o curso"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	m:laser({ at = deck:at(8), mode = "Sweep", height = 0.8, offset = Vector3.new(0, 0, 12), period = 4, phase = 0.5 })
	local root = first(m.model, "Laser")
	assert(root:GetAttribute("Mode") == "Sweep" and root:GetAttribute("Offset") == Vector3.new(0, 0, 12))
	local tracks = 0
	for _, child in root:GetChildren() do
		if child.Name == "DecoTrack" then
			tracks += 1
			assert(sizeEq(child.Size, Vector3.new(0.5, 0.2, 13)) and not child.CanCollide and not child.CanQuery)
			nearf(child.CFrame.Position.Z, deck:at(8).Z + 6, "centro do curso")
			nearf(math.abs(child.CFrame.Position.X), 19.75, "em cima da borda do piso")
		end
		assert(child.Name ~= "DecoEmitter")
	end
	assert(tracks == 2)
end

tests["laser: Sweep exige offset e a altura fica entre 0,6 e 4"] = function()
	local m = newMap()
	local deck = m:floor({ length = 40 })
	expectError(function()
		m:laser({ at = deck:at(8), mode = "Sweep" })
	end, "offset")
	expectError(function()
		m:laser({ at = deck:at(8), height = 0.5 })
	end, "height")
	expectError(function()
		m:laser({ at = deck:at(8), height = 4.5 })
	end, "height")
	expectError(function()
		m:laser({ at = deck:at(8), mode = "Zig" })
	end, "mode")
end

tests["os 8 construtores novos passam no Schema (sem problemas) e no contrato"] = function()
	if not Schema then
		return
	end
	local m = newMap()
	local deck = m:floor({ length = 40 })
	m:pendulum({ at = deck:at(10) })
	m:pushWall({ at = deck:at(20) })
	m:laser({ at = deck:at(25) })
	m:laser({ at = deck:at(30), mode = "Sweep", offset = Vector3.new(0, 0, 8) })
	m:conveyor({ length = 20, speed = 6 })
	m:ice({ length = 20 })
	m:logs({ count = 2 })
	m:floor({ length = 16 })
	m:fanLift({ xs = { -12, 12 }, rise = 12 })
	m:floor({ length = 20, rise = 12 })
	m:gap(3)
	m:discs({ count = 2, speeds = { 30, -30 } })
	m:gap(3)
	m:checkpoint({})
	m:finish({})
	local map = m:build()
	local seen: { [string]: boolean } = {}
	for _, root in map.Obstacles:GetChildren() do
		local problems = Schema.validate(root)
		assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		seen[root:GetAttribute("Type")] = true
	end
	for _, kind in { "Conveyor", "Ice", "RollingLog", "RotatingDisc", "Fan", "Pendulum", "PushWall", "Laser" } do
		assert(seen[kind], `faltou {kind}`)
	end
	local problems = contractCheck(map)
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["floor, gap e outros trechos recusam vir antes do piso que a corrente de ar pede"] = function()
	local m = newMap()
	m:floor({ length = 16 })
	m:fanLift({ xs = { 0 }, rise = 12 })
	expectError(function()
		m:checkpoint({})
	end, "fanLift")
	expectError(function()
		m:ramp({ length = 10, rise = 2 })
	end, "fanLift")
	expectError(function()
		m:conveyor({ length = 10 })
	end, "fanLift")
end

return tests
