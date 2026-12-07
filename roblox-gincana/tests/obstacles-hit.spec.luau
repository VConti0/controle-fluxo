-- Geometria de perigo: prensa, pad do trampolim e caixas.

local roblox = require("@lune/roblox")
local Hit = require("../src/shared/Obstacles/Hit")

local V3, CF = roblox.Vector3, roblox.CFrame

local tests = {}

-- Cabeca 12x8x12 com fundo em y = 10 (centro em y = 14) sobre a origem XZ.
local head = CF.new(0, 14, 0)
local headSize = V3.new(12, 8, 12)

tests["pressCrushes: embaixo da cabeca = sim"] = function()
	-- raiz a 9 (cabeca do personagem a 11): fundo 10 < raiz + 2.5
	assert(Hit.pressCrushes(head, headSize, V3.new(0, 9, 0)))
	assert(Hit.pressCrushes(head, headSize, V3.new(5, 8, -5)), "perto da borda, ainda dentro")
	assert(Hit.pressCrushes(head, headSize, V3.new(0, 9.99, 0)), "raiz quase no fundo")
end

tests["pressCrushes: ainda longe do fundo = nao"] = function()
	assert(not Hit.pressCrushes(head, headSize, V3.new(0, 7, 0)), "fundo a 3 acima da raiz")
	assert(Hit.pressCrushes(head, headSize, V3.new(0, 7.51, 0)), "fundo a 2.49 acima da raiz")
	assert(not Hit.pressCrushes(head, headSize, V3.new(0, 7.5, 0)), "limite exato exclusivo")
end

tests["pressCrushes: em cima da cabeca = nao"] = function()
	-- topo da cabeca em y = 18; em pe nele, a raiz fica em 21
	assert(not Hit.pressCrushes(head, headSize, V3.new(0, 21, 0)), "em pe no topo")
	assert(not Hit.pressCrushes(head, headSize, V3.new(0, 18, 0)), "raiz exatamente no topo")
end

tests["pressCrushes: raiz dentro da cabeca = sim (quadro perdido com FPS baixo)"] = function()
	assert(Hit.pressCrushes(head, headSize, V3.new(0, 10, 0)), "raiz exatamente no fundo")
	assert(Hit.pressCrushes(head, headSize, V3.new(0, 12, 0)), "raiz dentro da cabeca")
	-- cabeca ja embaixo (fundo no piso y = 0.5), personagem em pe no piso (raiz 3.5)
	assert(Hit.pressCrushes(CF.new(0, 4.5, 0), headSize, V3.new(0, 3.5, 0)), "cabeca pulou o personagem")
end

tests["pressCrushes: ao lado = nao"] = function()
	assert(not Hit.pressCrushes(head, headSize, V3.new(5.6, 9, 0)), "fora da projecao encolhida (6 - 0.5)")
	assert(Hit.pressCrushes(head, headSize, V3.new(5.4, 9, 0)))
	assert(not Hit.pressCrushes(head, headSize, V3.new(0, 9, 7)))
	assert(not Hit.pressCrushes(head, headSize, V3.new(-8, 9, 0)))
end

tests["pressCrushes: cabeca deslocada no mundo"] = function()
	local moved = CF.new(100, 214, 4000)
	assert(Hit.pressCrushes(moved, headSize, V3.new(103, 209, 3998)))
	assert(not Hit.pressCrushes(moved, headSize, V3.new(3, 9, -2)), "coordenadas do mapa original nao valem")
end

-- Pad 8x1x8 com topo em y = 1.5 (centro 1.0).
local pad = CF.new(0, 1, 0)
local padSize = V3.new(8, 1, 8)

tests["onPad: pes entre topo-0.5 e topo+1"] = function()
	-- pes = raiz - 3; topo = 1.5
	assert(Hit.onPad(pad, padSize, V3.new(0, 4.5, 0)), "pes no topo")
	assert(Hit.onPad(pad, padSize, V3.new(0, 4.0, 0)), "pes no limite inferior (1.0)")
	assert(Hit.onPad(pad, padSize, V3.new(0, 5.5, 0)), "pes no limite superior (2.5)")
	assert(not Hit.onPad(pad, padSize, V3.new(0, 3.9, 0)), "afundado demais")
	assert(not Hit.onPad(pad, padSize, V3.new(0, 5.6, 0)), "alto demais (no ar)")
end

