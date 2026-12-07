--!strict
-- Duplas: botão "Dupla" (logo abaixo do botão da fila), painel central com a lista de jogadores,
-- cartão de convite recebido (um por vez, some ao expirar) e aviso de 3 s com o texto de DuoUpdate.
-- Tudo escondido enquanto o servidor não oferecer o remote DuoRequest.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format") :: ModuleScript)
local Names = require(script.Parent.Names)
local Theme = require(script.Parent.Theme)

local DuoPanel = {}

local TOP_Y = 62 -- abaixo da barra do topo
local CARD_HEIGHT = 60
local NOTICE_HEIGHT = 28
local NOTICE_SECONDS = 3
local ROW_HEIGHT = 48
local REFRESH_SECONDS = 0.2
local INVITE_FALLBACK_SECONDS = 30 -- DUO_INVITE_SECONDS, só se o servidor não mandar expiresAt
-- O servidor aceita no máximo 4 pedidos por segundo; 0,5 s entre toques fica abaixo disso.
local CLICK_COOLDOWN = 0.5

type Received = { name: string, text: string, expiresAt: number }
type Sent = { userId: number, expiresAt: number }
type Row = {
	frame: Frame,
	name: TextLabel,
	status: TextLabel,
	invite: TextButton,
}

local function playerName(userId: number, fallback: string): string
	local player = Players:GetPlayerByUserId(userId)
	if player then
		return player.DisplayName
	end
	return fallback
end

