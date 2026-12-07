-- Cenário 10: convites de dupla pelo remote DuoRequest, sem corrida. Convite, recusa, cooldown, pendente,
-- aceite (dupla nos dois sentidos), convite para quem já tem dupla, convites cruzados que somem, expiração,
-- desfazer, parceiro que sai do servidor, pedidos inválidos.

local Harness = require("../lib/Harness")

local function kinds(list): string
	local out = {}
	for _, u in list do
		table.insert(out, u.kind)
	end
	return table.concat(out, ",")
end

local function last(list)
	return list[#list]
end

return function()
	local h = Harness.new("10 · duplas: convites", { config = Harness.PIER })
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		local bia = w:addPlayer("Bia", 102)
		local caio = w:addPlayer("Caio", 103)
		local dani = w:addPlayer("Dani", 104)
		w:runFor(1)
		h:equal(w:attr(ana, "DuoPartnerId"), 0, "DuoPartnerId começa em 0")

		-- Convite e recusa.
		local t0 = w:now()
		h:fire(ana, "DuoRequest", { action = "invite", userId = 102 })
		local toBia = h:duoUpdates(bia, t0)
		h:equal(kinds(toBia), "invited", "Bia recebe 'invited'")
		h:equal(toBia[1].text, "Ana quer fazer dupla com você", "texto do convite")
		h:equal(toBia[1].userId, 101, "userId = quem convidou")
		h:check(type(toBia[1].expiresAt) == "number" and math.abs(toBia[1].expiresAt - w.workspace:GetServerTimeNow() - 30) < 1, "expiresAt = agora + 30 s (relógio do servidor)", tostring(toBia[1].expiresAt))
		local toAna = h:duoUpdates(ana, t0)
		h:equal(kinds(toAna), "sent", "Ana recebe 'sent'")
		h:equal(toAna[1].text, "Convite enviado para Bia", "texto do envio")
		h:fire(ana, "DuoRequest", { action = "invite", userId = 103 })
		h:equal(last(h:duoUpdates(ana, t0)).text, "Você já tem um convite pendente", "segundo convite com um pendente é recusado")
		h:equal(last(h:duoUpdates(ana, t0)).kind, "error", "kind error")
		h:fire(bia, "DuoRequest", { action = "decline", userId = 101 })
		h:equal(last(h:duoUpdates(ana, t0)).kind, "declined", "Ana recebe 'declined'")
		h:equal(last(h:duoUpdates(ana, t0)).text, "Bia recusou", "texto da recusa")
		h:fire(ana, "DuoRequest", { action = "invite", userId = 103 })
		h:equal(last(h:duoUpdates(ana, t0)).text, "Espere um pouco para convidar de novo", "cooldown de 2 s entre convites")
		h:fire(bia, "DuoRequest", { action = "accept", userId = 101 })
		h:equal(w:attr(bia, "DuoPartnerId"), 0, "aceitar convite que não existe mais não forma dupla")
		h:equal(last(h:duoUpdates(bia, t0)).kind, "cancelled", "e avisa que o convite sumiu")

		-- Aceite: convites cruzados somem.
		w:runFor(2.2)
		local t1 = w:now()
		h:fire(ana, "DuoRequest", { action = "invite", userId = 102 }) -- Ana -> Bia
		h:fire(caio, "DuoRequest", { action = "invite", userId = 102 }) -- Caio -> Bia
		h:fire(bia, "DuoRequest", { action = "invite", userId = 104 }) -- Bia -> Dani
		h:fire(bia, "DuoRequest", { action = "accept", userId = 101 })
		h:equal(w:attr(ana, "DuoPartnerId"), 102, "Ana: DuoPartnerId = Bia")
		h:equal(w:attr(bia, "DuoPartnerId"), 101, "Bia: DuoPartnerId = Ana")
		h:equal(last(h:duoUpdates(bia, t1)).kind, "cancelled", "Bia vê os convites cruzados sumirem")
		local formedAna = h:duoUpdates(ana, t1)
		local sawFormed = false
		for _, u in formedAna do
			if u.kind == "formed" and u.text == "Dupla com Bia formada" and u.userId == 102 then
				sawFormed = true
			end
		end
		h:check(sawFormed, "Ana recebe 'Dupla com Bia formada'", kinds(formedAna))
		local caioCancelled = false
		for _, u in h:duoUpdates(caio, t1) do
			if u.kind == "cancelled" and u.userId == 102 then
				caioCancelled = true
			end
		end
		h:check(caioCancelled, "Caio vê o convite dele cancelado")
		local daniCancelled = false
		for _, u in h:duoUpdates(dani, t1) do
			if u.kind == "cancelled" and u.userId == 102 then
				daniCancelled = true
			end
		end
		h:check(daniCancelled, "Dani vê o convite da Bia cancelado")
		h:fire(dani, "DuoRequest", { action = "accept", userId = 102 })
		h:equal(w:attr(dani, "DuoPartnerId"), 0, "convite cancelado não pode ser aceito")

		-- Convidar quem já tem dupla, e quem já tem dupla convidar.
		w:runFor(2.2)
		local t2 = w:now()
		h:fire(caio, "DuoRequest", { action = "invite", userId = 101 })
		h:equal(last(h:duoUpdates(caio, t2)).text, "Ana já está em uma dupla", "convidar quem tem dupla é recusado")
		h:fire(ana, "DuoRequest", { action = "invite", userId = 103 })
		h:equal(last(h:duoUpdates(ana, t2)).text, "Você já está em uma dupla", "quem tem dupla não convida")
		h:fire(caio, "DuoRequest", { action = "invite", userId = 103 })
		h:equal(last(h:duoUpdates(caio, t2)).kind, "error", "convidar a si mesmo é recusado")

		-- Pedidos inválidos são ignorados em silêncio.
		local t3 = w:now()
		w:runFor(1)
		h:fire(caio, "DuoRequest", "invite")
		h:fire(caio, "DuoRequest", { action = "explodir", userId = 104 })
		h:fire(caio, "DuoRequest", { action = "invite", userId = 999 })
		h:fire(caio, "DuoRequest", { action = "invite", userId = 104.5 })
		h:fire(caio, "DuoRequest", { action = "invite" })
		h:equal(#h:duoUpdates(caio, t3), 0, "pedidos inválidos não geram aviso nem erro")

		-- Expiração: convite de 30 s.
		w:runFor(1.5)
		local t4 = w:now()
		h:fire(caio, "DuoRequest", { action = "invite", userId = 104 })
		w:runFor(29)
		h:check(#h:duoUpdates(dani, t4) == 1, "aos 29 s o convite ainda vale", kinds(h:duoUpdates(dani, t4)))
		w:runFor(2)
		h:equal(kinds(h:duoUpdates(dani, t4)), "invited,expired", "Dani vê o convite expirar")
		h:equal(last(h:duoUpdates(caio, t4)).text, "O convite expirou", "Caio também")
		h:fire(dani, "DuoRequest", { action = "accept", userId = 103 })
		h:equal(w:attr(dani, "DuoPartnerId"), 0, "convite expirado não forma dupla")

		-- Desfazer: os dois são avisados.
		local t5 = w:now()
		h:fire(bia, "DuoRequest", { action = "leave" })
		h:equal(w:attr(ana, "DuoPartnerId"), 0, "desfazer zera DuoPartnerId de um")
		h:equal(w:attr(bia, "DuoPartnerId"), 0, "e do outro")
		h:equal(last(h:duoUpdates(ana, t5)).text, "Bia desfez a dupla", "Ana vê 'Bia desfez a dupla'")
		h:equal(last(h:duoUpdates(ana, t5)).kind, "disbanded", "kind disbanded")

		-- Parceiro sai do servidor.
		w:runFor(2.2)
		h:fire(caio, "DuoRequest", { action = "invite", userId = 104 })
		h:fire(dani, "DuoRequest", { action = "accept", userId = 103 })
		h:equal(w:attr(dani, "DuoPartnerId"), 103, "Dani e Caio formaram dupla")
		local t6 = w:now()
		w:removePlayer(caio)
		w:runFor(0.3)
		h:equal(w:attr(dani, "DuoPartnerId"), 0, "parceiro saiu: DuoPartnerId volta a 0")
		h:equal(last(h:duoUpdates(dani, t6)).text, "Caio saiu do jogo", "Dani vê 'Caio saiu do jogo'")

		-- Convidado sai com convite pendente: quem convidou fica livre para convidar de novo.
		w:runFor(2.2)
		local t7 = w:now()
		h:fire(ana, "DuoRequest", { action = "invite", userId = 104 })
		w:removePlayer(dani)
		w:runFor(0.3)
		h:equal(last(h:duoUpdates(ana, t7)).kind, "cancelled", "Ana vê o convite para quem saiu cancelado")
		w:runFor(2)
		h:fire(ana, "DuoRequest", { action = "invite", userId = 102 })
		h:equal(last(h:duoUpdates(ana, t7)).kind, "sent", "e pode convidar outra pessoa (sem convite pendente preso)")
	end)
	return h:finish(if ok then nil else err)
end
