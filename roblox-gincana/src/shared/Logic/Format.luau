--!strict
-- Textos da tela (tempo, relógio, ordinal, nomes). Módulo puro: só math e string.

local Format = {}

-- Arredonda ao centésimo mais próximo (e não trunca): 62.35 em ponto flutuante é
-- 62.3499..., e truncar mostraria 1:02.34. Arredondar também faz 59.999 virar 1:00.00
-- com o "vai um" correto.
local function splitSeconds(totalSeconds: number, centis: boolean): (number, number, number, number)
	local value = math.max(0, totalSeconds)
	local units = if centis then math.floor(value * 100 + 0.5) else math.floor(value + 0.5)
	local perSecond = if centis then 100 else 1
	local wholeSeconds = units // perSecond
	local fraction = units % perSecond
	local hours = wholeSeconds // 3600
	local minutes = (wholeSeconds % 3600) // 60
	local seconds = wholeSeconds % 60
	return hours, minutes, seconds, fraction
end

-- "1:02.35" (ou "1:00:02.35" a partir de 1 hora). Tempo de corrida, com centésimos.
function Format.time(seconds: number): string
	local hours, minutes, secs, centis = splitSeconds(seconds, true)
	if hours > 0 then
		return string.format("%d:%02d:%02d.%02d", hours, minutes, secs, centis)
	end
	return string.format("%d:%02d.%02d", minutes, secs, centis)
end

-- "0:32". Contagem regressiva: arredonda para cima, para nunca mostrar 0:00 com tempo sobrando.
function Format.clock(seconds: number): string
	local value = math.max(0, seconds)
	local whole = math.ceil(value)
	local hours = whole // 3600
	local minutes = (whole % 3600) // 60
	local secs = whole % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, secs)
	end
	return string.format("%d:%02d", minutes, secs)
end

-- "3º". Colocação 0 (não chegou) ou inválida vira travessão.
function Format.ordinal(place: number): string
	local n = math.floor(place)
	if n < 1 then
		return "–"
	end
	return string.format("%dº", n)
end

-- "Ana", "Ana & Bia", "Ana, Bia & Cid".
function Format.names(list: { string }): string
	local count = #list
	if count == 0 then
		return ""
	elseif count == 1 then
		return list[1]
	end
	local head = table.concat(list, ", ", 1, count - 1)
	return head .. " & " .. list[count]
end

-- "0 votos", "1 voto", "2 votos".
function Format.votes(count: number): string
	local n = math.max(0, math.floor(count))
	if n == 1 then
		return "1 voto"
	end
	return string.format("%d votos", n)
end

-- Sublinha de uma dupla no resultado: "Ana 0:58.10 · Bia 1:01.02". Tempo negativo = não chegou.
-- Se as duas listas têm tamanhos diferentes, usa só os pares completos.
function Format.memberTimes(names: { string }, times: { number }): string
	local parts: { string } = {}
	for index = 1, math.min(#names, #times) do
		local time = times[index]
		local text = if time >= 0 then Format.time(time) else "não chegou"
		table.insert(parts, names[index] .. " " .. text)
	end
	return table.concat(parts, " · ")
end

-- Rodapé do resultado do próprio jogador. `best` e `previous` negativos = sem informação.
--   novo recorde:  "Seu tempo: 1:01.10 · novo recorde! (antes 1:02.35)"
--   sem novo:      "Seu tempo: 1:01.10 · recorde: 0:59.80"
--   sem recorde:   "Seu tempo: 1:01.10"
function Format.ownResult(time: number, newRecord: boolean, previous: number, best: number): string
	local line = "Seu tempo: " .. Format.time(time)
	if newRecord then
		line ..= " · novo recorde!"
		if previous >= 0 then
			line ..= " (antes " .. Format.time(previous) .. ")"
		end
	elseif best >= 0 then
		line ..= " · recorde: " .. Format.time(best)
	end
	return line
end

return Format
