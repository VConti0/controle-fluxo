--!strict
-- Duplas no lobby: convites, aceite, recusa e desfazer (docs/equipe2-etapas2-3.md, seção 3). A regra fica em
-- Logic/Duos (puro); aqui ficam os remotes, os atributos e os avisos em pt-BR. Escreve DuoPartnerId; o
-- RoundService lê o snapshot na largada e escreve PartnerUserId (parceiro desta corrida).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared.Net.State)
local Remotes = require(Shared.Net.Remotes)
local DuoLogic = require(Shared.Logic.Duos)

local Settings = require(script.Parent.Parent.Round.Settings)

local Duos = {}

local A = State.PlayerAttr
local MAX_REQUESTS_PER_SECOND = 4
local EXPIRE_CHECK_SECONDS = 1

local state = DuoLogic.new()
local initialized = false
local lastRequestAt: { [Player]: { number } } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function send(player: Player?, update: State.DuoUpdate)
	if player and player.Parent == Players then
		Remotes.get(State.Remote.DuoUpdate):FireClient(player, update)
	end
end

local function nameOf(userId: number): string
	local player = Players:GetPlayerByUserId(userId)
	return if player then player.DisplayName else tostring(userId)
end

local function setPartnerAttr(userId: number, partnerId: number)
	local player = Players:GetPlayerByUserId(userId)
	if player then
		player:SetAttribute(A.DuoPartnerId, partnerId)
	end
end

-- Convites apagados por causa de `cause`: quem convidou e quem recebeu ficam sabendo (kind "cancelled",
-- userId = a outra ponta do convite).
local function notifyCancelled(dropped: { DuoLogic.Cancelled }, causeUserId: number, causeText: (name: string) -> string)
	for _, invite in dropped do
		local sender = Players:GetPlayerByUserId(invite.from)
		local receiver = Players:GetPlayerByUserId(invite.to)
		if invite.from ~= causeUserId then
			send(sender, {
				kind = "cancelled",
				userId = invite.to,
				text = causeText(nameOf(invite.to)),
			})
		end
		if invite.to ~= causeUserId then
			send(receiver, {
				kind = "cancelled",
				userId = invite.from,
				text = `O convite de {nameOf(invite.from)} foi cancelado`,
			})
		end
	end
end

local ERROR_TEXT: { [string]: (other: string) -> string } = {
	self = function(_)
		return "Você não pode fazer dupla consigo mesmo"
	end,
	busy_from = function(_)
		return "Você já está em uma dupla"
	end,
	busy_to = function(other)
		return `{other} já está em uma dupla`
	end,
	pending = function(_)
		return "Você já tem um convite pendente"
	end,
	cooldown = function(_)
		return "Espere um pouco para convidar de novo"
	end,
}

local function onInvite(player: Player, targetId: number)
	local target = Players:GetPlayerByUserId(targetId)
	if not target then
		return
	end
	local ok, code = DuoLogic.invite(state, player.UserId, targetId, now(), Settings.DUO_INVITE_SECONDS, Settings.DUO_INVITE_COOLDOWN)
	if not ok then
		local text = ERROR_TEXT[code]
		send(player, { kind = "error", userId = targetId, text = if text then text(target.DisplayName) else "Não foi possível convidar" })
		return
	end
	local invite = state.invites[player.UserId]
	send(target, {
		kind = "invited",
		userId = player.UserId,
		text = `{player.DisplayName} quer fazer dupla com você`,
		expiresAt = invite.expiresAt,
	})
	send(player, { kind = "sent", userId = targetId, text = `Convite enviado para {target.DisplayName}`, expiresAt = invite.expiresAt })
end

local function onAccept(player: Player, fromId: number)
	-- Convites que somem junto com a dupla: todos os que envolvem um dos dois, menos o aceito.
	local before: { DuoLogic.Cancelled } = {}
	for from, invite in state.invites do
		if from == player.UserId or invite.to == player.UserId or from == fromId or invite.to == fromId then
			if not (from == fromId and invite.to == player.UserId) then
				table.insert(before, { from = from, to = invite.to })
			end
		end
	end
	local ok, code = DuoLogic.accept(state, player.UserId, fromId, now())
	if not ok then
		if code == "expired" or code == "no_invite" then
			send(player, {
				kind = if code == "expired" then "expired" else "cancelled",
				userId = fromId,
				text = if code == "expired" then "O convite expirou" else "O convite não está mais disponível",
			})
		else
			local text = ERROR_TEXT[code]
			send(player, { kind = "error", userId = fromId, text = if text then text(nameOf(fromId)) else "Não foi possível aceitar" })
		end
		return
	end
	local from = Players:GetPlayerByUserId(fromId)
	setPartnerAttr(player.UserId, fromId)
	setPartnerAttr(fromId, player.UserId)
	send(player, { kind = "formed", userId = fromId, text = `Dupla com {nameOf(fromId)} formada` })
	send(from, { kind = "formed", userId = player.UserId, text = `Dupla com {player.DisplayName} formada` })
	for _, invite in before do
		local sender = Players:GetPlayerByUserId(invite.from)
		local senderInDuo = invite.from == player.UserId or invite.from == fromId
		send(sender, {
			kind = "cancelled",
			userId = invite.to,
			text = if senderInDuo then `O convite para {nameOf(invite.to)} foi cancelado` else `{nameOf(invite.to)} já fez dupla com outra pessoa`,
		})
		send(Players:GetPlayerByUserId(invite.to), {
			kind = "cancelled",
			userId = invite.from,
			text = `O convite de {nameOf(invite.from)} foi cancelado`,
		})
	end
