--!strict
-- Espectador: quem já chegou (ou está no lobby) assiste a um corredor que ainda corre.
-- Botão "Assistir" no centro de baixo; ao assistir, a câmera segue o Humanoid do alvo e uma barra
-- "◀  Assistindo: Zé (CP 3/5)  ▶  [Voltar]" troca de alvo. Volta sozinho ao próprio personagem
-- quando não há mais alvos ou a fase deixa de ser Racing. A escolha do alvo é Logic/Spectate.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local SpectateLogic = require(Shared:WaitForChild("Logic"):WaitForChild("Spectate") :: ModuleScript)
local Theme = require(script.Parent.Theme)

local SpectateUi = {}

local SCAN_INTERVAL = 0.25 -- varrer os jogadores 4x por segundo basta
local BOTTOM = -12 -- distância da borda de baixo; a barra é estreita para não cobrir o direcional

type Target = { player: Player, humanoid: Humanoid }

function SpectateUi.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local R = State.RoundAttr
	local P = State.PlayerAttr
	local Phase = State.Phase
	local localPlayer = ctx.player

	local openButton = Theme.button(gui, "SpectateButton", "Assistir", Theme.PANEL_COLOR)
	openButton.BackgroundTransparency = Theme.PANEL_TRANSPARENCY
	openButton.AnchorPoint = Vector2.new(0.5, 1)
	openButton.Position = UDim2.new(0.5, 0, 1, BOTTOM)
	openButton.Size = UDim2.new(0.25, 0, 0, 48)
	Theme.limit(openButton, Vector2.new(140, Theme.BUTTON_HEIGHT), Vector2.new(200, 56))
	openButton.Visible = false

	local bar = Theme.panel(gui, "SpectateBar")
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, BOTTOM)
	bar.Size = UDim2.new(0.5, 0, 0, 52)
	bar.Visible = false
	Theme.limit(bar, Vector2.new(300, 52), Vector2.new(520, 52))

	local previousButton = Theme.button(bar, "Previous", "◀", Theme.PANEL_COLOR)
	previousButton.AnchorPoint = Vector2.new(0, 0.5)
	previousButton.Position = UDim2.new(0, 4, 0.5, 0)
	previousButton.Size = UDim2.new(0, 44, 0, Theme.BUTTON_HEIGHT)

	local nextButton = Theme.button(bar, "Next", "▶", Theme.PANEL_COLOR)
	nextButton.AnchorPoint = Vector2.new(1, 0.5)
	nextButton.Position = UDim2.new(1, -4 - 84, 0.5, 0)
	nextButton.Size = UDim2.new(0, 44, 0, Theme.BUTTON_HEIGHT)

	local backButton = Theme.button(bar, "Back", "Voltar", Theme.DANGER)
	backButton.AnchorPoint = Vector2.new(1, 0.5)
	backButton.Position = UDim2.new(1, -4, 0.5, 0)
	backButton.Size = UDim2.new(0, 80, 0, Theme.BUTTON_HEIGHT)

	local nameLabel = Theme.label(bar, "Name", 18)
	nameLabel.Position = UDim2.new(0, 4 + 44 + 4, 0, 0)
	nameLabel.Size = UDim2.new(1, -(4 + 44 + 4) - (4 + 84 + 44 + 4), 1, 0)

	local watching: number? = nil
	local targets: { [number]: Target } = {}
	local order: { number } = {}
	local lastScan = -math.huge

	local function camera(): Camera?
		return workspace.CurrentCamera
	end

	local function ownHumanoid(): Humanoid?
		local character = localPlayer.Character
		return if character then character:FindFirstChildOfClass("Humanoid") else nil
	end

	-- Devolve a câmera ao próprio personagem. Sempre CameraType = Custom, mesmo sem humanoide
	-- (personagem ainda renascendo): o Roblox reata a câmera quando ele aparece.
	local function stop()
		watching = nil
		local cam = camera()
		if cam then
			cam.CameraType = Enum.CameraType.Custom
			local own = ownHumanoid()
			if own then
				cam.CameraSubject = own
			end
		end
	end

	-- Corredores que ainda correm e têm humanoide vivo, ordenados por userId.
	local function scan()
		targets = {}
		order = {}
		for _, other in Players:GetPlayers() do
			if other ~= localPlayer and other:GetAttribute(P.InRace) == true and other:GetAttribute(P.Finished) ~= true then
				local character = other.Character
				local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
				if humanoid and humanoid.Health > 0 then
					targets[other.UserId] = { player = other, humanoid = humanoid }
					table.insert(order, other.UserId)
				end
			end
		end
		table.sort(order)
	end

	local function follow(userId: number?)
		watching = userId
		if userId == nil then
			stop()
			return
		end
		local target = targets[userId]
		local cam = camera()
		if target and cam then
			cam.CameraType = Enum.CameraType.Custom
			cam.CameraSubject = target.humanoid
		end
	end

	openButton.Activated:Connect(function()
		scan()
		follow(SpectateLogic.step(order, nil, 1))
	end)
	nextButton.Activated:Connect(function()
		scan()
		follow(SpectateLogic.step(order, watching, 1))
	end)
	previousButton.Activated:Connect(function()
		scan()
		follow(SpectateLogic.step(order, watching, -1))
	end)
	backButton.Activated:Connect(stop)

	-- Se o próprio personagem renasce enquanto assiste, a câmera volta para ele.
	localPlayer.CharacterAdded:Connect(function()
		if watching ~= nil then
			stop()
		end
	end)

	return {
		update = function(now: number)
			local phase = ctx.phase()
			local inRace = ctx.meBool(P.InRace, false)
			local finished = ctx.meBool(P.Finished, false)
			-- Pode assistir: quem chegou, e quem está fora da corrida (lobby).
			local eligible = phase == Phase.Racing and (not inRace or finished)

			if now - lastScan >= SCAN_INTERVAL or now < lastScan then
				lastScan = now
				if eligible or watching ~= nil then
					scan()
				else
					targets, order = {}, {}
				end
			end

			if watching ~= nil then
				if not eligible or #order == 0 then
					stop()
				else
					local current = watching
					if current == nil or targets[current] == nil then
						-- O alvo chegou ou saiu: passa para o mais próximo seguinte.
						follow(SpectateLogic.step(order, current, 1))
					end
					local id = watching
					local target = if id then targets[id] else nil
					local cam = camera()
					-- O alvo pode ter renascido (humanoide novo): reata a câmera.
					if target and cam and cam.CameraSubject ~= target.humanoid then
						cam.CameraSubject = target.humanoid
					end
				end
			end

			local id = watching
			local target = if id then targets[id] else nil
			if target then
				local checkpoint = target.player:GetAttribute(P.Checkpoint)
				local total = ctx.roundNumber(R.CheckpointCount, 0)
				local text = "Assistindo: " .. target.player.DisplayName
				if type(checkpoint) == "number" then
					text ..= string.format(" (CP %d/%d)", checkpoint, total)
				end
				Theme.setText(nameLabel, text)
			end
			Theme.setVisible(bar, watching ~= nil and target ~= nil)
			Theme.setVisible(openButton, eligible and watching == nil and #order > 0)
		end,
	}
end

return SpectateUi
