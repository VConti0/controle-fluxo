--!strict
-- Escolha do mapa da rodada. Ordem: mapa fixo da Config (modo de teste); o vencedor da votação, se ainda
-- é válido no catálogo; senão a regra da Etapa 1 (menor Order a partir de 1, depois o de Order 0).
-- Se o catálogo falhar, a regra antiga lê ServerStorage.Maps direto.

local ServerStorage = game:GetService("ServerStorage")

local Settings = require(script.Parent.Settings)

local MapSelector = {}

type Candidate = { name: string, order: number }

-- Mapas candidatos: os do catálogo (já conferidos) ou, se ele falhar, uma leitura simples da pasta.
local function candidates(folder: Instance): ({ Candidate }, boolean)
	local ok, result = pcall(function(): { Candidate }
		local MapCatalog = require(script.Parent.MapCatalog)
		local list: { Candidate } = {}
		for _, entry in MapCatalog.list() do
			table.insert(list, { name = entry.name, order = entry.order })
		end
		return list
	end)
	if ok then
		return result, true
	end
	warn("[Gincana] catálogo de mapas indisponível; lendo ServerStorage.Maps direto: " .. tostring(result))
	local list: { Candidate } = {}
	for _, map in folder:GetChildren() do
		local order = map:GetAttribute("Order")
		if type(order) == "number" then
			table.insert(list, { name = map.Name, order = order })
		end
	end
	return list, false
end

local function isValid(name: string, folder: Instance, viaCatalog: boolean): boolean
	if not viaCatalog then
		return folder:FindFirstChild(name) ~= nil
	end
	local ok, result = pcall(function(): boolean
		return require(script.Parent.MapCatalog).isValid(name)
	end)
	return ok and result
end

local function votedMap(folder: Instance, viaCatalog: boolean): string?
	if Settings.FIXED_MAP ~= "" then
		return nil
	end
	local ok, result = pcall(function(): string?
		local outcome = require(script.Parent.MapVote).result()
		return if outcome then outcome.mapName else nil
	end)
	if not ok then
		warn("[Gincana] votação indisponível para o mapa: " .. tostring(result))
		return nil
	end
	if result ~= nil and isValid(result, folder, viaCatalog) then
		return result
	end
	return nil
end

-- Devolve o nome de um mapa existente em ServerStorage.Maps; erro se não há nenhum.
function MapSelector.chooseMap(): string
	local folder = ServerStorage:FindFirstChild("Maps")
	assert(folder, "[Gincana] ServerStorage.Maps não existe")
	local list, viaCatalog = candidates(folder)

	local fixed = Settings.FIXED_MAP
	if fixed ~= "" then
		if isValid(fixed, folder, viaCatalog) then
			return fixed
		end
		warn(`[Gincana] FIXED_MAP "{fixed}" não existe ou é inválido em ServerStorage.Maps; escolhendo normalmente`)
	end

	local voted = votedMap(folder, viaCatalog)
	if voted then
		return voted
	end

	local bestName: string? = nil
	local bestOrder = math.huge
	local testName: string? = nil
	for _, map in list do
		if map.order >= 1 then
			if map.order < bestOrder or (map.order == bestOrder and bestName ~= nil and map.name < bestName) then
				bestOrder = map.order
				bestName = map.name
			end
		elseif map.order == 0 then
			testName = map.name
		end
	end
	local chosen = bestName or testName
	assert(chosen, "[Gincana] nenhum mapa utilizável em ServerStorage.Maps")
	return chosen
end

return MapSelector
