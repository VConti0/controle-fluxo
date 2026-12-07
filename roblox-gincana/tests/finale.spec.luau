-- O mapa 10 (Final) segue docs/equipe1-mapas.md, seção 3, e passa nos três validadores.

local contractCheck = require("../tools/lib/contract-check")
local routeCheck = require("../tools/maplib/route-check")
local buildFinale = require("../maps/10_finale")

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

tests["atributos do contrato: Order 10, 360 s, dificuldade 5, KillY -40"] = function()
	local map = buildFinale()
	assert(map.Name == "Finale" and map:GetAttribute("DisplayName") == "Final")
	assert(map:GetAttribute("Order") == 10 and map:GetAttribute("TimeLimit") == 360)
	assert(map:GetAttribute("Difficulty") == 5 and map:GetAttribute("KillY") == -40)
	assert(map:GetAttribute("Gravity") == nil)
end

tests["passa no validador do contrato"] = function()
	local problems = contractCheck(buildFinale())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["passa na rota"] = function()
	local problems = routeCheck(buildFinale())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["todo obstaculo passa no Schema (se existir)"] = function()
	if not Schema then
		return
	end
	local count = 0
	for _, root in buildFinale():GetDescendants() do
		if root:HasTag("Obstacle") then
			count += 1
			local problems = Schema.validate(root)
			assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		end
	end
	assert(count == 55)
end

tests["comprimento 793, 7 checkpoints, 55 obstaculos e 15 fisicos"] = function()
	local map = buildFinale()
	local a = zRange(map.StartPad)
	local _, b = zRange(map.Finish)
	near(a, -14, "início")
	near(b, 779, "fim")
	near(b - a, 793, "comprimento")
	assert(#map.Checkpoints:GetChildren() == 7)
	assert(#map.Obstacles:GetChildren() == 55)
	local byType = countByType(map)
	local physics = (byType.Sweeper or 0) + (byType.MovingPlatform or 0) + (byType.RollingLog or 0) + (byType.RotatingDisc or 0) + (byType.Pendulum or 0) + (byType.PushWall or 0)
	assert(physics == 15 and physics <= 40, `{physics} físicos`)
end

tests["checkpoints e chegada nos z da especificacao"] = function()
	local map = buildFinale()
	local function expect(part: any, z0: number, z1: number)
		local a, b = zRange(part)
		near(a, z0, `{part.Name} z0`)
		near(b, z1, `{part.Name} z1`)
	end
	expect(map.StartPad, -14, 14)
	expect(map.Checkpoints.Checkpoint1, 107, 119)
	expect(map.Checkpoints.Checkpoint2, 207, 219)
	expect(map.Checkpoints.Checkpoint3, 298, 310)
	expect(map.Checkpoints.Checkpoint4, 402, 414)
	expect(map.Checkpoints.Checkpoint5, 514, 526)
	expect(map.Checkpoints.Checkpoint6, 604, 616)
	expect(map.Checkpoints.Checkpoint7, 708, 720)
	expect(map.Finish, 763, 779)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 33.5, "topo da chegada")
end

tests["menos de 1500 pecas"] = function()
	local parts = 0
	for _, inst in buildFinale():GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= 1500 and parts > 50, `{parts} peças`)
end

tests["maior vao 5 (saida do trampolim), maior subida 8 e topo mais alto 33.5"] = function()
	local map = buildFinale()
	local gap, _, rise = routeCheck.largestGap(map)
	near(gap, 5, "maior vão")
	near(rise, 8, "maior subida")
	near(routeCheck.highestTop(map), 33.5, "topo mais alto")
end

tests["iluminacao do tema: atmosfera sem neblina"] = function()
	local map = buildFinale()
	assert(map.Theme:GetAttribute("FogEnd") == nil and map.Theme:FindFirstChild("Atmosphere") ~= nil)
end

