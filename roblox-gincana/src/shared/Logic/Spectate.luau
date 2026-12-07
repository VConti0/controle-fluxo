--!strict
-- Espectador: escolha do próximo alvo a assistir. Módulo puro (só table e math).

local Spectate = {}

-- Cópia ordenada e sem repetidos (a lista de entrada pode vir em qualquer ordem).
local function normalize(targets: { number }): { number }
	local sorted = table.clone(targets)
	table.sort(sorted)
	local out: { number } = {}
	for _, id in sorted do
		if out[#out] ~= id then
			table.insert(out, id)
		end
	end
	return out
end

local function indexOf(list: { number }, id: number): number?
	for index, value in list do
		if value == id then
			return index
		end
	end
	return nil
end

-- Anda `direction` (+1 avança, -1 volta, sinal apenas) na lista de userIds, em círculo.
--   * lista vazia: nil;
--   * sem alvo atual: avançar começa no primeiro, voltar no último;
--   * alvo atual que sumiu da lista: o mais próximo na direção pedida (o menor id maior que o
--     atual ao avançar; o maior id menor que o atual ao voltar), dando a volta se não houver;
--   * direção 0: mantém o atual se ainda existe; se sumiu, age como avançar.
function Spectate.step(targets: { number }, current: number?, direction: number): number?
	local list = normalize(targets)
	local count = #list
	if count == 0 then
		return nil
	end
	local sign = if direction > 0 then 1 elseif direction < 0 then -1 else 0
	if current == nil then
		return if sign < 0 then list[count] else list[1]
	end
	local index = indexOf(list, current)
	if index ~= nil then
		if sign == 0 then
			return current
		end
		return list[(index - 1 + sign) % count + 1]
	end
	-- O alvo atual sumiu: acha o vizinho pelo valor do id.
	if sign < 0 then
		for i = count, 1, -1 do
			if list[i] < current then
				return list[i]
			end
		end
		return list[count]
	end
	for i = 1, count do
		if list[i] > current then
			return list[i]
		end
	end
	return list[1]
end

return Spectate
