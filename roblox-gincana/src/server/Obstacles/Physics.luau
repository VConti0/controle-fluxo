--!strict
-- Ferramentas de física da família F: peça solta movida por constraint, dona de rede = servidor.
-- Tudo que é criado aqui é registrado em `ctx.own`, então `Obstacles.stop` desfaz.
-- Unidades: HingeConstraint.AngularVelocity/AngularSpeed em rad/s, TargetAngle em graus;
-- PrismaticConstraint em studs e studs/s.

local Physics = {}

-- Contexto que `Obstacles.start` entrega a cada tipo (§1.4 da especificação).
export type Ctx = {
	root: Model, -- raiz etiquetada Obstacle
	params: { [string]: any }, -- Schema.read(root)
	elapsed: () -> number?, -- GetServerTimeNow() - RoundStart do mapa; nil se ainda não há RoundStart
	onStep: (fn: (dt: number) -> ()) -> (), -- Heartbeat
	own: (thing: Instance | RBXScriptConnection | () -> ()) -> (), -- destruído/desconectado/chamado na limpeza
}

-- "Infinito" para força e torque: 10 jogadores em cima ou empurrando não freiam o obstáculo.
local HUGE_FORCE = 1e9

-- Base fixa invisível para tipos sem peça fixa própria (a peça móvel fica "presa" a ela).
function Physics.anchorFor(ctx: Ctx, part: BasePart): Part
	local anchor = Instance.new("Part")
	anchor.Name = "Anchor"
	anchor.Anchored = true
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CFrame = part.CFrame
	anchor.Parent = ctx.root
	ctx.own(anchor)
	return anchor
end

-- Eixo vertical do mundo (Y positivo) mais próximo de um dos eixos locais da peça. Cilindros "em pé"
-- podem ter o eixo próprio em X ou em Y conforme foram girados; assim o Hub funciona nos dois casos.
function Physics.verticalAxis(part: BasePart): Vector3
	local cf = part.CFrame
	local best = cf.UpVector
	for _, axis in { cf.RightVector, cf.LookVector } do
		if math.abs(axis.Y) > math.abs(best.Y) then
			best = axis
		end
	end
	if best.Y < 0 then
		best = -best
	end
	return best
end

-- Um vetor qualquer perpendicular a `axis`, para o SecondaryAxis.
local function perpendicular(axis: Vector3): Vector3
	local reference = if math.abs(axis.Y) < 0.9 then Vector3.new(0, 1, 0) else Vector3.new(1, 0, 0)
	return axis:Cross(reference).Unit
end

-- Cria um par de attachments com o mesmo eixo (em coordenadas do mundo) e o mesmo ponto de pivô.
-- Posição e eixos derivam do CFrame atual das peças: o mapa foi movido com PivotTo.
local function attachmentPair(
	ctx: Ctx,
	fixed: BasePart,
	moving: BasePart,
	pivotW: Vector3,
	axisW: Vector3
): (Attachment, Attachment)
	local secondaryW = perpendicular(axisW)
	local function make(part: BasePart, name: string): Attachment
		local att = Instance.new("Attachment")
		att.Name = name
		att.Position = part.CFrame:PointToObjectSpace(pivotW)
		att.Axis = part.CFrame:VectorToObjectSpace(axisW)
		att.SecondaryAxis = part.CFrame:VectorToObjectSpace(secondaryW)
		att.Parent = part
		ctx.own(att)
		return att
	end
	return make(fixed, "ObstacleAttachment0"), make(moving, "ObstacleAttachment1")
end

-- Evita que a peça fixa e a móvel (que se tocam) briguem entre si.
function Physics.noCollide(ctx: Ctx, a: BasePart, b: BasePart)
	local constraint = Instance.new("NoCollisionConstraint")
	constraint.Part0 = a
	constraint.Part1 = b
	constraint.Parent = a
	ctx.own(constraint)
end

