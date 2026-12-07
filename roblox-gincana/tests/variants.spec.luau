local Variants = require("../src/shared/Logic/Variants")
local DuoRule = require("../src/shared/Logic/DuoRule")

local tests = {}

tests["variação padrão existe"] = function()
	assert(Variants.all[Variants.DEFAULT_ID] ~= nil)
	assert(Variants.get(Variants.DEFAULT_ID).id == "Classica")
end

tests["id desconhecido volta para o padrão"] = function()
	local v = Variants.get("NaoExiste")
	assert(v.id == Variants.DEFAULT_ID, v.id)
end

tests["campo ausente é preenchido pelos valores padrão"] = function()
	local raw = Variants.all.Classica
	local saved = raw.duoRespawn
	-- a tabela é congelada, então o teste cria uma variação incompleta numa cópia
	local copy = table.clone(Variants.all)
	local incomplete: any = { id = "Parcial", displayName = "Parcial" }
	copy.Parcial = incomplete
	local original = Variants.all
	Variants.all = copy
	local v = Variants.get("Parcial")
	Variants.all = original
	assert(v.id == "Parcial")
	assert(v.duoRespawn == saved and v.duoFinish == "SecondArrives")
	assert(v.playersCollide == false and v.duosAllowed == false)
end

tests["tabela de variações é congelada"] = function()
	assert(table.isfrozen(Variants.all))
	for _, v in Variants.all do
		assert(table.isfrozen(v))
	end
	assert(table.isfrozen(Variants.get("Classica")))
end

tests["toda variação aponta para regras que existem"] = function()
	for id, v in Variants.all do
		assert(DuoRule.finish[v.duoFinish] ~= nil, `{id}: duoFinish {v.duoFinish}`)
		assert(DuoRule.respawn[v.duoRespawn] ~= nil, `{id}: duoRespawn {v.duoRespawn}`)
	end
end

return tests
