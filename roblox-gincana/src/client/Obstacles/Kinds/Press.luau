--!strict
-- Prensa (bate-estaca): a cabeça desce e sobe pelo relógio da rodada, movida só no cliente. A morte é
-- detectada aqui, só para o próprio personagem, com a mesma pose que acabou de ser desenhada.
-- Não usa `Touched` (pouco confiável com peça ancorada movida por CFrame).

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

local Press = {}

function Press.start(ctx: Ctx)
	local head = ctx.root:FindFirstChild("Head") :: BasePart
	local drop = ctx.params.Drop :: number
	local period = ctx.params.Period :: number
	local phase = ctx.params.Phase :: number

	-- No arquivo do mapa a cabeça está na posição ALTA.
	local originalCFrame = head.CFrame
	local lastOffset = 0

	ctx.onStep(function()
		local t = ctx.elapsed()
		if t == nil then
			-- Ainda sem RoundStart: pose de repouso e sem perigo.
			if lastOffset ~= 0 then
				lastOffset = 0
				head.CFrame = originalCFrame
			end
			return
		end

		local u = Motion.cycle(t, period, phase)
		local offset = drop * Motion.pressDrop(u)
		if offset ~= lastOffset then
			lastOffset = offset
			head.CFrame = originalCFrame + Vector3.new(0, -offset, 0)
		end

		if Motion.pressDanger(u) then
			local _, root = LocalCharacter.get()
			if root and Hit.pressCrushes(head.CFrame, head.Size, root.Position) then
				LocalCharacter.fall("Press")
			end
		end
	end)

	ctx.own(function()
		head.CFrame = originalCFrame
	end)
end

return Press
