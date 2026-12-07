-- O mapa 1 (Píer) segue docs/equipe1-pista.md, seção 5.1, e passa nos três validadores.

local roblox = require("@lune/roblox")
local contractCheck = require("../tools/lib/contract-check")
local routeCheck = require("../tools/maplib/route-check")
local jump = require("../tools/maplib/jump")
local buildPier = require("../maps/01_pier")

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

local tests = {}

tests["atributos do contrato: Order 1, 180 s, dificuldade 1, KillY -40"] = function()
	local map = buildPier()
	assert(map.Name == "Pier" and map:GetAttribute("DisplayName") == "Píer")
	assert(map:GetAttribute("Order") == 1 and map:GetAttribute("TimeLimit") == 180)
	assert(map:GetAttribute("Difficulty") == 1 and map:GetAttribute("KillY") == -40)
	assert(map:GetAttribute("Gravity") == nil)
end

tests["passa no validador do contrato"] = function()
	local problems = contractCheck(buildPier())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["passa na rota"] = function()
	local problems = routeCheck(buildPier())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["todo obstaculo passa no Schema (se existir)"] = function()
	if not Schema then
		return
	end
	local count = 0
	for _, root in buildPier():GetDescendants() do
		if root:HasTag("Obstacle") then
			count += 1
			local problems = Schema.validate(root)
			assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		end
	end
	assert(count == 27)
end

tests["3 checkpoints, 27 obstaculos e 4 fisicos"] = function()
	local map = buildPier()
	assert(#map.Checkpoints:GetChildren() == 3)
	local byType: { [string]: number } = {}
	for _, root in map.Obstacles:GetChildren() do
		local kind = root:GetAttribute("Type")
		byType[kind] = (byType[kind] or 0) + 1
	end
	assert(byType.Sweeper == 1 and byType.MovingPlatform == 3 and byType.Press == 3)
	assert(byType.FallingPlatform == 16 and byType.DisappearingFloor == 1 and byType.Trampoline == 3)
	assert(#map.Obstacles:GetChildren() == 27)
	local physics = (byType.Sweeper or 0) + (byType.MovingPlatform or 0)
	assert(physics == 4 and physics <= 40)
end

tests["trechos nos z da especificacao"] = function()
	local map = buildPier()
	local function expect(part: any, z0: number, z1: number)
		local a, b = zRange(part)
		near(a, z0, `{part.Name} z0`)
		near(b, z1, `{part.Name} z1`)
	end
	expect(map.StartPad, -14, 14)
	expect(map.Checkpoints.Checkpoint1, 89, 101)
	expect(map.Checkpoints.Checkpoint2, 181, 193)
	expect(map.Checkpoints.Checkpoint3, 265, 277)
	expect(map.Finish, 395, 411)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 9.5, "topo da chegada")
	local sweeperZ = map.Obstacles.Sweeper_1.Hub.CFrame.Position.Z
	near(sweeperZ, 121, "varredor em z=121")
	local xs = {}
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Press" then
			near(root.Head.CFrame.Position.Z, 161, "prensa em z=161")
			table.insert(xs, root.Head.CFrame.Position.X)
		end
	end
	table.sort(xs)
	assert(xs[1] == -13 and xs[2] == 0 and xs[3] == 13)
end

tests["comprimento de 425 studs e menos de 1500 pecas"] = function()
	local map = buildPier()
	local a = zRange(map.StartPad)
	local _, b = zRange(map.Finish)
	near(b - a, 425, "comprimento")
	local parts = 0
	for _, inst in map:GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= 1500 and parts > 50, `{parts} peças`)
end

tests["vaos de 2 a 4 e o maior (trampolim) dentro do limite"] = function()
	local map = buildPier()
	local gap = routeCheck.largestGap(map)
	-- o maior vão é a saída do pad do trampolim para o píer alto (5 studs, máx 9,8)
	near(gap, 5, "maior vão")
	assert(gap <= jump.maxGap(8, 196.2, 90) :: number)
end

tests["o pier alto so se alcanca pelo trampolim"] = function()
	local map = buildPier()
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Trampoline" then
			root.Pad:SetAttribute("RouteLaunch", 40)
		end
	end
	local problems = routeCheck(map)
	assert(#problems > 0 and problems[1]:find("subida de 8", 1, true), table.concat(problems, " | "))
end

tests["agua turquesa com topo em -8 e iluminacao do tema"] = function()
	local map = buildPier()
	local water = map.KillZones:GetChildren()[1]
	assert(water:HasTag("Kill"))
	near(water.CFrame.Position.Y + water.Size.Y / 2, -8, "topo da água")
	near(water.Transparency, 0.25, "transparência")
	assert(map.Theme:GetAttribute("ClockTime") == 13 and map.Theme:GetAttribute("Brightness") == 3)
	assert(map.Theme.Atmosphere.Haze == 1)
end

tests["grades so no cais de entrada"] = function()
	local map = buildPier()
	local rails = 0
	for _, inst in map.Geometry:GetChildren() do
		if inst.Name == "Rail" then
			rails += 1
			local a, b = zRange(inst)
			assert(a >= 14 and b <= 54, "grade fora do T1")
		end
	end
	assert(rails == 2)
end

return tests
