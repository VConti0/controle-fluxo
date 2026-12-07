--!strict
-- Descrição dos 14 tipos de obstáculo: peças exigidas, atributos, padrões e faixas.
-- Módulo puro: roda no Roblox e no Lune. Não usa serviços nem construtores globais
-- (por isso Vector3 não tem padrão: é sempre informado pelo mapa). Só chama
-- GetAttribute, FindFirstChild, GetChildren, IsA e typeof.

export type AttributeSpec = {
	kind: "number" | "string" | "Vector3",
	default: any?,
	-- number: valor mínimo/máximo. Vector3: faixa do comprimento do vetor.
	min: number?,
	max: number?,
	-- number: |valor| mínimo (ex.: velocidade que não pode ser quase zero).
	minAbs: number?,
	integer: boolean?,
	required: boolean?,
	oneOf: { string }?,
}

export type KindSpec = {
	family: "F" | "C" | "P" | "S",
	-- Nomes de filhos diretos que precisam existir (e ser BasePart).
	parts: { string },
	-- Subconjunto de `parts` que pode se repetir (várias peças com o mesmo nome).
	multi: { [string]: boolean }?,
	attributes: { [string]: AttributeSpec },
	-- Regras que cruzam atributos ou peças; devolve mensagens de problema.
	extra: ((root: Instance, params: { [string]: any }) -> { string })?,
}

local Schema = {}

local PHASE: AttributeSpec = { kind = "number", default = 0, min = 0, max = 1 }

-- DisappearingFloor: cada Tile tem Slot inteiro e OnFraction >= 1/Slots + 0.1, para que
-- fileiras vizinhas fiquem sólidas juntas por um tempo em cada ciclo.
local function disappearingExtra(root: Instance, params: { [string]: any }): { string }
	local problems = {}
	local slots = params.Slots :: number
	if params.OnFraction < 1 / slots + 0.1 - 1e-9 then
		table.insert(
			problems,
			`OnFraction {params.OnFraction} é menor que 1/Slots + 0.1 ({1 / slots + 0.1})`
		)
	end
	for _, child in root:GetChildren() do
		if child.Name == "Tile" and child:IsA("BasePart") then
			local slot = child:GetAttribute("Slot")
			if typeof(slot) ~= "number" then
				table.insert(problems, "Tile sem atributo Slot (número)")
			elseif slot % 1 ~= 0 or slot < 0 or slot > slots - 1 then
				table.insert(problems, `Tile com Slot {slot} fora de 0..{slots - 1}`)
			end
		end
	end
	return problems
end

-- Laser em modo Sweep precisa de Offset.
local function laserExtra(_root: Instance, params: { [string]: any }): { string }
	if params.Mode == "Sweep" and params.Offset == nil then
		return { "Mode Sweep exige o atributo Offset (Vector3)" }
	end
	return {}
end

Schema.KINDS = {
	Sweeper = {
		family = "F",
		parts = { "Hub", "Arm" },
		attributes = {
			Speed = { kind = "number", default = 90, min = -240, max = 240, minAbs = 20 },
		},
	},
	MovingPlatform = {
		family = "F",
		parts = { "Platform" },
		attributes = {
			Offset = { kind = "Vector3", required = true, min = 4, max = 80 },
			Speed = { kind = "number", default = 8, min = 2, max = 20 },
			Wait = { kind = "number", default = 1, min = 0, max = 5 },
			Phase = PHASE,
		},
	},
	FallingPlatform = {
		family = "S",
		parts = { "Tile" },
		attributes = {
			Delay = { kind = "number", default = 0.8, min = 0.2, max = 3 },
			Respawn = { kind = "number", default = 4, min = 1, max = 15 },
		},
	},
	DisappearingFloor = {
		family = "C",
		parts = { "Tile" },
		multi = { Tile = true },
		attributes = {
			Period = { kind = "number", default = 4, min = 2, max = 12 },
			Slots = { kind = "number", default = 2, min = 1, max = 6, integer = true },
			OnFraction = { kind = "number", default = 0.65, min = 0.3, max = 0.9 },
			Phase = PHASE,
		},
		extra = disappearingExtra,
	},
	Trampoline = {
		family = "P",
		parts = { "Pad" },
		attributes = {
			Power = { kind = "number", default = 90, min = 50, max = 160 },
		},
	},
	Press = {
		family = "C",
		parts = { "Head" },
		attributes = {
			Drop = { kind = "number", default = 8, min = 3, max = 20 },
			Period = { kind = "number", default = 3, min = 1.5, max = 10 },
			Phase = PHASE,
		},
	},
	Conveyor = {
		family = "S",
		parts = { "Belt" },
		multi = { Belt = true },
		attributes = {
			Velocity = { kind = "Vector3", required = true, min = 0, max = 30 },
		},
	},
	Pendulum = {
		family = "F",
		parts = { "Pivot", "Arm", "Bob" },
		attributes = {
			Angle = { kind = "number", default = 55, min = 10, max = 80 },
			Period = { kind = "number", default = 3, min = 1.5, max = 8 },
			Phase = PHASE,
		},
	},
	Ice = {
		family = "P",
		parts = { "Surface" },
		multi = { Surface = true },
		attributes = {
			Accel = { kind = "number", default = 12, min = 4, max = 60 },
		},
	},
	RollingLog = {
		family = "F",
		parts = { "Log" },
		attributes = {
			Speed = { kind = "number", default = 120, min = -360, max = 360 },
		},
	},
	PushWall = {
		family = "F",
		parts = { "Block" },
		attributes = {
			Offset = { kind = "Vector3", required = true, min = 4, max = 30 },
			OutSpeed = { kind = "number", default = 30, min = 5, max = 60 },
			BackSpeed = { kind = "number", default = 8, min = 2, max = 30 },
			Wait = { kind = "number", default = 1.5, min = 0, max = 6 },
			HoldOut = { kind = "number", default = 0.5, min = 0, max = 3 },
			Phase = PHASE,
		},
	},
	Fan = {
		family = "P",
		parts = { "Zone" },
		attributes = {
			Strength = { kind = "number", default = 40, min = 10, max = 80 },
			Accel = { kind = "number", default = 120, min = 30, max = 400 },
		},
	},
	Laser = {
		family = "C",
		parts = { "Beam" },
		attributes = {
			Mode = { kind = "string", default = "Blink", oneOf = { "Blink", "Sweep" } },
			Period = { kind = "number", default = 3, min = 1, max = 10 },
			OnFraction = { kind = "number", default = 0.5, min = 0.2, max = 0.9 },
			-- Obrigatório só em Sweep (conferido em `extra`).
			Offset = { kind = "Vector3" },
			Phase = PHASE,
		},
		extra = laserExtra,
	},
	RotatingDisc = {
		family = "F",
		parts = { "Disc" },
		attributes = {
			Speed = { kind = "number", default = 30, min = -90, max = 90 },
		},
	},
} :: { [string]: KindSpec }

