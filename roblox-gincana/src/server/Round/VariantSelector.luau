--!strict
-- Único ponto de decisão da variação da rodada. Hoje devolve sempre a padrão; votação, rodízio ou
-- servidor por variação entram aqui sem tocar no RoundService.

local Settings = require(script.Parent.Settings)

local VariantSelector = {}

function VariantSelector.chooseVariant(): string
	return Settings.DEFAULT_VARIANT
end

return VariantSelector
