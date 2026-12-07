--!strict
-- Catálogo dos mapas utilizáveis em ServerStorage.Maps. Cada modelo é resumido e conferido por
-- MapCheck (puro); mapa inválido fica de fora com um aviso, e mapa que falha ao carregar sai até o fim
-- da sessão (markBad). A votação e o seletor leem só daqui.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapContract = require(Shared.MapContract)
local MapCheck = require(Shared.Logic.MapCheck)

export type Entry = { name: string, order: number, displayName: string }

local MapCatalog = {}

local entries: { Entry } = {}
local byName: { [string]: Entry } = {}
local bad: { [string]: string } = {}
local scanned = false

local function summarize(child: Instance): MapCheck.Summary
	local summary: MapCheck.Summary = {
		name = child.Name,
		isModel = child:IsA("Model"),
		hasPrimary = false,
		finishCount = 0,
		checkpointIndexes = {},
		timeLimit = child:GetAttribute(MapContract.MapAttributes.TimeLimit),
		killY = child:GetAttribute(MapContract.MapAttributes.KillY),
		order = child:GetAttribute(MapContract.MapAttributes.Order),
		gravity = child:GetAttribute(MapContract.MapAttributes.Gravity),
	}
	if not child:IsA("Model") then
		return summary
	end
	summary.hasPrimary = child.PrimaryPart ~= nil
	for _, descendant in child:GetDescendants() do
		if descendant:IsA("BasePart") and CollectionService:HasTag(descendant, MapContract.Tags.Finish) then
			summary.finishCount += 1
		end
	end
	if summary.finishCount == 0 then
		-- o carregador aceita a peça chamada "Finish" como reserva
		local byNamePart = child:FindFirstChild("Finish")
		if byNamePart and byNamePart:IsA("BasePart") then
			summary.finishCount = 1
		end
	end
	local folder = child:FindFirstChild(MapContract.Folders.Checkpoints)
	if folder then
		for _, part in folder:GetChildren() do
			local index = part:GetAttribute(MapContract.PartAttributes.CheckpointIndex)
			if part:IsA("BasePart") and type(index) == "number" then
				table.insert(summary.checkpointIndexes, index)
			end
		end
	end
	return summary
end

-- Lê ServerStorage.Maps de novo. Seguro de chamar mais de uma vez (mapas marcados como ruins continuam fora).
function MapCatalog.scan()
	scanned = true
	table.clear(entries)
	table.clear(byName)
	local folder = ServerStorage:FindFirstChild("Maps")
	if not folder then
		warn("[Gincana] ServerStorage.Maps não existe")
		return
	end
	local children = folder:GetChildren()
	table.sort(children, function(a, b)
		return a.Name < b.Name
	end)
	for _, child in children do
		local summary = summarize(child)
		local ok, problems = MapCheck.check(summary)
		if ok then
			local displayName = child:GetAttribute(MapContract.MapAttributes.DisplayName)
			local entry: Entry = {
				name = child.Name,
				order = summary.order :: number,
				displayName = if type(displayName) == "string" then displayName else child.Name,
			}
			table.insert(entries, entry)
			byName[child.Name] = entry
		else
			warn(`[Gincana] mapa {child.Name} fora do catálogo: {table.concat(problems, "; ")}`)
		end
	end
end

local function ensure()
	if not scanned then
		MapCatalog.scan()
	end
end

-- Mapas válidos (inclui o de teste, Order 0; a votação filtra). Cópia da lista.
function MapCatalog.list(): { Entry }
	ensure()
	local out: { Entry } = {}
	for _, entry in entries do
		if bad[entry.name] == nil then
			table.insert(out, entry)
		end
	end
	return out
end

function MapCatalog.isValid(name: string): boolean
	ensure()
	return byName[name] ~= nil and bad[name] == nil
end

function MapCatalog.displayName(name: string): string
	ensure()
	local entry = byName[name]
	return if entry then entry.displayName else name
end

-- O mapa falhou ao carregar: fora do catálogo até o fim da sessão do servidor.
function MapCatalog.markBad(name: string, reason: string)
	bad[name] = reason
	warn(`[Gincana] mapa {name} removido do catálogo: {reason}`)
end

return MapCatalog
