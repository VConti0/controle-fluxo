-- Cenário 14: as telas das Etapas 2 e 3 contra o servidor de verdade (votação, duplas, recordes salvos,
-- espectador), do primeiro toque ao resultado. Cinco jogadores: Ana, Cid, Dan e Eve entram na gincana; Bia
-- (celular deitado) fica no lobby. Tudo o que aparece na tela vem do servidor real: convites, recusa,
-- expiração e dupla pelo remote DuoRequest; votos pelo remote Vote; recordes pelo DataStore (em memória);
-- parceiro, chegada em dupla e resultado pela corrida de verdade, num mapa escolhido pelo voto, com o
-- percurso genérico (lib/Route) andando em linha reta pelos checkpoints.
-- Preparado pelo roteiro (não é fingimento do servidor): os recordes que Ana e Cid trazem de sessões
-- anteriores ficam gravados no DataStore antes de eles entrarem, e o DataStore falha 3 vezes seguidas
-- quando Eve entra (Eve fica com DataStatus "off").
-- Estados que o jogo real não produz e por isso saíram daqui: PersonalBest ≥ 0 com DataStatus "off" (o
-- servidor nunca grava recorde para quem está "off"). A barra do topo sem votação continua coberta pelo
-- cenário 5 (interface, com mapa fixo) e pelo 16 (regra de ouro).

local Harness = require("../lib/Harness")
local Route = require("../lib/Route")
local Format = require("../../../src/shared/Logic/Format")
local roblox = require("@lune/roblox")

local NEW_PARTS = {
	"VotePanel", "DuoButton", "DuoPanel", "InviteCard", "DuoNotice", "PartnerLine",
	"SpectateButton", "SpectateBar", "CountdownRecord",
}
local MAPS = { "Pier", "Factory", "Volcano", "Glacier", "Temple", "Sky", "Carnival", "Station", "Castle", "Finale" }

-- Recorde de sessões anteriores: o mesmo tempo em todos os mapas e nas duas variações.
local function savedRecord(seconds: number)
	local best = {}
	for _, name in MAPS do
		best[name] = seconds
	end
	local variants = {}
	for _, id in { "Classica", "Empurra" } do
		variants[id] = { best = table.clone(best), rounds = 4, finishes = 4 }
	end
	return { v = 1, variants = variants }
end

