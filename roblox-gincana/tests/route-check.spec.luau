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

-- Furos fechados na revisão: vão que cabe em XZ mas tem parede ou teto no caminho, piso escondido
-- embaixo do próximo, e pêndulo que balança em X (o eixo do Pivot é o LookVector).

tests["parede solida no meio do vao bloqueia o pulo"] = function()
	local m = newMap()
	-- Floor1 termina em z = 34; vão de 4 até 38
	m:gap(4)
	m:part({ name = "Parede", size = Vector3.new(40, 10, 1), cframe = CFrame.new(0, 5.5, 36) })
	m:floor({ length = 12 })
	expectProblem(close(m), "Parede bloqueia o caminho")
end

tests["teto baixo sobre o vao bloqueia o pulo"] = function()
	local m = newMap()
	m:gap(4)
	m:part({ name = "Teto", size = Vector3.new(40, 1, 6), cframe = CFrame.new(0, 4.5, 36) })
	m:floor({ length = 12 })
	expectProblem(close(m), "Teto bloqueia o caminho")
end

tests["parede sem colisao ou acima do corpo nao bloqueia"] = function()
	local m = newMap()
	m:gap(4)
	m:part({ name = "Fantasma", size = Vector3.new(40, 10, 1), cframe = CFrame.new(0, 5.5, 36), collide = false })
	m:part({ name = "Arco", size = Vector3.new(40, 1, 6), cframe = CFrame.new(0, 8, 36) })
	m:floor({ length = 12 })
	expectOk(close(m))
end

tests["grade ao lado do piso nao bloqueia o pulo seguinte"] = function()
	local m = newMap()
	m:floor({ length = 20, rails = true })
	m:gap(4)
	m:floor({ length = 12 })
	expectOk(close(m))
end

tests["piso inteiro embaixo do proximo e inalcancavel"] = function()
	local m = newMap()
	-- uma laje pequena sob o trecho alto: só se sai dela batendo a cabeça
	m:gap(4)
	m:row({ { x = 0, width = 24, length = 8 } })
	m.z -= 10
	m:floor({ length = 14, rise = 4 })
	expectProblem(close(m), "fica inteiro embaixo de")
end

tests["pendulo que balanca em X sobre o checkpoint invade a area de deteccao"] = function()
	local m = newMap()
	local cp = m:checkpoint({})
	m:finish({})
	local map = m:build()
	-- Pêndulo ao lado do checkpoint (fora dele em X), pivô a 16 de altura, braço de 14:
	-- balançando em X (Pivot sem giro) o peso passa por cima do checkpoint.
	local root = roblox.Instance.new("Model")
	root.Name = "Pendulum_1"
	root:SetAttribute("Type", "Pendulum")
	root:AddTag("Obstacle")
	local function piece(name: string, size: any, cf: any)
		local part = roblox.Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Size = size
		part.CFrame = cf
		part.Parent = root
	end
	local z = cp:at(6).Z
	piece("Pivot", Vector3.new(2, 2, 2), CFrame.new(30, 16.5, z))
	piece("Arm", Vector3.new(1, 12, 1), CFrame.new(30, 10.5, z))
	piece("Bob", Vector3.new(4, 4, 4), CFrame.new(30, 3.5, z))
	root.Parent = map.Obstacles
	expectProblem(map, "invade os 14 studs acima de Checkpoint1")
end

-- Rodada A do projeto dos mapas (docs/equipe1-mapas.md, seção 1.3): deriva, gelo, ventilador,
-- rampa inclinada, disco, gravidade 80 e a regra 8 (reaparecer seguro).

tests["esteira contra o pulo: vao 3 contra a 6 passa"] = function()
	local m = newMap()
	m:conveyor({ length = 12, speed = 6, dir = "back" })
	m:gap(3)
	m:floor({ length = 12 })
	expectOk(close(m))
end

tests["esteira contra o pulo: vao 5 contra a 8 falha"] = function()
	local m = newMap()
	m:conveyor({ length = 12, speed = 8, dir = "back" })
	m:gap(5)
	m:floor({ length = 12 })
	expectProblem(close(m), "vão de 5")
end

