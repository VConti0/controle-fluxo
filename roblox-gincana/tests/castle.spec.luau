-- O mapa 9 (Castelo) segue docs/equipe1-mapas.md, seção 3, e passa nos três validadores.

local contractCheck = require("../tools/lib/contract-check")
local routeCheck = require("../tools/maplib/route-check")
local buildCastle = require("../maps/09_castle")

local loaded, Schema = pcall(require, "../src/shared/Obstacles/Schema")
if not loaded then
	Schema = nil
end

local function near(a: number, b: number, label: string)
	assert(math.abs(a - b) < 1e-6, `{label}: esperava {b}, veio {a}`)
end

local function zRange(part: any): (number, number)
	return part.CFrame.Position.Z - part.Size.Z / 2, part.CFrame.Position.Z + part.Size.Z / 2
end

local function countByType(map: any): { [string]: number }
	local byType: { [string]: number } = {}
	for _, root in map.Obstacles:GetChildren() do
		local kind = root:GetAttribute("Type")
		byType[kind] = (byType[kind] or 0) + 1
	end
	return byType
end

local function hasProblem(problems: { string }, text: string): boolean
	for _, problem in problems do
		if problem:find(text, 1, true) then
			return true
		end
	end
	return false
end

local tests = {}

tests["atributos do contrato: Order 9, 270 s, dificuldade 4, KillY -40"] = function()
	local map = buildCastle()
	assert(map.Name == "Castle" and map:GetAttribute("DisplayName") == "Castelo")
	assert(map:GetAttribute("Order") == 9 and map:GetAttribute("TimeLimit") == 270)
	assert(map:GetAttribute("Difficulty") == 4 and map:GetAttribute("KillY") == -40)
	assert(map:GetAttribute("Gravity") == nil)
end

tests["passa no validador do contrato"] = function()
	local problems = contractCheck(buildCastle())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["passa na rota"] = function()
	local problems = routeCheck(buildCastle())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["todo obstaculo passa no Schema (se existir)"] = function()
	if not Schema then
		return
	end
	local count = 0
	for _, root in buildCastle():GetDescendants() do
		if root:HasTag("Obstacle") then
			count += 1
			local problems = Schema.validate(root)
			assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		end
	end
	assert(count == 21)
end

tests["comprimento 582, 5 checkpoints, 21 obstaculos e 12 fisicos"] = function()
	local map = buildCastle()
	local a = zRange(map.StartPad)
	local _, b = zRange(map.Finish)
	near(a, -14, "início")
	near(b, 568, "fim")
	near(b - a, 582, "comprimento")
	assert(#map.Checkpoints:GetChildren() == 5)
	assert(#map.Obstacles:GetChildren() == 21)
	local byType = countByType(map)
	local physics = (byType.Pendulum or 0) + (byType.PushWall or 0)
	assert(physics == 12 and physics <= 40, `{physics} físicos`)
end

tests["checkpoints e chegada nos z da especificacao"] = function()
	local map = buildCastle()
	local function expect(part: any, z0: number, z1: number)
		local a, b = zRange(part)
		near(a, z0, `{part.Name} z0`)
		near(b, z1, `{part.Name} z1`)
	end
	expect(map.StartPad, -14, 14)
	expect(map.Checkpoints.Checkpoint1, 106, 118)
	expect(map.Checkpoints.Checkpoint2, 209, 221)
	expect(map.Checkpoints.Checkpoint3, 308, 320)
	expect(map.Checkpoints.Checkpoint4, 404, 416)
	expect(map.Checkpoints.Checkpoint5, 505, 517)
	expect(map.Finish, 552, 568)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 0.5, "topo da chegada")
end

tests["menos de 1500 pecas"] = function()
	local parts = 0
	for _, inst in buildCastle():GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= 1500 and parts > 50, `{parts} peças`)
end

tests["maior vao 3, maior subida 0 e topo mais alto 5.5"] = function()
	local map = buildCastle()
	local gap, _, rise = routeCheck.largestGap(map)
	near(gap, 3, "maior vão")
	assert(math.abs(rise) < 0.05, `maior subida {rise}`)
	near(routeCheck.highestTop(map), 5.5, "topo mais alto")
end

