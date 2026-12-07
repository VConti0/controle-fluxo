--!strict
-- Monta as inscrições da corrida (solo ou dupla) a partir de quem está na foto da largada.

local Entries = {}

-- `partners` mapeia userId -> userId do parceiro (basta uma das direções). A dupla só vale se os dois estão
-- na foto e a variação permite; senão cada um corre solo. A ordem segue `userIds`.
function Entries.build(
	userIds: { number },
	partners: { [number]: number },
	duosAllowed: boolean
): { { userIds: { number } } }
	local present: { [number]: boolean } = {}
	for _, id in userIds do
		present[id] = true
	end

	local used: { [number]: boolean } = {}
	local out: { { userIds: { number } } } = {}
	for _, id in userIds do
		if not used[id] then
			used[id] = true
			local partner: number? = nil
			if duosAllowed then
				local candidate = partners[id]
				if candidate == nil then
					-- procura quem aponta para este jogador
					for from, to in partners do
						if to == id then
							candidate = from
							break
						end
					end
				end
				if candidate ~= nil and candidate ~= id and present[candidate] and not used[candidate] then
					partner = candidate
				end
			end
			if partner ~= nil then
				used[partner] = true
				table.insert(out, { userIds = { id, partner } })
			else
				table.insert(out, { userIds = { id } })
			end
		end
	end
	return out
end

return Entries
