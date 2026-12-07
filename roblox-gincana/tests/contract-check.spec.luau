-- O validador precisa aceitar o mapa de teste e apontar cada quebra do combinado.

local roblox = require("@lune/roblox")
local check = require("../tools/lib/contract-check")
local buildTeste = require("../maps/00_teste")

local function has(problems: { string }, fragment: string): boolean
	for _, problem in problems do
		if problem:find(fragment, 1, true) then
			return true
		end
	end
	return false
end

local function expectProblem(map: any, fragment: string)
	local problems = check(map)
	assert(has(problems, fragment), `esperava problema contendo "{fragment}", veio: {table.concat(problems, " | ")}`)
end

local tests = {}

tests["mapa de teste passa sem problemas"] = function()
	local problems = check(buildTeste())
	assert(#problems == 0, table.concat(problems, " | "))
end

tests["acusa atributo obrigatorio ausente"] = function()
	local map = buildTeste()
	map:SetAttribute("TimeLimit", nil)
	expectProblem(map, "falta o atributo TimeLimit")
end

tests["acusa StartPad pequeno demais para 50 jogadores"] = function()
	local map = buildTeste()
	map.PrimaryPart.Size = roblox.Vector3.new(20, 1, 24)
	expectProblem(map, "o mínimo é 40 x 24")
end

tests["acusa buraco na numeracao dos checkpoints"] = function()
	local map = buildTeste()
	map.Checkpoints.Checkpoint2:SetAttribute("Index", 3)
	expectProblem(map, "falta o checkpoint de Index 2")
end

tests["acusa checkpoint repetido"] = function()
	local map = buildTeste()
	map.Checkpoints.Checkpoint2:SetAttribute("Index", 1)
	expectProblem(map, "Index 1 repetido")
end

tests["acusa mapa sem chegada"] = function()
	local map = buildTeste()
	map.Finish:Destroy()
	expectProblem(map, "exatamente 1 Finish, há 0")
end

tests["acusa script dentro do mapa"] = function()
	local map = buildTeste()
	local script = roblox.Instance.new("Script")
	script.Name = "Intruso"
	script.Parent = map
	expectProblem(map, "script dentro do mapa: Intruso")
end

tests["acusa obstaculo sem Type"] = function()
	local map = buildTeste()
	local part = roblox.Instance.new("Part")
	part.Name = "Varredor"
	part:AddTag("Obstacle")
	part.Parent = map.Obstacles
	expectProblem(map, "obstáculo Varredor sem atributo Type")
end

tests["acusa PrimaryPart errado"] = function()
	local map = buildTeste()
	map.PrimaryPart = map.Finish
	expectProblem(map, "PrimaryPart do modelo deve ser o StartPad")
end

return tests