tests["iluminacao do tema: atmosfera sem neblina (sem líquido: ravina)"] = function()
	local map = buildCastle()
	assert(map.Theme:GetAttribute("FogEnd") == nil and map.Theme:FindFirstChild("Atmosphere") ~= nil)
end

tests["nenhum perigo a menos de 6 studs de um checkpoint (regra 8)"] = function()
	for _, problem in routeCheck(buildCastle()) do
		assert(not problem:find("reaparecer", 1, true), problem)
	end
end

tests["mecanica marcante: 5 machados em onda (fases 0,2 de diferenca) e 4 ariete alternados"] = function()
	local map = buildCastle()
	local byType = countByType(map)
	assert(byType.Pendulum == 8 and byType.PushWall == 4 and byType.Press == 6 and byType.DisappearingFloor == 3)
	assert(byType.Sweeper == nil and byType.Laser == nil)
	-- os 5 primeiros pêndulos (corredor, z 118..206) são a onda
	local wave = {}
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Pendulum" and root.Pivot.CFrame.Position.Z < 206 then
			table.insert(wave, root)
		end
	end
	assert(#wave == 5)
	table.sort(wave, function(a, b)
		return a.Pivot.CFrame.Position.Z < b.Pivot.CFrame.Position.Z
	end)
	for i, root in wave do
		near(root:GetAttribute("Phase"), (i - 1) * 0.2, "fase do machado")
		near(root:GetAttribute("Angle"), 50, "ângulo")
		near(root:GetAttribute("Period"), 2.5, "período")
		near(root.Pivot.CFrame.Position.Z, 118 + 20 + (i - 1) * 12, "z do machado")
	end
	-- os aríetes saem de lados alternados e empurram para o outro lado
	local walls = {}
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "PushWall" then
			table.insert(walls, root)
		end
	end
	table.sort(walls, function(a, b)
		return a.Block.CFrame.Position.Z < b.Block.CFrame.Position.Z
	end)
	assert(#walls == 4)
	for i, root in walls do
		local side = if i % 2 == 1 then -1 else 1
		assert(math.sign(root.Block.CFrame.Position.X) == side, `aríete {i} do lado errado`)
		assert(math.sign(root:GetAttribute("Offset").X) == -side)
		near(root:GetAttribute("Phase"), (i - 1) * 0.25, "fase do aríete")
	end
end

tests["a torre sobe 5 e desce 5 por duas rampas de 20 que encostam nos checkpoints"] = function()
	local map = buildCastle()
	local roblox = require("@lune/roblox")
	local ramps = {}
	for _, inst in map.Geometry:GetChildren() do
		if inst:GetAttribute("RouteRamp") then
			table.insert(ramps, inst)
		end
	end
	assert(#ramps == 2)
	table.sort(ramps, function(x, y)
		return x.CFrame.Position.Z < y.CFrame.Position.Z
	end)
	-- arestas da face de cima exatamente nas pontas: (320, 0,5)-(340, 5,5) e (384, 5,5)-(404, 0,5)
	local expected = { { 320, 0.5, 340, 5.5 }, { 384, 5.5, 404, 0.5 } }
	for i, ramp in ramps do
		local e = expected[i]
		local back = ramp.CFrame:PointToWorldSpace(roblox.Vector3.new(0, 0.5, -ramp.Size.Z / 2))
		local front = ramp.CFrame:PointToWorldSpace(roblox.Vector3.new(0, 0.5, ramp.Size.Z / 2))
		-- Vector3 do Lune é float32: tolerância de milésimo
		for k, got in { back.Z, back.Y, front.Z, front.Y } do
			assert(math.abs(got - e[k]) < 1e-3, `rampa {i}, coordenada {k}: esperava {e[k]}, veio {got}`)
		end
	end
	-- encostada nos checkpoints sem folga, e o validador aceita
	assert(#routeCheck(map) == 0)
end

tests["o corredor dos machados mantem pelo menos 6 studs dos checkpoints e a rota passa"] = function()
	local map = buildCastle()
	local problems = routeCheck(map)
	assert(#problems == 0, table.concat(problems, " | "))
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Pendulum" then
			assert(root.Pivot.CFrame.Position.Y - 0.5 == 14)
		end
	end
end

return tests
