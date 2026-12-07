-- Cenário 13: os mapas em sequência e a rede de segurança. (1) Cada um dos mapas de ServerStorage carrega e
-- descarrega pelo MapLoader sem aviso, com a gravidade do mapa e de volta ao padrão. (2) Um mapa fora do
-- contrato fica fora do catálogo. (3) Sobra na Arena e gravidade trocada são varridas no início da rodada.
-- (4) Mapa que falha ao carregar sai do catálogo e a rodada seguinte joga outro.

local roblox = require("@lune/roblox")
local Harness = require("../lib/Harness")

return function()
	local h = Harness.new("13 · mapas em sequência e rede de segurança", {
		config = { FIXED_MAP = '"Glacier"' },
	})
	local w = h.world
	h:expectWarn("Quebrado fora do catálogo", "mapa sem Finish não entra no catálogo")
	h:expectWarn("mapa Glacier removido do catálogo", "mapa que falhou ao carregar")
	h:expectWarn("erro na rodada", "a rodada do mapa quebrado volta ao laço principal")
	h:expectWarn('FIXED_MAP "Glacier"', "mapa fixo que saiu do catálogo")
	local ok, err = pcall(function()
		-- Mapa fora do contrato (sem Finish), acrescentado antes de o servidor ligar.
		local maps = w.gameRaw:GetService("ServerStorage").Maps
		local broken = maps.Pier:Clone()
		broken.Name = "Quebrado"
		for _, d in broken:GetDescendants() do
			if d:HasTag("Finish") then
				d:RemoveTag("Finish")
				d.Name = "NaoEhChegada"
			end
		end
		broken.Parent = maps
		w:startServer()
		w:runFor(0.5)

		-- (1) Cada mapa pelo MapLoader.
		local loader = w.game:GetService("ServerScriptService").Server.Round.MapLoader
		local names = {}
		for _, m in maps:GetChildren() do
			if m.Name ~= "Quebrado" then
				table.insert(names, m.Name)
			end
		end
		table.sort(names)
		h:equal(#names, 11, "11 mapas de jogo e teste em ServerStorage.Maps (10 + Teste)")
		local loaded = 0
		for _, name in names do
			local info = w:runAs(nil, function(require)
				return require(loader).load(name)
			end)
			local expected = maps[name]:GetAttribute("Gravity") or 196.2
			local gravity = w.workspaceRaw.Gravity
			local limit = maps[name]:GetAttribute("TimeLimit")
			local good = math.abs(gravity - expected) < 0.01 and info.checkpointCount >= 1 and info.timeLimit >= 30 and info.timeLimit <= 900
			h:check(good, `{name}: carrega (gravidade {string.format("%.1f", gravity)}, {info.checkpointCount} checkpoints, limite {info.timeLimit})`)
			h:check(limit == info.timeLimit or limit < 30 or limit > 900, `{name}: TimeLimit lido`)
			w:runFor(0.2)
			w:runAs(nil, function(require)
				require(loader).unload(info)
			end)
			local arena = w.workspaceRaw:FindFirstChild("Arena")
			h:check(#arena:GetChildren() == 0 and math.abs(w.workspaceRaw.Gravity - 196.2) < 0.01, `{name}: descarrega e devolve a gravidade`)
			loaded += 1
		end
		h:equal(loaded, 11, "11 mapas carregados em sequência")

		-- (3) Sobra na Arena e gravidade trocada.
		local ana = w:addPlayer("Ana", 101)
		w:runFor(1)
		local stray = w.workspaceRaw.Arena
		local model = roblox.Instance.new("Model")
		model.Name = "Sobra"
		model.Parent = stray
		w.workspaceRaw.Gravity = 50
		h:joinQueue(ana)
		h:waitPhase("Intermission", 3)

		-- (4) Glacier existe no catálogo, mas some do ServerStorage: a carga falha.
		maps.Glacier:Destroy()
		h:waitPhase("Waiting", 25) -- a carga falha antes de a fase virar Loading
		w:runFor(0.5)
		h:check(w.workspaceRaw.Arena:FindFirstChild("Sobra") == nil, "a Arena foi varrida no início da rodada")
		h:check(math.abs(w.workspaceRaw.Gravity - 196.2) < 0.01, "gravidade padrão depois do erro", tostring(w.workspaceRaw.Gravity))
		h:equal(#w.workspaceRaw.Arena:GetChildren(), 0, "Arena vazia depois do erro")
		h:equal(w:attr(ana, "InRace"), false, "Ana fora da corrida depois do erro")
		h:waitPhase("Intermission", 8)
		h:waitPhase("Loading", 25)
		w:runFor(0.2)
		h:equal(w:round("MapName"), "Pier", "o mapa quebrado saiu do catálogo: a regra antiga escolhe o de menor Order (Pier; Quebrado, também Order 1, está fora)")
		w:removePlayer(ana)
		w:runFor(1)
	end)
	return h:finish(if ok then nil else err)
end
