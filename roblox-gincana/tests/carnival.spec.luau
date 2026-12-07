-- O mapa 7 (Parque) segue docs/equipe1-mapas.md, seção 3, e passa nos três validadores.

local contractCheck = require("../tools/lib/contract-check")
local routeCheck = require("../tools/maplib/route-check")
local buildCarnival = require("../maps/07_carnival")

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

tests["atributos do contrato: Order 7, 240 s, dificuldade 4, KillY -40"] = function()
	local map = buildCarnival()
	assert(map.Name == "Carnival" and map:GetAttribute("DisplayName") == "Parque")
	assert(map:GetAttribute("Order") == 7 and map:GetAttribute("TimeLimit") == 240)
	assert(map:GetAttribute("Difficulty") == 4 and map:GetAttribute("KillY") == -40)
	assert(map:GetAttribute("Gravity") == nil)
end

tests["passa no validador do contrato"] = function()
	local problems = contractCheck(buildCarnival())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["passa na rota"] = function()
	local problems = routeCheck(buildCarnival())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["todo obstaculo passa no Schema (se existir)"] = function()
	if not Schema then
		return
	end
	local count = 0
	for _, root in buildCarnival():GetDescendants() do
		if root:HasTag("Obstacle") then
			count += 1
			local problems = Schema.validate(root)
			assert(#problems == 0, `{root.Name}: {table.concat(problems, " | ")}`)
		end
	end
	assert(count == 18)
end

tests["comprimento 514, 4 checkpoints, 18 obstaculos e 15 fisicos"] = function()
	local map = buildCarnival()
	local a = zRange(map.StartPad)
	local _, b = zRange(map.Finish)
	near(a, -14, "início")
	near(b, 500, "fim")
	near(b - a, 514, "comprimento")
	assert(#map.Checkpoints:GetChildren() == 4)
	assert(#map.Obstacles:GetChildren() == 18)
	local byType = countByType(map)
	local physics = (byType.Sweeper or 0) + (byType.Pendulum or 0) + (byType.RotatingDisc or 0)
	assert(physics == 15 and physics <= 40, `{physics} físicos`)
end

tests["checkpoints e chegada nos z da especificacao"] = function()
	local map = buildCarnival()
	local function expect(part: any, z0: number, z1: number)
		local a, b = zRange(part)
		near(a, z0, `{part.Name} z0`)
		near(b, z1, `{part.Name} z1`)
	end
	expect(map.StartPad, -14, 14)
	expect(map.Checkpoints.Checkpoint1, 97, 109)
	expect(map.Checkpoints.Checkpoint2, 215, 227)
	expect(map.Checkpoints.Checkpoint3, 323, 335)
	expect(map.Checkpoints.Checkpoint4, 413, 425)
	expect(map.Finish, 484, 500)
	near(map.Finish.CFrame.Position.Y + map.Finish.Size.Y / 2, 0.5, "topo da chegada")
end

tests["menos de 1500 pecas"] = function()
	local parts = 0
	for _, inst in buildCarnival():GetDescendants() do
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= 1500 and parts > 50, `{parts} peças`)
end

tests["maior vao 5, maior subida 8, topo mais alto 9,5"] = function()
	local map = buildCarnival()
	local gap, _, rise = routeCheck.largestGap(map)
	near(gap, 5, "maior vão")
	near(rise, 8, "maior subida")
	near(routeCheck.highestTop(map), 9.5, "topo mais alto")
end

tests["agua com topo em -8 e iluminacao do tema"] = function()
	local map = buildCarnival()
	local liquid = map.KillZones:GetChildren()[1]
	assert(liquid:HasTag("Kill") and liquid.Name:find("Water", 1, true))
	near(liquid.CFrame.Position.Y + liquid.Size.Y / 2, -8, "topo do líquido")
	assert(map.Theme:GetAttribute("FogEnd") == nil and map.Theme:FindFirstChild("Atmosphere") ~= nil)
end


tests["mecanica marcante: 7 discos, 4 varredores girando ao contrario sobre eles e o barco-pendulo"] = function()
	local map = buildCarnival()
	local byType = countByType(map)
	assert(byType.RotatingDisc == 7 and byType.Sweeper == 7 and byType.Pendulum == 1 and byType.Trampoline == 3)
	local discs = {}
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "RotatingDisc" then
			table.insert(discs, root)
		end
	end
	local onDisc = 0
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Sweeper" and math.abs(root.Hub.CFrame.Position.X) < 1e-6 then
			for _, disc in discs do
				local d = disc.Disc
				if math.abs(d.CFrame.Position.Z - root.Hub.CFrame.Position.Z) < 1e-6 then
					onDisc += 1
					assert(root:GetAttribute("Speed") * disc:GetAttribute("Speed") < 0, `{root.Name} gira no mesmo sentido do disco`)
					local discTop = d.CFrame.Position.Y + 0.5
					assert(math.abs(root.Hub.CFrame.Position.Y - root.Hub.Size.Y / 2 - (discTop + 0.2)) < 1e-3, "Hub 0,2 sobre o disco")
				end
			end
		end
	end
	assert(onDisc == 4, `{onDisc} varredores sobre discos`)
end

tests["o barco-pendulo e gigante: bob 6, comprimento 18, amplitude 48, passarela de 32 sem faixa livre"] = function()
	local map = buildCarnival()
	local boat = map.Obstacles.Pendulum_1
	near(boat:GetAttribute("Angle"), 48, "amplitude")
	near(boat:GetAttribute("Period"), 4, "período")
	near(boat.Bob.Size.X, 6, "bob")
	near(boat.Pivot.CFrame.Position.Y - 0.5, 18, "altura do pivô")
	near(boat.Pivot.CFrame.Position.Z, 190, "posição do barco")
	assert(17 * math.sin(math.rad(48)) + 3 <= 16, "alcance dentro da passarela de 32")
	-- o Bob acerta quem está em pé enquanto o fundo dele fica abaixo de T + 5: cos(θ) > 10/14 (o centro
	-- dele está a 14 do pivô); nesse ângulo cobre 14 sen(θ) + 3 + 1 (meio corpo) = 13,8: sobra só a
	-- beirada de 2,2 em cada lado
	local hitAngle = math.acos(10 / 14)
	assert(16 - (14 * math.sin(hitAngle) + 3 + 1) < 2.5)
	local walk = nil
	for _, inst in map.Geometry:GetChildren() do
		if inst:GetAttribute("RouteStep") and math.abs(inst.CFrame.Position.Z - 190) < 1e-3 then
			walk = inst
		end
	end
	assert(walk ~= nil and math.abs(walk.Size.X - 32) < 1e-6, "passarela do barco com 32 de largura")
end

tests["o primeiro carrossel sustenta o maior vao (5): sem RouteLaunch o pula-pula reprova a rota"] = function()
	local map = buildCarnival()
	assert(#routeCheck(map) == 0)
	for _, root in map.Obstacles:GetChildren() do
		if root:GetAttribute("Type") == "Trampoline" then
			root.Pad:SetAttribute("RouteLaunch", nil)
		end
	end
	assert(#routeCheck(map) > 0, "sem o trampolim a montanha (9,5) não deveria ser alcançável")
end

return tests
