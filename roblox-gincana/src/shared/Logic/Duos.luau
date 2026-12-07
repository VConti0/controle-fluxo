--!strict
-- Duplas e convites, sem Roblox: o estado é uma tabela e o tempo (`now`) entra por parâmetro.
-- Códigos de recusa: self, busy_from, busy_to, pending, cooldown, no_invite, expired.

export type Invite = { to: number, expiresAt: number }
export type DuoState = {
	partner: { [number]: number },
	invites: { [number]: Invite }, -- indexado por quem convidou
	lastInviteAt: { [number]: number },
}
export type Cancelled = { from: number, to: number }

local Duos = {}

function Duos.new(): DuoState
	return { partner = {}, invites = {}, lastInviteAt = {} }
end

-- Convite de `from` ainda válido em `now`; apaga o vencido que encontrar.
local function liveInvite(s: DuoState, from: number, now: number): Invite?
	local invite = s.invites[from]
	if invite and invite.expiresAt <= now then
		s.invites[from] = nil
		return nil
	end
	return invite
end

function Duos.invite(
	s: DuoState,
	from: number,
	to: number,
	now: number,
	expireSeconds: number,
	cooldown: number
): (boolean, string)
	if from == to then
		return false, "self"
	end
	if s.partner[from] ~= nil then
		return false, "busy_from"
	end
	if s.partner[to] ~= nil then
		return false, "busy_to"
	end
	if liveInvite(s, from, now) ~= nil then
		return false, "pending"
	end
	local last = s.lastInviteAt[from]
	if last ~= nil and now - last < cooldown then
		return false, "cooldown"
	end
	s.invites[from] = { to = to, expiresAt = now + expireSeconds }
	s.lastInviteAt[from] = now
	return true, "ok"
end

-- Apaga todo convite que envolve `id` (enviado ou recebido) e devolve os apagados.
local function clearInvitesOf(s: DuoState, id: number, into: { Cancelled })
	local from_list: { number } = {}
	for from, invite in s.invites do
		if from == id or invite.to == id then
			table.insert(from_list, from)
		end
	end
	table.sort(from_list)
	for _, from in from_list do
		local invite = s.invites[from]
		table.insert(into, { from = from, to = invite.to })
		s.invites[from] = nil
	end
end

function Duos.accept(s: DuoState, to: number, from: number, now: number): (boolean, string)
	local invite = s.invites[from]
	if invite == nil or invite.to ~= to then
		return false, "no_invite"
	end
	if invite.expiresAt <= now then
		s.invites[from] = nil
		return false, "expired"
	end
	if s.partner[from] ~= nil then
		return false, "busy_from"
	end
	if s.partner[to] ~= nil then
		return false, "busy_to"
	end
	s.partner[from] = to
	s.partner[to] = from
	local dropped: { Cancelled } = {}
	clearInvitesOf(s, from, dropped)
	clearInvitesOf(s, to, dropped)
	return true, "ok"
end

function Duos.decline(s: DuoState, to: number, from: number): (boolean, string)
	local invite = s.invites[from]
	if invite == nil or invite.to ~= to then
		return false, "no_invite"
	end
	s.invites[from] = nil
	return true, "ok"
end

-- Desfaz a dupla de `id`; devolve o ex-parceiro (nil se não tinha dupla).
function Duos.leave(s: DuoState, id: number): number?
	local other = s.partner[id]
	if other == nil then
		return nil
	end
	s.partner[id] = nil
	s.partner[other] = nil
	return other
end

-- Jogador saiu do servidor: desfaz a dupla e apaga os convites dele, nos dois sentidos.
function Duos.removePlayer(s: DuoState, id: number): (number?, { Cancelled })
	local other = Duos.leave(s, id)
	local dropped: { Cancelled } = {}
	clearInvitesOf(s, id, dropped)
	s.lastInviteAt[id] = nil
	return other, dropped
end

-- Apaga e devolve os convites vencidos em `now`.
function Duos.expire(s: DuoState, now: number): { Cancelled }
	local expired: { Cancelled } = {}
	local froms: { number } = {}
	for from, invite in s.invites do
		if invite.expiresAt <= now then
			table.insert(froms, from)
		end
	end
	table.sort(froms)
	for _, from in froms do
		table.insert(expired, { from = from, to = s.invites[from].to })
		s.invites[from] = nil
	end
	return expired
end

-- Convites recebidos por `to` e ainda válidos, do que vence primeiro para o último.
function Duos.incoming(s: DuoState, to: number, now: number): { { from: number, expiresAt: number } }
	local list: { { from: number, expiresAt: number } } = {}
	for from, invite in s.invites do
		if invite.to == to and invite.expiresAt > now then
			table.insert(list, { from = from, expiresAt = invite.expiresAt })
		end
	end
	table.sort(list, function(a, b)
		if a.expiresAt ~= b.expiresAt then
			return a.expiresAt < b.expiresAt
		end
		return a.from < b.from
	end)
	return list
end

-- Cópia das duplas formadas, com as duas direções ({ [a] = b, [b] = a }).
function Duos.snapshot(s: DuoState): { [number]: number }
	local copy: { [number]: number } = {}
	for id, other in s.partner do
		copy[id] = other
	end
	return copy
end

return Duos
