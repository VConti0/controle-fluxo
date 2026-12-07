--!strict
-- Dados salvos do jogador (melhores tempos por mapa e variação), sem Roblox. Formato guardado no DataStore:
--   { v = 1, variants = { [variantId] = { best = { [mapName] = segundos }, rounds = n, finishes = n } } }
-- `migrate` é o único caminho de leitura. Campo de rating por variação está reservado (não implementado).

export type VariantData = { best: { [string]: number }, rounds: number, finishes: number }
export type Data = { v: number, variants: { [string]: VariantData } }

type RecordEntry = {
	userIds: { number },
	time: number,
	finished: boolean,
	left: boolean,
	memberTimes: { number }?,
}
export type RoundRecord = { variantId: string, mapName: string, entries: { RecordEntry } }
export type NewBest = { mapName: string, variantId: string, time: number, previous: number? }

local PlayerData = {}

PlayerData.VERSION = 1

function PlayerData.empty(): Data
	return { v = PlayerData.VERSION, variants = {} }
end

local function validTime(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

local function validCount(value: any): number
	if type(value) == "number" and value == value and value >= 0 and value < math.huge then
		return math.floor(value)
	end
	return 0
end

local function sanitizeVariant(raw: any): VariantData?
	if type(raw) ~= "table" then
		return nil
	end
	local best: { [string]: number } = {}
	if type(raw.best) == "table" then
		for mapName, time in raw.best do
			if type(mapName) == "string" and validTime(time) then
				best[mapName] = time
			end
		end
	end
	return { best = best, rounds = validCount(raw.rounds), finishes = validCount(raw.finishes) }
end

-- (dados saneados, podeGravar). nil ou lixo viram vazio e gravável; versão maior que a conhecida é lida
-- e saneada, mas não pode ser gravada de volta (outra versão do jogo é dona do formato).
function PlayerData.migrate(raw: any): (Data, boolean)
	if type(raw) ~= "table" or type(raw.v) ~= "number" or raw.v ~= raw.v or raw.v < 1 then
		return PlayerData.empty(), true
	end
	local data: Data = { v = math.floor(raw.v), variants = {} }
	if type(raw.variants) == "table" then
		for id, entry in raw.variants do
			local clean = sanitizeVariant(entry)
			if type(id) == "string" and clean ~= nil then
				data.variants[id] = clean
			end
		end
	end
	if data.v > PlayerData.VERSION then
		return data, false
	end
	data.v = PlayerData.VERSION
	return data, true
end

local function variantOf(data: Data, variantId: string): VariantData
	local entry = data.variants[variantId]
	if entry == nil then
		entry = { best = {}, rounds = 0, finishes = 0 }
		data.variants[variantId] = entry
	end
	return entry
end

-- Registra a rodada de `userId` em `data` e em `pending` (que guarda só o que ainda não foi gravado).
-- Usa o tempo do próprio membro; tempo menor que `minSeconds` não vale (sanidade) e entrada `left` é
-- ignorada. Devolve o novo recorde ou nil.
function PlayerData.applyRecord(
	data: Data,
	pending: Data,
	record: RoundRecord,
	userId: number,
	minSeconds: number
): NewBest?
	local entry: RecordEntry? = nil
	local slot = 0
	for _, candidate in record.entries do
		local index = table.find(candidate.userIds, userId)
		if index ~= nil then
			entry = candidate
			slot = index
			break
		end
	end
	if entry == nil or entry.left then
		return nil
	end

	local time = -1
	local memberTimes = entry.memberTimes
	if memberTimes ~= nil then
		time = memberTimes[slot] or -1
	elseif entry.finished then
		time = entry.time
	end
	local counts = validTime(time) and time >= minSeconds

	local variantId, mapName = record.variantId, record.mapName
	for _, target in { data, pending } do
		local variant = variantOf(target, variantId)
		variant.rounds += 1
		if counts then
			variant.finishes += 1
		end
	end
	if not counts then
		return nil
	end

	local stored = variantOf(data, variantId)
	local previous = stored.best[mapName]
	if previous ~= nil and time >= previous then
		return nil
	end
	stored.best[mapName] = time
	local waiting = variantOf(pending, variantId)
	local queued = waiting.best[mapName]
	if queued == nil or time < queued then
		waiting.best[mapName] = time
	end
	return { mapName = mapName, variantId = variantId, time = time, previous = previous }
end

-- Junta o que está guardado com o que ainda não foi gravado: menor tempo por mapa, contadores somados.
function PlayerData.merge(stored: Data, pending: Data): Data
	local out = PlayerData.empty()
	for _, source in { stored, pending } do
		for id, entry in source.variants do
			local target = variantOf(out, id)
			target.rounds += entry.rounds
			target.finishes += entry.finishes
			for mapName, time in entry.best do
				local current = target.best[mapName]
				if current == nil or time < current then
					target.best[mapName] = time
				end
			end
		end
	end
	return out
end

function PlayerData.bestFor(data: Data, variantId: string, mapName: string): number?
	local entry = data.variants[variantId]
	if entry == nil then
		return nil
	end
	return entry.best[mapName]
end

-- Sem nada a gravar (nenhuma rodada, nenhum tempo).
function PlayerData.isEmpty(data: Data): boolean
	for _, entry in data.variants do
		if entry.rounds > 0 or entry.finishes > 0 or next(entry.best) ~= nil then
			return false
		end
	end
	return true
end

return PlayerData
