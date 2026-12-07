--!strict
-- Tábua que cai: o primeiro personagem (em corrida) que a toca dispara um único relógio para todos.
-- O servidor só grava `TriggeredAt` na raiz e liga/desliga a colisão; o tremor e a queda visual são
-- desenhados no cliente (client/Obstacles/Kinds/FallingPlatform).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Motion = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles"):WaitForChild("Motion"))
local Physics = require(script.Parent.Parent.Physics)

local FallingPlatform = {}

function FallingPlatform.start(ctx: Physics.Ctx)
	local tile = ctx.root:FindFirstChild("Tile") :: BasePart
	local root = ctx.root
	local delaySeconds = ctx.params.Delay :: number
	local respawn = ctx.params.Respawn :: number

	-- Começa limpo: um mapa reaproveitado não pode herdar um disparo antigo.
	root:SetAttribute("TriggeredAt", nil)
	tile.CanCollide = true

	ctx.own(tile.Touched:Connect(function(other: BasePart)
		if root:GetAttribute("TriggeredAt") ~= nil then
			return
		end
		local character = other:FindFirstAncestorOfClass("Model")
		local player = if character then Players:GetPlayerFromCharacter(character) else nil
		-- Quem não corre (lobby, espectador) não derruba tábuas.
		if player == nil or player:GetAttribute("InRace") ~= true then
			return
		end
		root:SetAttribute("TriggeredAt", workspace:GetServerTimeNow())
	end))

	ctx.onStep(function()
		local triggeredAt = root:GetAttribute("TriggeredAt")
		if typeof(triggeredAt) ~= "number" then
			return
		end
		local state = Motion.fallingState(workspace:GetServerTimeNow() - triggeredAt, delaySeconds, respawn)
		if state == "Fallen" then
			if tile.CanCollide then
				tile.CanCollide = false
			end
		elseif state == "Idle" then
			tile.CanCollide = true
			root:SetAttribute("TriggeredAt", nil)
		end
	end)

	ctx.own(function()
		root:SetAttribute("TriggeredAt", nil)
		tile.CanCollide = true
	end)
end

return FallingPlatform
