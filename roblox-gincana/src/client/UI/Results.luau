--!strict
-- Painel de resultado da rodada, para todos (corredores e quem ficou de fora).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes") :: ModuleScript)
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format") :: ModuleScript)
local Names = require(script.Parent.Names)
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
	memberTimes: { number }?, -- mesma ordem de userIds; -1 = não chegou (opcional: servidor antigo não manda)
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
local DUO_ROW_HEIGHT = 52 -- linha de dupla: a linha normal mais a sublinha com os dois tempos
local ROW_GAP = 2 -- Padding do UIListLayout
local FOOTER_HEIGHT = 26

local COLUMNS: { Theme.Column } = {
	{ position = UDim2.new(0, 6, 0, 0), size = UDim2.new(0, 44, 1, 0), align = Enum.TextXAlignment.Left },
	{ position = UDim2.new(0, 54, 0, 0), size = UDim2.new(1, -54 - 200, 1, 0), align = Enum.TextXAlignment.Left },
	{ position = UDim2.new(1, -196, 0, 0), size = UDim2.new(0, 150, 1, 0), align = Enum.TextXAlignment.Right },
	{ position = UDim2.new(1, -44, 0, 0), size = UDim2.new(0, 40, 1, 0), align = Enum.TextXAlignment.Right },
}

-- Mesmas colunas, mas só na parte de cima da linha de dupla (a sublinha ocupa o resto).
local DUO_COLUMNS: { Theme.Column } = {}
for index, column in COLUMNS do
	DUO_COLUMNS[index] = {
		position = column.position,
		size = UDim2.new(column.size.X.Scale, column.size.X.Offset, 0, ROW_HEIGHT - 2),
		align = column.align,
	}
end

-- memberTimes só vale se tiver um número por jogador da inscrição.
local function memberTimesOf(row: ResultRow): { number }?
	local times = row.memberTimes
	if type(times) ~= "table" or #row.userIds < 2 or #times ~= #row.userIds then
		return nil
	end
	for _, value in times do
		if type(value) ~= "number" then
			return nil
		end
	end
	return times
end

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

	-- Rodapé do próprio jogador: "Seu tempo: 1:01.10 · novo recorde! (antes 1:02.35)".
	local footer = Theme.label(panel, "Footer", 20)
	footer.AnchorPoint = Vector2.new(0.5, 1)
	footer.Position = UDim2.new(0.5, 0, 1, -56)
	footer.Size = UDim2.new(1, -16, 0, FOOTER_HEIGHT)
	footer.ZIndex = 11
	footer.Visible = false

	local closeButton = Theme.button(panel, "Close", "Fechar", Theme.DANGER)
	closeButton.AnchorPoint = Vector2.new(0.5, 1)
	closeButton.Position = UDim2.new(0.5, 0, 1, -8)
	closeButton.Size = UDim2.new(0, 160, 0, Theme.BUTTON_HEIGHT)
	closeButton.ZIndex = 12

	local payload: ResultsPayload? = nil
	local dismissed = false
	local rendered: ResultsPayload? = nil
	local pendingScrollY: number? = nil
	local ownTime: number? = nil -- o tempo do próprio jogador na rodada exibida; nil = não chegou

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
		local ownY = 0
		local y = 0 -- posição da linha no canvas, para rolar até a do próprio jogador
		ownTime = nil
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

			local memberTimes = memberTimesOf(row)
			local height = if memberTimes then DUO_ROW_HEIGHT else ROW_HEIGHT
			local frame, cells = Theme.row(list, height, if memberTimes then DUO_COLUMNS else COLUMNS)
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
			if memberTimes then
				-- Sublinha menor e apagada: "Ana 0:58.10 · Bia 1:01.02".
				local sub = Instance.new("TextLabel")
				sub.Name = "MemberTimes"
				sub.BackgroundTransparency = 1
				sub.Font = Theme.FONT
				sub.TextSize = Theme.MIN_TEXT
				sub.TextColor3 = Theme.MUTED
				sub.TextXAlignment = Enum.TextXAlignment.Left
				sub.TextTruncate = Enum.TextTruncate.AtEnd
				sub.Position = UDim2.new(0, 54, 0, ROW_HEIGHT - 4)
				sub.Size = UDim2.new(1, -54 - 8, 0, DUO_ROW_HEIGHT - ROW_HEIGHT + 2)
				sub.Text = Format.memberTimes(names, memberTimes)
				sub.ZIndex = 12
				sub.Parent = frame
			end
			if mine then
				ownIndex = index
				ownY = y
				for _, cell in cells do
					cell.TextColor3 = Theme.GOLD
				end
				-- O tempo do próprio jogador: o dele na dupla, ou o da linha.
				local own = row.time
				if memberTimes then
					for memberIndex, userId in row.userIds do
						if userId == myId then
							own = memberTimes[memberIndex]
						end
					end
				end
				ownTime = if own >= 0 then own else nil
			end
			y += height + ROW_GAP
		end

		if #data.rows == 0 then
			local empty = Theme.label(list, "Empty", 20)
			empty.Size = UDim2.new(1, 0, 0, 40)
			empty.Text = "Ninguém correu nesta rodada."
			empty.ZIndex = 12
		end

		-- O canvas só tem tamanho depois do layout; a rolagem acontece num quadro seguinte.
		list.CanvasPosition = Vector2.new(0, 0)
		pendingScrollY = if ownIndex then math.max(0, ownY - 2 * (ROW_HEIGHT + ROW_GAP)) else nil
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

			-- O rodapé é refeito a cada quadro: NewRecord e PersonalBest podem replicar um instante
			-- depois do aviso de resultado. Com DataStatus "off" não há recorde na tela.
			local time = ownTime
			local footerText = ""
			if time ~= nil then
				local dataOff = ctx.meString(Names.Player.DataStatus, "ok") == "off"
				local newRecord = not dataOff and ctx.meBool(Names.Player.NewRecord, false)
				local best = if dataOff then -1 else ctx.meNumber(Names.Player.PersonalBest, -1)
				footerText = Format.ownResult(time, newRecord, ctx.meNumber(Names.Player.PreviousBest, -1), best)
				Theme.setColor(footer, if newRecord then Theme.GOLD else Theme.TEXT)
			end
			Theme.setText(footer, footerText)
			Theme.setVisible(footer, footerText ~= "")
			local listHeight = if footerText ~= "" then -48 - 60 - FOOTER_HEIGHT - 4 else -48 - 60
			if list.Size.Y.Offset ~= listHeight then
				list.Size = UDim2.new(1, -16, 1, listHeight)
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
