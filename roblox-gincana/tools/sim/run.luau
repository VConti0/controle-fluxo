-- Simulador da gincana: roda o código real do jogo (build/gincana.rbxlx) em partidas roteirizadas.
-- Uso: lune run tools/sim/run.luau [trecho-do-nome ...]
-- Precisa do build pronto (./tools/build.sh). Sai com código 1 se alguma verificação falhar.

local process = require("@lune/process")
local fs = require("@lune/fs")

local SCENARIOS = {
	{ name = "fidelidade", run = require("./scenarios/fidelity") },
	{ name = "solo", run = require("./scenarios/solo") },
	{ name = "quedas", run = require("./scenarios/falls") },
	{ name = "ninguem-chega", run = require("./scenarios/deadline") },
	{ name = "dois-jogadores", run = require("./scenarios/two") },
	{ name = "interface", run = require("./scenarios/ui") },
	{ name = "obstaculos", run = require("./scenarios/obstacles") },
	{ name = "multidao", run = require("./scenarios/crowd") },
	{ name = "bordas", run = require("./scenarios/edges") },
	{ name = "votacao", run = require("./scenarios/vote") },
	{ name = "duplas", run = require("./scenarios/duos") },
	{ name = "empurra", run = require("./scenarios/empurra") },
	{ name = "dados", run = require("./scenarios/data") },
	{ name = "mapas", run = require("./scenarios/maps") },
	{ name = "etapas23-tela", run = require("./scenarios/stage23") },
	{ name = "percursos", run = require("./scenarios/routes") },
	{ name = "regra-de-ouro", run = require("./scenarios/fallback") },
	{ name = "multidao-etapas23", run = require("./scenarios/crowd23") },
}

if not fs.isFile("build/gincana.rbxlx") then
	print("build/gincana.rbxlx não existe: rode ./tools/build.sh antes")
	process.exit(1)
end

local filters = process.args
local started = os.clock()
local failures = {}
local ran = 0
for _, scenario in SCENARIOS do
	local selected = #filters == 0
	for _, f in filters do
		if string.find(scenario.name, f, 1, true) then
			selected = true
		end
	end
	if selected then
		ran += 1
		local ok, result = pcall(scenario.run)
		if not ok then
			print(`CENÁRIO {scenario.name}: o roteiro quebrou: {result}`)
			table.insert(failures, scenario.name)
		elseif not result then
			table.insert(failures, scenario.name)
		end
	end
end
print(string.rep("=", 78))
print(string.format("simulador: %d cenário(s), %d com falha, %.1f s", ran, #failures, os.clock() - started))
if #failures > 0 then
	print("falharam: " .. table.concat(failures, ", "))
	process.exit(1)
end
