-- O mapa 6 (Nuvens) segue docs/equipe1-mapas.md, seção 3, e passa nos três validadores.

local contractCheck = require("../tools/lib/contract-check")
local routeCheck = require("../tools/maplib/route-check")
local buildSky = require("../maps/06_sky")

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

tests["atributos do contrato: Order 6, 270 s, dificuldade 3, KillY -40"] = function()
	local map = buildSky()
	assert(map.Name == "Sky" and map:GetAttribute("DisplayName") == "Nuvens")
	assert(map:GetAttribute("Order") == 6 and map:GetAttribute("TimeLimit") == 270)
	assert(map:GetAttribute("Difficulty") == 3 and map:GetAttribute("KillY") == -40)
	assert(map:GetAttribute("Gravity") == nil)
end

tests["passa no validador do contrato"] = function()
	local problems = contractCheck(buildSky())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["passa na rota"] = function()
	local problems = routeCheck(buildSky())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["todo obstaculo passa no Schema (se existir)"] = function()
	if not Schema then
		return
	end
	local count = 0
	for _, root in buildSky():GetDescendants() do
		if root:HasTag("Obstacle") then
			count += 1
			local problems = Schema.validate(root)
			assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		end
	end
	assert(count == 55)
end

tests["comprimento 556, 5 checkpoints, 55 obstaculos e 6 fisicos"] = function()
	local map = buildSky()
	local a = zRange(map.StartPad)
	local _, b = zRange(map.Finish)
	near(a, -14, "início")
	near(b, 542, "fim")
	near(b - a, 556, "comprimento")
	assert(#map.Checkpoints:GetChildren() == 5)
	assert(#map.Obstacles:GetChildren() == 55)
	local byType = countByType(map)
	local physics = byType.MovingPlatform or 0
	assert(physics == 6 and physics <= 40, `{physics} físicos`)
end

tests["checkpoints e chegada nos z da especificacao"] = function()
	local map = buildSky()
	local function expect(part: any, z0: number, z1: number)
		local a, b = zRange(part)
		near(a, z0, `{part.Name} z0`)
		near(b, z1, `{part.Name} z1`)
	end
	expect(map.StartPad, -14, 14)
	expect(map.Checkpoints.Checkpoint1, 110, 122)
	expect(map.Checkpoints.Checkpoint2, 226, 238)
	expect(map.Checkpoints.Checkpoint3, 306, 318)
	expect(map.Checkpoints.Checkpoint4, 402, 414)
	expect(map.Checkpoints.Checkpoint5, 492, 504)
	expect(map.Finish, 526, 542)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 52.5, "topo da chegada")
end

tests["menos de 1500 pecas"] = function()
	local parts = 0
	for _, inst in buildSky():GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= 1500 and parts > 50, `{parts} peças`)
end

tests["maior vao 5, maior subida 8, topo mais alto 52,5"] = function()
	local map = buildSky()
	local gap, _, rise = routeCheck.largestGap(map)
	near(gap, 5, "maior vão")
	near(rise, 8, "maior subida")
	near(routeCheck.highestTop(map), 52.5, "topo mais alto")
end

tests["sem liquido (tema Void) e iluminacao do tema"] = function()
	local map = buildSky()
	assert(#map.KillZones:GetChildren() == 0, "tema Void: só vale a altura KillY")
	assert(map.Theme:GetAttribute("FogEnd") == nil and map.Theme:FindFirstChild("Atmosphere") ~= nil)
end


tests["mecanica marcante: sobe de 0,5 a 52,5 e so alcanca o topo pelas 9 zonas de corrente de ar"] = function()
	local map = buildSky()
	local byType = countByType(map)
	assert(byType.Fan == 9 and byType.Trampoline == 6 and byType.MovingPlatform == 6)
	assert(byType.FallingPlatform == 32 and byType.DisappearingFloor == 2)
	near(routeCheck.highestTop(map), 52.5, "topo mais alto")
	local top = zRange(map.Finish)
	assert(top > 500)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 52.5, "topo da chegada")
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Fan" then
			assert(root.Zone:GetAttribute("RouteVolume") == true)
			assert(root:GetAttribute("Strength") == 40 and root:GetAttribute("Accel") == 120)
		end
	end
end

tests["sem RouteVolume nas zonas a rota reprova (so os ventiladores sobem os andares)"] = function()
	local map = buildSky()
	assert(#routeCheck(map) == 0)
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Fan" then
			root.Zone:SetAttribute("RouteVolume", nil)
		end
	end
	assert(#routeCheck(map) > 0, "sem as zonas de corrente de ar o topo 52,5 não deveria ser alcançável")
end

tests["os andares sobem 9, 12, 9, 12 e 10 studs: topos 9,5 / 21,5 / 30,5 / 42,5 / 52,5"] = function()
	local map = buildSky()
	local tops = {}
	for _, floor in map.Geometry:GetChildren() do
		if floor:IsA("BasePart") and floor.Name:find("^Floor") then
			tops[string.format("%.1f", floor.CFrame.Position.Y + floor.Size.Y / 2)] = true
		end
	end
	for _, top in { "0.5", "9.5", "21.5", "30.5", "42.5", "52.5" } do
		assert(tops[top], `nenhum piso com topo {top}`)
	end
end

return tests
