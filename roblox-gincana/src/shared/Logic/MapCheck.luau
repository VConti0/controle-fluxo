--!strict
-- Conferência de um mapa contra o contrato (docs/CONTRATO.md, seção 2), sem Roblox. O servidor monta o
-- resumo lendo o modelo; aqui só se decide. Mapa inválido sai do catálogo da votação.

export type Summary = {
	name: string,
	isModel: boolean,
	hasPrimary: boolean,
	finishCount: number,
	checkpointIndexes: { number },
	timeLimit: any,
	killY: any,
	order: any,
	gravity: any,
}

local MapCheck = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- (válido, problemas). TimeLimit e KillY não invalidam o mapa: o MapLoader usa limites e padrões.
function MapCheck.check(summary: Summary): (boolean, { string })
	local problems: { string } = {}
	if not summary.isModel then
		table.insert(problems, "não é um Model")
		return false, problems
	end
	if not summary.hasPrimary then
		table.insert(problems, "sem PrimaryPart (StartPad)")
	end
	if summary.finishCount ~= 1 then
		table.insert(problems, `esperava 1 Finish, achou {summary.finishCount}`)
	end

	local count = #summary.checkpointIndexes
	if count == 0 then
		table.insert(problems, "nenhum checkpoint")
	else
		local seen: { [number]: boolean } = {}
		local duplicated = false
		for _, index in summary.checkpointIndexes do
			if seen[index] then
				duplicated = true
			end
			seen[index] = true
		end
		if duplicated then
			table.insert(problems, "índice de checkpoint repetido")
		end
		for i = 1, count do
			if not seen[i] then
				table.insert(problems, `falta o checkpoint {i}`)
				break
			end
		end
		if not duplicated then
			for _, index in summary.checkpointIndexes do
				if index < 1 or index > count or index ~= math.floor(index) then
					table.insert(problems, `índice de checkpoint fora de 1..{count}: {index}`)
					break
				end
			end
		end
	end

	local order = summary.order
	if not isFinite(order) or order < 0 or order > 10 or order ~= math.floor(order) then
		table.insert(problems, "Order ausente ou fora de 0..10")
	end
	local gravity = summary.gravity
	if gravity ~= nil and (not isFinite(gravity) or gravity <= 0) then
		table.insert(problems, "Gravity precisa ser maior que 0")
	end
	return #problems == 0, problems
end

-- TimeLimit dentro de [min, max]; ausente ou não numérico usa `default` (também limitado).
function MapCheck.timeLimit(raw: any, min: number, max: number, default: number): number
	local value = if isFinite(raw) then raw :: number else default
	return math.max(min, math.min(max, value))
end

return MapCheck
