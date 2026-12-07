--!strict
-- Tronco rolante: cilindro com o eixo no X local (atravessa a pista) girado por um motor de dobradiça
-- ancorado a uma base invisível. O jogador anda em cima e é levado pela velocidade da superfície.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Obstacles = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles")
local Physics = require(script.Parent.Parent.Physics)

local DENSITY = 5

local RollingLog = {}

function RollingLog.start(ctx: Physics.Ctx)
	local log = ctx.root:FindFirstChild("Log") :: BasePart
	local speed = ctx.params.Speed :: number -- graus/s; positivo = topo anda para -Z

	-- O eixo de um Cylinder do Roblox é o X local da peça. Girando em torno de +X, a velocidade
	-- angular positiva leva o topo para +Z (X cross Y = Z); por isso o sinal é invertido, para que
	-- Speed positivo faça o topo andar para -Z, contra o avanço dos jogadores.
	local axisW = log.CFrame.RightVector
	local anchor = Physics.anchorFor(ctx, log)
	Physics.hinge(ctx, anchor, log, log.Position, axisW, { motorDegreesPerSecond = -speed })
	Physics.release(ctx, log, DENSITY)
end

return RollingLog