tests["nenhum perigo a menos de 6 studs de um checkpoint (regra 8)"] = function()
	for _, problem in routeCheck(buildFinale()) do
		assert(not problem:find("reaparecer", 1, true), problem)
	end
end

tests["mecanica marcante: os 14 tipos de obstaculo, 55 no total"] = function()
	local map = buildFinale()
	local byType = countByType(map)
	local expected = {
		Conveyor = 1, Sweeper = 2, MovingPlatform = 3, FallingPlatform = 20, Press = 6, RollingLog = 3, Ice = 1,
		Pendulum = 2, DisappearingFloor = 1, PushWall = 3, RotatingDisc = 2, Laser = 2, Trampoline = 3, Fan = 6,
	}
	local kinds, total = 0, 0
	for kind, n in expected do
		assert(byType[kind] == n, `{kind}: esperava {n}, veio {tostring(byType[kind])}`)
		kinds += 1
		total += n
	end
	assert(kinds == 14 and total == 55)
	for kind in byType do
		assert(expected[kind] ~= nil, `tipo inesperado {kind}`)
	end
end

tests["limites do contrato: 55 obstaculos, 15 fisicos (maximo 40) e no maximo 1500 pecas"] = function()
	local map = buildFinale()
	local physics, parts = 0, 0
	for _, root in map.Obstacles:GetChildren() do
		local kind = root:GetAttribute("Type")
		if kind == "Sweeper" or kind == "MovingPlatform" or kind == "RollingLog" or kind == "RotatingDisc" or kind == "Pendulum" or kind == "PushWall" then
			physics += 1
		end
	end
	for _, inst in map:GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(physics == 15 and physics <= 40, `{physics} físicos`)
	assert(#map.Obstacles:GetChildren() == 55)
	assert(parts <= 1500, `{parts} peças`)
end

tests["a subida final sai de 9,5 por tres andares ate 33,5 e depende das correntes de ar"] = function()
	local map = buildFinale()
	assert(#routeCheck(map) == 0)
	near(routeCheck.highestTop(map), 33.5, "topo mais alto")
	local zones = 0
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Fan" then
			zones += 1
			root.Zone:SetAttribute("RouteVolume", nil)
		end
	end
	assert(zones == 6)
	assert(#routeCheck(map) > 0, "sem as correntes de ar a subida de 12 não deveria passar")
end

tests["os trampolins sao necessarios para a plataforma alta"] = function()
	local map = buildFinale()
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Trampoline" then
			root.Pad:SetAttribute("RouteLaunch", nil)
		end
	end
	assert(#routeCheck(map) > 0, "sem o trampolim a subida de 9 não deveria passar")
end

tests["esteira de entrada a favor (8), tronco a 120 e carrosseis sem varredor"] = function()
	local map = buildFinale()
	near(map.Obstacles.Conveyor_1:GetAttribute("Velocity").Z, 8, "esteira")
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "RollingLog" then
			near(root:GetAttribute("Speed"), 120, "tronco")
		end
	end
	local sweepers = 0
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Sweeper" then
			sweepers += 1
			local z = root.Hub.CFrame.Position.Z
			assert(z < 104 or z > 720, "varredor sobre os carrosséis")
		end
	end
	assert(sweepers == 2)
end

tests["carrosseis com vao de 4 ate, entre e depois deles, e o CP5 no mesmo z"] = function()
	local map = buildFinale()
	assert(#routeCheck(map) == 0)
	local zs = {}
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "RotatingDisc" then
			table.insert(zs, root.Disc.CFrame.Position.Z)
		end
	end
	table.sort(zs)
	assert(#zs == 2)
	-- aríetes terminam em 454: 4 + disco (458..482) + 4 + disco (486..510) + 4 = CP5 em 514
	near(zs[1], 470, "centro do 1º disco")
	near(zs[2], 498, "centro do 2º disco")
	near(map.Checkpoints.Checkpoint5.CFrame.Position.Z - 6, 514, "início do CP5")
end

return tests
