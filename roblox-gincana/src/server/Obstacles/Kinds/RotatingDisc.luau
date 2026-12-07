--!strict
-- Disco giratório: cilindro com o eixo vertical, girado por um motor de dobradiça. O jogador anda em
-- cima e é levado (e empurrado para fora pela borda) pela física.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Obstacles = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles")
local Physics = require(script.Parent.Parent.Physics)

local DENSITY = 5

local RotatingDisc = {}

function RotatingDisc.start(ctx: Physics.Ctx)
	local disc = ctx.root:FindFirstChild("Disc") :: BasePart
	local speed = ctx.params.Speed :: number -- graus/s; positivo = anti-horário visto de cima

	-- verticalAxis escolhe o eixo local mais vertical: num Cylinder "deitado" para ter o eixo vertical
	-- é o X local, e isso funciona qualquer que seja a rotação gravada no mapa.
	local anchor = Physics.anchorFor(ctx, disc)
	Physics.hinge(ctx, anchor, disc, disc.Position, Physics.verticalAxis(disc), { motorDegreesPerSecond = speed })
	Physics.release(ctx, disc, DENSITY)
end

return RotatingDisc
