local Duos = require("../src/shared/Logic/Duos")

local tests = {}
local EXPIRE, COOLDOWN = 30, 2

local function invite(s: any, from: number, to: number, now: number): (boolean, string)
	return Duos.invite(s, from, to, now, EXPIRE, COOLDOWN)
end

tests["convite simples e aceite formam a dupla nos dois sentidos"] = function()
	local s = Duos.new()
	local ok, code = invite(s, 1, 2, 100)
	assert(ok and code == "ok")
	local list = Duos.incoming(s, 2, 101)
	assert(#list == 1 and list[1].from == 1 and list[1].expiresAt == 130)
	ok, code = Duos.accept(s, 2, 1, 105)
	assert(ok and code == "ok")
	local snap = Duos.snapshot(s)
	assert(snap[1] == 2 and snap[2] == 1)
	assert(#Duos.incoming(s, 2, 106) == 0)
end

tests["recusas de convite: self, busy_from, busy_to, pending, cooldown"] = function()
	local s = Duos.new()
	local ok, code = invite(s, 1, 1, 0)
	assert(not ok and code == "self")

	invite(s, 3, 4, 0)
	Duos.accept(s, 4, 3, 1)
	ok, code = invite(s, 3, 5, 10)
	assert(not ok and code == "busy_from")
	ok, code = invite(s, 5, 4, 10)
	assert(not ok and code == "busy_to")

	ok = invite(s, 5, 6, 10)
	assert(ok)
	ok, code = invite(s, 5, 7, 10.5)
	assert(not ok and code == "pending")
end

tests["cooldown conta a partir do último convite de quem convidou"] = function()
	local s = Duos.new()
	assert(invite(s, 1, 2, 100))
	assert(Duos.decline(s, 2, 1))
	local ok, code = invite(s, 1, 3, 101)
	assert(not ok and code == "cooldown")
	ok = invite(s, 1, 3, 102)
	assert(ok)
	-- depois do cooldown, mas com convite pendente vencido: o vencido não conta como pendente
	local s2 = Duos.new()
	assert(invite(s2, 1, 2, 0))
	ok, code = invite(s2, 1, 3, 31)
	assert(ok, code)
end

tests["accept: sem convite, convite para outro, expirado"] = function()
	local s = Duos.new()
	local ok, code = Duos.accept(s, 2, 1, 0)
	assert(not ok and code == "no_invite")
	invite(s, 1, 2, 0)
	ok, code = Duos.accept(s, 3, 1, 1)
	assert(not ok and code == "no_invite")
	ok, code = Duos.accept(s, 2, 1, 30)
	assert(not ok and code == "expired")
	ok, code = Duos.accept(s, 2, 1, 31)
	assert(not ok and code == "no_invite") -- o vencido foi apagado
	assert(next(Duos.snapshot(s)) == nil)
end

tests["aceitar limpa convites cruzados dos dois"] = function()
	local s = Duos.new()
	assert(invite(s, 1, 2, 0)) -- A -> B
	assert(invite(s, 3, 2, 0)) -- C -> B
	assert(invite(s, 2, 4, 0)) -- B -> D
	local ok = Duos.accept(s, 2, 1, 5)
	assert(ok)
	assert(#Duos.incoming(s, 2, 6) == 0)
	assert(#Duos.incoming(s, 4, 6) == 0)
	local ok2, code = Duos.accept(s, 2, 3, 6)
	assert(not ok2 and code == "no_invite")
	assert(next(s.invites) == nil)
end

tests["decline apaga só o convite pedido"] = function()
	local s = Duos.new()
	invite(s, 1, 2, 0)
	invite(s, 3, 2, 0)
	local ok, code = Duos.decline(s, 2, 1)
	assert(ok and code == "ok")
	local list = Duos.incoming(s, 2, 1)
	assert(#list == 1 and list[1].from == 3)
	ok, code = Duos.decline(s, 2, 1)
	assert(not ok and code == "no_invite")
end

tests["expire devolve só os vencidos"] = function()
	local s = Duos.new()
	invite(s, 1, 2, 0) -- vence em 30
	invite(s, 3, 4, 10) -- vence em 40
	local gone = Duos.expire(s, 35)
	assert(#gone == 1 and gone[1].from == 1 and gone[1].to == 2)
	assert(#Duos.incoming(s, 4, 35) == 1)
	assert(#Duos.expire(s, 35) == 0)
end

tests["incoming ordenado por expiresAt"] = function()
	local s = Duos.new()
	invite(s, 5, 9, 10)
	invite(s, 6, 9, 2)
	invite(s, 7, 9, 5)
	local list = Duos.incoming(s, 9, 11)
	assert(#list == 3 and list[1].from == 6 and list[2].from == 7 and list[3].from == 5)
end

tests["leave é simétrico e devolve o ex-parceiro"] = function()
	local s = Duos.new()
	invite(s, 1, 2, 0)
	Duos.accept(s, 2, 1, 1)
	assert(Duos.leave(s, 2) == 1)
	assert(next(Duos.snapshot(s)) == nil)
	assert(Duos.leave(s, 2) == nil and Duos.leave(s, 1) == nil)
end

tests["removePlayer: dupla e convites nos dois sentidos"] = function()
	local s = Duos.new()
	invite(s, 1, 2, 0)
	Duos.accept(s, 2, 1, 1)
	-- 3 convida 1? 1 já está em dupla: recusado. 5 -> 9 e 9 -> 6 são os convites do removido.
	invite(s, 5, 9, 0)
	invite(s, 9, 6, 0)
	invite(s, 7, 8, 0)
	local other, dropped = Duos.removePlayer(s, 9)
	assert(other == nil and #dropped == 2)
	assert(#Duos.incoming(s, 9, 1) == 0 and #Duos.incoming(s, 6, 1) == 0)
	assert(#Duos.incoming(s, 8, 1) == 1)
	local partner, dropped2 = Duos.removePlayer(s, 1)
	assert(partner == 2 and #dropped2 == 0)
	assert(next(Duos.snapshot(s)) == nil)
	-- sem cooldown depois de sair (o estado dele foi apagado)
	assert(s.lastInviteAt[9] == nil)
end

tests["snapshot é uma cópia"] = function()
	local s = Duos.new()
	invite(s, 1, 2, 0)
	Duos.accept(s, 2, 1, 1)
	local snap = Duos.snapshot(s)
	snap[1] = nil
	assert(Duos.snapshot(s)[1] == 2)
end

return tests
