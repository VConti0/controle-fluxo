--!strict
-- Pêndulo: Arm preso ao Pivot por uma dobradiça em servo (balança atravessando a pista), com o Bob
-- soldado ao Arm. O alvo alterna entre +Angle e -Angle pelo relógio da rodada.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Obstacles = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles")
local Motion = require(Obstacles:WaitForChild("Motion"))
local Physics = require(script.Parent.Parent.Physics)

local ARM_DENSITY = 3
local BOB_DENSITY = 8

local Pendulum = {}

function Pendulum.start(ctx: Physics.Ctx)
	local pivot = ctx.root:FindFirstChild("Pivot") :: BasePart
	local arm = ctx.root:FindFirstChild("Arm") :: BasePart
	local bob = ctx.root:FindFirstChild("Bob") :: BasePart
	local angle = ctx.params.Angle :: number -- graus
	local period = ctx.params.Period :: number
	local phase = ctx.params.Phase :: number

	Physics.noCollide(ctx, pivot, arm)
	-- Eixo = LookVector do Pivot: o pêndulo balança em X, atravessando a pista (que corre em Z).
	local hinge = Physics.hinge(ctx, pivot, arm, pivot.Position, pivot.CFrame.LookVector, {
		servo = true,
		targetDegrees = 0,
		-- AngularSpeed é em rad/s (TargetAngle é em graus).
		servoRadiansPerSecond = Motion.pendulumAngularSpeed(angle, period),
	})
	Physics.weld(ctx, arm, bob)
	Physics.release(ctx, arm, ARM_DENSITY)
	Physics.release(ctx, bob, BOB_DENSITY)

	-- Só escreve quando o lado do balanço muda (2 vezes por ciclo).
	local lastSign = 0
	ctx.onStep(function()
		local t = ctx.elapsed()
		if t == nil then
			return
		end
		local sign = Motion.swingSign(t, period, phase)
		if sign ~= lastSign then
			lastSign = sign
			hinge.TargetAngle = angle * sign
		end
	end)
end

return Pendulum