tests["esteira a favor nao alarga o vao: vao 7 a favor de 8 continua falhando"] = function()
	local m = newMap()
	m:conveyor({ length = 12, speed = 8, dir = "forward" })
	m:gap(7)
	m:floor({ length = 12 })
	expectProblem(close(m), "vão de 7")
	local plain = newMap()
	plain:conveyor({ length = 12, speed = 8, dir = "forward" })
	plain:gap(6)
	plain:floor({ length = 12 })
	expectOk(close(plain))
end

tests["tronco rolante contra o pulo encurta o vao da mesma forma"] = function()
	local m = newMap()
	m:logs({ count = 2, speed = 120, gap = 1.5 })
	m:floor({ length = 12 })
	expectOk(close(m))
	local far = newMap()
	far:logs({ count = 1, speed = 120, gap = 1.5 })
	far:gap(4)
	far:floor({ length = 12 })
	-- 16 - 7,3 = 8,7 de velocidade: vão máximo 3,5
	expectProblem(close(far), "vão de 5.5")
end

tests["esteira forte demais para andar contra falha, mesmo sem vao"] = function()
	local m = newMap()
	m:conveyor({ length = 12, speed = 8, dir = "back" })
	local map = close(m)
	expectOk(map)
	local belt = map.Obstacles.Conveyor_1.Belt
	belt:SetAttribute("RouteDrift", Vector3.new(0, 0, -11))
	expectProblem(map, "esteira forte demais")
	belt:SetAttribute("RouteDrift", Vector3.new(7, 0, 0))
	expectProblem(map, "esteira forte demais")
	belt:SetAttribute("RouteDrift", Vector3.new(0, 0, 12))
	expectOk(map)
end

tests["gelo curto depois de um vao falha e gelo de 16 passa"] = function()
	local short = newMap()
	short:gap(3)
	local deck = short:floor({ length = 10 })
	deck.part:SetAttribute("RouteSlippery", 16 * 16 / 24 + 2)
	expectProblem(close(short), "pouso em gelo curto")
	local long = newMap()
	long:gap(3)
	local ice = long:ice({ length = 16, accel = 12 })
	expectOk(close(long))
	assert(ice.part:GetAttribute("RouteSlippery") ~= nil)
end

tests["gelo em rampa (tobogã) liga dois pisos"] = function()
	local m = newMap()
	m:floor({ length = 8, rise = 4 })
	m:ice({ length = 30, rise = -4, accel = 12 })
	m:floor({ length = 12 })
	expectOk(close(m))
end

tests["ventilador: zona 4 acima do proximo piso e encostada passa"] = function()
	local m = newMap()
	m:floor({ length = 16 })
	m:fanLift({ xs = { -12, 0, 12 }, rise = 12 })
	m:floor({ length = 20, rise = 12 })
	expectOk(close(m))
end

tests["ventilador: zona mais baixa que o piso seguinte falha"] = function()
	local m = newMap()
	m:floor({ length = 16 })
	m:fanLift({ xs = { -12, 0, 12 }, rise = 12 })
	m:floor({ length = 20, rise = 12 })
	local map = close(m)
	-- sobe o piso 5 studs: o topo da zona (16,5) fica abaixo do piso (17,5)
	map.Geometry.Floor3.CFrame += Vector3.new(0, 5, 0)
	expectProblem(map, "subida de")
end

