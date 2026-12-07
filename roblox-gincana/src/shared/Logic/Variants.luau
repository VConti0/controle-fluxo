--!strict
-- Variações de regra da rodada. Regra nova = campo novo com valor em DEFAULTS + quem o lê;
-- variação nova = uma linha em `all`.

export type Variant = {
	id: string,
	displayName: string,
	playersCollide: boolean,
	duosAllowed: boolean,
	duoFinish: string, -- chave em DuoRule.finish
	duoRespawn: string, -- chave em DuoRule.respawn
}

local Variants = {}

Variants.DEFAULT_ID = "Classica"

-- Valores de campos que uma variação deixou de informar.
local DEFAULTS: Variant = table.freeze({
	id = "Classica",
	displayName = "Clássica",
	playersCollide = false,
	duosAllowed = false,
	duoFinish = "SecondArrives",
	duoRespawn = "BestOfPair",
})
Variants.DEFAULTS = DEFAULTS

Variants.all = table.freeze({
	Classica = table.freeze({
		id = "Classica",
		displayName = "Clássica",
		playersCollide = false,
		duosAllowed = true,
		duoFinish = "SecondArrives",
		duoRespawn = "BestOfPair",
	}),
	Empurra = table.freeze({
		id = "Empurra",
		displayName = "Empurra",
		playersCollide = true,
		duosAllowed = true,
		duoFinish = "SecondArrives",
		duoRespawn = "BestOfPair",
	}),
}) :: { [string]: Variant }

-- Completa os campos ausentes com DEFAULTS e devolve uma cópia congelada.
local function fill(id: string, raw: { [string]: any }): Variant
	local out: { [string]: any } = {}
	for key, value in DEFAULTS :: any do
		local own = raw[key]
		if own == nil then
			out[key] = value
		else
			out[key] = own
		end
	end
	out.id = id
	return table.freeze(out) :: any
end

-- Id desconhecido volta para a variação padrão.
function Variants.get(id: string): Variant
	local raw = Variants.all[id]
	if raw == nil then
		raw = Variants.all[Variants.DEFAULT_ID]
		id = Variants.DEFAULT_ID
	end
	if raw == nil then
		return DEFAULTS
	end
	return fill(id, raw :: any)
end

return Variants
