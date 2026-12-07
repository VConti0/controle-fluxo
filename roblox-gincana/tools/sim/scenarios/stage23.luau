-- Cenário 9: a tela das Etapas 2 e 3 contra o servidor de hoje (sem votação, duplas nem recordes).
-- Parte 1: os painéis novos montam e ficam escondidos/inertes (a tela da Etapa 1 não muda).
-- Parte 2: o roteiro faz o papel de um servidor das Etapas 2 e 3 (remotes, atributos e DuoUpdate com
-- os nomes da docs/equipe2-etapas2-3.md, seção 4) e confere votação, duplas, parceiro na corrida,
-- recorde, resultado de dupla e espectador (alvo que troca, chega, sai; volta da câmera).
-- Ana, Dan e Eve correm; Bia (celular) e Cid ficam no lobby.

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")
local roblox = require("@lune/roblox")

local NEW_PARTS = {
	"VotePanel", "DuoButton", "DuoPanel", "InviteCard", "DuoNotice", "PartnerLine",
	"SpectateButton", "SpectateBar", "CountdownRecord",
}

return function()
	local h = Harness.new("9 · telas das etapas 2 e 3 (votação, duplas, recorde, espectador)")
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		local bia = w:addPlayer("Bia", 102, { viewport = roblox.Vector2.new(667, 375) })
		local cid = w:addPlayer("Cid", 103)
		local dan = w:addPlayer("Dan", 104)
		local eve = w:addPlayer("Eve", 105)
		w:runFor(1)

		local function serverNow()
			return w.T0 + w.sched.now
		end
		local function text(player, path)
			local g = w:findGui(player, path)
			return g and g.Text
		end
		local function shown(player, path)
			local g = w:findGui(player, path)
			return g ~= nil and w:guiShown(g)
		end
		local function rect(player, path)
			local g = w:wrap(w:findGui(player, path))
			return g.AbsolutePosition, g.AbsoluteSize
		end
		local function lastRequest(remote)
			local list = w:clientRequests(remote)
			return list[#list]
		end
		local function inside(pos, size)
			return pos.X >= 0 and pos.Y >= 0 and pos.X + size.X <= 667 and pos.Y + size.Y <= 375
		end

		-- Parte 1: servidor de hoje -------------------------------------------------------------------
		local missing = {}
		for _, name in NEW_PARTS do
			if not w:findGui(ana, "GincanaHud." .. name) then
				table.insert(missing, name)
			end
		end
		h:check(#missing == 0, "painéis novos montados", table.concat(missing, ", "))
		for _, name in NEW_PARTS do
			h:check(not shown(ana, "GincanaHud." .. name), `servidor de hoje: {name} escondido`)
		end

		-- Parte 2a: duplas, ainda sem ninguém na fila (Waiting) ------------------------------------------
		w:serverRemote("DuoRequest")
		w:serverRemote("DuoUpdate")
		w:runFor(0.2)
		h:check(shown(ana, "GincanaHud.DuoButton"), "com o remote DuoRequest: botão Dupla aparece")
		local qp, qs = rect(bia, "GincanaHud.QueueButton")
		local dp, ds = rect(bia, "GincanaHud.DuoButton")
		h:check(ds.Y >= 44 and dp.Y >= qp.Y + qs.Y and inside(dp, ds), "celular: botão Dupla ≥ 44, abaixo do botão da fila e dentro da tela", `{dp} {ds}`)

		h:check(w:click(ana, "GincanaHud.DuoButton"), "toque em Dupla")
		w:runFor(0.4)
		h:check(shown(ana, "GincanaHud.DuoPanel"), "painel de dupla abre")
		h:equal(text(ana, "GincanaHud.DuoPanel.PartnerLine"), "Você está sem dupla", "sem dupla")
		h:check(not shown(ana, "GincanaHud.DuoPanel.Leave"), "sem dupla: nada para desfazer")
		local rowsOfAna = 0
		for _, row in w:findGui(ana, "GincanaHud.DuoPanel.List"):GetChildren() do
			if row:IsA("Frame") then
				rowsOfAna += 1
			end
		end
		h:equal(rowsOfAna, 4, "lista com os 4 outros jogadores")
		local invite = nil
		for _, row in w:findGui(ana, "GincanaHud.DuoPanel.List"):GetChildren() do
			if row:IsA("Frame") then
				local label = row:FindFirstChild("Name")
				if label and label.Text == "Bia" then
					invite = row:FindFirstChild("Invite")
				end
			end
		end
		h:check(invite ~= nil and w:guiShown(invite), "linha da Bia tem 'Convidar'")
		h:check(invite ~= nil and w:wrap(invite).AbsoluteSize.Y >= 44, "'Convidar' com altura de toque")
		h:check(w:clickGui(ana, invite), "toque em Convidar")
		w:runFor(0.2)
		local req = lastRequest("DuoRequest")
		h:check(req ~= nil and req.args[1].action == "invite" and req.args[1].userId == 102, "convidar manda { action = 'invite', userId = 102 }")

		-- O servidor responde: convite enviado (Ana) e recebido (Bia).
		w:fireClient(ana, "DuoUpdate", { kind = "sent", userId = 102, text = "Convite enviado para Bia", expiresAt = serverNow() + 30 })
		w:fireClient(bia, "DuoUpdate", { kind = "invited", userId = 101, text = "Ana quer fazer dupla com você", expiresAt = serverNow() + 30 })
		w:runFor(0.5)
		h:check(shown(ana, "GincanaHud.DuoNotice") and text(ana, "GincanaHud.DuoNotice.Text") == "Convite enviado para Bia", "Ana: aviso 'Convite enviado para Bia'")
		local status = nil
		for _, row in w:findGui(ana, "GincanaHud.DuoPanel.List"):GetChildren() do
			local label = row:FindFirstChild("Name")
			if label and label.Text == "Bia" then
				status = row:FindFirstChild("Status").Text
				h:check(not w:guiShown(row:FindFirstChild("Invite")), "convite pendente: sem 'Convidar' na linha da Bia")
			end
		end
		h:check(status ~= nil and string.match(status, "^convite enviado %(0:%d%d%)$") ~= nil, "linha da Bia: convite enviado com relógio", status)
		h:check(shown(bia, "GincanaHud.InviteCard"), "Bia: cartão de convite")
		local line = text(bia, "GincanaHud.InviteCard.Text")
		h:check(string.match(line, "^Ana quer fazer dupla com você %(0:%d%d%)$") ~= nil, "cartão: texto e relógio", line)
		local cp, cs = rect(bia, "GincanaHud.InviteCard")
		h:check(inside(cp, cs) and cp.Y >= 56, "celular: cartão dentro da tela e abaixo da barra do topo", `{cp} {cs}`)
		for _, b in { "Accept", "Decline" } do
			local bp, bs = rect(bia, "GincanaHud.InviteCard." .. b)
			h:check(bs.Y >= 44 and inside(bp, bs), `celular: {b} ≥ 44 e dentro da tela`, `{bp} {bs}`)
		end

		-- Bia recusa.
		h:check(w:click(bia, "GincanaHud.InviteCard.Decline"), "Bia toca em Recusar")
		w:runFor(0.2)
		req = lastRequest("DuoRequest")
		h:check(req.args[1].action == "decline" and req.args[1].userId == 101, "recusar manda { action = 'decline', userId = 101 }")
		h:check(not shown(bia, "GincanaHud.InviteCard"), "cartão some depois de recusar")
		w:fireClient(ana, "DuoUpdate", { kind = "declined", userId = 102, text = "Bia recusou" })
		w:runFor(0.4)
		h:equal(text(ana, "GincanaHud.DuoNotice.Text"), "Bia recusou", "Ana: aviso 'Bia recusou'")
		w:runFor(3.2)
		h:check(not shown(ana, "GincanaHud.DuoNotice"), "aviso some depois de 3 s")

		-- Convite que expira sozinho (2 s).
		w:fireClient(bia, "DuoUpdate", { kind = "invited", userId = 101, text = "Ana quer fazer dupla com você", expiresAt = serverNow() + 2 })
		w:runFor(0.5)
		h:check(shown(bia, "GincanaHud.InviteCard"), "convite curto aparece")
		w:runFor(2)
		h:check(not shown(bia, "GincanaHud.InviteCard"), "convite some ao expirar")

		-- Convite aceito: dupla formada.
		w:fireClient(bia, "DuoUpdate", { kind = "invited", userId = 101, text = "Ana quer fazer dupla com você", expiresAt = serverNow() + 30 })
		w:runFor(0.5)
		h:check(w:click(bia, "GincanaHud.InviteCard.Accept"), "Bia toca em Aceitar")
		w:runFor(0.2)
		req = lastRequest("DuoRequest")
		h:check(req.args[1].action == "accept" and req.args[1].userId == 101, "aceitar manda { action = 'accept', userId = 101 }")
		w:setPlayerAttr(ana, "DuoPartnerId", 102)
		w:setPlayerAttr(bia, "DuoPartnerId", 101)
		w:fireClient(ana, "DuoUpdate", { kind = "formed", userId = 102, text = "Dupla com Bia formada" })
		w:runFor(0.5)
		h:equal(text(ana, "GincanaHud.DuoPanel.PartnerLine"), "Sua dupla: Bia", "Ana: 'Sua dupla: Bia'")
		h:check(shown(ana, "GincanaHud.DuoPanel.Leave"), "Ana: botão Desfazer")
		local statusBia
		for _, row in w:findGui(ana, "GincanaHud.DuoPanel.List"):GetChildren() do
			local label = row:FindFirstChild("Name")
			if label and label.Text == "Cid" then
				h:check(not w:guiShown(row:FindFirstChild("Invite")), "com dupla: sem 'Convidar' nas outras linhas")
			elseif label and label.Text == "Bia" then
				statusBia = row:FindFirstChild("Status").Text
			end
		end
		h:equal(statusBia, "sua dupla", "linha da Bia: 'sua dupla'")
		h:check(w:click(ana, "GincanaHud.DuoPanel.Leave"), "Ana toca em Desfazer")
		w:runFor(0.2)
		req = lastRequest("DuoRequest")
		h:check(req.args[1].action == "leave", "desfazer manda { action = 'leave' }")
		w:setPlayerAttr(ana, "DuoPartnerId", 0)
		w:setPlayerAttr(bia, "DuoPartnerId", 0)
		w:runFor(0.4)
		h:equal(text(ana, "GincanaHud.DuoPanel.PartnerLine"), "Você está sem dupla", "de volta a sem dupla")
		h:check(w:click(ana, "GincanaHud.DuoPanel.Close"), "Ana fecha o painel")
		w:runFor(0.1)
		h:check(not shown(ana, "GincanaHud.DuoPanel"), "painel fecha")

		-- Parte 2b: votação ------------------------------------------------------------------------------
		h:joinQueue(ana)
		h:joinQueue(dan)
		h:joinQueue(eve)
		h:waitPhase("Intermission", 3)
		w:runFor(0.3)
		-- ainda sem VoteOptionCount: nada de votação, texto da Etapa 1
		h:check(not shown(ana, "GincanaHud.VotePanel"), "sem VoteOptionCount: votação escondida")
		h:check(string.match(text(ana, "GincanaHud.TopBar.Text"), "^Próxima rodada em 0:%d%d · Clássica$") ~= nil, "sem votação: barra do topo como na Etapa 1")

		local options = {
			{ "Vulcão", "Clássica", 0 }, { "Fábrica", "Empurra", 0 }, { "Geleira", "Clássica", 0 },
		}
		w:serverRemote("Vote")
		w:setRoundAttr("VoteOptionCount", 3)
		for i, o in options do
			w:setRoundAttr("VoteMap" .. i, "Map" .. i)
			w:setRoundAttr("VoteMapName" .. i, o[1])
			w:setRoundAttr("VoteVariant" .. i, o[2])
			w:setRoundAttr("VoteVariantName" .. i, o[2])
			w:setRoundAttr("VoteCount" .. i, o[3])
		end
		w:setPlayerAttr(ana, "VotedOption", 0)
		w:runFor(0.4)
		h:check(shown(ana, "GincanaHud.VotePanel"), "votação aparece no intervalo")
		for i = 1, 3 do
			h:check(shown(ana, "GincanaHud.VotePanel.Card" .. i), `cartão {i} visível`)
		end
		h:equal(text(ana, "GincanaHud.VotePanel.Card2"), "Fábrica\nEmpurra\n0 votos", "cartão 2: mapa, variação e votos")
		local clock = text(ana, "GincanaHud.TopBar.Text")
		h:check(string.match(clock, "^Vote no próximo mapa · 0:%d%d$") ~= nil, "na fila: 'Vote no próximo mapa · 0:SS'", clock)
		h:check(not shown(ana, "GincanaHud.VotePanel.Hint"), "na fila: sem a dica de entrar")
		-- Bia (fora da fila, celular)
		h:check(shown(bia, "GincanaHud.VotePanel.Hint") and text(bia, "GincanaHud.VotePanel.Hint") == "Entre na gincana para votar", "fora da fila: 'Entre na gincana para votar'")
		for i = 1, 3 do
			local p, s = rect(bia, "GincanaHud.VotePanel.Card" .. i)
			h:check(s.Y >= 44 and inside(p, s), `celular: cartão {i} ≥ 44 de altura e dentro da tela`, `{p} {s}`)
		end
		local vp, vs = rect(bia, "GincanaHud.VotePanel")
		h:check(inside(vp, vs) and vp.Y >= 56 and vs.X <= 600, "celular: painel de votação cabe e fica abaixo da barra do topo", `{vp} {vs}`)
		h:check(w:click(bia, "GincanaHud.VotePanel.Card1"), "Bia toca num cartão")
		w:runFor(0.2)
		h:check(lastRequest("Vote") == nil, "fora da fila: o toque não manda voto")

		-- Ana vota no cartão 2.
		h:check(w:click(ana, "GincanaHud.VotePanel.Card2"), "Ana toca no cartão 2")
		w:runFor(0.2)
		req = lastRequest("Vote")
		h:check(req ~= nil and req.args[1] == 2 and req.args.n == 1, "voto manda o índice 2")
		h:check(w:findGui(ana, "GincanaHud.VotePanel.Card2.UIStroke").Enabled == false, "antes da resposta do servidor: sem borda")
		w:setPlayerAttr(ana, "VotedOption", 2)
		w:setRoundAttr("VoteCount2", 1)
		w:runFor(0.2)
		h:check(w:findGui(ana, "GincanaHud.VotePanel.Card2.UIStroke").Enabled == true, "cartão votado com borda")
		h:check(w:findGui(ana, "GincanaHud.VotePanel.Card1.UIStroke").Enabled == false, "outro cartão sem borda")
		h:equal(text(ana, "GincanaHud.VotePanel.Card2"), "Fábrica\nEmpurra\n1 voto", "cartão 2: '1 voto'")
		w:setPlayerAttr(ana, "VotedOption", 3)
		w:setRoundAttr("VoteCount2", 0)
		w:setRoundAttr("VoteCount3", 1)
		w:runFor(0.2)
		h:check(w:findGui(ana, "GincanaHud.VotePanel.Card3.UIStroke").Enabled and not w:findGui(ana, "GincanaHud.VotePanel.Card2.UIStroke").Enabled, "trocar o voto move a borda")

		-- Convite chega durante a votação: o cartão desce por baixo dela.
		w:fireClient(dan, "DuoUpdate", { kind = "invited", userId = 105, text = "Eve quer fazer dupla com você", expiresAt = serverNow() + 30 })
		w:runFor(0.4)
		local ip = rect(dan, "GincanaHud.InviteCard")
		local vpD, vsD = rect(dan, "GincanaHud.VotePanel")
		h:check(ip.Y >= vpD.Y + vsD.Y, "cartão de convite abaixo do painel de votação", `{ip} {vpD} {vsD}`)
		h:check(w:click(dan, "GincanaHud.InviteCard.Decline"), "Dan recusa")
		w:runFor(0.2)

		-- Contagem: recorde pessoal
		w:setPlayerAttr(ana, "PersonalBest", 62.35)
		w:setPlayerAttr(ana, "DataStatus", "ok")
		w:setPlayerAttr(eve, "PersonalBest", 70)
		w:setPlayerAttr(eve, "DataStatus", "off")
		h:waitPhase("Countdown", 25)
		w:runFor(0.2)
		h:check(not shown(ana, "GincanaHud.VotePanel"), "votação some depois do intervalo")
		h:check(shown(ana, "GincanaHud.CountdownRecord") and text(ana, "GincanaHud.CountdownRecord") == "Seu recorde: 1:02.35", "contagem: 'Seu recorde: 1:02.35'", text(ana, "GincanaHud.CountdownRecord"))
		h:check(not shown(eve, "GincanaHud.CountdownRecord"), "DataStatus off: sem recorde na contagem")
		h:check(not shown(dan, "GincanaHud.CountdownRecord"), "sem PersonalBest: sem recorde")

		-- Corrida: parceiro
		h:waitPhase("Racing", 6)
		w:runFor(0.3)
		w:setPlayerAttr(ana, "PartnerUserId", 103)
		w:setPlayerAttr(cid, "Checkpoint", 2)
		w:runFor(0.4)
		h:equal(text(ana, "GincanaHud.PartnerLine"), "Parceiro: Cid · CP 2/3", "linha do parceiro com checkpoint")
		local pp, ps = rect(ana, "GincanaHud.PartnerLine")
		local cp1 = rect(ana, "GincanaHud.CheckpointLine")
		h:check(pp.Y > cp1.Y, "linha do parceiro abaixo do checkpoint")
		w:setPlayerAttr(ana, "Finished", true)
		w:runFor(0.3)
		local top = text(ana, "GincanaHud.TopBar.Text")
		h:check(string.match(top, "^Você chegou! Esperando Cid… %d:%d%d$") ~= nil, "chegou antes do parceiro: 'Esperando Cid…'", top)
		w:setPlayerAttr(ana, "Finished", false)
		w:setPlayerAttr(cid, "FinishTime", 58.1)
		w:setPlayerAttr(cid, "Finished", true)
		w:runFor(0.3)
		h:equal(text(ana, "GincanaHud.PartnerLine"), "Cid chegou · 0:58.10", "parceiro chegou com o tempo")
		h:check(not shown(dan, "GincanaHud.PartnerLine"), "sem dupla: sem linha de parceiro")

		-- Espectador (Bia no lobby, celular)
		h:check(shown(bia, "GincanaHud.SpectateButton"), "lobby: botão Assistir na corrida")
		h:check(not shown(ana, "GincanaHud.SpectateButton"), "quem corre e não chegou: sem Assistir")
		local sp, ss = rect(bia, "GincanaHud.SpectateButton")
		h:check(ss.Y >= 44 and inside(sp, ss), "celular: Assistir ≥ 44 e dentro da tela", `{sp} {ss}`)
		local function subjectIs(player, other)
			local cam = w:cameraOf(player)
			local character = w:unwrap(other).Character
			return cam.subject ~= nil and cam.subject.Parent == character
		end
		h:check(subjectIs(bia, bia), "antes de assistir: câmera no próprio personagem")
		h:check(w:click(bia, "GincanaHud.SpectateButton"), "Bia toca em Assistir")
		w:runFor(0.3)
		h:check(subjectIs(bia, ana), "câmera segue Ana (primeiro alvo)")
		h:check(shown(bia, "GincanaHud.SpectateBar"), "barra do espectador aparece")
		h:check(string.match(text(bia, "GincanaHud.SpectateBar.Name"), "^Assistindo: Ana %(CP %d/3%)$") ~= nil, "barra: 'Assistindo: Ana (CP k/3)'", text(bia, "GincanaHud.SpectateBar.Name"))
		local bp, bs = rect(bia, "GincanaHud.SpectateBar")
		h:check(inside(bp, bs), "celular: barra do espectador dentro da tela", `{bp} {bs}`)
		for _, b in { "Previous", "Next", "Back" } do
			local p, s = rect(bia, "GincanaHud.SpectateBar." .. b)
			h:check(s.Y >= 44 and s.X >= 44, `celular: {b} ≥ 44 px`, tostring(s))
		end
		h:check(not shown(bia, "GincanaHud.SpectateButton"), "assistindo: botão Assistir some")
		h:check(w:click(bia, "GincanaHud.SpectateBar.Next"), "▶")
		w:runFor(0.1)
		h:check(subjectIs(bia, dan), "▶: Dan")
		h:check(w:click(bia, "GincanaHud.SpectateBar.Next"), "▶")
		w:runFor(0.1)
		h:check(subjectIs(bia, eve), "▶: Eve")
		h:check(w:click(bia, "GincanaHud.SpectateBar.Next"), "▶ (volta circular)")
		w:runFor(0.1)
		h:check(subjectIs(bia, ana), "▶ depois do último: Ana")
		h:check(w:click(bia, "GincanaHud.SpectateBar.Previous"), "◀ (volta circular)")
		w:runFor(0.1)
		h:check(subjectIs(bia, eve), "◀ antes do primeiro: Eve")
		h:check(w:click(bia, "GincanaHud.SpectateBar.Back"), "Voltar")
		w:runFor(0.2)
		h:check(subjectIs(bia, bia), "Voltar: câmera no próprio personagem")
		h:equal(tostring(w:cameraOf(bia).cameraType), "Enum.CameraType.Custom", "Voltar: CameraType Custom")
		h:check(not shown(bia, "GincanaHud.SpectateBar"), "barra some ao voltar")

		-- Bia assiste Ana; Ana chega: o alvo passa para o seguinte. Ana (que chegou) assiste Dan.
		h:check(w:click(bia, "GincanaHud.SpectateButton"), "Bia volta a assistir")
		w:runFor(0.2)
		h:check(subjectIs(bia, ana), "de novo em Ana")
		h:walkMap(ana, Pier.toCheckpoint1)
		h:walkMap(ana, Pier.toCheckpoint2)
		h:walkMap(ana, Pier.toCheckpoint3)
		h:walkMap(ana, Pier.toTrampoline)
		h:walkMap(ana, Pier.toFinish)
		w:runFor(0.6)
		h:equal(w:attr(ana, "Finished"), true, "Ana chegou")
		h:check(subjectIs(bia, dan), "alvo chegou: a câmera da Bia passa a Dan")
		h:check(shown(ana, "GincanaHud.SpectateButton"), "Ana (chegou): botão Assistir")
		h:check(w:click(ana, "GincanaHud.SpectateButton"), "Ana toca em Assistir")
		w:runFor(0.2)
		h:check(subjectIs(ana, dan), "Ana assiste Dan (Ana não é alvo)")
		h:check(string.match(text(ana, "GincanaHud.SpectateBar.Name"), "^Assistindo: Dan") ~= nil, "barra de Ana: Dan")

		-- Eve chega (atributo): Dan segue; Dan sai: sem alvos, tudo volta.
		w:setPlayerAttr(eve, "Finished", true)
		w:runFor(0.5)
		h:check(subjectIs(ana, dan) and subjectIs(bia, dan), "Eve chegou: continua em Dan")
		w:removePlayer(dan)
		w:runFor(0.6)
		h:check(subjectIs(ana, ana), "alvo saiu, sem outros: câmera de Ana volta a ela")
		h:check(subjectIs(bia, bia), "alvo saiu, sem outros: câmera de Bia volta a ela")
		h:equal(tostring(w:cameraOf(ana).cameraType), "Enum.CameraType.Custom", "CameraType Custom ao voltar")
		h:check(not shown(ana, "GincanaHud.SpectateBar") and not shown(bia, "GincanaHud.SpectateBar"), "barras somem")

		-- Voltar sozinho ao próprio personagem quando o próprio personagem renasce.
		w:setPlayerAttr(eve, "Finished", false)
		w:runFor(0.6)
		h:check(w:click(bia, "GincanaHud.SpectateButton"), "Bia assiste Eve")
		w:runFor(0.2)
		h:check(subjectIs(bia, eve), "Bia segue Eve")
		w:spawnCharacter(w:unwrap(bia))
		w:runFor(0.3)
		h:check(subjectIs(bia, bia) and not shown(bia, "GincanaHud.SpectateBar"), "personagem próprio renasce: espectador encerra")

		-- Resultado: dupla com tempos de cada um e rodapé de recorde.
		h:waitPhase("Results", 50)
		w:runFor(0.5)
		h:check(not shown(ana, "GincanaHud.SpectateButton"), "fora de Racing: sem Assistir")
		w:setPlayerAttr(ana, "NewRecord", true)
		w:setPlayerAttr(ana, "PreviousBest", 62.35)
		w:setPlayerAttr(ana, "PersonalBest", 58.1)
		w:fireClient(ana, "RaceResults", {
			roundId = 99, mapName = "Pier", mapDisplayName = "Píer", variantName = "Clássica", checkpointCount = 3,
			rows = {
				{ place = 1, userIds = { 101, 103 }, names = { "Ana", "Cid" }, time = 61.02, checkpoint = 3, points = 10, memberTimes = { 58.1, 61.02 } },
				{ place = 2, userIds = { 105 }, names = { "Eve" }, time = 70, checkpoint = 3, points = 6 },
				{ place = 0, userIds = { 104 }, names = { "Dan" }, time = -1, checkpoint = 1, points = 0 },
			},
		})
		w:runFor(0.4)
		h:check(shown(ana, "GincanaHud.ResultsPanel"), "resultado aberto")
		local rows = {}
		for _, row in w:findGui(ana, "GincanaHud.ResultsPanel.List"):GetChildren() do
			if row:IsA("Frame") then
				table.insert(rows, row)
			end
		end
		table.sort(rows, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
		h:equal(#rows, 3, "3 linhas")
		h:equal(w:wrap(rows[1]).AbsoluteSize.Y, 52, "linha de dupla com 52 px")
		h:equal(w:wrap(rows[2]).AbsoluteSize.Y, 32, "linha solo com 32 px")
		h:equal(rows[1].Cell2.Text, "Você & Cid", "dupla: nomes")
		h:equal(rows[1].MemberTimes.Text, "Você 0:58.10 · Cid 1:01.02", "dupla: sublinha com os dois tempos")
		h:check(rows[1].MemberTimes.TextSize >= 14, "sublinha com texto ≥ 14")
		h:equal(rows[2]:FindFirstChild("MemberTimes"), nil, "linha solo sem sublinha")
		h:equal(text(ana, "GincanaHud.ResultsPanel.Footer"), "Seu tempo: 0:58.10 · novo recorde! (antes 1:02.35)", "rodapé: novo recorde")
		h:check(w:findGui(ana, "GincanaHud.ResultsPanel.Footer").TextColor3 == roblox.Color3.fromRGB(255, 220, 90), "rodapé em dourado")
		-- mesmo resultado, para quem não bateu o recorde, e com dados desligados
		w:setPlayerAttr(ana, "NewRecord", false)
		w:runFor(0.2)
		h:equal(text(ana, "GincanaHud.ResultsPanel.Footer"), "Seu tempo: 0:58.10 · recorde: 0:58.10", "rodapé: com recorde, sem novo")
		w:setPlayerAttr(ana, "DataStatus", "off")
		w:runFor(0.2)
		h:equal(text(ana, "GincanaHud.ResultsPanel.Footer"), "Seu tempo: 0:58.10", "DataStatus off: sem recorde no rodapé")
		-- Bia (celular) recebe o resultado real, sem memberTimes: nada quebra e cabe na tela
		local rp, rs = rect(bia, "GincanaHud.ResultsPanel")
		h:check(inside(rp, rs), "celular: resultado cabe", `{rp} {rs}`)
		h:check(not shown(bia, "GincanaHud.ResultsPanel.Footer"), "quem não correu: sem rodapé")
	end)
	return h:finish(if ok then nil else err)
end
