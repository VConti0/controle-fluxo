-- O mapa 5 (Templo) segue docs/equipe1-mapas.md, seção 3, e passa nos três validadores.

local contractCheck = require("../tools/lib/contract-check")
local routeCheck = require("../tools/maplib/route-check")
local buildTemple = require("../maps/05_temple")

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

tests["atributos do contrato: Order 5, 240 s, dificuldade 3, KillY -40"] = function()
	local map = buildTemple()
	assert(map.Name == "Temple" and map:GetAttribute("DisplayName") == "Templo")
	assert(map:GetAttribute("Order") == 5 and map:GetAttribute("TimeLimit") == 240)
	assert(map:GetAttribute("Difficulty") == 3 and map:GetAttribute("KillY") == -40)
	assert(map:GetAttribute("Gravity") == nil)
end

tests["passa no validador do contrato"] = function()
	local problems = contractCheck(buildTemple())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["passa na rota"] = function()
	local problems = routeCheck(buildTemple())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["todo obstaculo passa no Schema (se existir)"] = function()
	if not Schema then
		return
	end
	local count = 0
	for _, root in buildTemple():GetDescendants() do
		if root:HasTag("Obstacle") then
			count += 1
			local problems = Schema.validate(root)
			assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		end
	end
	assert(count == 22)
end

tests["comprimento 510,5, 4 checkpoints, 22 obstaculos e 17 fisicos"] = function()
	local map = buildTemple()
	local a = zRange(map.StartPad)
	local _, b = zRange(map.Finish)
	near(a, -14, "início")
	near(b, 496.5, "fim")
	near(b - a, 510.5, "comprimento")
	assert(#map.Checkpoints:GetChildren() == 4)
	assert(#map.Obstacles:GetChildren() == 22)
	local byType = countByType(map)
	local physics = (byType.RollingLog or 0) + (byType.PushWall or 0)
	assert(physics == 17 and physics <= 40, `{physics} físicos`)
end

tests["checkpoints e chegada nos z da especificacao"] = function()
	local map = buildTemple()
	local function expect(part: any, z0: number, z1: number)
		local a, b = zRange(part)
		near(a, z0, `{part.Name} z0`)
		near(b, z1, `{part.Name} z1`)
	end
	expect(map.StartPad, -14, 14)
	expect(map.Checkpoints.Checkpoint1, 107.5, 119.5)
	expect(map.Checkpoints.Checkpoint2, 224.5, 236.5)
	expect(map.Checkpoints.Checkpoint3, 318.5, 330.5)
	expect(map.Checkpoints.Checkpoint4, 433.5, 445.5)
	expect(map.Finish, 480.5, 496.5)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 4.5, "topo da chegada")
end

tests["menos de 1500 pecas"] = function()
	local parts = 0
	for _, inst in buildTemple():GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= 1500 and parts > 50, `{parts} peças`)
end

tests["maior vao 5, maior subida 8, topo mais alto 13,5"] = function()
	local map = buildTemple()
	local gap, _, rise = routeCheck.largestGap(map)
	near(gap, 5, "maior vão")
	near(rise, 8, "maior subida")
	near(routeCheck.highestTop(map), 13.5, "topo mais alto")
end

tests["liquido com topo em -8 e iluminacao do tema"] = function()
	local map = buildTemple()
	local liquid = map.KillZones:GetChildren()[1]
	assert(liquid:HasTag("Kill") and liquid.Name:find("Goo", 1, true))
	near(liquid.CFrame.Position.Y + liquid.Size.Y / 2, -8, "topo do líquido")
	assert(map.Theme:GetAttribute("FogEnd") == nil and map.Theme:FindFirstChild("Atmosphere") ~= nil)
end


tests["mecanica marcante: 12 troncos rolantes em 3 escadas, 5 blocos de pedra e 3 trampolins ao terraco"] = function()
	local map = buildTemple()
	local byType = countByType(map)
	assert(byType.RollingLog == 12 and byType.PushWall == 5 and byType.Trampoline == 3 and byType.DisappearingFloor == 2)
	-- escada 1 (z 58..93,5): 4 troncos a 90 graus/s; escadas 2 e 3: 120 graus/s
	local expected = { 90, 90, 90, 90, 120, 120, 120, 120, 120, 120, 120, 120 }
	for i, speed in expected do
		local root = map.Obstacles[`RollingLog_{i}`]
		near(root:GetAttribute("Speed"), speed, `velocidade do tronco {i}`)
		local drift = root.Log:GetAttribute("RouteDrift")
		near(drift.Z, -math.rad(speed) * 3.5, `deriva do tronco {i}`)
		assert(-drift.Z <= 8, `superfície do tronco {i} forte demais`)
	end
	-- a primeira escada sobe 1 stud por tronco: o último tem o topo em 4,5
	local last = map.Obstacles.RollingLog_4.Log
	near(last.CFrame.Position.Y + last.Size.Y / 2, 4.5, "topo do 4º tronco")
end

tests["o terraco so se alcanca pelos trampolins: sem RouteLaunch a rota reprova"] = function()
	local map = buildTemple()
	assert(#routeCheck(map) == 0)
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Trampoline" then
			root.Pad:SetAttribute("RouteLaunch", nil)
		end
	end
	assert(#routeCheck(map) > 0, "sem o lançamento do trampolim o terraço (13,5) não deveria ser alcançável")
end

tests["os blocos de pedra empurram ate o meio e nunca para fora da pista"] = function()
	local map = buildTemple()
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "PushWall" then
			local offset = root:GetAttribute("Offset")
			assert(math.abs(offset.X) == 18 and offset.Y == 0 and offset.Z == 0, `{root.Name}: offset {offset}`)
			near(root:GetAttribute("OutSpeed"), 18, "OutSpeed")
		end
	end
end

return tests
