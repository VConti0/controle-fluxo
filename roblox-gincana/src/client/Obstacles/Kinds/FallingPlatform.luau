--!strict
-- Lado cliente da tábua que cai: o servidor decide QUANDO (atributo TriggeredAt na raiz); aqui só se
-- desenha o tremor e a queda, e se desliga a colisão local no início da queda para não haver "pé no ar".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Motion = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles"):WaitForChild("Motion"))

type Ctx = {
	root: Model,
	params: { [string]: any },
	elapsed: () -> number?,
	onStep: (fn: (dt: number) -> ()) -> (),
	own: (thing: Instance | RBXScriptConnection | () -> ()) -> (),
}

local SHAKE_AMPLITUDE = 0.15 -- studs, em X e Z
local SHAKE_HZ = 20
local FALL_DISTANCE = 6 -- studs
local FALL_SECONDS = 1

local FallingPlatform = {}

function FallingPlatform.start(ctx: Ctx)
	local root = ctx.root
	local tile = root:FindFirstChild("Tile") :: BasePart
	local delaySeconds = ctx.params.Delay :: number
	local respawn = ctx.params.Respawn :: number

	local originalCFrame = tile.CFrame
	local originalTransparency = tile.Transparency
	-- Em repouso a tábua é sólida. Não lê a propriedade: quem entra no meio de uma queda a veria
	-- desligada pelo servidor e nunca mais a restauraria.
	local originalCollide = true

	-- "Idle", "Shaking", "Fallen" (ainda animando) ou "Gone" (queda terminada): só escreve ao mudar.
	local lastKey = "Idle"

	ctx.onStep(function()
		local triggeredAt = root:GetAttribute("TriggeredAt")
		local since = if typeof(triggeredAt) == "number" then workspace:GetServerTimeNow() - triggeredAt else nil
		local state = Motion.fallingState(since, delaySeconds, respawn)

		if state == "Idle" then
			if lastKey ~= "Idle" then
				lastKey = "Idle"
				tile.CFrame = originalCFrame
				tile.Transparency = originalTransparency
				tile.CanCollide = originalCollide
			end
		elseif state == "Shaking" then
			lastKey = "Shaking"
			local angle = 2 * math.pi * SHAKE_HZ * workspace:GetServerTimeNow()
			tile.CFrame = originalCFrame
				+ Vector3.new(math.sin(angle) * SHAKE_AMPLITUDE, 0, math.cos(angle * 0.7) * SHAKE_AMPLITUDE)
		else
			-- Fallen. A colisão local já some no primeiro quadro; o servidor a desliga logo depois
			-- e, se a réplica dele chegar antes do nosso fim, não pode religá-la aqui.
			if tile.CanCollide then
				tile.CanCollide = false
			end
			if lastKey ~= "Gone" then
				local progress = math.clamp(((since :: number) - delaySeconds) / FALL_SECONDS, 0, 1)
				tile.CFrame = originalCFrame - Vector3.new(0, FALL_DISTANCE * progress, 0)
				tile.Transparency = originalTransparency + (1 - originalTransparency) * progress
				lastKey = if progress >= 1 then "Gone" else "Fallen"
			end
		end
	end)

	ctx.own(function()
		tile.CFrame = originalCFrame
		tile.Transparency = originalTransparency
		tile.CanCollide = originalCollide
	end)
end

return FallingPlatform