tests["onPad: XZ com folga de 0.5"] = function()
	assert(Hit.onPad(pad, padSize, V3.new(4.4, 4.5, 0)))
	assert(Hit.onPad(pad, padSize, V3.new(0, 4.5, -4.4)))
	assert(not Hit.onPad(pad, padSize, V3.new(4.6, 4.5, 0)))
	assert(not Hit.onPad(pad, padSize, V3.new(0, 4.5, 4.6)))
end

tests["pointInBox: com e sem margem, caixa deslocada"] = function()
	local cf = CF.new(10, 0, 0)
	local size = V3.new(4, 2, 4)
	assert(Hit.pointInBox(cf, size, V3.new(11.9, 0.9, 1.9), 0))
	assert(not Hit.pointInBox(cf, size, V3.new(12.1, 0, 0), 0))
	assert(Hit.pointInBox(cf, size, V3.new(12.1, 0, 0), 0.2))
	assert(not Hit.pointInBox(cf, size, V3.new(10, 1.1, 0), 0))
	assert(Hit.pointInBox(cf, size, V3.new(12, 1, 2), 0), "borda inclusiva")
end

tests["pointInBox: caixa girada"] = function()
	-- 90 graus em Y: o lado de 8 em X passa a apontar para Z do mundo
	local cf = CF.Angles(0, math.pi / 2, 0)
	local size = V3.new(8, 2, 2)
	assert(Hit.pointInBox(cf, size, V3.new(0, 0, 3.5), 0))
	assert(not Hit.pointInBox(cf, size, V3.new(3.5, 0, 0), 0))
end

tests["characterInBox: pes, raiz ou cabeca bastam"] = function()
	-- laser fino em y = 5 (espessura 0.5), 20 de largura
	local beam = CF.new(0, 5, 0)
	local size = V3.new(20, 0.5, 0.5)
	assert(Hit.characterInBox(beam, size, V3.new(0, 5, 0), 0), "raiz")
	assert(Hit.characterInBox(beam, size, V3.new(0, 7.5, 0), 0), "pes (raiz - 2.5)")
	assert(Hit.characterInBox(beam, size, V3.new(0, 3, 0), 0), "cabeca (raiz + 2)")
	assert(not Hit.characterInBox(beam, size, V3.new(0, 8, 0), 0), "tudo acima")
	assert(not Hit.characterInBox(beam, size, V3.new(0, 1, 0), 0), "tudo abaixo")
	assert(not Hit.characterInBox(beam, size, V3.new(0, 5, 1), 0), "ao lado")
	assert(not Hit.characterInBox(beam, size, V3.new(0, 5, 0.4), 0), "fora sem margem")
	assert(Hit.characterInBox(beam, size, V3.new(0, 5, 0.4), 0.2), "dentro com margem")
end

tests["characterInBox: feixe fino entre os pes e a raiz acerta"] = function()
	-- laser que pisca a 2,5 do piso; o personagem em pé tem a raiz a 3 e os pés amostrados a 0,5
	local beam = CF.new(0, 2.5, 0)
	local size = V3.new(20, 0.4, 0.4)
	assert(Hit.characterInBox(beam, size, V3.new(0, 3, 0), 0), "em pe, atravessado pelo feixe")
	assert(not Hit.characterInBox(beam, size, V3.new(0, 3, 1), 0), "um passo antes")
	assert(not Hit.characterInBox(beam, size, V3.new(0, 5.5, 0), 0), "pulando por cima")
end

tests["characterInBox: caixa girada contem os 3 pontos e nada alem do segmento"] = function()
	local cf = CF.new(3, 4, 5) * CF.Angles(0.3, 0.8, -0.4)
	local size = V3.new(6, 3, 5)
	for x = -4, 4 do
		for y = -2, 2 do
			for z = -4, 4 do
				local root = cf.Position + V3.new(x, y * 2, z)
				local got = Hit.characterInBox(cf, size, root, 0.2)
				local sampled = false
				for step = 0, 45 do
					local p = root + V3.new(0, -2.5 + step * 0.1, 0)
					sampled = sampled or Hit.pointInBox(cf, size, p, 0.2)
				end
				if sampled then
					assert(got, `ponto do segmento dentro, mas nao acertou em {root}`)
				end
				local far = Hit.pointInBox(cf, size, root, 3)
					or Hit.pointInBox(cf, size, root - V3.new(0, 2.5, 0), 3)
					or Hit.pointInBox(cf, size, root + V3.new(0, 2, 0), 3)
				if not far then
					assert(not got, `acertou longe da caixa em {root}`)
				end
			end
		end
	end
end

return tests
