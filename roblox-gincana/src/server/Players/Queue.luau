--!strict
-- Fila da gincana: o atributo Queued de cada jogador. Começa desligado e continua ligado entre rodadas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared.Net.State)
local Remotes = require(Shared.Net.Remotes)

local Queue = {}

local queued: { [Player]: boolean } = {}
local listeners: { () -> () } = {}
local lastRequestAt: { [Player]: { number } } = {}
local initialized = false

local MAX_REQUESTS_PER_SECOND = 2

local function notify()
	for _, callback in listeners do
		local ok, err = pcall(callback)
		if not ok then
			warn("[Gincana] erro ao avisar mudança da fila: " .. tostring(err))
		end
	end
end

-- API do servidor (e do lobby de modos): entra ou sai da fila.
function Queue.set(player: Player, value: boolean)
	if player.Parent ~= Players then
		return
	end
	local current = queued[player] == true
	player:SetAttribute(State.PlayerAttr.Queued, value)
	if current == value then
		return
	end
	queued[player] = if value then true else nil :: any
	notify()
end

function Queue.isQueued(player: Player): boolean
	return queued[player] == true
end

function Queue.count(): number
	local n = 0
	for player in queued do
		if player.Parent == Players then
			n += 1
		end
	end
	return n
end

function Queue.getQueued(): { Player }
	local list: { Player } = {}
	for player in queued do
		if player.Parent == Players then
			table.insert(list, player)
		end
	end
	return list
end

-- Chamado a cada mudança da fila (entrada, saída, jogador que saiu do servidor).
function Queue.onChanged(callback: () -> ()): () -> ()
	table.insert(listeners, callback)
	return function()
		local index = table.find(listeners, callback)
		if index then
			table.remove(listeners, index)
		end
	end
end

-- Limite de pedidos por jogador: no máximo 2 por segundo.
local function allowRequest(player: Player): boolean
	local now = os.clock()
	local times = lastRequestAt[player]
	if not times then
		times = {}
		lastRequestAt[player] = times
	end
	local kept: { number } = {}
	for _, t in times do
		if now - t < 1 then
			table.insert(kept, t)
		end
	end
	if #kept >= MAX_REQUESTS_PER_SECOND then
		lastRequestAt[player] = kept
		return false
	end
	table.insert(kept, now)
	lastRequestAt[player] = kept
	return true
end

local function onPlayerAdded(player: Player)
	player:SetAttribute(State.PlayerAttr.Queued, false)
end

local function onPlayerRemoving(player: Player)
	lastRequestAt[player] = nil
	if queued[player] then
		queued[player] = nil
		notify()
	end
end

function Queue.init()
	if initialized then
		return
	end
	initialized = true

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	Remotes.get(State.Remote.SetQueued).OnServerEvent:Connect(function(player: Player, value: any)
		if type(value) ~= "boolean" then
			return
		end
		if not allowRequest(player) then
			return
		end
		Queue.set(player, value)
	end)
end

return Queue