function DuoPanel.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local P = Names.Player
	local Phase = State.Phase
	local myId = ctx.player.UserId

	-- Estado vindo de DuoUpdate ---------------------------------------------------------------
	local received: { [number]: Received } = {}
	local sent: Sent? = nil
	local noticeText = ""
	local noticeUntil = 0
	local duoRequest: RemoteEvent? = nil
	local lastClick = -math.huge
	local panelOpen = false
	local lastRefresh = -math.huge

	local function fire(payload: { action: string, userId: number? })
		local remote = duoRequest
		local clock = os.clock()
		if remote == nil or clock - lastClick < CLICK_COOLDOWN then
			return
		end
		lastClick = clock
		remote:FireServer(payload)
	end

	-- Botão "Dupla" -------------------------------------------------------------------------------
	local openButton = Theme.button(gui, "DuoButton", "Dupla", Theme.PANEL_COLOR)
	openButton.BackgroundTransparency = Theme.PANEL_TRANSPARENCY
	-- Logo abaixo do botão da fila (meio da borda esquerda, 48 de altura).
	openButton.AnchorPoint = Vector2.new(0, 0)
	openButton.Position = UDim2.new(0, 12, 0.5, 30)
	openButton.Size = UDim2.new(0.2, 0, 0, 48)
	Theme.limit(openButton, Vector2.new(140, Theme.BUTTON_HEIGHT), Vector2.new(220, 56))
	openButton.Visible = false

	-- Painel ------------------------------------------------------------------------------------------
	local panel = Theme.panel(gui, "DuoPanel")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.new(0.9, 0, 0.8, 0)
	panel.ZIndex = 10
	panel.Visible = false
	Theme.limit(panel, Vector2.new(280, 200), Vector2.new(460, 10000))

	local title = Theme.label(panel, "Title", 24)
	title.Position = UDim2.new(0, 8, 0, 6)
	title.Size = UDim2.new(1, -16, 0, 32)
	title.Text = "Dupla"
	title.ZIndex = 11

	local partnerLine = Theme.label(panel, "PartnerLine", 20)
	partnerLine.Position = UDim2.new(0, 8, 0, 44)
	partnerLine.Size = UDim2.new(1, -16 - 112, 0, Theme.BUTTON_HEIGHT)
	partnerLine.TextXAlignment = Enum.TextXAlignment.Left
	partnerLine.ZIndex = 11

	local leaveButton = Theme.button(panel, "Leave", "Desfazer", Theme.DANGER)
	leaveButton.AnchorPoint = Vector2.new(1, 0)
	leaveButton.Position = UDim2.new(1, -8, 0, 44)
	leaveButton.Size = UDim2.new(0, 104, 0, Theme.BUTTON_HEIGHT)
	leaveButton.ZIndex = 12
	leaveButton.Visible = false

	local list = Theme.scrollList(panel, "List")
	list.Position = UDim2.new(0, 8, 0, 94)
	list.Size = UDim2.new(1, -16, 1, -94 - 80)
	list.ZIndex = 11

	local note = Theme.label(panel, "Note", 16)
	note.AnchorPoint = Vector2.new(0.5, 1)
	note.Position = UDim2.new(0.5, 0, 1, -56)
	note.Size = UDim2.new(1, -16, 0, 22)
	note.TextColor3 = Theme.MUTED
	note.Text = "Os dois precisam estar na gincana."
	note.ZIndex = 11

	local closeButton = Theme.button(panel, "Close", "Fechar", Theme.DANGER)
	closeButton.AnchorPoint = Vector2.new(0.5, 1)
	closeButton.Position = UDim2.new(0.5, 0, 1, -8)
	closeButton.Size = UDim2.new(0, 160, 0, Theme.BUTTON_HEIGHT)
	closeButton.ZIndex = 12

	-- Convite recebido e aviso --------------------------------------------------------------------
	local card = Theme.panel(gui, "InviteCard")
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.Position = UDim2.new(0.5, 0, 0, TOP_Y)
	card.Size = UDim2.new(0.92, 0, 0, CARD_HEIGHT)
	card.ZIndex = 20
	card.Visible = false
	Theme.limit(card, Vector2.new(280, CARD_HEIGHT), Vector2.new(560, CARD_HEIGHT))

	local cardText = Theme.label(card, "Text", 20)
	cardText.Position = UDim2.new(0, 8, 0, 0)
	cardText.Size = UDim2.new(1, -16 - 2 * 92, 1, 0)
	cardText.TextXAlignment = Enum.TextXAlignment.Left
	cardText.ZIndex = 21

	local acceptButton = Theme.button(card, "Accept", "Aceitar", Theme.GREEN)
	acceptButton.AnchorPoint = Vector2.new(1, 0.5)
	acceptButton.Position = UDim2.new(1, -100, 0.5, 0)
	acceptButton.Size = UDim2.new(0, 88, 0, Theme.BUTTON_HEIGHT)
	acceptButton.ZIndex = 22

	local declineButton = Theme.button(card, "Decline", "Recusar", Theme.DANGER)
	declineButton.AnchorPoint = Vector2.new(1, 0.5)
	declineButton.Position = UDim2.new(1, -8, 0.5, 0)
	declineButton.Size = UDim2.new(0, 88, 0, Theme.BUTTON_HEIGHT)
	declineButton.ZIndex = 22

	local notice = Theme.panel(gui, "DuoNotice")
	notice.AnchorPoint = Vector2.new(0.5, 0)
	notice.Position = UDim2.new(0.5, 0, 0, TOP_Y)
	notice.Size = UDim2.new(0.8, 0, 0, NOTICE_HEIGHT)
	notice.ZIndex = 20
	notice.Visible = false
	Theme.limit(notice, Vector2.new(240, NOTICE_HEIGHT), Vector2.new(520, NOTICE_HEIGHT))
	local noticeLabel = Theme.label(notice, "Text", 18)
	noticeLabel.Position = UDim2.new(0, 6, 0, 0)
	noticeLabel.Size = UDim2.new(1, -12, 1, 0)
	noticeLabel.ZIndex = 21

	-- Convite mais urgente ainda válido (o que vence primeiro).
	local function currentInvite(now: number): (number?, Received?)
		local bestId: number? = nil
		local best: Received? = nil
		for from, invite in received do
			if invite.expiresAt > now and (best == nil or invite.expiresAt < best.expiresAt) then
				bestId, best = from, invite
			end
		end
		return bestId, best
	end

	acceptButton.Activated:Connect(function()
		local from = currentInvite(ctx.serverNow())
		if from then
			fire({ action = "accept", userId = from })
			received[from] = nil
		end
	end)
	declineButton.Activated:Connect(function()
		local from = currentInvite(ctx.serverNow())
		if from then
			fire({ action = "decline", userId = from })
			received[from] = nil
		end
	end)
	leaveButton.Activated:Connect(function()
		fire({ action = "leave" })
	end)
	openButton.Activated:Connect(function()
		panelOpen = not panelOpen
		lastRefresh = -math.huge
	end)
	closeButton.Activated:Connect(function()
		panelOpen = false
	end)

	-- Linhas de jogadores ------------------------------------------------------------------------
	local rows: { [number]: Row } = {}

	local function makeRow(userId: number): Row
		local frame = Instance.new("Frame")
		frame.Name = "Row"
		frame.BackgroundColor3 = Theme.PANEL_COLOR
		frame.BackgroundTransparency = 0.5
		frame.BorderSizePixel = 0
		frame.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
		frame.ZIndex = 11
		frame.Parent = list
		Theme.corner(frame, 6)

		local name = Theme.label(frame, "Name", 18)
		name.Position = UDim2.new(0, 8, 0, 0)
		name.Size = UDim2.new(0.5, -8, 1, 0)
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.ZIndex = 12

		local status = Theme.label(frame, "Status", 16)
		status.Position = UDim2.new(0.5, 0, 0, 0)
		status.Size = UDim2.new(0.5, -8, 1, 0)
		status.TextXAlignment = Enum.TextXAlignment.Right
		status.TextColor3 = Theme.MUTED
		status.ZIndex = 12

		local invite = Theme.button(frame, "Invite", "Convidar", Theme.GREEN)
		invite.AnchorPoint = Vector2.new(1, 0.5)
		invite.Position = UDim2.new(1, -4, 0.5, 0)
		invite.Size = UDim2.new(0, 104, 0, Theme.BUTTON_HEIGHT)
		invite.ZIndex = 13
		invite.Visible = false
		invite.Activated:Connect(function()
			fire({ action = "invite", userId = userId })
		end)
		return { frame = frame, name = name, status = status, invite = invite }
	end

	local function refreshPanel(now: number)
		local partnerId = math.floor(ctx.meNumber(P.DuoPartnerId, 0))
		if partnerId ~= 0 then
			Theme.setText(partnerLine, "Sua dupla: " .. playerName(partnerId, "?"))
		else
			Theme.setText(partnerLine, "Você está sem dupla")
		end
		Theme.setVisible(leaveButton, partnerId ~= 0)

		local others: { Player } = {}
		for _, other in Players:GetPlayers() do
			if other ~= ctx.player then
				table.insert(others, other)
			end
		end
		table.sort(others, function(a: Player, b: Player): boolean
			local an, bn = string.lower(a.DisplayName), string.lower(b.DisplayName)
			if an ~= bn then
				return an < bn
			end
			return a.UserId < b.UserId
		end)

		local present: { [number]: boolean } = {}
		local pending = sent
		for order, other in others do
			local id = other.UserId
			present[id] = true
			local row = rows[id]
			if row == nil then
				row = makeRow(id)
				rows[id] = row
			end
			row.frame.LayoutOrder = order
			Theme.setText(row.name, other.DisplayName)

			local theirPartner = other:GetAttribute(P.DuoPartnerId)
			local status = ""
			local canInvite = false
			if type(theirPartner) == "number" and theirPartner == myId then
				status = "sua dupla"
			elseif type(theirPartner) == "number" and theirPartner ~= 0 then
				status = "em dupla"
			elseif received[id] ~= nil and received[id].expiresAt > now then
				status = "convidou você"
			elseif pending ~= nil and pending.userId == id then
				status = "convite enviado (" .. Format.clock(pending.expiresAt - now) .. ")"
			elseif partnerId == 0 and pending == nil then
				canInvite = true
			end
			Theme.setText(row.status, status)
			Theme.setVisible(row.status, status ~= "")
			Theme.setVisible(row.invite, canInvite)
		end
		for id, row in rows do
			if not present[id] then
				row.frame:Destroy()
				rows[id] = nil
			end
		end
	end

	-- Rede ----------------------------------------------------------------------------------------------
	Names.onRemote(Names.Remote.DuoRequest, function(remote: RemoteEvent)
		duoRequest = remote
	end)

	local function onUpdate(data: any)
		if type(data) ~= "table" then
			return
		end
		local kind = (data :: any).kind
		local userId = (data :: any).userId
		local text = (data :: any).text
		local expiresAt = (data :: any).expiresAt
		if type(kind) ~= "string" then
			return
		end
		local now = ctx.serverNow()
		local other = if type(userId) == "number" then math.floor(userId) else 0
		local expiry = if type(expiresAt) == "number" then expiresAt else now + INVITE_FALLBACK_SECONDS

		if kind == "invited" then
			received[other] = {
				name = playerName(other, "?"),
				text = if type(text) == "string" then text else "Convite de dupla",
				expiresAt = expiry,
			}
			return -- o cartão já mostra o texto
		elseif kind == "sent" then
			sent = { userId = other, expiresAt = expiry }
		elseif kind == "formed" then
			received = {}
			sent = nil
		elseif kind == "declined" or kind == "expired" or kind == "cancelled" then
			received[other] = nil
			local pending = sent
			if pending and (pending.userId == other or other == 0) then
				sent = nil
			end
		end
		if type(text) == "string" and text ~= "" then
			noticeText = text
			noticeUntil = now + NOTICE_SECONDS
		end
	end

	Names.onRemote(Names.Remote.DuoUpdate, function(remote: RemoteEvent)
		remote.OnClientEvent:Connect(function(data: any)
			local ok, err = pcall(onUpdate, data)
			if not ok then
				warn("[Gincana] aviso de dupla inválido: " .. tostring(err))
			end
		end)
	end)

	-- Quadro ----------------------------------------------------------------------------------------------
	return {
		update = function(now: number)
			-- O remote existe sempre (Remotes cria todos); quem diz que as duplas funcionam é o atributo
			-- DuoPartnerId, escrito só por Duos.init. Sem ele (Duos desligado), nada de botão.
			local available = duoRequest ~= nil and type(ctx.player:GetAttribute(P.DuoPartnerId)) == "number"
			local phase = ctx.phase()
			local inRace = ctx.meBool(State.PlayerAttr.InRace, false)
			local midRound = phase == Phase.Loading or phase == Phase.Countdown or phase == Phase.Racing
			local racing = inRace and midRound
			-- Mesma regra do botão da fila: some atrás do resultado e para quem está correndo.
			local canUse = available and not ctx.flags.resultsOpen and not racing
			Theme.setVisible(openButton, canUse)
			if not canUse then
				panelOpen = false
			end
			if panelOpen then
				if now - lastRefresh >= REFRESH_SECONDS or now < lastRefresh then
					lastRefresh = now
					local ok, err = pcall(refreshPanel, now)
					if not ok then
						warn("[Gincana] falha ao montar o painel de dupla: " .. tostring(err))
					end
				end
			end
			Theme.setVisible(panel, panelOpen)

			-- Convites que passaram do prazo somem sozinhos.
			for from, invite in received do
				if invite.expiresAt <= now then
					received[from] = nil
				end
			end
			local pending = sent
			if pending and pending.expiresAt <= now then
				sent = nil
			end

			-- Cartão e aviso descem por baixo do painel de votação; ficam escondidos de quem corre
			-- (as linhas da corrida ocupam esse espaço) e o convite espera a corrida acabar.
			local base = TOP_Y + (if ctx.flags.voteHeight > 0 then ctx.flags.voteHeight + 6 else 0)
			local _, invite = currentInvite(now)
			local showCard = available and invite ~= nil and not racing
			Theme.setVisible(card, showCard)
			if showCard and invite then
				Theme.setText(cardText, invite.text .. " (" .. Format.clock(invite.expiresAt - now) .. ")")
				if card.Position.Y.Offset ~= base then
					card.Position = UDim2.new(0.5, 0, 0, base)
				end
			end
			local noticeY = base + (if showCard then CARD_HEIGHT + 6 else 0)
			local showNotice = available and noticeText ~= "" and now < noticeUntil and not racing
			Theme.setVisible(notice, showNotice)
			if showNotice then
				Theme.setText(noticeLabel, noticeText)
				if notice.Position.Y.Offset ~= noticeY then
					notice.Position = UDim2.new(0.5, 0, 0, noticeY)
				end
			end
		end,
	}
end

return DuoPanel
