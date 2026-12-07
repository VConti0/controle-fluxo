-- Confere rota e obstáculos de cada mapa gerado em build/maps (rodar depois de tools/build.sh).
-- Uso: lune run tools/maplib/check.luau
-- Para cada mapa: route-check (travessia) e Schema.validate em cada obstáculo. Mapa com Order 0 e
-- sem RouteStep (o mapa de teste da Etapa 0) é pulado. Sai com código 1 se algo falhar.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local routeCheck = require("./route-check")

local DIR = "build/maps"
local MAX_PHYSICS = 40
-- Família F (física no servidor), usada se o Schema não estiver disponível para dizer.
local PHYSICS_TYPES = { Sweeper = true, MovingPlatform = true, Pendulum = true, RollingLog = true, PushWall = true, RotatingDisc = true }

-- O Schema é do outro implementador (src/shared/Obstacles/Schema.luau): se ainda não existe,
-- avisa em vez de quebrar.
local loaded, Schema = pcall(require, "../../src/shared/Obstacles/Schema")
if not loaded then
	Schema = nil
	print("AVISO: src/shared/Obstacles/Schema.luau ausente ou com erro: os obstáculos não serão conferidos contra o Schema")
end

local function hasRoute(map: any): boolean
	for _, inst in map:GetDescendants() do
		if inst:IsA("BasePart") and inst:GetAttribute("RouteStep") ~= nil then
			return true
		end
	end
	return false
end

local function isPhysics(kind: any): boolean
	if Schema and Schema.KINDS[kind] then
		return Schema.KINDS[kind].family == "F"
	end
	return PHYSICS_TYPES[kind] == true
end

local failed, total, skipped = 0, 0, 0
local names = fs.readDir(DIR)
table.sort(names)
for _, name in names do
	if not name:match("%.rbxm$") then
		continue
	end
	local roots = roblox.deserializeModel(fs.readFile(`{DIR}/{name}`))
	local map = roots[1]
	if #roots ~= 1 or map.ClassName ~= "Model" then
		total += 1
		failed += 1
		print(`FALHA {name}\n        - o arquivo deve conter exatamente um Model`)
		continue
	end
	if map:GetAttribute("Order") == 0 and not hasRoute(map) then
		skipped += 1
		print(`pulado {name} (Order 0 sem RouteStep)`)
		continue
	end

	total += 1
	local problems = routeCheck(map)
	local obstacleCount, physics = 0, 0
	for _, inst in map:GetDescendants() do
		if not inst:HasTag("Obstacle") then
			continue
		end
		obstacleCount += 1
		if isPhysics(inst:GetAttribute("Type")) then
			physics += 1
		end
		if Schema then
			for _, problem in Schema.validate(inst) do
				table.insert(problems, `{inst.Name}: {problem}`)
			end
		end
	end
	if physics > MAX_PHYSICS then
		table.insert(problems, `{physics} obstáculos com física no servidor, o limite é {MAX_PHYSICS}`)
	end

	if #problems == 0 then
		local gap, where, rise, steps = routeCheck.largestGap(map)
		local schemaNote = if Schema then "Schema ok" else "Schema NÃO conferido"
		-- comprimento: do começo do StartPad ao fim do Finish, em Z
		local zMin, zMax = math.huge, -math.huge
		local checkpoints = 0
		for _, inst in map:GetDescendants() do
			if inst:IsA("BasePart") then
				if inst:HasTag("StartPad") then
					zMin = math.min(zMin, inst.CFrame.Position.Z - inst.Size.Z / 2)
				elseif inst:HasTag("Finish") then
					zMax = math.max(zMax, inst.CFrame.Position.Z + inst.Size.Z / 2)
				elseif inst:HasTag("Checkpoint") then
					checkpoints += 1
				end
			end
		end
		local top = routeCheck.highestTop(map)
		print(
			`ok    {name} (rota ok, {schemaNote}; comprimento {string.format("%.1f", zMax - zMin)} (z {zMin}..{zMax}), {checkpoints} checkpoints, {obstacleCount} obstáculos, {physics} com física; maior vão {string.format("%.1f", gap)} em {where}, maior subida {string.format("%.1f", rise)}, topo mais alto {string.format("%.1f", top)}, {steps} passos)`
		)
	else
		failed += 1
		print(`FALHA {name}`)
		for _, problem in problems do
			print(`        - {problem}`)
		end
	end
end

print(`{total - failed} de {total} mapa(s) conferidos ({skipped} pulado(s))`)
if failed > 0 or total == 0 then
	process.exit(1)
end
