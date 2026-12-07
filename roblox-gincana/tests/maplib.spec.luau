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
	assert(up.part.ClassName == "WedgePart" and up.part:GetAttribute("RouteRamp") == true)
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
	assert(theme:GetAttribute("ClockTime") == 13 and theme:GetAttribute("FogEnd") == 1200)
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

return tests
