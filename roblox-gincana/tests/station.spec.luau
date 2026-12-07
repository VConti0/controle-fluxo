-- O mapa 8 (Estação) segue docs/equipe1-mapas.md, seção 3, e passa nos três validadores.

local contractCheck = require("../tools/lib/contract-check")
local routeCheck = require("../tools/maplib/route-check")
local buildStation = require("../maps/08_station")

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

tests["atributos do contrato: Order 8, 270 s, dificuldade 4, KillY -40, Gravity 80"] = function()
	local map = buildStation()
	assert(map.Name == "Station" and map:GetAttribute("DisplayName") == "Estação")
	assert(map:GetAttribute("Order") == 8 and map:GetAttribute("TimeLimit") == 270)
	assert(map:GetAttribute("Difficulty") == 4 and map:GetAttribute("KillY") == -40)
	assert(map:GetAttribute("Gravity") == 80)
end

tests["passa no validador do contrato"] = function()
	local problems = contractCheck(buildStation())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["passa na rota"] = function()
	local problems = routeCheck(buildStation())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["todo obstaculo passa no Schema (se existir)"] = function()
	if not Schema then
		return
	end
	local count = 0
	for _, root in buildStation():GetDescendants() do
		if root:HasTag("Obstacle") then
			count += 1
			local problems = Schema.validate(root)
			assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		end
	end
	assert(count == 16)
end

tests["comprimento 618, 5 checkpoints, 16 obstaculos e 8 fisicos"] = function()
	local map = buildStation()
	local a = zRange(map.StartPad)
	local _, b = zRange(map.Finish)
	near(a, -14, "início")
	near(b, 604, "fim")
	near(b - a, 618, "comprimento")
	assert(#map.Checkpoints:GetChildren() == 5)
	assert(#map.Obstacles:GetChildren() == 16)
	local byType = countByType(map)
	local physics = (byType.MovingPlatform or 0) + (byType.RotatingDisc or 0)
	assert(physics == 8 and physics <= 40, `{physics} físicos`)
end

tests["checkpoints e chegada nos z da especificacao"] = function()
	local map = buildStation()
	local function expect(part: any, z0: number, z1: number)
		local a, b = zRange(part)
		near(a, z0, `{part.Name} z0`)
		near(b, z1, `{part.Name} z1`)
	end
	expect(map.StartPad, -14, 14)
	expect(map.Checkpoints.Checkpoint1, 96, 108)
	expect(map.Checkpoints.Checkpoint2, 210, 222)
	expect(map.Checkpoints.Checkpoint3, 325, 337)
	expect(map.Checkpoints.Checkpoint4, 424, 436)
	expect(map.Checkpoints.Checkpoint5, 542, 554)
	expect(map.Finish, 588, 604)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 0.5, "topo da chegada")
end

tests["menos de 1500 pecas"] = function()
	local parts = 0
	for _, inst in buildStation():GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= 1500 and parts > 50, `{parts} peças`)
end

tests["maior vao 8, maior subida 0 e topo mais alto 0.5"] = function()
	local map = buildStation()
	local gap, _, rise = routeCheck.largestGap(map)
	near(gap, 8, "maior vão")
	near(rise, 0, "maior subida")
	near(routeCheck.highestTop(map), 0.5, "topo mais alto")
end

tests["iluminacao do tema: atmosfera sem neblina"] = function()
	local map = buildStation()
	assert(map.Theme:GetAttribute("FogEnd") == nil and map.Theme:FindFirstChild("Atmosphere") ~= nil)
end

tests["nenhum perigo a menos de 6 studs de um checkpoint (regra 8)"] = function()
	for _, problem in routeCheck(buildStation()) do
		assert(not problem:find("reaparecer", 1, true), problem)
	end
end

tests["mecanica marcante: gravidade 80 sustenta os vaos de 7 e 8; sem ela a rota reprova"] = function()
	local map = buildStation()
	assert(#routeCheck(map) == 0)
	assert(map:GetAttribute("Gravity") == 80)
	map:SetAttribute("Gravity", nil)
	local problems = routeCheck(map)
	assert(#problems > 0 and hasProblem(problems, "vão"), "sem Gravity a rota deveria falhar: " .. table.concat(problems, " | "))
end

tests["sem trampolim nem ventilador; 7 lasers (4 piscam, 3 varrem) e vazio sem zona Kill"] = function()
	local map = buildStation()
	local byType = countByType(map)
	assert(byType.Trampoline == nil and byType.Fan == nil)
	assert(byType.Laser == 7 and byType.MovingPlatform == 6 and byType.RotatingDisc == 2 and byType.DisappearingFloor == 1)
	local blink, sweep = 0, 0
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Laser" then
			if root:GetAttribute("Mode") == "Sweep" then
				sweep += 1
				assert(root:GetAttribute("Offset") ~= nil)
			else
				blink += 1
			end
		end
	end
	assert(blink == 4 and sweep == 3, `{blink} piscam, {sweep} varrem`)
	assert(#map.KillZones:GetChildren() == 0)
end

tests["os lasers rentes ao chao ficam a 0,8 (varredura) e a 2,5 (pisca) do piso"] = function()
	local map = buildStation()
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Laser" then
			local height = if root:GetAttribute("Mode") == "Sweep" then 0.8 else 2.5
			assert(math.abs(root.Beam.CFrame.Position.Y - (0.5 + height)) < 1e-3, root.Name)
			assert(not root.Beam.CanCollide)
		end
	end
end

return tests
