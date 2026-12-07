--!strict
-- Gelo: sobre a Surface, o personagem local mantém uma velocidade horizontal que só se aproxima do
-- que ele quer (MoveDirection * WalkSpeed) com aceleração Accel: arranca e para devagar.
--
-- Como a velocidade é aplicada fica atrás de UM seletor (DRIVER_MODE). Plano principal: um
-- LinearVelocity no RootAttachment, em modo Plane (só X/Z), que existe apenas enquanto se está
-- sobre o gelo. Plano B, se o LinearVelocity travar o pulo: trocar DRIVER_MODE para "Overwrite",
-- que só sobrescreve a velocidade horizontal a cada quadro. Nada mais precisa mudar.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Obstacles = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles")
local Motion = require(Obstacles:WaitForChild("Motion"))
local Schema = require(Obstacles:WaitForChild("Schema"))
local LocalCharacter = require(script.Parent.Parent.LocalCharacter)

type Ctx = {
	root: Model,
	params: { [string]: any },
	elapsed: () -> number?,
	onStep: (fn: (dt: number) -> ()) -> (),
	own: (thing: Instance | RBXScriptConnection | () -> ()) -> (),
}

local DRIVER_MODE: "LinearVelocity" | "Overwrite" = "LinearVelocity"

local RAY_LENGTH = 4 -- studs abaixo da raiz
local FORCE_PER_MASS = 400

type Driver = {
	-- Aplica a velocidade horizontal desejada (mundo) ao personagem.
	apply: (root: BasePart, vx: number, vz: number) -> (),
	-- Remove qualquer efeito (saiu do gelo, caiu, fim da rodada). Idempotente.
	release: () -> (),
}

local function makeLinearVelocityDriver(): Driver
	local constraint: LinearVelocity? = nil
	return {
		apply = function(root: BasePart, vx: number, vz: number)
			local current = constraint
			if current == nil or current.Parent ~= root then
				if current then
					current:Destroy()
				end
				local attachment = root:FindFirstChild("RootAttachment")
				if attachment == nil or not attachment:IsA("Attachment") then
					return
				end
				local created = Instance.new("LinearVelocity")
				created.Name = "IceVelocity"
				created.Attachment0 = attachment
				created.RelativeTo = Enum.ActuatorRelativeTo.World
				created.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
				-- Plano horizontal do mundo: Y fica livre (pulo e queda).
				created.PrimaryTangentAxis = Vector3.new(1, 0, 0)
				created.SecondaryTangentAxis = Vector3.new(0, 0, 1)
				created.ForceLimitMode = Enum.ForceLimitMode.Magnitude
				created.MaxForce = root.AssemblyMass * FORCE_PER_MASS
				created.Parent = root
				constraint = created
				current = created
			end
			(current :: LinearVelocity).PlaneVelocity = Vector2.new(vx, vz)
		end,
		release = function()
			if constraint then
				constraint:Destroy()
				constraint = nil
			end
		end,
	}
end

local function makeOverwriteDriver(): Driver
	return {
		apply = function(root: BasePart, vx: number, vz: number)
			local velocity = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(vx, velocity.Y, vz)
		end,
		release = function() end,
	}
end

local Ice = {}

function Ice.start(ctx: Ctx)
	local accel = ctx.params.Accel :: number
	local surfaces = Schema.partsNamed(ctx.root, "Surface")

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = surfaces

	local driver = if DRIVER_MODE == "LinearVelocity" then makeLinearVelocityDriver() else makeOverwriteDriver()
	local onIce = false
	local iceX, iceZ = 0, 0

	local function leaveIce()
		driver.release()
		onIce = false
	end

	local function step(dt: number)
		local _, root, humanoid = LocalCharacter.get()
		-- Morreu, caiu ou ainda não tem personagem: nada de restos de constraint.
		if root == nil or humanoid == nil then
			if onIce then
				leaveIce()
			end
			return
		end
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -RAY_LENGTH, 0), rayParams)
		if hit == nil then
			if onIce then
				leaveIce()
			end
			return
		end

		if not onIce then
			-- Ao pisar no gelo parte da velocidade que já tinha: sem tranco.
			local velocity = root.AssemblyLinearVelocity
			iceX, iceZ = velocity.X, velocity.Z
			onIce = true
		end
		local move = humanoid.MoveDirection
		iceX, iceZ = Motion.approach2(
			iceX,
			iceZ,
			move.X * humanoid.WalkSpeed,
			move.Z * humanoid.WalkSpeed,
			accel * dt
		)
		driver.apply(root, iceX, iceZ)
	end

	-- Se o passo der erro o laço o desliga; antes disso o LinearVelocity tem de sair do personagem.
	ctx.onStep(function(dt: number)
		local ok, err = pcall(step, dt)
		if not ok then
			leaveIce()
			error(err, 0)
		end
	end)

	-- Fim da rodada, mapa removido ou erro: o LinearVelocity não pode ficar no personagem.
	ctx.own(leaveIce)
end

return Ice
