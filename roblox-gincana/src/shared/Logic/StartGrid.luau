--!strict
-- Vagas de largada no espaço local do StartPad (origem no centro da peça, X e Z no plano do piso).

export type Slot = { x: number, z: number, dy: number }

local StartGrid = {}

-- Altura extra entre camadas, só usada se o pad não comportar todos (pad fora do contrato).
local LAYER_HEIGHT = 4

local function layout(usableX: number, usableZ: number, spacing: number): (number, number)
	-- 1e-9 evita perder uma coluna por erro de ponto flutuante (36 / 4 = 9 exato, mas 36 / 3.6 não).
	local cols = math.floor(usableX / spacing + 1e-9) + 1
	local rows = math.floor(usableZ / spacing + 1e-9) + 1
	return cols, rows
end

-- Grade centrada, colunas em X, primeira linha mais perto de +Z. Se não couber, reduz o espaçamento de
-- 0,5 em 0,5 até `minSpacing`; se ainda não couber, repete as vagas em camadas mais altas.
function StartGrid.slots(
	padX: number,
	padZ: number,
	count: number,
	spacing: number,
	minSpacing: number,
	margin: number
): { Slot }
	local out: { Slot } = {}
	if count <= 0 then
		return out
	end
	local usableX = math.max(padX - 2 * margin, 0)
	local usableZ = math.max(padZ - 2 * margin, 0)
	local sp = math.max(spacing, minSpacing)
	local cols, rows = layout(usableX, usableZ, sp)
	while cols * rows < count and sp > minSpacing do
		sp = math.max(sp - 0.5, minSpacing)
		cols, rows = layout(usableX, usableZ, sp)
	end
	local capacity = cols * rows

	for i = 0, count - 1 do
		local layer = math.floor(i / capacity)
		local j = i % capacity
		local layerCount = math.min(count - layer * capacity, capacity)
		local colsUsed = math.min(cols, layerCount)
		local rowsUsed = math.ceil(layerCount / colsUsed)
		local row = math.floor(j / colsUsed)
		local col = j % colsUsed
		-- A última linha pode ter menos gente; ela fica centrada.
		local inRow = if row == rowsUsed - 1 then layerCount - row * colsUsed else colsUsed
		table.insert(out, {
			x = (col - (inRow - 1) / 2) * sp,
			z = ((rowsUsed - 1) / 2 - row) * sp,
			dy = layer * LAYER_HEIGHT,
		})
	end
	return out
end

return StartGrid
