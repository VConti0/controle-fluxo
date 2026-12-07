--!strict
-- Varredor: barra (Arm) girando em torno do eixo vertical do Hub, movida por um motor de hinge.
-- O varredor nunca derruba ninguém: empurra, e quem cair na água/lava é tratado pela Equipe 2.

local Physics = require(script.Parent.Parent.Physics)

local DENSITY = 3

local Sweeper = {}

function Sweeper.start(ctx: Physics.Ctx)
	local hub = ctx.root:FindFirstChild("Hub") :: BasePart
	local arm = ctx.root:FindFirstChild("Arm") :: BasePart
	local speed = ctx.params.Speed :: number -- graus/s; o sinal é o sentido

	-- O Hub fica ancorado (serve de base); só o Arm é solto. Eixo vertical pelo centro do Hub.
	Physics.noCollide(ctx, hub, arm)
	Physics.hinge(ctx, hub, arm, hub.Position, Physics.verticalAxis(hub), {
		motorDegreesPerSecond = speed,
	})
	Physics.release(ctx, arm, DENSITY)
end

return Sweeper
