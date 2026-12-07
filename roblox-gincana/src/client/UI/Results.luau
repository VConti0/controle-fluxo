--!strict
-- Painel de resultado da rodada, para todos (corredores e quem ficou de fora).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes") :: ModuleScript)
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format") :: ModuleScript)
local Theme = require(script.Parent.Theme)

local Results = {}

-- Tipos redeclarados (tipagem estrutural) para não depender do arquivo do servidor.
type ResultRow = {
	place: number,
	userIds: { number },
	names: { string },
	time: number,
	checkpoint: number,
	points: number,
}
type ResultsPayload = {
	roundId: number,
	mapName: string,
	mapDisplayName: string,
	variantName: string,
	checkpointCount: number,
	rows: { ResultRow },
}

local ROW_HEIGHT = 32
local ROW_STEP = ROW_HEIGHT + 2 -- altura + Padding do UIListLayout

local COLUMNS: { Theme.Column } = {
	{ position = UDim2.new(0, 6, 0, 0), size = UDim2.new(0, 44, 1, 0), align = Enum.TextXAlignment.Left },
	{ position = UDim2.new(0, 54, 0, 0), size = UDim2.new(1, -54 - 200, 1, 0), align = Enum.TextXAlignment.Left },
	{ position = UDim2.new(1, -196, 0, 0), size = UDim2.new(0, 150, 1, 0), align = Enum.TextXAlignment.Right },
	{ position = UDim2.new(1, -44, 0, 0), size = UDim2.new(0, 40, 1, 0), align = Enum.TextXAlignment.Right },
}

local function isPayload(value: any): boolean
	return type(value) == "table" and type((value :: any).rows) == "table"
end

function Results.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local Phase = State.Phase
	local myId = ctx.player.UserId

	local panel = Theme.panel(gui, "ResultsPanel")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.new(0.9, 0, 0.7, 0)
	panel.ZIndex = 10
	panel.Visible = false
	Theme.limit(panel, Vector2.new(280, 200), Vector2.new(520, 10000))

	local title = Theme.label(panel, "Title", 24)
	title.Position = UDim2.new(0, 8, 0, 6)
	title.Size = UDim2.new(1, -16, 0, 36)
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

	local payload: ResultsPayload? = nil
	local dismissed = false
	local rendered: ResultsPayload? = nil
	local pendingScrollY: number? = nil

	closeButton.Activated:Connect(function()
		dismissed = true
	end)

	local function clearRows()
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function render(data: ResultsPayload)
		clearRows()
		local mapName = if type(data.mapDisplayName) == "string" then data.mapDisplayName else ""
		local variantName = if type(data.variantName) == "string" then data.variantName else ""
		local heading = "Resultado"
		if mapName ~= "" then
			heading ..= " — " .. mapName
		end
		if variantName ~= "" then
			heading ..= " · " .. variantName
		end
		Theme.setText(title, heading)

		local ownIndex: number? = nil
		for index, row in data.rows do
			local mine = false
			for _, userId in row.userIds do
				if userId == myId then
					mine = true
				end
			end
			-- "Você" no lugar do próprio nome; o parceiro de dupla mantém o nome.
			local names: { string } = {}
			for nameIndex, name in row.names do
				names[nameIndex] = if row.userIds[nameIndex] == myId then "Você" else name
			end

			local frame, cells = Theme.row(list, ROW_HEIGHT, COLUMNS)
			frame.LayoutOrder = index
			frame.ZIndex = 11
			for _, cell in cells do
				cell.ZIndex = 12
			end
			cells[1].Text = if row.place >= 1 then Format.ordinal(row.place) else "–"
			cells[2].Text = Format.names(names)
			if row.time >= 0 then
				cells[3].Text = Format.time(row.time)
			else
				cells[3].Text = string.format("não chegou · CP %d/%d", row.checkpoint, data.checkpointCount)
			end
			cells[4].Text = if row.points > 0 then string.format("+%d", row.points) else ""
			if mine then
				ownIndex = index
				for _, cell in cells do
					cell.TextColor3 = Theme.GOLD
				end
			end
		end

		if #data.rows == 0 then
			local empty = Theme.label(list, "Empty", 20)
			empty.Size = UDim2.new(1, 0, 0, 40)
			empty.Text = "Ninguém correu nesta rodada."
			empty.ZIndex = 12
		end

		-- O canvas só tem tamanho depois do layout; a rolagem acontece num quadro seguinte.
		list.CanvasPosition = Vector2.new(0, 0)
		pendingScrollY = if ownIndex then math.max(0, (ownIndex - 1) * ROW_STEP - ROW_STEP * 2) else nil
	end

	-- RaceResults pode chegar antes de o cliente ligar; a conexão fica fora do fluxo principal.
	task.spawn(function()
		local ok, err = pcall(function()
			local remote = Remotes.get(State.Remote.RaceResults) :: RemoteEvent
			remote.OnClientEvent:Connect(function(received: any)
				if isPayload(received) then
					payload = received :: ResultsPayload
					dismissed = false
				else
					warn("[Gincana] resultado recebido em formato inesperado")
				end
			end)
		end)
		if not ok then
			warn("[Gincana] resultado sem remote RaceResults: " .. tostring(err))
		end
	end)

	return {
		update = function(_now: number)
			local phase = ctx.phase()
			-- O resultado antigo morre quando a próxima rodada começa a se montar. Não olha o
			-- RoundId: o aviso pode chegar um instante antes de a fase virar Results.
			if phase == Phase.Intermission or phase == Phase.Waiting or phase == Phase.Loading or phase == Phase.Countdown then
				payload = nil
			end

			local current = payload
			local open = current ~= nil and not dismissed and phase == Phase.Results
			ctx.flags.resultsOpen = open
			Theme.setVisible(panel, open)
			if not open or current == nil then
				return
			end

			if rendered ~= current then
				rendered = current
				local ok, err = pcall(render, current)
				if not ok then
					warn("[Gincana] falha ao montar o resultado: " .. tostring(err))
				end
			end

			local scrollY = pendingScrollY
			if scrollY ~= nil and list.AbsoluteCanvasSize.Y > 0 then
				pendingScrollY = nil
				list.CanvasPosition = Vector2.new(0, scrollY)
			end
		end,
	}
end

return Results