tests["ventilador: sem RouteVolume a zona nao leva a lugar nenhum"] = function()
	local m = newMap()
	m:floor({ length = 16 })
	m:fanLift({ xs = { 0 }, rise = 12 })
	m:floor({ length = 20, rise = 12 })
	local map = close(m)
	map.Obstacles.Fan_1.Zone:SetAttribute("RouteVolume", nil)
	local problems = problemsOf(map)
	assert(#problems > 0, "esperava falhar sem RouteVolume")
end

tests["rampa de 20 com subida 5 liga dois pisos"] = function()
	local m = newMap()
	m:ramp({ length = 20, rise = 5 })
	m:floor({ length = 12 })
	expectOk(close(m))
	local down = newMap()
	down:floor({ length = 12, rise = 4 })
	down:ramp({ length = 24, rise = -4 })
	down:floor({ length = 12 })
	expectOk(close(down))
end

tests["rampa que nao encosta no piso seguinte falha pelo vao"] = function()
	local m = newMap()
	m:ramp({ length = 20, rise = 5 })
	m:gap(8)
	m:floor({ length = 12 })
	-- a aresta de baixo da rampa avança sin(a) = 0,24 além da ponta: o vão medido é 7,76
	expectProblem(close(m), "vão de 7.76")
end

tests["carrossel de 24 com vao 3 passa"] = function()
	local m = newMap()
	m:gap(3)
	m:discs({ count = 2, diameter = 24, gap = 3, speeds = { 30, -30 } })
	m:gap(3)
	m:floor({ length = 12 })
	expectOk(close(m))
end

tests["gravidade 80: vao 8 passa e sem a gravidade falha"] = function()
	local low = newMap({ gravity = 80 })
	low:gap(8)
	low:floor({ length = 12 })
	expectOk(close(low))
	local normal = newMap()
	normal:gap(8)
	normal:floor({ length = 12 })
	expectProblem(close(normal), "vão de 8")
end

tests["regra 8: pendulo a 4 studs de um checkpoint falha e a 12 passa"] = function()
	local near4 = newMap()
	-- o alcance do pêndulo é a esfera de 13,3 a partir do pivô: centro a 22,7 do fim do trecho de 40
	local deck = near4:floor({ length = 40 })
	near4:pendulum({ at = deck:at(22.7), length = 14, angle = 40 })
	expectProblem(close(near4), "chega a 4 de Checkpoint1")
	local far = newMap()
	local deck2 = far:floor({ length = 40 })
	far:pendulum({ at = deck2:at(14), length = 14, angle = 40 })
	expectOk(close(far))
end

tests["regra 8: laser sobre o checkpoint falha mesmo sem colisao"] = function()
	local m = newMap()
	local cp = m:checkpoint({})
	m:laser({ at = cp:at(6), mode = "Blink" })
	m:floor({ length = 12 })
	m:finish({})
	expectProblem(m:build(), "chega a 0 de Checkpoint1")
end

tests["regra 8: laser Sweep conta o fim do curso"] = function()
	local m = newMap()
	local deck = m:floor({ length = 30 })
	-- o feixe fica a 8 do checkpoint em repouso, mas varre 12 em direção a ele
	m:laser({ at = deck:at(14), mode = "Sweep", offset = Vector3.new(0, 0, 12), height = 0.8 })
	expectProblem(close(m), "Laser_1 chega a")
end

tests["regra 8: parede e varredor a 4 do checkpoint falham, prensa a 12 passa"] = function()
	local wall = newMap()
	local d1 = wall:floor({ length = 40 })
	-- bloco de 10 de profundidade: termina 4 antes do fim do trecho
	wall:pushWall({ at = d1:at(31) })
	expectProblem(close(wall), "PushWall_1 chega a 4 de Checkpoint1")
	local sweep = newMap()
	local d2 = sweep:floor({ length = 40 })
	sweep:sweeper({ at = d2:at(20), radius = 16, speed = 60 })
	expectProblem(close(sweep), "Sweeper_1 chega a 4 de Checkpoint1")
	local press = newMap()
	local d3 = press:floor({ length = 40 })
	press:press({ at = d3:at(22), size = Vector3.new(12, 8, 12) })
	expectOk(close(press))
end

tests["regra 8: obstaculo depois do checkpoint tambem conta"] = function()
	local m = newMap()
	m:checkpoint({})
	local deck = m:floor({ length = 40 })
	m:pendulum({ at = deck:at(4), length = 14, angle = 40 })
	m:finish({})
	expectProblem(m:build(), "Pendulum_1 chega a")
end

tests["largestGap devolve tambem a maior subida e o numero de passos"] = function()
	local m = newMap()
	m:gap(4)
	m:floor({ length = 12, rise = 3 })
	local map = close(m)
	local gap, _, rise, steps = routeCheck.largestGap(map)
	assert(math.abs(gap - 4) < 1e-6 and math.abs(rise - 3) < 1e-6, `{gap} {rise}`)
	assert(steps == 5, `esperava 5 passos (0..4), veio {steps}`)
	assert(math.abs(routeCheck.highestTop(map) - 3.5) < 1e-6)
end

return tests
