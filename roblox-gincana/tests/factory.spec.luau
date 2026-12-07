-- O mapa 2 (Fábrica) segue docs/equipe1-mapas.md, seção 3, e passa nos três validadores.

local roblox = require("@lune/roblox")
local contractCheck = require("../tools/lib/contract-check")
local routeCheck = require("../tools/maplib/route-check")
local buildFactory = require("../maps/02_factory")

local Vector3 = roblox.Vector3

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

local tests = {}

tests["atributos do contrato: Order 2, 210 s, dificuldade 2, KillY -40"] = function()
	local map = buildFactory()
	assert(map.Name == "Factory" and map:GetAttribute("DisplayName") == "Fábrica")
	assert(map:GetAttribute("Order") == 2 and map:GetAttribute("TimeLimit") == 210)
	assert(map:GetAttribute("Difficulty") == 2 and map:GetAttribute("KillY") == -40)
	assert(map:GetAttribute("Gravity") == nil)
end

tests["passa no validador do contrato"] = function()
	local problems = contractCheck(buildFactory())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["passa na rota"] = function()
	local problems = routeCheck(buildFactory())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["todo obstaculo passa no Schema (se existir)"] = function()
	if not Schema then
		return
	end
	local count = 0
	for _, root in buildFactory():GetDescendants() do
		if root:HasTag("Obstacle") then
			count += 1
			local problems = Schema.validate(root)
			assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		end
	end
	assert(count == 20)
end

tests["comprimento 507, 4 checkpoints, 20 obstaculos e 7 fisicos"] = function()
	local map = buildFactory()
	local a = zRange(map.StartPad)
	local _, b = zRange(map.Finish)
	near(a, -14, "início")
	near(b, 493, "fim")
	near(b - a, 507, "comprimento")
	assert(#map.Checkpoints:GetChildren() == 4)
	assert(#map.Obstacles:GetChildren() == 20)
	local byType = countByType(map)
	local physics = (byType.Sweeper or 0) + (byType.PushWall or 0)
	assert(physics == 7 and physics <= 40, `{physics} físicos`)
end

tests["checkpoints e chegada nos z da especificacao"] = function()
	local map = buildFactory()
	local function expect(part: any, z0: number, z1: number)
		local a, b = zRange(part)
		near(a, z0, `{part.Name} z0`)
		near(b, z1, `{part.Name} z1`)
	end
	expect(map.StartPad, -14, 14)
	expect(map.Checkpoints.Checkpoint1, 95, 107)
	expect(map.Checkpoints.Checkpoint2, 214, 226)
	expect(map.Checkpoints.Checkpoint3, 327, 339)
	expect(map.Checkpoints.Checkpoint4, 422, 434)
	expect(map.Finish, 477, 493)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 0.5, "topo da chegada")
end

tests["menos de 1500 pecas"] = function()
	local parts = 0
	for _, inst in buildFactory():GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= 1500 and parts > 50, `{parts} peças`)
end

tests["maior vao 3, maior subida 0 e topo mais alto 0,5"] = function()
	local map = buildFactory()
	local gap, _, rise = routeCheck.largestGap(map)
	near(gap, 3, "maior vão")
	assert(math.abs(rise) < 0.01, `maior subida {rise}`)
	near(routeCheck.highestTop(map), 0.5, "topo mais alto")
end

tests["agua com topo em -8 e iluminacao do tema"] = function()
	local map = buildFactory()
	local liquid = map.KillZones:GetChildren()[1]
	assert(liquid:HasTag("Kill") and liquid.Name:find("Goo", 1, true))
	near(liquid.CFrame.Position.Y + liquid.Size.Y / 2, -8, "topo do líquido")
	assert(map.Theme:GetAttribute("FogEnd") == nil and map.Theme:FindFirstChild("Atmosphere") ~= nil)
end

tests["mecanica marcante: 4 esteiras, 2 contra (a 6) e 2 a favor (a 8), e prensas sobre a primeira"] = function()
	local map = buildFactory()
	local byType = countByType(map)
	assert(byType.Conveyor == 4 and byType.Press == 9 and byType.PushWall == 3 and byType.Sweeper == 4)
	local against, along = 0, 0
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Conveyor" then
			local v = root:GetAttribute("Velocity")
			if v.Z < 0 then
				against += 1
				near(v.Z, -6, "esteira contrária")
			else
				along += 1
				near(v.Z, 8, "esteira a favor")
			end
			assert(root.Belt:GetAttribute("RouteDrift") == v)
		end
	end
	assert(against == 2 and along == 2)
	-- as três primeiras prensas estão sobre a esteira da linha de montagem (z 107..155)
	local belt = map.Obstacles.Conveyor_1.Belt
	local over = 0
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Press" and math.abs(root.Head.CFrame.Position.Z - 131) < 1e-6 then
			over += 1
			assert(math.abs(root.Head.Size.X - 11) < 1e-6 and math.abs(root.Head.CFrame.Position.Y - (belt.CFrame.Position.Y + 0.5 + 8 + 4)) < 1e-3)
		end
	end
	assert(over == 3)
end

tests["as esteiras contrarias sustentam o vao de 3: com deriva de 9 a rota reprova"] = function()
	local map = buildFactory()
	assert(#routeCheck(map) == 0)
	-- Conveyor_2 e Conveyor_3 são as contrárias (T8, T9); o vão entre elas é 3
	for _, name in { "Conveyor_2", "Conveyor_3" } do
		map.Obstacles[name].Belt:SetAttribute("RouteDrift", Vector3.new(0, 0, -9))
	end
	local problems = routeCheck(map)
	local found = false
	for _, problem in problems do
		if problem:find("vão de 3", 1, true) then
			found = true
		end
	end
	assert(found, table.concat(problems, " | "))
end

tests["nenhum perigo a menos de 6 studs de um checkpoint (regra 8)"] = function()
	for _, problem in routeCheck(buildFactory()) do
		assert(not problem:find("reaparecer", 1, true), problem)
	end
end

return tests