-- Peças filhas diretas com o nome dado que são BasePart (várias, para tipos `multi`).
function Schema.partsNamed(root: Instance, name: string): { Instance }
	local found: { Instance } = {}
	for _, child in root:GetChildren() do
		if child.Name == name and child:IsA("BasePart") then
			table.insert(found, child)
		end
	end
	return found
end

local function vectorLength(v: any): number
	return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
end

local function checkAttribute(name: string, spec: AttributeSpec, value: any, problems: { string })
	local actual = typeof(value)
	if value == nil then
		if spec.required then
			table.insert(problems, `atributo obrigatório ausente: {name} ({spec.kind})`)
		end
		return
	end
	if actual ~= spec.kind then
		table.insert(problems, `atributo {name} deveria ser {spec.kind}, é {actual}`)
		return
	end
	if spec.kind == "number" then
		if value ~= value then
			table.insert(problems, `atributo {name} não é um número válido`)
			return
		end
		if spec.min and value < spec.min or spec.max and value > spec.max then
			table.insert(problems, `atributo {name} = {value} fora da faixa {spec.min}..{spec.max}`)
		elseif spec.minAbs and math.abs(value) < spec.minAbs then
			table.insert(problems, `atributo {name} = {value} tem módulo menor que {spec.minAbs}`)
		elseif spec.integer and value % 1 ~= 0 then
			table.insert(problems, `atributo {name} = {value} deveria ser inteiro`)
		end
	elseif spec.kind == "string" then
		if spec.oneOf and not table.find(spec.oneOf, value) then
			table.insert(problems, `atributo {name} = "{value}" não é um de: {table.concat(spec.oneOf, ", ")}`)
		end
	elseif spec.kind == "Vector3" then
		local length = vectorLength(value)
		if spec.min and length < spec.min or spec.max and length > spec.max then
			table.insert(
				problems,
				`atributo {name} tem comprimento {string.format("%.2f", length)} fora da faixa {spec.min}..{spec.max}`
			)
		end
	end
end

-- Devolve a lista de problemas do obstáculo (vazia = válido).
function Schema.validate(root: Instance): { string }
	local problems: { string } = {}
	local kindName = root:GetAttribute("Type")
	if typeof(kindName) ~= "string" then
		return { "falta o atributo Type (string)" }
	end
	local kind = Schema.KINDS[kindName]
	if not kind then
		return { `Type desconhecido: "{kindName}"` }
	end

	for _, partName in kind.parts do
		local part = root:FindFirstChild(partName)
		if part == nil then
			table.insert(problems, `falta a peça {partName}`)
		elseif not part:IsA("BasePart") then
			table.insert(problems, `{partName} deveria ser uma BasePart, é {part.ClassName}`)
		elseif kind.multi and kind.multi[partName] then
			for _, other in root:GetChildren() do
				if other.Name == partName and not other:IsA("BasePart") then
					table.insert(problems, `{partName} deveria ser uma BasePart, é {other.ClassName}`)
				end
			end
		end
	end

	for name, spec in kind.attributes do
		checkAttribute(name, spec, root:GetAttribute(name), problems)
	end

	if kind.extra then
		-- `extra` lê os parâmetros já com padrão e faixa aplicados.
		for _, problem in kind.extra(root, Schema.read(root)) do
			table.insert(problems, problem)
		end
	end
	return problems
end

-- Lê os atributos aplicando padrão e limitando números à faixa. Nunca devolve nil
-- em número ou string com padrão; Vector3 ausente fica nil.
function Schema.read(root: Instance): { [string]: any }
	local params: { [string]: any } = {}
	local kindName = root:GetAttribute("Type")
	local kind = if typeof(kindName) == "string" then Schema.KINDS[kindName] else nil
	if not kind then
		return params
	end
	for name, spec in kind.attributes do
		local value: any = root:GetAttribute(name)
		if typeof(value) ~= spec.kind or (spec.kind == "number" and value ~= value) then
			value = spec.default
		end
		if spec.kind == "number" and value ~= nil then
			if spec.min and value < spec.min then
				value = spec.min
			end
			if spec.max and value > spec.max then
				value = spec.max
			end
			if spec.integer then
				value = math.floor(value + 0.5)
			end
		end
		params[name] = value
	end
	return params
end

return Schema
