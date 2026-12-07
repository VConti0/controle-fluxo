-- Schema: os 14 tipos, validação e leitura com padrão e faixa.

local roblox = require("@lune/roblox")
local Schema = require("../src/shared/Obstacles/Schema")

local Instance, V3 = roblox.Instance, roblox.Vector3

local function part(name: string, parent: any): any
	local p = Instance.new("Part")
	p.Name = name
	p.Parent = parent
	return p
end

local function make(kind: string, attrs: { [string]: any }?, partNames: { string }?): any
	local root = Instance.new("Model")
	root:SetAttribute("Type", kind)
	for name, value in attrs or {} do
		root:SetAttribute(name, value)
	end
	local names = partNames
	if names == nil then
		local spec = Schema.KINDS[kind]
		names = spec and spec.parts or {}
	end
	for _, name in names :: { string } do
		part(name, root)
	end
	return root
end

local function has(problems: { string }, fragment: string): boolean
	for _, problem in problems do
		if problem:find(fragment, 1, true) then
			return true
		end
	end
	return false
end

local function expectProblem(root: any, fragment: string)
	local problems = Schema.validate(root)
	assert(has(problems, fragment), `esperava "{fragment}", veio: {table.concat(problems, " | ")}`)
end

local tests = {}

tests["os 14 tipos existem com familia, pecas e atributos"] = function()
	local names = {
		"Sweeper", "MovingPlatform", "FallingPlatform", "DisappearingFloor", "Trampoline", "Press",
		"Conveyor", "Pendulum", "Ice", "RollingLog", "PushWall", "Fan", "Laser", "RotatingDisc",
	}
	for _, name in names do
		local spec = Schema.KINDS[name]
		assert(spec, `falta o tipo {name}`)
		assert(spec.family == "F" or spec.family == "C" or spec.family == "P" or spec.family == "S", name)
		assert(#spec.parts >= 1, `{name} sem pecas`)
	end
	local count = 0
	for _ in Schema.KINDS do
		count += 1
	end
	assert(count == 14, `esperava 14 tipos, veio {count}`)
end

tests["validate: Type ausente e desconhecido"] = function()
	local noType = Instance.new("Model")
	expectProblem(noType, "falta o atributo Type")
	expectProblem(make("Boomerang"), 'Type desconhecido: "Boomerang"')
end

tests["validate: obstaculo completo com padroes passa"] = function()
	assert(#Schema.validate(make("Sweeper")) == 0)
	assert(#Schema.validate(make("Press")) == 0)
	assert(#Schema.validate(make("Trampoline")) == 0)
	assert(#Schema.validate(make("FallingPlatform")) == 0)
	local mp = make("MovingPlatform", { Offset = V3.new(0, 0, 16) })
	assert(#Schema.validate(mp) == 0, table.concat(Schema.validate(mp), " | "))
end

tests["validate: peca faltando e peca que nao e BasePart"] = function()
	expectProblem(make("Sweeper", nil, { "Hub" }), "falta a peça Arm")
	local root = make("Press", nil, {})
	Instance.new("Folder").Parent = root
	root:FindFirstChildOfClass("Folder").Name = "Head"
	expectProblem(root, "Head deveria ser uma BasePart")
end

tests["validate: numero fora da faixa e modulo minimo"] = function()
	expectProblem(make("Press", { Drop = 25 }), "Drop = 25 fora da faixa")
	expectProblem(make("Trampoline", { Power = 10 }), "Power = 10 fora da faixa")
	expectProblem(make("Sweeper", { Speed = 5 }), "Speed = 5 tem módulo menor que 20")
	expectProblem(make("Sweeper", { Speed = -300 }), "fora da faixa")
	assert(#Schema.validate(make("Sweeper", { Speed = -60 })) == 0, "sentido negativo vale")
end

tests["validate: atributo com tipo errado"] = function()
	expectProblem(make("Press", { Drop = "oito" }), "Drop deveria ser number, é string")
	expectProblem(make("MovingPlatform", { Offset = 5 }), "Offset deveria ser Vector3")
end

tests["validate: Vector3 obrigatorio ausente e fora da faixa"] = function()
	expectProblem(make("MovingPlatform"), "atributo obrigatório ausente: Offset")
	expectProblem(make("PushWall"), "atributo obrigatório ausente: Offset")
	expectProblem(make("Conveyor"), "atributo obrigatório ausente: Velocity")
	expectProblem(make("MovingPlatform", { Offset = V3.new(0, 0, 2) }), "Offset tem comprimento 2.00 fora da faixa")
	expectProblem(make("MovingPlatform", { Offset = V3.new(0, 0, 100) }), "fora da faixa")
	expectProblem(make("Conveyor", { Velocity = V3.new(40, 0, 0) }), "fora da faixa")
end

tests["validate: Laser Sweep exige Offset, Blink nao"] = function()
	assert(#Schema.validate(make("Laser")) == 0)
	expectProblem(make("Laser", { Mode = "Sweep" }), "Mode Sweep exige")
	assert(#Schema.validate(make("Laser", { Mode = "Sweep", Offset = V3.new(10, 0, 0) })) == 0)
	expectProblem(make("Laser", { Mode = "Spin" }), 'Mode = "Spin" não é um de')
end

tests["validate: DisappearingFloor confere Slot e OnFraction"] = function()
	local ok = make("DisappearingFloor", { Slots = 2, OnFraction = 0.65 }, {})
	for slot = 0, 1 do
		local tile = part("Tile", ok)
		tile:SetAttribute("Slot", slot)
	end
	assert(#Schema.validate(ok) == 0, table.concat(Schema.validate(ok), " | "))

	local bad = make("DisappearingFloor", { Slots = 2, OnFraction = 0.65 }, {})
	part("Tile", bad):SetAttribute("Slot", 2)
	part("Tile", bad)
	local problems = Schema.validate(bad)
	assert(has(problems, "Slot 2 fora de 0..1"), table.concat(problems, " | "))
	assert(has(problems, "Tile sem atributo Slot"), table.concat(problems, " | "))

	local tight = make("DisappearingFloor", { Slots = 2, OnFraction = 0.55 }, {})
	part("Tile", tight):SetAttribute("Slot", 0)
	expectProblem(tight, "OnFraction 0.55 é menor que 1/Slots + 0.1")

	expectProblem(make("DisappearingFloor", nil, {}), "falta a peça Tile")
end

tests["read: aplica padroes"] = function()
	local p = Schema.read(make("Sweeper"))
	assert(p.Speed == 90)
	local m = Schema.read(make("MovingPlatform", { Offset = V3.new(0, 0, 16) }))
	assert(m.Speed == 8 and m.Wait == 1 and m.Phase == 0, "padroes de MovingPlatform")
	assert(m.Offset == V3.new(0, 0, 16))
	local f = Schema.read(make("FallingPlatform"))
	assert(f.Delay == 0.8 and f.Respawn == 4)
	local l = Schema.read(make("Laser"))
	assert(l.Mode == "Blink" and l.Offset == nil)
end

tests["read: usa o valor do atributo e limita a faixa"] = function()
	assert(Schema.read(make("Press", { Drop = 12 })).Drop == 12)
	assert(Schema.read(make("Press", { Drop = 99 })).Drop == 20, "limita ao maximo")
	assert(Schema.read(make("Press", { Drop = 0 })).Drop == 3, "limita ao minimo")
	assert(Schema.read(make("Press", { Phase = 7 })).Phase == 1)
	assert(Schema.read(make("Press", { Drop = "x" })).Drop == 8, "tipo errado volta ao padrao")
	assert(Schema.read(make("DisappearingFloor", { Slots = 2.7 }, {})).Slots == 3, "inteiro")
end

tests["read: tipo desconhecido devolve tabela vazia"] = function()
	assert(next(Schema.read(make("Boomerang"))) == nil)
end

tests["partsNamed: junta todas as pecas de mesmo nome"] = function()
	local root = make("DisappearingFloor", nil, { "Tile", "Tile", "Tile" })
	part("Outra", root)
	assert(#Schema.partsNamed(root, "Tile") == 3)
	assert(#Schema.partsNamed(root, "Nada") == 0)
end

return tests
