--!strict
-- Laser: faixa luminosa que pisca (Blink) ou varre (Sweep) pelo relógio da rodada. O perigo é
-- detectado no cliente, só para o próprio personagem, com a pose que acabou de ser desenhada.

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

-- Meia-largura do corpo: o teste usa só a linha central do personagem.
local HIT_MARGIN = 0.8

local Laser = {}

function Laser.start(ctx: Ctx)
	local beam = ctx.root:FindFirstChild("Beam") :: BasePart
	local params = ctx.params
	local sweeping = params.Mode == "Sweep"
	local period = params.Period :: number
	local onFraction = params.OnFraction :: number
	local phase = params.Phase :: number
	-- Offset é local ao Beam (§2: direções locais são no espaço da peça).
	local offset = params.Offset :: Vector3?

	local originalCFrame = beam.CFrame
	local originalTransparency = beam.Transparency
	local sweepWorld = if sweeping and offset then originalCFrame:VectorToWorldSpace(offset) else nil
	local visible = true

	local function setVisible(value: boolean)
		if value ~= visible then
			visible = value
			beam.Transparency = if value then originalTransparency else 1
		end
	end

	ctx.onStep(function()
		local t = ctx.elapsed()
		if t == nil then
			-- Sem RoundStart: pose de repouso e sem perigo.
			if sweepWorld then
				beam.CFrame = originalCFrame
			end
			setVisible(true)
			return
		end
		local u = Motion.cycle(t, period, phase)

		local on = true
		if sweepWorld then
			beam.CFrame = originalCFrame + sweepWorld * Motion.sweep(u)
		else
			on = Motion.laserOn(u, onFraction)
		end
		setVisible(on)

		if on then
			local _, root = LocalCharacter.get()
			if root and Hit.characterInBox(beam.CFrame, beam.Size, root.Position, HIT_MARGIN) then
				LocalCharacter.fall("Laser")
			end
		end
	end)

	ctx.own(function()
		beam.CFrame = originalCFrame
		beam.Transparency = originalTransparency
	end)
end

return Laser