-- Solda duas peças que serão soltas juntas (Arm e Bob do pêndulo). Criada ANTES de soltar, para
-- que a posição relativa gravada na solda seja a do arquivo do mapa.
function Physics.weld(ctx: Ctx, a: BasePart, b: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = a
	weld.Part1 = b
	weld.Parent = a
	ctx.own(weld)
end

export type HingeOptions = {
	-- Motor: velocidade constante (graus/s, o sinal é o sentido em torno de `axisW`).
	motorDegreesPerSecond: number?,
	-- Servo: ângulo alvo em GRAUS e velocidade angular máxima em RAD/s (unidades da propriedade).
	servo: boolean?,
	targetDegrees: number?,
	servoRadiansPerSecond: number?,
}

function Physics.hinge(
	ctx: Ctx,
	fixed: BasePart,
	moving: BasePart,
	pivotW: Vector3,
	axisW: Vector3,
	options: HingeOptions
): HingeConstraint
	local att0, att1 = attachmentPair(ctx, fixed, moving, pivotW, axisW)
	local hinge = Instance.new("HingeConstraint")
	hinge.Attachment0 = att0
	hinge.Attachment1 = att1
	if options.servo then
		hinge.ActuatorType = Enum.ActuatorType.Servo
		hinge.ServoMaxTorque = HUGE_FORCE
		hinge.AngularSpeed = options.servoRadiansPerSecond or math.rad(90) -- rad/s
		hinge.TargetAngle = options.targetDegrees or 0 -- graus
	else
		hinge.ActuatorType = Enum.ActuatorType.Motor
		hinge.MotorMaxTorque = HUGE_FORCE
		hinge.AngularVelocity = math.rad(options.motorDegreesPerSecond or 0) -- rad/s
	end
	hinge.Parent = moving
	ctx.own(hinge)
	return hinge
end

-- Servo linear ao longo de `directionW` (unitário), de 0 até `length` studs a partir da posição atual.
function Physics.prismatic(
	ctx: Ctx,
	fixed: BasePart,
	moving: BasePart,
	directionW: Vector3,
	length: number,
	speed: number
): PrismaticConstraint
	local att0, att1 = attachmentPair(ctx, fixed, moving, moving.Position, directionW)
	local prismatic = Instance.new("PrismaticConstraint")
	prismatic.Attachment0 = att0
	prismatic.Attachment1 = att1
	prismatic.ActuatorType = Enum.ActuatorType.Servo
	prismatic.ServoMaxForce = HUGE_FORCE
	prismatic.Speed = speed
	prismatic.TargetPosition = 0
	prismatic.LimitsEnabled = true
	prismatic.LowerLimit = 0
	prismatic.UpperLimit = length
	prismatic.Parent = moving
	ctx.own(prismatic)
	return prismatic
end

-- Solta a peça móvel: densidade, desancorar e dono de rede = servidor (sem isso o Roblox a daria ao
-- jogador mais próximo e ela tremeria). Chamar DEPOIS de criar as constraints.
-- Na limpeza a peça volta ancorada e à pose original.
function Physics.release(ctx: Ctx, part: BasePart, density: number)
	local originalCFrame = part.CFrame
	local originalProperties = part.CustomPhysicalProperties
	part.CustomPhysicalProperties = PhysicalProperties.new(density, 0.5, 0, 1, 1)
	part.Anchored = false
	local ok, err = pcall(function()
		part:SetNetworkOwner(nil)
	end)
	if not ok then
		-- Peças soldadas soltas uma a uma (Arm e Bob do pêndulo): enquanto outra peça da mesma
		-- montagem rígida ainda está ancorada, SetNetworkOwner dá erro. É esperado e não avisa: o
		-- release da última peça da montagem define o dono de todas.
		local heldByAnchored = false
		for _, other in part:GetConnectedParts(true) do
			if other ~= part and other.Anchored then
				heldByAnchored = true
				break
			end
		end
		if not heldByAnchored then
			warn(`[Obstacles] SetNetworkOwner(nil) falhou em {part:GetFullName()}: {err}`)
		end
	end
	-- Registrado depois das constraints: roda antes delas na limpeza (ordem inversa).
	ctx.own(function()
		part.AssemblyLinearVelocity = Vector3.zero
		part.AssemblyAngularVelocity = Vector3.zero
		part.Anchored = true
		part.CFrame = originalCFrame
		part.CustomPhysicalProperties = originalProperties
	end)
end

return Physics