return function()
	local h = Harness.new("14 · telas das etapas 2 e 3 com o servidor de verdade")
	local w = h.world
	h:expectWarn("dados salvos desligados neste servidor", "DataStore falhando quando Eve entra")
	local ok, err = pcall(function()
		w:startServer()
		w:_dataStore("Gincana", "global")
		local box = w.dataStores["Gincana/global"]
		box.values["u_101"] = savedRecord(99.5)
		box.values["u_103"] = savedRecord(10)

		local ana = w:addPlayer("Ana", 101)
		local bia = w:addPlayer("Bia", 102, { viewport = roblox.Vector2.new(667, 375) })
		local cid = w:addPlayer("Cid", 103)
		local dan = w:addPlayer("Dan", 104)
		w:runFor(1)
		w.dataStoreFailures = 3
		local eve = w:addPlayer("Eve", 105)
		w:runFor(5)
		h:equal(w:attr(ana, "DataStatus"), "ok", "Ana: dados carregados")
		h:equal(w:attr(eve, "DataStatus"), "off", "Eve: DataStore falhou 3 vezes, 'off'")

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
		local function rowOf(player, name)
			for _, row in w:findGui(player, "GincanaHud.DuoPanel.List"):GetChildren() do
				local label = row:IsA("Frame") and row:FindFirstChild("Name")
				if label and label.Text == name then
					return row
				end
			end
			return nil
		end
		local function subjectIs(player, other)
			local cam = w:cameraOf(player)
			local character = w:unwrap(other).Character
			return cam.subject ~= nil and cam.subject.Parent == character
		end

		-- Parte 1: lobby, ninguém na fila -------------------------------------------------------------
		local missing = {}
		for _, name in NEW_PARTS do
			if not w:findGui(ana, "GincanaHud." .. name) then
				table.insert(missing, name)
			end
		end
		h:check(#missing == 0, "painéis novos montados", table.concat(missing, ", "))
		for _, name in NEW_PARTS do
			if name ~= "DuoButton" then
				h:check(not shown(ana, "GincanaHud." .. name), `lobby sem rodada: {name} escondido`)
			end
		end
		h:check(shown(ana, "GincanaHud.DuoButton"), "duplas ligadas no servidor: botão Dupla aparece")
		local qp, qs = rect(bia, "GincanaHud.QueueButton")
		local dp, ds = rect(bia, "GincanaHud.DuoButton")
		h:check(ds.Y >= 44 and dp.Y >= qp.Y + qs.Y and inside(dp, ds), "celular: botão Dupla ≥ 44, abaixo do botão da fila e dentro da tela", `{dp} {ds}`)

		-- Parte 2: duplas pelo servidor ----------------------------------------------------------------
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
		local invite = rowOf(ana, "Bia") and rowOf(ana, "Bia"):FindFirstChild("Invite")
		h:check(invite ~= nil and w:guiShown(invite), "linha da Bia tem 'Convidar'")
		h:check(invite ~= nil and w:wrap(invite).AbsoluteSize.Y >= 44, "'Convidar' com altura de toque")
		h:check(w:clickGui(ana, invite), "toque em Convidar")
		w:runFor(0.5)
		local req = lastRequest("DuoRequest")
		h:check(req ~= nil and req.args[1].action == "invite" and req.args[1].userId == 102, "convidar manda { action = 'invite', userId = 102 }")
		h:check(shown(ana, "GincanaHud.DuoNotice") and text(ana, "GincanaHud.DuoNotice.Text") == "Convite enviado para Bia", "Ana: aviso do servidor 'Convite enviado para Bia'")
		local status = rowOf(ana, "Bia"):FindFirstChild("Status").Text
		h:check(not w:guiShown(rowOf(ana, "Bia"):FindFirstChild("Invite")), "convite pendente: sem 'Convidar' na linha da Bia")
		h:check(string.match(status, "^convite enviado %(0:%d%d%)$") ~= nil, "linha da Bia: convite enviado com relógio", status)
		h:check(shown(bia, "GincanaHud.InviteCard"), "Bia: cartão de convite")
		local line = text(bia, "GincanaHud.InviteCard.Text")
		h:check(string.match(line, "^Ana quer fazer dupla com você %(0:%d%d%)$") ~= nil, "cartão: texto do servidor e relógio", line)
		local cp, cs = rect(bia, "GincanaHud.InviteCard")
		h:check(inside(cp, cs) and cp.Y >= 56, "celular: cartão dentro da tela e abaixo da barra do topo", `{cp} {cs}`)
		for _, b in { "Accept", "Decline" } do
			local bp, bs = rect(bia, "GincanaHud.InviteCard." .. b)
			h:check(bs.Y >= 44 and inside(bp, bs), `celular: {b} ≥ 44 e dentro da tela`, `{bp} {bs}`)
		end

		-- Bia recusa.
		h:check(w:click(bia, "GincanaHud.InviteCard.Decline"), "Bia toca em Recusar")
		w:runFor(0.5)
		req = lastRequest("DuoRequest")
		h:check(req.args[1].action == "decline" and req.args[1].userId == 101, "recusar manda { action = 'decline', userId = 101 }")
		h:check(not shown(bia, "GincanaHud.InviteCard"), "cartão some depois de recusar")
		h:equal(text(ana, "GincanaHud.DuoNotice.Text"), "Bia recusou", "Ana: aviso 'Bia recusou'")
		h:check(rowOf(ana, "Bia") ~= nil and w:guiShown(rowOf(ana, "Bia"):FindFirstChild("Invite")), "recusado: 'Convidar' volta na linha da Bia")
		w:runFor(3.2)
		h:check(not shown(ana, "GincanaHud.DuoNotice"), "aviso some depois de 3 s")

		-- Convite que expira (30 s no servidor).
		h:check(w:clickGui(ana, rowOf(ana, "Bia"):FindFirstChild("Invite")), "Ana convida de novo")
		w:runFor(0.5)
		h:check(shown(bia, "GincanaHud.InviteCard"), "novo convite aparece")
		w:runFor(29)
		h:check(shown(bia, "GincanaHud.InviteCard"), "aos 29 s o convite ainda está na tela")
		w:runFor(1.6)
		h:check(not shown(bia, "GincanaHud.InviteCard"), "convite some ao expirar")
		h:equal(text(bia, "GincanaHud.DuoNotice.Text"), "O convite expirou", "Bia: aviso do servidor 'O convite expirou'")
		h:equal(text(ana, "GincanaHud.DuoNotice.Text"), "O convite expirou", "Ana: idem")

		-- Convite aceito: dupla formada; desfazer.
		w:runFor(0.5)
		h:check(w:clickGui(ana, rowOf(ana, "Bia"):FindFirstChild("Invite")), "Ana convida a Bia")
		w:runFor(0.5)
		h:check(w:click(bia, "GincanaHud.InviteCard.Accept"), "Bia toca em Aceitar")
		w:runFor(0.5)
		req = lastRequest("DuoRequest")
		h:check(req.args[1].action == "accept" and req.args[1].userId == 101, "aceitar manda { action = 'accept', userId = 101 }")
		h:equal(w:attr(ana, "DuoPartnerId"), 102, "servidor: DuoPartnerId de Ana = Bia")
		h:equal(text(ana, "GincanaHud.DuoNotice.Text"), "Dupla com Bia formada", "Ana: 'Dupla com Bia formada'")
		w:runFor(0.6) -- o painel se refaz a cada meio segundo
		h:equal(text(ana, "GincanaHud.DuoPanel.PartnerLine"), "Sua dupla: Bia", "Ana: 'Sua dupla: Bia'")
		h:check(shown(ana, "GincanaHud.DuoPanel.Leave"), "Ana: botão Desfazer")
		h:check(not w:guiShown(rowOf(ana, "Cid"):FindFirstChild("Invite")), "com dupla: sem 'Convidar' nas outras linhas")
		h:equal(rowOf(ana, "Bia"):FindFirstChild("Status").Text, "sua dupla", "linha da Bia: 'sua dupla'")
		h:check(w:click(ana, "GincanaHud.DuoPanel.Leave"), "Ana toca em Desfazer")
		w:runFor(0.6)
		req = lastRequest("DuoRequest")
		h:check(req.args[1].action == "leave", "desfazer manda { action = 'leave' }")
		h:equal(w:attr(bia, "DuoPartnerId"), 0, "servidor desfez a dupla nos dois")
		h:equal(text(bia, "GincanaHud.DuoNotice.Text"), "Ana desfez a dupla", "Bia: 'Ana desfez a dupla'")
		h:equal(text(ana, "GincanaHud.DuoPanel.PartnerLine"), "Você está sem dupla", "de volta a sem dupla")

		-- Dupla da corrida: Ana e Cid.
		w:runFor(2)
		h:check(w:clickGui(ana, rowOf(ana, "Cid"):FindFirstChild("Invite")), "Ana convida Cid")
		w:runFor(0.5)
		h:check(w:click(cid, "GincanaHud.InviteCard.Accept"), "Cid aceita")
		w:runFor(0.6)
		h:equal(w:attr(cid, "DuoPartnerId"), 101, "Ana e Cid em dupla")
		h:check(w:click(ana, "GincanaHud.DuoPanel.Close"), "Ana fecha o painel")
		w:runFor(0.1)
		h:check(not shown(ana, "GincanaHud.DuoPanel"), "painel fecha")

		-- Parte 3: votação ------------------------------------------------------------------------------
		for _, p in { ana, cid, dan, eve } do
			h:joinQueue(p)
		end
		h:waitPhase("Intermission", 3)
		w:runFor(0.3)
		local count = w:round("VoteOptionCount")
		h:equal(count, 3, "servidor abriu a votação com 3 opções")
		h:equal(w:round("VariantName"), "", "durante a votação a variação ainda não está decidida")
		h:check(shown(ana, "GincanaHud.VotePanel"), "votação aparece no intervalo")
		for i = 1, 3 do
			h:check(shown(ana, "GincanaHud.VotePanel.Card" .. i), `cartão {i} visível`)
		end
		local card2 = `{w:round("VoteMapName2")}\n{w:round("VoteVariantName2")}\n0 votos`
		h:equal(text(ana, "GincanaHud.VotePanel.Card2"), card2, "cartão 2: mapa, variação e votos do RoundState")
		local clock = text(ana, "GincanaHud.TopBar.Text")
		h:check(string.match(clock, "^Vote no próximo mapa · 0:%d%d$") ~= nil, "na fila: 'Vote no próximo mapa · 0:SS' (sem variação vazia pendurada)", clock)
		h:check(not shown(ana, "GincanaHud.VotePanel.Hint"), "na fila: sem a dica de entrar")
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

		h:check(w:click(ana, "GincanaHud.VotePanel.Card2"), "Ana toca no cartão 2")
		req = lastRequest("Vote")
		h:check(req ~= nil and req.args[1] == 2 and req.args.n == 1, "voto manda o índice 2")
		h:check(w:findGui(ana, "GincanaHud.VotePanel.Card2.UIStroke").Enabled == false, "antes da resposta do servidor: sem borda")
		w:runFor(0.3)
		h:equal(w:attr(ana, "VotedOption"), 2, "servidor: VotedOption 2")
		h:check(w:findGui(ana, "GincanaHud.VotePanel.Card2.UIStroke").Enabled == true, "cartão votado com borda")
		h:check(w:findGui(ana, "GincanaHud.VotePanel.Card1.UIStroke").Enabled == false, "outro cartão sem borda")
		h:equal(text(ana, "GincanaHud.VotePanel.Card2"), `{w:round("VoteMapName2")}\n{w:round("VoteVariantName2")}\n1 voto`, "cartão 2: '1 voto'")
		h:check(w:click(ana, "GincanaHud.VotePanel.Card3"), "Ana troca para o cartão 3")
		w:runFor(0.3)
		h:check(w:findGui(ana, "GincanaHud.VotePanel.Card3.UIStroke").Enabled and not w:findGui(ana, "GincanaHud.VotePanel.Card2.UIStroke").Enabled, "trocar o voto move a borda")
		h:equal(w:round("VoteCount2"), 0, "servidor: o voto saiu do 2")
		for _, p in { cid, dan, eve } do
			h:check(w:click(p, "GincanaHud.VotePanel.Card3"), `{w:unwrap(p).Name} vota no 3`)
		end
		w:runFor(0.3)
		h:equal(text(ana, "GincanaHud.VotePanel.Card3"), `{w:round("VoteMapName3")}\n{w:round("VoteVariantName3")}\n4 votos`, "cartão 3: '4 votos'")
		local votedMap, votedVariant = w:round("VoteMap3"), w:round("VoteVariant3")

		-- Convite chega durante a votação: o cartão desce por baixo dela.
		h:fire(eve, "DuoRequest", { action = "invite", userId = 104 })
		w:runFor(0.4)
		local ip = rect(dan, "GincanaHud.InviteCard")
		local vpD, vsD = rect(dan, "GincanaHud.VotePanel")
		h:check(shown(dan, "GincanaHud.InviteCard") and ip.Y >= vpD.Y + vsD.Y, "cartão de convite abaixo do painel de votação", `{ip} {vpD} {vsD}`)
		h:check(w:click(dan, "GincanaHud.InviteCard.Decline"), "Dan recusa")
		w:runFor(0.2)

		-- Contagem: o mapa e a variação votados; recorde pessoal da sessão anterior.
		h:waitPhase("Loading", 25)
		w:runFor(0.1)
		h:equal(w:round("VoteOptionCount"), 0, "Loading: opções saem do RoundState")
		h:equal(w:attr(ana, "VotedOption"), 0, "Loading: VotedOption zerado")
		h:equal(w:round("MapName"), votedMap, "mapa da rodada = o da opção vencedora")
		h:equal(w:round("VariantId"), votedVariant, "variação da rodada = a da opção vencedora")
		h:note(`opção vencedora: {votedMap} · {votedVariant}`)
		h:waitPhase("Countdown", 8)
		w:runFor(0.2)
		h:check(not shown(ana, "GincanaHud.VotePanel"), "votação some depois do intervalo")
		h:equal(text(ana, "GincanaHud.CountdownRecord"), "Seu recorde: 1:39.50", "contagem de Ana: 'Seu recorde: 1:39.50'")
		h:check(shown(ana, "GincanaHud.CountdownRecord"), "recorde visível na contagem")
		h:check(shown(cid, "GincanaHud.CountdownRecord") and text(cid, "GincanaHud.CountdownRecord") == "Seu recorde: 0:10.00", "contagem de Cid: 'Seu recorde: 0:10.00'")
		h:check(not shown(eve, "GincanaHud.CountdownRecord"), "DataStatus off: sem recorde na contagem")
		h:check(not shown(dan, "GincanaHud.CountdownRecord"), "sem recorde salvo: nada na contagem")
		local top = text(ana, "GincanaHud.TopBar.Text")
		h:equal(top, `{w:round("MapDisplayName")} · {w:round("VariantName")}`, "contagem: barra do topo com mapa e variação votados")

		-- Parte 4: corrida em dupla e espectador ------------------------------------------------------
		h:waitPhase("Racing", 6)
		w:runFor(0.4)
		local n = w:round("CheckpointCount")
		h:equal(w:attr(ana, "PartnerUserId"), 103, "servidor: parceiro desta corrida de Ana = Cid")
		h:equal(w:attr(dan, "PartnerUserId"), 0, "Dan corre solo")
		h:equal(text(ana, "GincanaHud.PartnerLine"), `Parceiro: Cid · CP 0/{n}`, "linha do parceiro na largada")
		local pp = rect(ana, "GincanaHud.PartnerLine")
		local cp1 = rect(ana, "GincanaHud.CheckpointLine")
		h:check(pp.Y > cp1.Y, "linha do parceiro abaixo do checkpoint")
		h:check(not shown(dan, "GincanaHud.PartnerLine"), "sem dupla: sem linha de parceiro")
		h:check(not shown(ana, "GincanaHud.DuoButton"), "correndo: sem botão Dupla")

		-- Espectador (Bia no lobby, celular): Ana, Cid, Dan e Eve correm.
		h:check(shown(bia, "GincanaHud.SpectateButton"), "lobby: botão Assistir na corrida")
		h:check(not shown(ana, "GincanaHud.SpectateButton"), "quem corre e não chegou: sem Assistir")
		local sp, ss = rect(bia, "GincanaHud.SpectateButton")
		h:check(ss.Y >= 44 and inside(sp, ss), "celular: Assistir ≥ 44 e dentro da tela", `{sp} {ss}`)
		h:check(subjectIs(bia, bia), "antes de assistir: câmera no próprio personagem")
		h:check(w:click(bia, "GincanaHud.SpectateButton"), "Bia toca em Assistir")
		w:runFor(0.3)
		h:check(subjectIs(bia, ana), "câmera segue Ana (primeiro alvo)")
		h:check(shown(bia, "GincanaHud.SpectateBar"), "barra do espectador aparece")
		h:equal(text(bia, "GincanaHud.SpectateBar.Name"), `Assistindo: Ana (CP 0/{n})`, "barra: 'Assistindo: Ana (CP 0/N)'")
		local bp, bs = rect(bia, "GincanaHud.SpectateBar")
		h:check(inside(bp, bs), "celular: barra do espectador dentro da tela", `{bp} {bs}`)
		for _, b in { "Previous", "Next", "Back" } do
			local _, s = rect(bia, "GincanaHud.SpectateBar." .. b)
			h:check(s.Y >= 44 and s.X >= 44, `celular: {b} ≥ 44 px`, tostring(s))
		end
		h:check(not shown(bia, "GincanaHud.SpectateButton"), "assistindo: botão Assistir some")
		for _, expected in { cid, dan, eve, ana } do
			h:check(w:click(bia, "GincanaHud.SpectateBar.Next"), "▶")
			w:runFor(0.1)
			h:check(subjectIs(bia, expected), `▶: {w:unwrap(expected).Name}`)
		end
		h:check(w:click(bia, "GincanaHud.SpectateBar.Previous"), "◀ (volta circular)")
		w:runFor(0.1)
		h:check(subjectIs(bia, eve), "◀ antes do primeiro: Eve")
		h:check(w:click(bia, "GincanaHud.SpectateBar.Back"), "Voltar")
		w:runFor(0.2)
		h:check(subjectIs(bia, bia), "Voltar: câmera no próprio personagem")
		h:equal(tostring(w:cameraOf(bia).cameraType), "Enum.CameraType.Custom", "Voltar: CameraType Custom")
		h:check(not shown(bia, "GincanaHud.SpectateBar"), "barra some ao voltar")
		h:check(w:click(bia, "GincanaHud.SpectateButton"), "Bia volta a assistir")
		w:runFor(0.2)
		h:check(subjectIs(bia, ana), "de novo em Ana")

		-- Ana corre até a chegada; Cid vai até o penúltimo checkpoint; Eve até o último.
		local cidStop = math.max(1, n - 1)
		local outcomes = Route.run(h, {
			{ player = ana, to = n + 1 },
			{ player = cid, to = cidStop },
			{ player = eve, to = n },
		})
		h:check(outcomes[1].done and outcomes[2].done and outcomes[3].done, "percursos da primeira parte", `{outcomes[1].reached} {outcomes[2].reached} {outcomes[3].reached}`)
		w:runFor(0.4)
		h:equal(w:attr(ana, "Finished"), true, "Ana chegou")
		h:equal(w:attr(ana, "Place"), 0, "dupla em 'o segundo chega': Ana sem colocação até Cid chegar")
		local waiting = text(ana, "GincanaHud.TopBar.Text")
		h:check(string.match(waiting, "^Você chegou! Esperando Cid… %d:%d%d$") ~= nil, "chegou antes do parceiro: 'Esperando Cid…'", waiting)
		h:equal(text(ana, "GincanaHud.PartnerLine"), `Parceiro: Cid · CP {cidStop}/{n}`, "linha do parceiro com o checkpoint dele")
		h:check(subjectIs(bia, cid), "alvo chegou: a câmera da Bia passa ao seguinte (Cid)")
		h:check(shown(ana, "GincanaHud.SpectateButton"), "Ana (chegou): botão Assistir")
		h:check(w:click(ana, "GincanaHud.SpectateButton"), "Ana toca em Assistir")
		w:runFor(0.2)
		h:check(subjectIs(ana, cid), "Ana assiste Cid (ela mesma não é alvo)")
		h:check(string.match(text(ana, "GincanaHud.SpectateBar.Name"), "^Assistindo: Cid") ~= nil, "barra de Ana: Cid")

		-- O próprio personagem renasce (Bia redefine no lobby): o espectador encerra sozinho.
		w:pressReset(bia)
		local oldCharacter = w:unwrap(bia).Character
		w:runUntil(function()
			local c = w:unwrap(bia).Character
			return c ~= nil and c ~= oldCharacter and c:FindFirstChildOfClass("Humanoid") ~= nil
		end, 10, "Bia renascer")
		w:runFor(0.3)
		h:check(subjectIs(bia, bia) and not shown(bia, "GincanaHud.SpectateBar"), "personagem próprio renasce: espectador encerra")
		h:check(w:click(bia, "GincanaHud.SpectateButton"), "Bia assiste de novo")
		w:runFor(0.2)
		h:check(subjectIs(bia, cid), "Bia segue Cid")

		-- Cid e Eve chegam: as câmeras passam a Dan, o único que ainda corre.
		-- (Cid antes de Eve: a dupla vale pela chegada do segundo, e assim fica em 1º.)
		local cidDone = Route.run(h, { { player = cid, to = n + 1, speed = 20 } })[1].done
		local eveDone = Route.run(h, { { player = eve, to = n + 1, speed = 20 } })[1].done
		h:check(cidDone and eveDone, "percursos da segunda parte")
		w:runFor(0.4)
		local anaTime, cidTime, eveTime = w:attr(ana, "FinishTime"), w:attr(cid, "FinishTime"), w:attr(eve, "FinishTime")
		h:equal(text(ana, "GincanaHud.PartnerLine"), `Cid chegou · {Format.time(cidTime)}`, "parceiro chegou com o tempo")
		h:equal(w:attr(ana, "Place"), 1, "a dupla chegou: 1º lugar")
		h:check(subjectIs(ana, dan) and subjectIs(bia, dan), "Cid e Eve chegaram: Ana e Bia assistem Dan")
		h:check(string.match(text(bia, "GincanaHud.SpectateBar.Name"), "^Assistindo: Dan %(CP 0/") ~= nil, "barra da Bia: Dan")

		-- Dan sai do servidor: sem alvos, tudo volta, e a corrida acaba.
		w:removePlayer(dan)
		w:runFor(0.6)
		h:check(subjectIs(ana, ana), "alvo saiu, sem outros: câmera de Ana volta a ela")
		h:check(subjectIs(bia, bia), "alvo saiu, sem outros: câmera de Bia volta a ela")
		h:equal(tostring(w:cameraOf(ana).cameraType), "Enum.CameraType.Custom", "CameraType Custom ao voltar")
		h:check(not shown(ana, "GincanaHud.SpectateBar") and not shown(bia, "GincanaHud.SpectateBar"), "barras somem")

		-- Parte 5: resultado com a dupla, os tempos de cada um e o recorde --------------------------
		h:waitPhase("Results", 5)
		w:runFor(0.5)
		h:check(not shown(ana, "GincanaHud.SpectateButton"), "fora de Racing: sem Assistir")
		h:equal(w:attr(ana, "NewRecord"), true, "servidor: Ana bateu o recorde")
		h:equal(w:attr(ana, "PreviousBest"), 99.5, "servidor: PreviousBest = o recorde salvo")
		h:equal(w:attr(ana, "PersonalBest"), anaTime, "servidor: PersonalBest = o tempo de Ana (não o da dupla)")
		h:equal(w:attr(cid, "NewRecord"), false, "Cid não bateu o recorde de 10 s")
		h:check(shown(ana, "GincanaHud.ResultsPanel"), "resultado aberto")
		local rows = {}
		for _, row in w:findGui(ana, "GincanaHud.ResultsPanel.List"):GetChildren() do
			if row:IsA("Frame") then
				table.insert(rows, row)
			end
		end
		table.sort(rows, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		h:check(#rows >= 2, "linhas da dupla e da Eve", tostring(#rows))
		h:equal(w:wrap(rows[1]).AbsoluteSize.Y, 52, "linha de dupla com 52 px")
		h:equal(rows[1].Cell2.Text, "Você & Cid", "dupla: nomes")
		h:equal(rows[1].MemberTimes.Text, `Você {Format.time(anaTime)} · Cid {Format.time(cidTime)}`, "dupla: sublinha com os dois tempos (memberTimes)")
		h:check(rows[1].MemberTimes.TextSize >= 14, "sublinha com texto ≥ 14")
		h:equal(w:wrap(rows[2]).AbsoluteSize.Y, 32, "linha solo com 32 px")
		h:equal(rows[2]:FindFirstChild("MemberTimes"), nil, "linha solo sem sublinha")
		h:equal(text(ana, "GincanaHud.ResultsPanel.Footer"), `Seu tempo: {Format.time(anaTime)} · novo recorde! (antes 1:39.50)`, "rodapé de Ana: novo recorde")
		h:check(w:findGui(ana, "GincanaHud.ResultsPanel.Footer").TextColor3 == roblox.Color3.fromRGB(255, 220, 90), "rodapé em dourado")
		h:equal(text(cid, "GincanaHud.ResultsPanel.Footer"), `Seu tempo: {Format.time(cidTime)} · recorde: 0:10.00`, "rodapé de Cid: com recorde, sem novo")
		h:equal(text(eve, "GincanaHud.ResultsPanel.Footer"), `Seu tempo: {Format.time(eveTime)}`, "rodapé de Eve (DataStatus off): sem recorde")
		local rp, rs = rect(bia, "GincanaHud.ResultsPanel")
		h:check(shown(bia, "GincanaHud.ResultsPanel") and inside(rp, rs), "celular: resultado cabe", `{rp} {rs}`)
		h:check(not shown(bia, "GincanaHud.ResultsPanel.Footer"), "quem não correu: sem rodapé")

		-- Volta ao lobby: nova votação sem o mapa que acabou de ser jogado.
		h:waitPhase("Intermission", 15)
		w:runFor(0.3)
		h:equal(w:attr(ana, "InRace"), false, "de volta ao lobby")
		h:equal(w:attr(ana, "DuoPartnerId"), 103, "a dupla continua formada para a próxima rodada")
		local again = {}
		for i = 1, w:round("VoteOptionCount") do
			table.insert(again, w:round(`VoteMap{i}`))
		end
		h:check(#again == 3 and table.find(again, votedMap) == nil, "nova votação sem o mapa anterior", table.concat(again, ", "))
	end)
	return h:finish(if ok then nil else err)
end
