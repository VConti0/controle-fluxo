-- Cenário 12: melhores tempos salvos. Um DataStore em memória (World:_dataStore). Ana corre o Píer inteiro:
-- DataStatus loading -> ok, recorde novo (NewRecord, PersonalBest, PreviousBest -1) antes de o resultado chegar,
-- a segunda rodada mostra o recorde na largada, sair do servidor grava (UpdateAsync), voltar relê. Bia tem o
-- DataStore falhando: DataStatus off, nada gravado, um aviso só.

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")

local function resultsIndex(w, name: string): number
	local index
	for i, r in w.remoteLog do
		if r.remote == "RaceResults" and r.player == name then
			index = i
		end
	end
	return index or 0
end

return function()
	local h = Harness.new("12 · melhores tempos salvos", { config = Harness.PIER })
	local w = h.world
	h:expectWarn("dados salvos desligados neste servidor", "DataStore falhando para a Bia")
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		h:equal(w:attr(ana, "DataStatus"), "loading", "DataStatus começa em loading")
		h:equal(w:attr(ana, "PersonalBest"), -1, "PersonalBest começa em -1")
		h:equal(w:attr(ana, "NewRecord"), false, "NewRecord começa falso")
		w:runFor(1)
		h:equal(w:attr(ana, "DataStatus"), "ok", "depois de carregar: ok")
		h:joinQueue(ana)
		h:waitPhase("Loading", 25)
		w:runFor(0.2)
		h:equal(w:attr(ana, "PersonalBest"), -1, "sem recorde no Loading: -1")
		h:waitPhase("Racing", 6)
		-- Os atributos já estão gravados quando o resultado chega ao cliente.
		local seenBefore
		table.insert(w.attrHooks, function(raw, name, value)
			if raw == w:roundState() and name == "Phase" and value == "Results" then
				seenBefore = { w:attr(ana, "NewRecord"), w:attr(ana, "PersonalBest") }
			end
		end)
		h:equal(h:walkMap(ana, Pier.fullRoute()), "arrived", "Ana corre o Píer")
		local sawResults = false
		local finishTime
		w:runUntil(function()
			return w:attr(ana, "Finished") == true
		end, 3, "Ana Finished")
		finishTime = w:attr(ana, "FinishTime")
		h:waitPhase("Results", 5)
		w:runFor(0.2)
		sawResults = resultsIndex(w, "Ana") > 0
		h:check(sawResults, "resultado enviado")
		h:check(seenBefore ~= nil and seenBefore[1] == true and seenBefore[2] == finishTime, "NewRecord e PersonalBest já valem quando a fase vira Results", seenBefore and `{tostring(seenBefore[1])} {tostring(seenBefore[2])}` or "nunca")
		h:equal(w:attr(ana, "NewRecord"), true, "NewRecord ligado")
		h:equal(w:attr(ana, "PersonalBest"), finishTime, "PersonalBest = tempo da corrida")
		h:equal(w:attr(ana, "PreviousBest"), -1, "PreviousBest -1 (não havia)")

		-- Segunda rodada: o recorde aparece na largada e NewRecord volta a falso.
		h:waitPhase("Loading", 40)
		w:runFor(0.2)
		h:equal(w:attr(ana, "NewRecord"), false, "NewRecord limpo no Loading")
		h:equal(w:attr(ana, "PersonalBest"), finishTime, "PersonalBest da largada = recorde")
		-- Sai no meio da rodada: gravação final no PlayerRemoving.
		w:runFor(4)
		w:removePlayer(ana)
		w:runFor(1)
		local box = w.dataStores and w.dataStores["Gincana/global"]
		local saved = box and box.values["u_101"]
		h:check(saved ~= nil, "u_101 gravado no DataStore")
		if saved then
			local c = saved.variants.Classica
			h:equal(saved.v, 1, "versão 1")
			h:equal(c.best.Pier, finishTime, "melhor tempo do Píer gravado")
			h:equal(c.rounds, 1, "1 rodada contada")
			h:equal(c.finishes, 1, "1 chegada contada")
		end

		-- Volta: relê o tempo e o mostra na largada.
		w:runFor(2)
		local ana2 = w:addPlayer("Ana", 101)
		w:runFor(1)
		h:equal(w:attr(ana2, "DataStatus"), "ok", "ao voltar, os dados carregam")
		h:joinQueue(ana2)
		h:waitPhase("Loading", 40)
		w:runFor(0.2)
		h:equal(w:attr(ana2, "PersonalBest"), finishTime, "recorde relido aparece na largada")
		w:removePlayer(ana2)
		w:runFor(1)

		-- Falha do DataStore: Bia fica sem dados e a rodada segue normalmente.
		w.dataStoreFailures = 3
		local bia = w:addPlayer("Bia", 102)
		h:equal(w:attr(bia, "DataStatus"), "loading", "Bia: loading")
		w:runFor(5)
		h:equal(w:attr(bia, "DataStatus"), "off", "3 falhas seguidas: off")
		h:joinQueue(bia)
		h:waitPhase("Racing", 40)
		h:equal(h:walkMap(bia, Pier.fullRoute()), "arrived", "Bia corre mesmo assim")
		h:waitPhase("Results", 5)
		w:runFor(0.2)
		h:equal(w:attr(bia, "NewRecord"), false, "sem dados: nenhum recorde")
		h:equal(w:attr(bia, "PersonalBest"), -1, "sem dados: PersonalBest -1")
		w:removePlayer(bia)
		w:runFor(1)
		h:equal(box.values["u_102"], nil, "nada gravado para quem está off")
	end)
	return h:finish(if ok then nil else err)
end
