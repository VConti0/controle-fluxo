--!strict
-- Plataforma que vai e volta: servo prismático ancorado a uma base invisível. O alvo alterna entre 0 e
-- |Offset| segundo o relógio da rodada, então todos os jogadores veem o mesmo barco no mesmo lugar.

local Motion = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Obstacles"):WaitForChild("Motion"))
local Physics = require(script.Parent.Parent.Physics)

local DENSITY = 5
-- O servo chega ~10% antes da troca, deixando uma pequena pausa nas pontas.
local ARRIVAL_MARGIN = 0.9

local MovingPlatform = {}

function MovingPlatform.start(ctx: Physics.Ctx)
	local platform = ctx.root:FindFirstChild("Platform") :: BasePart
	local params = ctx.params
	local offset = params.Offset :: Vector3
	local length = offset.Magnitude
	local speed = params.Speed :: number
	local wait = params.Wait :: number
	local phase = params.Phase :: number
	local travel = length / speed

	-- Offset é local à Platform (§2); o eixo do prismático é em coordenadas do mundo. Calculado antes de
	-- soltar a peça, a partir do CFrame atual (o mapa já foi movido com PivotTo).
	local directionW = platform.CFrame:VectorToWorldSpace(offset.Unit)
	local anchor = Physics.anchorFor(ctx, platform)
	local prismatic = Physics.prismatic(ctx, anchor, platform, directionW, length, speed / ARRIVAL_MARGIN)
	Physics.release(ctx, platform, DENSITY)

	-- Só escreve na constraint quando o alvo muda (2 vezes por ciclo), nunca a cada quadro.
	local atEnd: boolean? = nil
	ctx.onStep(function()
		local t = ctx.elapsed()
		if t == nil then
			return
		end
		local wanted = Motion.shuttleAtEnd(t, travel, wait, phase)
		if wanted ~= atEnd then
			atEnd = wanted
			prismatic.TargetPosition = if wanted then length else 0
		end
	end)
end

return MovingPlatform
