--!strict
-- Ventilador: dentro da Zone, a velocidade VERTICAL do próprio personagem se aproxima de Strength.
-- Só o componente Y do mundo e só o personagem local (o cliente é quem o simula).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Obstacles = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles")
local Motion = require(Obstacles:WaitForChild("Motion"))
local Hit = require(Obstacles:WaitForChild("Hit"))
local LocalCharacter = require(script.Parent.Parent.LocalCharacter)

type Ctx = {
	root: Model,
	params: { [string]: any },
	elapsed: () -> number?,
	onStep: (fn: (dt: number) -> ()) -> (),
	own: (thing: Instance | RBXScriptConnection | () -> ()) -> (),
}

local BLADES_DEGREES_PER_SECOND = 360

local Fan = {}

function Fan.start(ctx: Ctx)
	local zone = ctx.root:FindFirstChild("Zone") :: BasePart
	local strength = ctx.params.Strength :: number
	local accel = ctx.params.Accel :: number

	-- Hélice decorativa opcional: gira em torno do eixo Y local, só para enfeite.
	local blades = ctx.root:FindFirstChild("DecoBlades")
	local bladesPart = if blades and blades:IsA("BasePart") then blades else nil
	local bladesOriginal = if bladesPart then bladesPart.CFrame else nil

	ctx.onStep(function(dt: number)
		if bladesPart and bladesOriginal then
			local angle = math.rad(BLADES_DEGREES_PER_SECOND) * os.clock()
			bladesPart.CFrame = bladesOriginal * CFrame.Angles(0, angle % (2 * math.pi), 0)
		end

		local _, root = LocalCharacter.get()
		if root == nil or not Hit.characterInBox(zone.CFrame, zone.Size, root.Position, 0) then
			return
		end
		local velocity = root.AssemblyLinearVelocity
		-- Accel é líquida: fanVelocity devolve a gravidade que a física vai tirar neste passo.
		local newY = Motion.fanVelocity(velocity.Y, strength, accel, workspace.Gravity, dt)
		root.AssemblyLinearVelocity = Vector3.new(velocity.X, newY, velocity.Z)
	end)

	ctx.own(function()
		if bladesPart and bladesOriginal then
			bladesPart.CFrame = bladesOriginal
		end
	end)
end

return Fan
