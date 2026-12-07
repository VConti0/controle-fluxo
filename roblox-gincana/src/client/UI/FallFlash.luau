--!strict
-- Efeito de queda: a tela pisca em branco por 0,3 s e um aviso diz para onde o jogador volta.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes") :: ModuleScript)
local Theme = require(script.Parent.Theme)

local FallFlash = {}

local FLASH_SECONDS = 0.3
local TEXT_SECONDS = 1
-- A queda pode avisar por dois caminhos (Respawn.onLocalFall e o remote Respawned); o efeito
-- toca uma vez só.
local DEBOUNCE_SECONDS = 0.5

function FallFlash.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local P = State.PlayerAttr

	local flash = Instance.new("Frame")
	flash.Name = "FallFlash"
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Size = UDim2.new(1, 0, 1, 0)
	flash.ZIndex = 50
	flash.Visible = false
	flash.Parent = gui

	local label = Theme.label(gui, "FallText", 32)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.new(0.5, 0, 0.3, 0)
	label.Size = UDim2.new(0.6, 0, 0, 48)
	label.TextStrokeTransparency = 0.3
	label.ZIndex = 51
	label.Visible = false
	Theme.limit(label, Vector2.new(240, 40), Vector2.new(640, 60))

	local startedAt = -math.huge

	local function trigger(_reason: string)
		local clock = os.clock()
		if clock - startedAt < DEBOUNCE_SECONDS then
			return
		end
		startedAt = clock
		local index = ctx.meNumber(P.RespawnIndex, 0)
		local text = "Voltando à largada"
		if ctx.meBool(P.Finished, false) then
			text = "Voltando à chegada"
		elseif index >= 1 then
			text = string.format("Voltando ao checkpoint %d", index)
		end
		Theme.setText(label, text)
	end

	-- O módulo Respawn e o remote podem ainda não existir quando a tela sobe.
	task.spawn(function()
		local ok, err = pcall(function()
			local respawn = require(Shared:WaitForChild("Respawn") :: ModuleScript) :: any
			respawn.onLocalFall(trigger)
		end)
		if not ok then
			warn("[Gincana] efeito de queda sem Respawn.onLocalFall: " .. tostring(err))
		end
	end)
	task.spawn(function()
		local ok, err = pcall(function()
			local remote = Remotes.get(State.Remote.Respawned) :: RemoteEvent
			remote.OnClientEvent:Connect(trigger)
		end)
		if not ok then
			warn("[Gincana] efeito de queda sem remote Respawned: " .. tostring(err))
		end
	end)

	return {
		update = function(_now: number)
			local elapsed = os.clock() - startedAt
			if elapsed < FLASH_SECONDS then
				-- Começa quase opaco e some linearmente.
				flash.BackgroundTransparency = 0.15 + 0.85 * (elapsed / FLASH_SECONDS)
				Theme.setVisible(flash, true)
			else
				Theme.setVisible(flash, false)
			end
			Theme.setVisible(label, elapsed < TEXT_SECONDS)
		end,
	}
end

return FallFlash
