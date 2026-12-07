-- Mapa de teste da Etapa 0: uma reta com dois vãos. Existe só para a Equipe 2
-- desenvolver contra um mapa que segue docs/CONTRATO.md. Sai quando o Píer entrar.

local roblox = require("@lune/roblox")
local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local WIDTH = 40

local function slab(name: string, parent: any, zStart: number, zEnd: number, color: any): any
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = Vector3.new(WIDTH, 1, zEnd - zStart)
	part.CFrame = CFrame.new(0, 0, (zStart + zEnd) / 2)
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function folder(name: string, parent: any): any
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

return function(): any
	local map = Instance.new("Model")
	map.Name = "Teste"
	map:SetAttribute("DisplayName", "Mapa de teste")
	map:SetAttribute("Order", 0)
	map:SetAttribute("TimeLimit", 120)
	map:SetAttribute("Difficulty", 1)
	map:SetAttribute("KillY", -60)

	local geometry = folder("Geometry", map)
	local checkpoints = folder("Checkpoints", map)
	folder("Obstacles", map)
	local killZones = folder("KillZones", map)

	local gray = Color3.fromRGB(163, 162, 165)
	local yellow = Color3.fromRGB(245, 205, 48)
	local green = Color3.fromRGB(75, 151, 75)

	local start = slab("StartPad", map, -12, 12, yellow)
	start:AddTag("StartPad")
	map.PrimaryPart = start

	local gate = Instance.new("Part")
	gate.Name = "StartGate"
	gate.Anchored = true
	gate.Size = Vector3.new(WIDTH, 10, 1)
	gate.CFrame = CFrame.new(0, 5.5, 12.5)
	gate.Color = Color3.fromRGB(196, 40, 28)
	gate.Transparency = 0.4
	gate.Material = Enum.Material.ForceField
	gate:AddTag("StartGate")
	gate.Parent = map

	slab("TrechoA", geometry, 12, 60, gray)
	-- vão de 8 studs
	local cp1 = slab("Checkpoint1", checkpoints, 68, 80, yellow)
	cp1:AddTag("Checkpoint")
	cp1:SetAttribute("Index", 1)
	slab("TrechoB", geometry, 80, 120, gray)
	-- vão de 8 studs
	local cp2 = slab("Checkpoint2", checkpoints, 128, 140, yellow)
	cp2:AddTag("Checkpoint")
	cp2:SetAttribute("Index", 2)
	slab("TrechoC", geometry, 140, 180, gray)

	local finish = slab("Finish", map, 180, 196, green)
	finish:AddTag("Finish")

	local water = Instance.new("Part")
	water.Name = "Agua"
	water.Anchored = true
	water.CanCollide = false
	water.Size = Vector3.new(200, 2, 320)
	water.CFrame = CFrame.new(0, -30, 92)
	water.Color = Color3.fromRGB(13, 105, 172)
	water.Transparency = 0.3
	water.Material = Enum.Material.SmoothPlastic
	water:AddTag("Kill")
	water.Parent = killZones

	return map
end
