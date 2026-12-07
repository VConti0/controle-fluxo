-- Confere um mapa contra docs/CONTRATO.md, seção 2. Devolve a lista de problemas (vazia = ok).

local MAX_PARTS = 1500
local MIN_START_X, MIN_START_Z = 40, 24
local MIN_CHECKPOINT_DEPTH = 8
local SCRIPT_CLASSES = { Script = true, LocalScript = true, ModuleScript = true }

local function tagged(map: any, tag: string): { any }
	local found = {}
	for _, inst in map:GetDescendants() do
		if inst:HasTag(tag) then
			table.insert(found, inst)
		end
	end
	return found
end

local function isAxisAligned(part: any): boolean
	local cf = part.CFrame
	return math.abs(cf.LookVector.Z + 1) < 1e-4 and math.abs(cf.UpVector.Y - 1) < 1e-4
end

local function check(map: any): { string }
	local problems: { string } = {}
	local function fail(message: string)
		table.insert(problems, message)
	end

	local function numberAttribute(name: string, required: boolean): number?
		local value = map:GetAttribute(name)
		if value == nil then
			if required then
				fail(`falta o atributo {name}`)
			end
			return nil
		end
		if type(value) ~= "number" then
			fail(`atributo {name} deveria ser número, é {type(value)}`)
			return nil
		end
		return value
	end

	if type(map:GetAttribute("DisplayName")) ~= "string" or map:GetAttribute("DisplayName") == "" then
		fail("falta o atributo DisplayName (texto)")
	end
	local order = numberAttribute("Order", true)
	if order and (order < 0 or order > 10 or order % 1 ~= 0) then
		fail(`Order deve ser inteiro de 0 a 10, é {order}`)
	end
	local timeLimit = numberAttribute("TimeLimit", true)
	if timeLimit and timeLimit <= 0 then
		fail("TimeLimit deve ser maior que zero")
	end
	local difficulty = numberAttribute("Difficulty", true)
	if difficulty and (difficulty < 1 or difficulty > 5) then
		fail(`Difficulty deve ficar entre 1 e 5, é {difficulty}`)
	end
	local killY = numberAttribute("KillY", true)
	if killY and killY >= 0 then
		fail("KillY deve ser negativo (abaixo do StartPad)")
	end
	local gravity = numberAttribute("Gravity", false)
	if gravity and gravity <= 0 then
		fail("Gravity deve ser maior que zero")
	end

	for _, name in { "Geometry", "Checkpoints", "Obstacles", "KillZones" } do
		local child = map:FindFirstChild(name)
		if not child or child.ClassName ~= "Folder" then
			fail(`falta a pasta {name}`)
		end
	end

	local partCount = 0
	for _, inst in map:GetDescendants() do
		if SCRIPT_CLASSES[inst.ClassName] then
			fail(`script dentro do mapa: {inst.Name}`)
		end
		if inst:IsA("BasePart") then
			partCount += 1
		end
	end
	if partCount > MAX_PARTS then
		fail(`{partCount} peças, o limite é {MAX_PARTS}`)
	end

	local function solidPad(part: any, label: string)
		if not part:IsA("BasePart") then
			fail(`{label} não é uma peça`)
			return
		end
		if not part.Anchored then
			fail(`{label} precisa ser Anchored`)
		end
		if not part.CanCollide then
			fail(`{label} precisa ter colisão`)
		end
	end

	local starts = tagged(map, "StartPad")
	if #starts ~= 1 then
		fail(`deve haver exatamente 1 StartPad, há {#starts}`)
	else
		local start = starts[1]
		solidPad(start, "StartPad")
		if map.PrimaryPart ~= start then
			fail("PrimaryPart do modelo deve ser o StartPad")
		end
		if start:IsA("BasePart") then
			if not isAxisAligned(start) then
				fail("StartPad não pode ter rotação")
			end
			if start.Size.X < MIN_START_X or start.Size.Z < MIN_START_Z then
				fail(`StartPad tem {start.Size.X} x {start.Size.Z}, o mínimo é {MIN_START_X} x {MIN_START_Z}`)
			end
		end
	end

	local finishes = tagged(map, "Finish")
	if #finishes ~= 1 then
		fail(`deve haver exatamente 1 Finish, há {#finishes}`)
	else
		solidPad(finishes[1], "Finish")
	end

	local checkpoints = tagged(map, "Checkpoint")
	if #checkpoints == 0 then
		fail("deve haver pelo menos 1 Checkpoint")
	end
	local seen: { [number]: boolean } = {}
	local checkpointsFolder = map:FindFirstChild("Checkpoints")
	for _, checkpoint in checkpoints do
		local label = `Checkpoint {checkpoint.Name}`
		solidPad(checkpoint, label)
		if checkpoint.Parent ~= checkpointsFolder then
			fail(`{label} deve ficar na pasta Checkpoints`)
		end
		local index = checkpoint:GetAttribute("Index")
		if type(index) ~= "number" or index % 1 ~= 0 or index < 1 then
			fail(`{label} precisa do atributo Index (inteiro a partir de 1)`)
		elseif seen[index] then
			fail(`Index {index} repetido nos checkpoints`)
		else
			seen[index] = true
		end
		if checkpoint:IsA("BasePart") and math.min(checkpoint.Size.X, checkpoint.Size.Z) < MIN_CHECKPOINT_DEPTH then
			fail(`{label} tem menos de {MIN_CHECKPOINT_DEPTH} studs de profundidade`)
		end
	end
	for index = 1, #checkpoints do
		if not seen[index] then
			fail(`falta o checkpoint de Index {index} (devem ir de 1 a {#checkpoints})`)
		end
	end

	local obstaclesFolder = map:FindFirstChild("Obstacles")
	for _, obstacle in tagged(map, "Obstacle") do
		local kind = obstacle:GetAttribute("Type")
		if type(kind) ~= "string" or kind == "" then
			fail(`obstáculo {obstacle.Name} sem atributo Type`)
		end
		if obstaclesFolder and not obstacle:IsDescendantOf(obstaclesFolder) then
			fail(`obstáculo {obstacle.Name} deve ficar na pasta Obstacles`)
		end
	end

	local killFolder = map:FindFirstChild("KillZones")
	for _, kill in tagged(map, "Kill") do
		if killFolder and not kill:IsDescendantOf(killFolder) then
			fail(`peça Kill {kill.Name} deve ficar na pasta KillZones`)
		end
	end

	return problems
end

return check
