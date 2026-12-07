-- O validador de travessia precisa aprovar mapas bons e reprovar cada defeito pelo motivo certo.
-- Os mapas são sintéticos, feitos com o próprio maplib.

local roblox = require("@lune/roblox")
local maplib = require("../tools/maplib")
local routeCheck = require("../tools/maplib/route-check")

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame

local function newMap(extra: any?): any
	local opts = {
		name = "Sintetico",
		displayName = "Sintético",
		order = 1,
		timeLimit = 60,
		difficulty = 1,
		killY = -40,
		theme = maplib.themes.Pier,
	}
	for key, value in extra or {} do
		opts[key] = value
	end
	local m = maplib.new(opts)
	m:startPad({})
	m:floor({ length = 20 })
	return m
end

-- Fecha o mapa com checkpoint e chegada e devolve o Model.
local function close(m: any): any
	m:checkpoint({})
	m:finish({})
	return m:build()
end

local function problemsOf(map: any): { string }
	return routeCheck(map)
end

local function expectOk(map: any)
	local problems = problemsOf(map)
	assert(#problems == 0, "esperava mapa sem problemas, veio: " .. table.concat(problems, " | "))
end

local function expectProblem(map: any, fragment: string)
	local problems = problemsOf(map)
	for _, problem in problems do
		if problem:find(fragment, 1, true) then
			return
		end
	end
	error(`esperava problema contendo "{fragment}", veio: {#problems == 0 and "(nada)" or table.concat(problems, " | ")}`)
end

local tests = {}

tests["passa um mapa reto com vao de 6"] = function()
	local m = newMap()
	m:gap(6)
	m:floor({ length = 12 })
	expectOk(close(m))
end

tests["falha vao de 7 no plano e cita as pecas e os numeros"] = function()
	local m = newMap()
	m:gap(7)
	m:floor({ length = 12 })
	local map = close(m)
	expectProblem(map, "vão de 7 entre Floor1 e Floor2 (máx 6.5)")
end

tests["falha subida de 6"] = function()
	local m = newMap()
	m:gap(2)
	m:floor({ length = 12, rise = 6 })
	expectProblem(close(m), "subida de 6 de Floor1 a Floor2")
end

tests["passa subida de 9 a partir de trampolim"] = function()
	local m = newMap()
	m:gap(2)
	m:floor({ length = 12 })
	m:trampolines({ xs = { -12, 0, 12 }, size = 8, power = 90 })
	m:gap(4)
	m:floor({ length = 20, rise = 9 })
	expectOk(close(m))
end

tests["sem o trampolim a mesma subida de 9 falha"] = function()
	local m = newMap()
	m:gap(4)
	m:floor({ length = 20, rise = 9 })
	expectProblem(close(m), "subida de 9")
end

tests["trampolim fraco demais nao alcanca o piso alto"] = function()
	local m = newMap()
	m:gap(2)
	m:floor({ length = 12 })
	m:trampolines({ xs = { -12, 0, 12 }, size = 8, power = 50 })
	m:gap(4)
	m:floor({ length = 20, rise = 9 })
	expectProblem(close(m), "subida de 8")
end

tests["plataforma movel cobre vao de 30 por RouteSweep"] = function()
	local m = newMap()
	m:shuttles({ length = 30, size = 12, xs = { -14, 0, 14 }, speed = 6, wait = 1.5, phases = { 0, 0.33, 0.66 } })
	expectOk(close(m))
end

tests["sem o RouteSweep a plataforma nao chega do outro lado"] = function()
	local m = newMap()
	m:shuttles({ length = 30, size = 12, xs = { -14, 0, 14 }, speed = 6, wait = 1.5 })
	local map = close(m)
	for _, inst in map:GetDescendants() do
		if inst.Name == "Platform" then
			inst:SetAttribute("RouteSweep", nil)
		end
	end
	expectProblem(map, "inalcançável")
	expectProblem(map, "beco sem saída")
end

tests["falha checkpoint fora de ordem"] = function()
	local m = newMap()
	m:checkpoint({})
	m:gap(3)
	m:floor({ length = 12 })
	local map = close(m)
	-- troca os Index: o checkpoint mais longe passa a ser o 1
	map.Checkpoints.Checkpoint1:SetAttribute("Index", 2)
	map.Checkpoints.Checkpoint2:SetAttribute("Index", 1)
	expectProblem(map, "deveria vir depois de")
end

tests["falha beco sem saida"] = function()
	local m = newMap()
	-- a peça curta é alcançável, mas fica a 9 do próximo passo
	m:row({
		{ x = 0, width = 40, length = 12 },
		{ x = 0, width = 6, length = 3, zOffset = 0 },
	})
	m:floor({ length = 12 })
	local map = close(m)
	expectProblem(map, "beco sem saída em Row2_2")
end

tests["falha passo estreito com uma viga so"] = function()
	local m = newMap()
	m:row({ { x = 0, width = 3, length = 10 } })
	m:floor({ length = 12 })
	expectProblem(close(m), "passo 2 estreito demais")
end

tests["passa passo com cinco vigas lado a lado"] = function()
	local m = newMap()
	m:beams({ count = 5, beamWidth = 3, length = 20, spacing = 8 })
	m:floor({ length = 12 })
	expectOk(close(m))
end

tests["falha passo com buraco na numeracao"] = function()
	local m = newMap()
	m:floor({ length = 12 })
	local map = close(m)
	map.Geometry.Floor2:SetAttribute("RouteStep", 9)
	expectProblem(map, "falta o passo 2")
end

tests["falha peca solida a 10 studs acima de um checkpoint"] = function()
	local m = newMap()
	local cpTop = m.top
	m:checkpoint({})
	m:part({ name = "Viga", size = Vector3.new(10, 1, 10), cframe = CFrame.new(0, cpTop + 10, 30), collide = true })
	m:finish({})
	expectProblem(m:build(), "Viga")
end

tests["passa peca solida acima dos 14 studs de deteccao"] = function()
	local m = newMap()
	local cpTop = m.top
	m:checkpoint({})
	m:part({ name = "Viga", size = Vector3.new(10, 1, 10), cframe = CFrame.new(0, cpTop + 16, 30), collide = true })
	m:finish({})
	expectOk(m:build())
end

tests["varredor sobre o checkpoint invade a area de deteccao pelo raio"] = function()
	local m = newMap()
	-- raio 18 no último trecho: a ponta do braço passa por cima do checkpoint logo adiante
	local deck = m:floor({ length = 20 })
	m:sweeper({ at = deck:at(15), radius = 18, speed = 70 })
	expectProblem(close(m), "Sweeper_1.Arm")
end

tests["falha checkpoint estreito demais"] = function()
	local m = newMap()
	m:checkpoint({ width = 30 })
	m:finish({})
	expectProblem(m:build(), "mínimo é 40 x 12")
end

tests["falha topo de rota perto demais do KillY"] = function()
	local m = newMap()
	local map = close(m)
	map:SetAttribute("KillY", -5)
	expectProblem(map, "do KillY")
end

tests["gravidade baixa do mapa alarga o vao permitido"] = function()
	local low = newMap({ gravity = 80 })
	low:gap(9)
	low:floor({ length = 12 })
	expectOk(close(low))

	local normal = newMap()
	normal:gap(9)
	normal:floor({ length = 12 })
	expectProblem(close(normal), "vão de 9")
end

tests["mapa sem RouteStep e reportado"] = function()
	local map = roblox.Instance.new("Model")
	expectProblem(map, "nenhuma peça tem RouteStep")
end

tests["largestGap mede o maior vao do melhor caso"] = function()
	local m = newMap()
	m:gap(4)
	m:floor({ length = 12 })
	m:gap(2)
	local map = close(m)
	local gap = routeCheck.largestGap(map)
	assert(math.abs(gap - 4) < 1e-6, `esperava 4, veio {gap}`)
end

return tests
