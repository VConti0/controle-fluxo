--!strict
-- Escolha do mapa da rodada. Etapa 1: o mapa fixo da Config, senão o de menor Order a partir de 1,
-- senão o de Order 0 (mapa de teste). A votação da Etapa 2 troca só este arquivo.

local ServerStorage = game:GetService("ServerStorage")

local Settings = require(script.Parent.Settings)

local MapSelector = {}

-- Devolve o nome de um mapa existente em ServerStorage.Maps; erro se não há nenhum.
function MapSelector.chooseMap(): string
	local folder = ServerStorage:FindFirstChild("Maps")
	assert(folder, "[Gincana] ServerStorage.Maps não existe")

	local fixed = Settings.FIXED_MAP
	if fixed ~= "" then
		if folder:FindFirstChild(fixed) then
			return fixed
		end
		warn(`[Gincana] FIXED_MAP "{fixed}" não existe em ServerStorage.Maps; escolhendo normalmente`)
	end

	local bestName: string? = nil
	local bestOrder = math.huge
	local testName: string? = nil
	for _, map in folder:GetChildren() do
		local order = map:GetAttribute("Order")
		if type(order) == "number" then
			if order >= 1 then
				if order < bestOrder or (order == bestOrder and bestName ~= nil and map.Name < bestName) then
					bestOrder = order
					bestName = map.Name
				end
			elseif order == 0 then
				testName = map.Name
			end
		end
	end
	local chosen = bestName or testName
	assert(chosen, "[Gincana] nenhum mapa utilizável em ServerStorage.Maps")
	return chosen
end

return MapSelector
