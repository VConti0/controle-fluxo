--!strict
-- Placar de quem correu na sessão (atributo Raced), lido dos leaderstats do servidor.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Theme = require(script.Parent.Theme)

local Scoreboard = {}

local ROW_HEIGHT = 32
local REFRESH_SECONDS = 0.5

local COLUMNS: { Theme.Column } = {
	{ position = UDim2.new(0, 6, 0, 0), size = UDim2.new(0, 36, 1, 0), align = Enum.TextXAlignment.Left },
	{ position = UDim2.new(0, 44, 0, 0), size = UDim2.new(1, -44 - 130, 1, 0), align = Enum.TextXAlignment.Left },
	{ position = UDim2.new(1, -126, 0, 0), size = UDim2.new(0, 60, 1, 0), align = Enum.TextXAlignment.Right },
	{ position = UDim2.new(1, -62, 0, 0), size = UDim2.new(0, 56, 1, 0), align = Enum.TextXAlignment.Right },
}

type Entry = { player: Player, name: string, points: number, wins: number }

local function readStat(player: Player, statName: string): number
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		local value = stats:FindFirstChild(statName)
		if value and value:IsA("IntValue") then
			return value.Value
		end
	end
	return 0
end

-- Pontos decrescente, vitórias decrescente, nome crescente (mesma ordem do servidor).
local function sortEntries(entries: { Entry })
	table.sort(entries, function(a: Entry, b: Entry): boolean
		if a.points ~= b.points then
			return a.points > b.points
		end
		if a.wins ~= b.wins then
			return a.wins > b.wins
		end
		return string.lower(a.name) < string.lower(b.name)
	end)
end

function Scoreboard.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local P = State.PlayerAttr
	local Phase = State.Phase

	local openButton = Theme.button(gui, "ScoreboardButton", "Placar", Theme.PANEL_COLOR)
	openButton.BackgroundTransparency = Theme.PANEL_TRANSPARENCY
	-- Meio da borda direita: o canto inferior direito é do pulo no celular e a lista de
	-- jogadores do Roblox ocupa o superior direito no computador.
	openButton.AnchorPoint = Vector2.new(1, 0.5)
	openButton.Position = UDim2.new(1, -12, 0.5, 0)
	openButton.Size = UDim2.new(0.14, 0, 0, 48)
	Theme.limit(openButton, Vector2.new(96, Theme.BUTTON_HEIGHT), Vector2.new(160, 56))
	openButton.Visible = false

	local panel = Theme.panel(gui, "ScoreboardPanel")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.new(0.8, 0, 0.7, 0)
	panel.ZIndex = 10
	panel.Visible = false
	Theme.limit(panel, Vector2.new(280, 200), Vector2.new(460, 10000))

	local title = Theme.label(panel, "Title", 24)
	title.Position = UDim2.new(0, 8, 0, 6)
	title.Size = UDim2.new(1, -16, 0, 36)
	title.Text = "Placar da gincana"
	title.ZIndex = 11

	local list = Theme.scrollList(panel, "List")
	list.Position = UDim2.new(0, 8, 0, 48)
	list.Size = UDim2.new(1, -16, 1, -48 - 60)
	list.ZIndex = 11

	local closeButton = Theme.button(panel, "Close", "Fechar", Theme.DANGER)
	closeButton.AnchorPoint = Vector2.new(0.5, 1)
	closeButton.Position = UDim2.new(0.5, 0, 1, -8)
	closeButton.Size = UDim2.new(0, 160, 0, Theme.BUTTON_HEIGHT)
	closeButton.ZIndex = 12

	local isOpen = false
	local lastRefresh = -math.huge
	-- Linhas reaproveitadas: o placar atualiza várias vezes por segundo e não recria 50 objetos.
	local pool: { { frame: Frame, cells: { TextLabel } } } = {}
	local emptyLabel = Theme.label(list, "Empty", 20)
	emptyLabel.Size = UDim2.new(1, 0, 0, 40)
	emptyLabel.Text = "Ninguém correu ainda."
	emptyLabel.ZIndex = 12
	emptyLabel.Visible = false

	openButton.Activated:Connect(function()
		isOpen = not isOpen
	end)
	closeButton.Activated:Connect(function()
		isOpen = false
	end)

	local function refresh()
		local entries: { Entry } = {}
		for _, player in Players:GetPlayers() do
			if player:GetAttribute(P.Raced) == true then
				table.insert(entries, {
					player = player,
					name = player.DisplayName,
					points = readStat(player, "Gincana"),
					wins = readStat(player, "Vitórias"),
				})
			end
		end
		sortEntries(entries)

		for index, entry in entries do
			local slot = pool[index]
			if not slot then
				local frame, cells = Theme.row(list, ROW_HEIGHT, COLUMNS)
				frame.ZIndex = 11
				for _, cell in cells do
					cell.ZIndex = 12
				end
				slot = { frame = frame, cells = cells }
				pool[index] = slot
			end
			slot.frame.LayoutOrder = index
			slot.frame.Visible = true
			slot.cells[1].Text = tostring(index)
			slot.cells[2].Text = entry.name
			slot.cells[3].Text = string.format("%d pts", entry.points)
			slot.cells[4].Text = string.format("%d vit", entry.wins)
			local color = if entry.player == ctx.player then Theme.GOLD else Theme.TEXT
			for _, cell in slot.cells do
				cell.TextColor3 = color
			end
		end
		for index = #entries + 1, #pool do
			pool[index].frame.Visible = false
		end
		emptyLabel.Visible = #entries == 0
	end

	return {
		update = function(now: number)
			local phase = ctx.phase()
			local inRace = ctx.meBool(P.InRace, false)
			local midRound = phase == Phase.Loading or phase == Phase.Countdown or phase == Phase.Racing
			-- Atrapalha quem corre e se sobrepõe ao resultado: nesses momentos fica fora.
			local available = not ctx.flags.resultsOpen and not (inRace and midRound)
			if not available then
				isOpen = false
			end
			Theme.setVisible(openButton, available)
			ctx.flags.scoreboardOpen = isOpen
			Theme.setVisible(panel, isOpen)
			if isOpen and now - lastRefresh >= REFRESH_SECONDS then
				lastRefresh = now
				refresh()
			elseif not isOpen then
				lastRefresh = -math.huge
			end
		end,
	}
end

return Scoreboard
