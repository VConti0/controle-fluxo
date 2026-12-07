--!strict
-- Regras da dupla, isoladas para trocar uma sem mexer na corrida.
-- Restrição para regra nova: a inscrição só "chega" no instante em que a função de chegada passa a
-- devolver um tempo que já aconteceu.

type FinishMember = { finished: boolean, finishTime: number, left: boolean }

local DuoRule = {}

-- Tempo da inscrição (segundos desde a largada) ou nil se ainda não chegou.
DuoRule.finish = {
	-- Chega quando o último membro presente chega; quem saiu do servidor não segura o parceiro.
	SecondArrives = function(members: { FinishMember }): number?
		local latest: number? = nil
		local remaining = 0
		for _, m in members do
			if not m.left then
				remaining += 1
				if not m.finished then
					return nil
				end
				if latest == nil or m.finishTime > latest then
					latest = m.finishTime
				end
			end
		end
		if remaining == 0 then
			return nil
		end
		return latest
	end,
	-- Chega quando o primeiro membro chega (mesmo que ele já tenha saído depois).
	FirstArrives = function(members: { FinishMember }): number?
		local best: number? = nil
		for _, m in members do
			if m.finished and (best == nil or m.finishTime < best) then
				best = m.finishTime
			end
		end
		return best
	end,
} :: { [string]: (members: { FinishMember }) -> number? }

-- Checkpoint de volta depois de uma queda. `partners` só traz parceiros que não saíram.
DuoRule.respawn = {
	BestOfPair = function(own: number, partners: { number }): number
		local best = own
		for _, p in partners do
			if p > best then
				best = p
			end
		end
		return best
	end,
	Own = function(own: number, _partners: { number }): number
		return own
	end,
} :: { [string]: (own: number, partners: { number }) -> number }

return DuoRule
