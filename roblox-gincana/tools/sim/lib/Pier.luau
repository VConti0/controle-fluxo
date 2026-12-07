-- Rota do mapa Píer (Equipe 1) em coordenadas do arquivo do mapa, na altura da raiz do personagem
-- (piso + 3). Desvia das prensas pela faixa x = 6,5 (entre as cabeças de x = 0 e x = 13).

local Pier = {}

Pier.ROOT_Y = 3.5 -- piso com topo em 0,5

-- Trechos: largada até depois do CP3; depois até a frente dos trampolins; o pulo; e a chegada.
Pier.toCheckpoint1 = { { 6.5, 3.5, 20 }, { 6.5, 3.5, 97 } }
Pier.toCheckpoint2 = { { 6.5, 3.5, 140 }, { 6.5, 3.5, 189 } }
Pier.toCheckpoint3 = { { 8, 3.5, 195 }, { 8, 3.5, 229 }, { 5, 3.5, 250 }, { 5, 3.5, 272 } }
Pier.toTrampoline = { { 5, 3.5, 283 }, { 5, 3.5, 313 }, { 5, 3.5, 343 }, { 0, 3.5, 360 }, { 0, 4.5, 366 } }
Pier.toFinish = { { 0, 12.5, 378 }, { 0, 12.5, 404 } }

-- Rota inteira, da largada à chegada.
function Pier.fullRoute(): { { number } }
	local out = {}
	for _, part in { Pier.toCheckpoint1, Pier.toCheckpoint2, Pier.toCheckpoint3, Pier.toTrampoline, Pier.toFinish } do
		for _, p in part do
			table.insert(out, p)
		end
	end
	return out
end

-- Peças do mapa já posicionado (Arena).
Pier.water = "KillZones.Water1"

return Pier
