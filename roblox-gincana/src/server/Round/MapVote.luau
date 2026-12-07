--!strict
-- Votação do intervalo (docs/equipe2-etapas2-3.md, seção 1). `open` sorteia as opções (mapa + variação) e as
-- publica em RoundState; os jogadores na fila votam pelo remote Vote; `close` apura. O RoundService chama
-- cada função em pcall: se qualquer coisa aqui falhar, vale a escolha da Etapa 1.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared.Net.State)
local Remotes = require(Shared.Net.Remotes)
local Variants = require(Shared.Logic.Variants)
local Vote = require(Shared.Logic.Vote)

local Settings = require(script.Parent.Settings)
local MapCatalog = require(script.Parent.MapCatalog)
local Queue = require(script.Parent.Parent.Players.Queue)

export type Option = Vote.Option

local MapVote = {}

local R = State.RoundAttr
local A = State.PlayerAttr

local MAX_VOTES_PER_SECOND = 4

local options: { Option } = {}
local votes: { [number]: number } = {} -- userId -> índice da opção
local outcome: Option? = nil
local isOpen = false
local initialized = false
local lastVoteAt: { [Player]: { number } } = {}

local function rng(min: number, max: number): number
	return math.random(min, max)
end

local function setRound(name: string, value: any)
	local folder = ReplicatedStorage:FindFirstChild(State.ROUND_STATE_FOLDER)
	if folder then
		folder:SetAttribute(name, value)
	end
end

-- Contagem de votos de cada opção, no RoundState.
local function publishCounts()
	local counts = Vote.counts(votes, #options)
	for index, count in counts do
		setRound(State.voteAttr("Count", index), count)
	end
end

local function publishOptions()
	for index = 1, math.max(Settings.VOTE_OPTIONS, #options) do
		local option = options[index]
		if option then
			setRound(State.voteAttr("Map", index), option.mapName)
			setRound(State.voteAttr("MapName", index), MapCatalog.displayName(option.mapName))
			setRound(State.voteAttr("Variant", index), option.variantId)
			setRound(State.voteAttr("VariantName", index), Variants.get(option.variantId).displayName)
			setRound(State.voteAttr("Count", index), 0)
		else
			setRound(State.voteAttr("Map", index), nil)
			setRound(State.voteAttr("MapName", index), nil)
			setRound(State.voteAttr("Variant", index), nil)
			setRound(State.voteAttr("VariantName", index), nil)
			setRound(State.voteAttr("Count", index), nil)
		end
	end
	setRound(R.VoteOptionCount, #options)
end

local function clearVotedOption()
	for _, player in Players:GetPlayers() do
		player:SetAttribute(A.VotedOption, 0)
	end
end

-- Quem saiu da fila ou do servidor perde o voto.
local function pruneVotes()
	local changed = false
	for userId in votes do
		local player = Players:GetPlayerByUserId(userId)
		if player == nil or player.Parent ~= Players or not Queue.isQueued(player) then
			votes[userId] = nil
			changed = true
			if player then
				player:SetAttribute(A.VotedOption, 0)
			end
		end
	end
	if changed and isOpen then
		publishCounts()
	end
end

local function allowVote(player: Player): boolean
	local now = os.clock()
	local kept: { number } = {}
	local previous = lastVoteAt[player]
	if previous then
		for _, t in previous do
			if now - t < 1 then
				table.insert(kept, t)
			end
		end
	end
	lastVoteAt[player] = kept
	if #kept >= MAX_VOTES_PER_SECOND then
		return false
	end
	table.insert(kept, now)
	return true
end

local function onVote(player: Player, index: any)
	if type(index) ~= "number" or index ~= math.floor(index) or index < 1 or index > #options then
		return
	end
	if not allowVote(player) then
		return
	end
	local folder = ReplicatedStorage:FindFirstChild(State.ROUND_STATE_FOLDER)
	if not isOpen or not folder or folder:GetAttribute(R.Phase) ~= State.Phase.Intermission then
		return
	end
	if not Queue.isQueued(player) then
		return
	end
	votes[player.UserId] = index
	player:SetAttribute(A.VotedOption, index)
	publishCounts()
end

function MapVote.init()
	if initialized then
		return
	end
	initialized = true
	Remotes.get(State.Remote.Vote).OnServerEvent:Connect(onVote)
	Queue.onChanged(pruneVotes)
	Players.PlayerRemoving:Connect(function(player)
		lastVoteAt[player] = nil
		if votes[player.UserId] ~= nil then
			votes[player.UserId] = nil
			if isOpen then
				publishCounts()
			end
		end
	end)
	local function initPlayer(player: Player)
		player:SetAttribute(A.VotedOption, 0)
	end
	Players.PlayerAdded:Connect(initPlayer)
	for _, player in Players:GetPlayers() do
		initPlayer(player)
	end
end

-- Início do intervalo: sorteia e publica as opções. Com FIXED_MAP não há votação (modo de teste); sem `init`
-- (que liga o remote Vote) também não: cartões que não recebem voto seriam uma tela quebrada, e a regra de
-- ouro manda voltar à escolha da Etapa 1.
function MapVote.open(last: string?)
	table.clear(votes)
	outcome = nil
	options = {}
	isOpen = false
	if Settings.FIXED_MAP == "" and initialized then
		local known: { [string]: boolean } = {}
		for id in Variants.all do
			known[id] = true
		end
		local weights = Vote.weightList(Settings.VARIANT_WEIGHTS, known)
		local maps: { Vote.MapEntry } = {}
		for _, entry in MapCatalog.list() do
			table.insert(maps, { name = entry.name, order = entry.order })
		end
		options = Vote.pickOptions(maps, last, Settings.VOTE_OPTIONS, weights, Settings.DEFAULT_VARIANT, rng)
		isOpen = #options > 0
	end
	publishOptions()
	clearVotedOption()
end

-- Fim do intervalo: apura. O resultado fica disponível em result() até o próximo open ou cancel.
function MapVote.close()
	if not isOpen then
		outcome = nil
		return
	end
	pruneVotes()
	isOpen = false
	local winner = Vote.tally(votes, #options, rng)
	outcome = options[winner]
end

-- A fila esvaziou: limpa votos, opções e atributos.
function MapVote.cancel()
	table.clear(votes)
	options = {}
	outcome = nil
	isOpen = false
	publishOptions()
	clearVotedOption()
end

function MapVote.result(): Option?
	return outcome
end

return MapVote
