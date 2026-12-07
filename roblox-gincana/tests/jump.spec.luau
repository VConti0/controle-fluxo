-- Confere o módulo de pulo contra a tabela de docs/equipe1-pista.md, seção 4 (±0,05).

local jump = require("../tools/maplib/jump")

local tests = {}

local function near(actual: number?, expected: number, label: string)
	assert(actual ~= nil, `{label}: esperava {expected}, veio nil`)
	assert(math.abs((actual :: number) - expected) <= 0.05, `{label}: esperava {expected}, veio {actual}`)
end

tests["vao maximo com gravidade normal bate com a tabela"] = function()
	local table196 = { [-10] = 8.3, [-5] = 7.5, [0] = 6.5, [2] = 6.0, [3] = 5.7, [4] = 5.4, [5] = 5.0 }
	for dh, expected in table196 do
		near(jump.maxGap(dh, 196.2), expected, `g=196,2 dh={dh}`)
	end
end

tests["vao maximo com gravidade 80 bate com a tabela"] = function()
	local table80 = { [-10] = 13.0, [-5] = 11.7, [0] = 10.2, [2] = 9.4, [3] = 9.0, [4] = 8.5, [5] = 7.9 }
	for dh, expected in table80 do
		near(jump.maxGap(dh, 80), expected, `g=80 dh={dh}`)
	end
end

tests["velocidade de saida a gravidade normal e 53,15"] = function()
	near(jump.takeoffSpeed(196.2), 53.15, "v0")
	near(jump.takeoffSpeed(nil), 53.15, "v0 padrao")
end

tests["subida maxima a gravidade normal e 5,0"] = function()
	near(jump.maxRise(196.2), 5.0, "subida")
	-- a altura do pulo e fixa: a subida maxima nao depende da gravidade
	near(jump.maxRise(80), 5.04, "subida g=80")
end

tests["subida acima do limite nao tem vao"] = function()
	assert(jump.maxGap(5.1, 196.2) == nil)
	assert(not jump.canJump(0, 6, 196.2))
	assert(jump.canJump(0, 5, 196.2))
end

tests["trampolim de potencia 90: subida 14,4 e vao plano 11,0"] = function()
	near(jump.maxRise(196.2, 90), 14.45, "subida do trampolim")
	near(jump.maxGap(0, 196.2, 90), 11.0, "vao plano do trampolim")
	-- saida do Pad (topo 1,5) para o Pier alto (9,5): subida 8, vao 5 (docs, T13)
	assert(jump.canJump(5, 8, 196.2, 90))
end

tests["canJump respeita a margem nos dois lados do limite"] = function()
	assert(jump.canJump(6.4, 0, 196.2))
	assert(not jump.canJump(6.6, 0, 196.2))
end

tests["alcance zero quando o pico nao chega"] = function()
	assert(jump.reach(20, 196.2) == 0)
end

return tests
