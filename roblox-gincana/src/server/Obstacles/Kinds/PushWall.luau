--!strict
-- Parede que empurra: servo prismático que sai e volta. Sempre empurra de lado para fora da pista ou
-- para um vão (decisão do mapa). Ao trocar o alvo troca também a velocidade (saída rápida, volta lenta).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Obstacles = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles")
local Motion = require(Obstacles:WaitForChild("Motion"))
local Physics = require(script.Parent.Parent.Physics)

local DENSITY = 10
-- O servo chega um pouco antes do fim da janela de cada movimento.
local ARRIVAL_MARGIN = 1.05

local PushWall = {}

function PushWall.start(ctx: Physics.Ctx)
	local block = ctx.root:FindFirstChild("Block") :: BasePart
	local params = ctx.params
	local offset = params.Offset :: Vector3 -- local ao Block
	local length = offset.Magnitude
	local outSpeed = params.OutSpeed :: number
	local backSpeed = params.BackSpeed :: number
	local timing: Motion.PushParams = {
		Wait = params.Wait :: number,
		Reach = length,
		OutSpeed = outSpeed,
		HoldOut = params.HoldOut :: number,
		BackSpeed = backSpeed,
		Phase = params.Phase :: number,
	}

	local directionW = block.CFrame:VectorToWorldSpace(offset.Unit)
	local anchor = Physics.anchorFor(ctx, block)
	local prismatic = Physics.prismatic(ctx, anchor, block, directionW, length, backSpeed * ARRIVAL_MARGIN)
	Physics.release(ctx, block, DENSITY)

	local isOut: boolean? = nil
	ctx.onStep(function()
		local t = ctx.elapsed()
		if t == nil then
			return
		end
		local wanted = Motion.pushOut(t, timing)
		if wanted ~= isOut then
			isOut = wanted
			prismatic.Speed = (if wanted then outSpeed else backSpeed) * ARRIVAL_MARGIN
			prismatic.TargetPosition = if wanted then length else 0
		end
	end)
end

return PushWall
