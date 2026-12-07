-- O mapa 3 (Vulcão) segue docs/equipe1-mapas.md, seção 3, e passa nos três validadores.

local contractCheck = require("../tools/lib/contract-check")
local routeCheck = require("../tools/maplib/route-check")
local buildVolcano = require("../maps/03_volcano")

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

tests["atributos do contrato: Order 3, 210 s, dificuldade 3, KillY -40"] = function()
	local map = buildVolcano()
	assert(map.Name == "Volcano" and map:GetAttribute("DisplayName") == "Vulcão")
	assert(map:GetAttribute("Order") == 3 and map:GetAttribute("TimeLimit") == 210)
	assert(map:GetAttribute("Difficulty") == 3 and map:GetAttribute("KillY") == -40)
	assert(map:GetAttribute("Gravity") == nil)
end

tests["passa no validador do contrato"] = function()
	local problems = contractCheck(buildVolcano())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["passa na rota"] = function()
	local problems = routeCheck(buildVolcano())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["todo obstaculo passa no Schema (se existir)"] = function()
	if not Schema then
		return
	end
	local count = 0
	for _, root in buildVolcano():GetDescendants() do
		if root:HasTag("Obstacle") then
			count += 1
			local problems = Schema.validate(root)
			assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		end
	end
	assert(count == 51)
end

tests["comprimento 488, 4 checkpoints, 51 obstaculos e 10 fisicos"] = function()
	local map = buildVolcano()
	local a = zRange(map.StartPad)
	local _, b = zRange(map.Finish)
	near(a, -14, "início")
	near(b, 474, "fim")
	near(b - a, 488, "comprimento")
	assert(#map.Checkpoints:GetChildren() == 4)
	assert(#map.Obstacles:GetChildren() == 51)
	local byType = countByType(map)
	local physics = (byType.MovingPlatform or 0) + (byType.Pendulum or 0)
	assert(physics == 10 and physics <= 40, `{physics} físicos`)
end

tests["checkpoints e chegada nos z da especificacao"] = function()
	local map = buildVolcano()
	local function expect(part: any, z0: number, z1: number)
		local a, b = zRange(part)
		near(a, z0, `{part.Name} z0`)
		near(b, z1, `{part.Name} z1`)
	end
	expect(map.StartPad, -14, 14)
	expect(map.Checkpoints.Checkpoint1, 94, 106)
	expect(map.Checkpoints.Checkpoint2, 199, 211)
	expect(map.Checkpoints.Checkpoint3, 305, 317)
	expect(map.Checkpoints.Checkpoint4, 414, 426)
	expect(map.Finish, 458, 474)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 0.5, "topo da chegada")
end

tests["menos de 1500 pecas"] = function()
	local parts = 0
	for _, inst in buildVolcano():GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= 1500 and parts > 50, `{parts} peças`)
end

tests["maior vao 3, maior subida 0 e topo mais alto 0,5"] = function()
	local map = buildVolcano()
	local gap, _, rise = routeCheck.largestGap(map)
	near(gap, 3, "maior vão")
	assert(math.abs(rise) < 0.01, `maior subida {rise}`)
	near(routeCheck.highestTop(map), 0.5, "topo mais alto")
end

tests["agua com topo em -8 e iluminacao do tema"] = function()
	local map = buildVolcano()
	local liquid = map.KillZones:GetChildren()[1]
	assert(liquid:HasTag("Kill") and liquid.Name:find("Lava", 1, true))
	near(liquid.CFrame.Position.Y + liquid.Size.Y / 2, -8, "topo do líquido")
	assert(map.Theme:GetAttribute("FogEnd") == nil and map.Theme:FindFirstChild("Atmosphere") ~= nil)
end

tests["mecanica marcante: 40 tabuas que desabam, 6 barcos, 4 pendulos e 1 piso que some"] = function()
	local map = buildVolcano()
	local byType = countByType(map)
	assert(byType.FallingPlatform == 40 and byType.MovingPlatform == 6)
	assert(byType.Pendulum == 4 and byType.DisappearingFloor == 1)
end

tests["os barcos cobrem o rio: sem RouteSweep a rota reprova"] = function()
	local map = buildVolcano()
	assert(#routeCheck(map) == 0)
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "MovingPlatform" then
			root.Platform:SetAttribute("RouteSweep", nil)
		end
	end
	assert(#routeCheck(map) > 0, "sem o curso dos barcos o rio não deveria passar")
end

tests["as cacambas alcancam 13,3 e ficam a mais de 6 studs dos checkpoints"] = function()
	local map = buildVolcano()
	local found = 0
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Pendulum" then
			found += 1
			assert(root.Pivot.CFrame.Position.Y - 0.5 == 14 and root:GetAttribute("Period") >= 3)
		end
	end
	assert(found == 4)
	for _, problem in routeCheck(map) do
		assert(not problem:find("reaparecer", 1, true), problem)
	end
end

return tests