end

local function onDecline(player: Player, fromId: number)
	local ok = DuoLogic.decline(state, player.UserId, fromId)
	if not ok then
		send(player, { kind = "cancelled", userId = fromId, text = "O convite expirou" })
		return
	end
	send(Players:GetPlayerByUserId(fromId), { kind = "declined", userId = player.UserId, text = `{player.DisplayName} recusou` })
end

local function onLeave(player: Player)
	local other = DuoLogic.leave(state, player.UserId)
	if other == nil then
		return
	end
	setPartnerAttr(player.UserId, 0)
	setPartnerAttr(other, 0)
	send(player, { kind = "disbanded", userId = other, text = `Você desfez a dupla com {nameOf(other)}` })
	send(Players:GetPlayerByUserId(other), { kind = "disbanded", userId = player.UserId, text = `{player.DisplayName} desfez a dupla` })
end

local function allowRequest(player: Player): boolean
	local time = os.clock()
	local kept: { number } = {}
	local previous = lastRequestAt[player]
	if previous then
		for _, t in previous do
			if time - t < 1 then
				table.insert(kept, t)
			end
		end
	end
	lastRequestAt[player] = kept
	if #kept >= MAX_REQUESTS_PER_SECOND then
		return false
	end
	table.insert(kept, time)
	return true
end

local ACTIONS = { invite = true, accept = true, decline = true, leave = true }

local function onRequest(player: Player, payload: any)
	if type(payload) ~= "table" then
		return
	end
	local action = payload.action
	if type(action) ~= "string" or ACTIONS[action] ~= true then
		return
	end
	if not allowRequest(player) then
		return
	end
	if action == "leave" then
		onLeave(player)
		return
	end
	local userId = payload.userId
	if type(userId) ~= "number" or userId ~= math.floor(userId) or Players:GetPlayerByUserId(userId) == nil then
		return
	end
	if action == "invite" then
		onInvite(player, userId)
	elseif action == "accept" then
		onAccept(player, userId)
	else
		onDecline(player, userId)
	end
end

local function onPlayerRemoving(player: Player)
	lastRequestAt[player] = nil
	local userId = player.UserId
	local other, dropped = DuoLogic.removePlayer(state, userId)
	if other ~= nil then
		setPartnerAttr(other, 0)
		send(Players:GetPlayerByUserId(other), { kind = "disbanded", userId = userId, text = `{player.DisplayName} saiu do jogo` })
	end
	notifyCancelled(dropped, userId, function(name)
		return `{name} saiu do jogo`
	end)
end

local function expireInvites()
	for _, invite in DuoLogic.expire(state, now()) do
		send(Players:GetPlayerByUserId(invite.from), { kind = "expired", userId = invite.to, text = "O convite expirou" })
		send(Players:GetPlayerByUserId(invite.to), { kind = "expired", userId = invite.from, text = "O convite expirou" })
	end
end

-- Duplas formadas, { [userId] = parceiro } nas duas direções.
function Duos.snapshot(): { [number]: number }
	return DuoLogic.snapshot(state)
end

function Duos.init()
	if initialized then
		return
	end
	initialized = true

	local function initPlayer(player: Player)
		player:SetAttribute(A.DuoPartnerId, 0)
	end
	Players.PlayerAdded:Connect(initPlayer)
	for _, player in Players:GetPlayers() do
		initPlayer(player)
	end
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	Remotes.get(State.Remote.DuoRequest).OnServerEvent:Connect(onRequest)

	task.spawn(function()
		while true do
			task.wait(EXPIRE_CHECK_SECONDS)
			local ok, err = pcall(expireInvites)
			if not ok then
				warn("[Gincana] erro ao expirar convites de dupla: " .. tostring(err))
			end
		end
	end)
end

return Duos
