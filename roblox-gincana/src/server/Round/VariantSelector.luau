--!strict
-- Único ponto de decisão da variação da rodada. Com votação: a variação da opção vencedora; sem resultado
-- válido (ou com FIXED_MAP, modo de teste): a padrão da Config.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Variants = require(ReplicatedStorage:WaitForChild("Shared").Logic.Variants)
local Settings = require(script.Parent.Settings)

local VariantSelector = {}

-- A votação é opcional: qualquer falha nela cai na variação padrão.
local function votedVariant(): string?
	local ok, result = pcall(function(): string?
		local MapVote = require(script.Parent.MapVote)
		local outcome = MapVote.result()
		if outcome ~= nil and Variants.all[outcome.variantId] ~= nil then
			return outcome.variantId
		end
		return nil
	end)
	if not ok then
		warn("[Gincana] votação indisponível para a variação: " .. tostring(result))
		return nil
	end
	return result
end

function VariantSelector.chooseVariant(): string
	if Settings.FIXED_MAP ~= "" then
		return Settings.DEFAULT_VARIANT
	end
	return votedVariant() or Settings.DEFAULT_VARIANT
end

return VariantSelector
