-- O mapa 4 (Geleira) segue docs/equipe1-mapas.md, seção 3, e passa nos três validadores.

local contractCheck = require("../tools/lib/contract-check")
local routeCheck = require("../tools/maplib/route-check")
local buildGlacier = require("../maps/04_glacier")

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

tests["atributos do contrato: Order 4, 240 s, dificuldade 3, KillY -40"] = function()
	local map = buildGlacier()
	assert(map.Name == "Glacier" and map:GetAttribute("DisplayName") == "Geleira")
	assert(map:GetAttribute("Order") == 4 and map:GetAttribute("TimeLimit") == 240)
	assert(map:GetAttribute("Difficulty") == 3 and map:GetAttribute("KillY") == -40)
	assert(map:GetAttribute("Gravity") == nil)
end

tests["passa no validador do contrato"] = function()
	local problems = contractCheck(buildGlacier())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["passa na rota"] = function()
	local problems = routeCheck(buildGlacier())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["todo obstaculo passa no Schema (se existir)"] = function()
	if not Schema then
		return
	end
	local count = 0
	for _, root in buildGlacier():GetDescendants() do
		if root:HasTag("Obstacle") then
			count += 1
			local problems = Schema.validate(root)
			assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		end
	end
	assert(count == 14)
end

tests["comprimento 518, 4 checkpoints, 14 obstaculos e 6 fisicos"] = function()
	local map = buildGlacier()
	local a = zRange(map.StartPad)
	local _, b = zRange(map.Finish)
	near(a, -14, "início")
	near(b, 504, "fim")
	near(b - a, 518, "comprimento")
	assert(#map.Checkpoints:GetChildren() == 4)
	assert(#map.Obstacles:GetChildren() == 14)
	local byType = countByType(map)
	local physics = (byType.Pendulum or 0) + (byType.Sweeper or 0)
	assert(physics == 6 and physics <= 40, `{physics} físicos`)
end

tests["checkpoints e chegada nos z da especificacao"] = function()
	local map = buildGlacier()
	local function expect(part: any, z0: number, z1: number)
		local a, b = zRange(part)
		near(a, z0, `{part.Name} z0`)
		near(b, z1, `{part.Name} z1`)
	end
	expect(map.StartPad, -14, 14)
	expect(map.Checkpoints.Checkpoint1, 128, 140)
	expect(map.Checkpoints.Checkpoint2, 244, 256)
	expect(map.Checkpoints.Checkpoint3, 344, 356)
	expect(map.Checkpoints.Checkpoint4, 444, 456)
	expect(map.Finish, 488, 504)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 0.5, "topo da chegada")
end

tests["menos de 1500 pecas"] = function()
	local parts = 0
	for _, inst in buildGlacier():GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= 1500 and parts > 50, `{parts} peças`)
end

tests["maior vao 3, maior subida 0 e topo mais alto 5,5"] = function()
	local map = buildGlacier()
	local gap, _, rise = routeCheck.largestGap(map)
	near(gap, 3, "maior vão")
	assert(math.abs(rise) < 0.01, `maior subida {rise}`)
	-- o topo 5,5 é o da rampa inclinada: a caixa dela fica 0,01 abaixo (precisão aceita no projeto, 2.1)
	assert(math.abs(routeCheck.highestTop(map) - 5.5) < 0.02, `topo mais alto {routeCheck.highestTop(map)}`)
end

tests["agua com topo em -8 e iluminacao do tema"] = function()
	local map = buildGlacier()
	local liquid = map.KillZones:GetChildren()[1]
	assert(liquid:HasTag("Kill") and liquid.Name:find("Water", 1, true))
	near(liquid.CFrame.Position.Y + liquid.Size.Y / 2, -8, "topo do líquido")
	assert(map.Theme:GetAttribute("FogEnd") == nil and map.Theme:FindFirstChild("Atmosphere") ~= nil)
end

tests["mecanica marcante: 6 gelos sem freio, 5 pendulos, 1 varredor e 2 gelos finos"] = function()
	local map = buildGlacier()
	local byType = countByType(map)
	assert(byType.Ice == 6 and byType.Pendulum == 5 and byType.Sweeper == 1 and byType.DisappearingFloor == 2)
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Ice" then
			near(root:GetAttribute("Accel"), 12, "accel do gelo")
			local surface = root.Surface
			local slippery = surface:GetAttribute("RouteSlippery")
			assert(math.abs(slippery - (16 * 16 / 24 + 2)) < 1e-6, `RouteSlippery {slippery}`)
			assert(surface.Size.Z >= slippery, "o gelo precisa ter o espaço de frenagem")
		end
	end
	-- Ice_1 é o tobogã (rampa de gelo) e Ice_2 o lago plano onde os dois primeiros pêndulos balançam
	assert(map.Obstacles.Ice_1.Surface:GetAttribute("RouteRamp") == true)
	assert(map.Obstacles.Ice_2.Surface:GetAttribute("RouteRamp") == nil)
	local z0, z1 = zRange(map.Obstacles.Ice_2.Surface)
	near(z0, 80, "início do lago")
	near(z1, 116, "fim do lago")
	near(map.Obstacles.Pendulum_1.Pivot.CFrame.Position.Z, 92, "pêndulo 1")
	near(map.Obstacles.Pendulum_2.Pivot.CFrame.Position.Z, 106, "pêndulo 2")
end

tests["o gelo exige espaco para frear: pouso curto reprova a rota"] = function()
	local map = buildGlacier()
	assert(#routeCheck(map) == 0)
	local surface = map.Obstacles.Ice_3.Surface
	surface:SetAttribute("RouteSlippery", surface.Size.Z + 1)
	local found = false
	for _, problem in routeCheck(map) do
		if problem:find("gelo curto", 1, true) then
			found = true
		end
	end
	assert(found, "esperava o aviso de pouso em gelo curto")
end

tests["os pendulos cabem na pista e ficam a mais de 6 studs dos checkpoints"] = function()
	local map = buildGlacier()
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Pendulum" then
			local reach = 13 * math.sin(math.rad(root:GetAttribute("Angle"))) + 2
			assert(reach <= 18, `{root.Name} alcança {reach}`)
			near(root:GetAttribute("Period"), 3, "período")
		end
	end
	for _, problem in routeCheck(map) do
		assert(not problem:find("reaparecer", 1, true), problem)
	end
end

return tests
