-- Cenário 16: regra de ouro das Etapas 2 e 3 (docs/equipe2-etapas2-3.md, seção 0). Os três sistemas novos
-- quebram ao ligar (Duos.init, MapVote.init e PlayerData.init dão erro, injetado no código antes de o servidor
-- subir). O jogo tem de seguir como na Etapa 1: um aviso por sistema, intervalo sem votação com a barra do topo
-- antiga, mapa pela regra antiga (menor Order: Píer), sem botão Dupla, sem recorde, corrida solo até o
-- resultado e a volta ao lobby.

local Harness = require("../lib/Harness")
local Route = require("../lib/Route")

local BROKEN = {
	{ path = { "Players", "Duos" }, fn = "function Duos.init()\n" },
	{ path = { "Round", "MapVote" }, fn = "function MapVote.init()\n" },
	{ path = { "Data", "PlayerData" }, fn = "function PlayerData.init()\n" },
}

return function()
	local h = Harness.new("16 · regra de ouro: sistemas novos quebrados, jogo da Etapa 1")
	local w = h.world
	h:expectWarn("Duplas desligado", "Duos.init quebrado de propósito")
	h:expectWarn("Votação desligado", "MapVote.init quebrado de propósito")
	h:expectWarn("Dados salvos desligado", "PlayerData.init quebrado de propósito")
	local ok, err = pcall(function()
		local server = w.gameRaw:GetService("ServerScriptService"):FindFirstChild("Server")
		for _, b in BROKEN do
			local module = server
			for _, name in b.path do
				module = module:FindFirstChild(name)
			end
			local source = module.Source
			local at = string.find(source, b.fn, 1, true)
			assert(at, `não achei {b.fn} em {module.Name}`)
			local cut = at + #b.fn - 1
			module.Source = string.sub(source, 1, cut) .. '\terror("quebrado de propósito")\n' .. string.sub(source, cut + 1)
		end

		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		w:runFor(1)
		local function shown(path)
			local g = w:findGui(ana, path)
			return g ~= nil and w:guiShown(g)
		end
		h:check(not shown("GincanaHud.DuoButton"), "sem Duos: sem botão Dupla (nada que não funciona na tela)")
		h:joinQueue(ana)
		h:waitPhase("Intermission", 3)
		w:runFor(0.3)
		h:equal(w:round("VoteOptionCount"), 0, "sem MapVote.init: sem votação (VoteOptionCount 0)")
		h:check(not shown("GincanaHud.VotePanel"), "sem cartões de votação")
		local top = w:findGui(ana, "GincanaHud.TopBar.Text").Text
		h:check(string.match(top, "^Próxima rodada em 0:%d%d · Clássica$") ~= nil, "barra do topo da Etapa 1, com a variação padrão", top)
		h:waitPhase("Countdown", 25)
		w:runFor(0.2)
		h:equal(w:round("MapName"), "Pier", "mapa pela regra antiga (menor Order)")
		h:check(not shown("GincanaHud.CountdownRecord"), "sem PlayerData: sem recorde na contagem")
		h:waitPhase("Racing", 5)
		local outcome = Route.run(h, { { player = ana, to = w:round("CheckpointCount") + 1 } })[1]
		h:check(outcome.done and w:attr(ana, "Finished") == true, "corrida solo até a chegada")
		h:equal(w:attr(ana, "PartnerUserId"), 0, "solo: sem parceiro")
		h:waitPhase("Results", 5)
		w:runFor(0.5)
		local footer = w:findGui(ana, "GincanaHud.ResultsPanel.Footer").Text
		h:check(string.match(footer, "^Seu tempo: %d+:%d%d%.%d%d$") ~= nil, "rodapé só com o tempo (sem recorde)", footer)
		h:waitPhase("Intermission", 15)
		w:runFor(0.3)
		h:equal(w:attr(ana, "InRace"), false, "de volta ao lobby")
		h:equal(w:round("VoteOptionCount"), 0, "segunda rodada também sem votação")
	end)
	return h:finish(if ok then nil else err)
end
