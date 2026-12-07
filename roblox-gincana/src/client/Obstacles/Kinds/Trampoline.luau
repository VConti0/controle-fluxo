--!strict
-- Trampolim: o personagem é simulado pelo próprio cliente, então o impulso é aplicado aqui, só na
-- velocidade vertical (impulso horizontal brigaria com o controle aéreo do Humanoid).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles"):WaitForChild("Hit"))
local LocalCharacter = require(script.Parent.Parent.LocalCharacter)

type Ctx = {
	root: Model,
	params: { [string]: any },
	elapsed: () -> number?,
	onStep: (fn: (dt: number) -> ()) -> (),
	own: (thing: Instance | RBXScriptConnection | () -> ()) -> (),
}

local COOLDOWN_SECONDS = 0.4
-- Só salta quem está parado ou descendo: quem já está subindo acabou de saltar.
local MAX_UPWARD_SPEED = 1

local Trampoline = {}

function Trampoline.start(ctx: Ctx)
	local pad = ctx.root:FindFirstChild("Pad") :: BasePart
	local power = ctx.params.Power :: number
	local lastJump = -math.huge

	ctx.onStep(function()
		local _, root, humanoid = LocalCharacter.get()
		if root == nil or humanoid == nil then
			return
		end
		local now = os.clock()
		if now - lastJump < COOLDOWN_SECONDS then
			return
		end
		local velocity = root.AssemblyLinearVelocity
		if velocity.Y > MAX_UPWARD_SPEED or not Hit.onPad(pad.CFrame, pad.Size, root.Position) then
			return
		end
		lastJump = now
		humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		root.AssemblyLinearVelocity = Vector3.new(velocity.X, power, velocity.Z)
	end)
end

return Trampoline
