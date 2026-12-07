--!strict
-- Iluminação do mapa (§3.4): o modelo traz um filho `Theme` (Configuration) cujos atributos têm os
-- nomes das propriedades de `Lighting`, e opcionalmente uma `Atmosphere`. `apply` troca, `restore` devolve.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapContract = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MapContract"))

local Theme = {}

local THEME_CHILD = MapContract.THEME_CHILD

local owner: Model? = nil
local savedProperties: { [string]: any } = {}
local hiddenAtmospheres: { Atmosphere } = {}
local appliedAtmosphere: Atmosphere? = nil

function Theme.restore(map: Model?)
	if owner == nil or (map ~= nil and map ~= owner) then
		return
	end
	for name, value in savedProperties do
		pcall(function()
			(Lighting :: any)[name] = value
		end)
	end
	if appliedAtmosphere then
		appliedAtmosphere:Destroy()
	end
	for _, atmosphere in hiddenAtmospheres do
		atmosphere.Parent = Lighting
	end
	owner = nil
	savedProperties = {}
	hiddenAtmospheres = {}
	appliedAtmosphere = nil
end

function Theme.apply(map: Model)
	-- Nunca empilha dois temas: o segundo guardaria os valores do primeiro como "originais".
	Theme.restore()
	local theme = map:FindFirstChild(THEME_CHILD)
	if theme == nil then
		return
	end
	owner = map

	for name, value in theme:GetAttributes() do
		local ok, current = pcall(function()
			return (Lighting :: any)[name]
		end)
		if ok then
			savedProperties[name] = current
			local applied, err = pcall(function()
				(Lighting :: any)[name] = value
			end)
			if not applied then
				warn(`[Obstacles] Theme: não foi possível aplicar {name}: {err}`)
			end
		else
			warn(`[Obstacles] Theme: Lighting não tem a propriedade {name}`)
		end
	end

	local atmosphere = theme:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		-- Tira (sem destruir) as atmosferas que já existem; só pode haver uma ativa.
		for _, existing in Lighting:GetChildren() do
			if existing:IsA("Atmosphere") then
				table.insert(hiddenAtmospheres, existing)
				existing.Parent = nil
			end
		end
		local copy = atmosphere:Clone() :: Atmosphere
		copy.Parent = Lighting
		appliedAtmosphere = copy
	end
end

return Theme
