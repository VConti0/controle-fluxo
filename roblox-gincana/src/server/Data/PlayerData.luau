--!strict
-- Melhores tempos salvos (DataStore "Gincana", chave "u_<userId>"), docs/equipe2-etapas2-3.md, seção 5.
-- A conta fica em Logic/PlayerData (puro). Aqui: carregar, gravar com UpdateAsync (nunca SetAsync), e os
-- atributos que a tela lê (PersonalBest, PreviousBest, NewRecord, DataStatus). Tudo que falha vira aviso e
-- o jogador segue sem dados salvos ("off"): o jogo nunca depende disto.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared.Net.State)
local Logic = require(Shared.Logic.PlayerData)

local Settings = require(script.Parent.Parent.Round.Settings)

local PlayerData = {}

local A = State.PlayerAttr

local SAVE_CHECK_SECONDS = 15
local CLOSE_WAIT_SECONDS = 25
local BUDGET_RETRY_SECONDS = 1
local BUDGET_RETRIES = 10

type Session = {
	data: Logic.Data,
	pending: Logic.Data,
	canWrite: boolean,
	dirtySince: number?,
	saving: boolean,
}

local sessions: { [Player]: Session } = {}
local store: DataStore? = nil
local storeDisabled = false
local warnedOff = false
local initialized = false

local function keyOf(player: Player): string
	return `u_{player.UserId}`
end

local function warnOnce(text: string)
	if not warnedOff then
		warnedOff = true
		warn("[Gincana] dados salvos desligados neste servidor: " .. text)
	end
end

local function getStore(): DataStore?
	if storeDisabled then
		return nil
	end
	if store then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Settings.DATA_STORE_NAME)
	end)
	if ok then
		store = result
		return result
	end
	storeDisabled = true
	warnOnce(tostring(result))
	return nil
end

-- Falha de acesso à API (Studio sem "Enable Studio Access to API Services"): desliga o servidor inteiro.
local function onStoreError(err: any)
	if RunService:IsStudio() then
		storeDisabled = true
	end
	warnOnce(tostring(err))
end

local function setAttrs(player: Player, personalBest: number, previousBest: number, newRecord: boolean)
	player:SetAttribute(A.PersonalBest, personalBest)
	player:SetAttribute(A.PreviousBest, previousBest)
	player:SetAttribute(A.NewRecord, newRecord)
end

local function markDirty(session: Session)
	if session.canWrite and session.dirtySince == nil then
		session.dirtySince = os.clock()
	end
end

local function load(player: Player)
	local key = keyOf(player)
	local raw: any = nil
	local loaded = false
	for attempt = 1, Settings.DATA_LOAD_RETRIES do
		local current = getStore()
		if current == nil then
			break
		end
		local ok, result = pcall(function()
			return current:GetAsync(key)
		end)
		if ok then
			raw = result
			loaded = true
			break
		end
		onStoreError(result)
		if storeDisabled or attempt >= Settings.DATA_LOAD_RETRIES then
			break
		end
		task.wait(2 ^ (attempt - 1)) -- 1, 2, 4 s
	end
	if player.Parent ~= Players then
		return
	end
	if not loaded then
		player:SetAttribute(A.DataStatus, "off")
		return
	end
	local data, canWrite = Logic.migrate(raw)
	sessions[player] = { data = data, pending = Logic.empty(), canWrite = canWrite, dirtySince = nil, saving = false }
	player:SetAttribute(A.DataStatus, "ok")
end

-- Grava o que está pendente. `final`: o jogador está saindo (espera um orçamento de requisições e uma gravação em
-- andamento). Devolve true se não sobrou nada a gravar.
local function save(player: Player, final: boolean): boolean
	local session = sessions[player]
	if session == nil or player:GetAttribute(A.DataStatus) ~= "ok" or not session.canWrite then
		return true
	end
	local waited = 0
	while session.saving and final and waited < BUDGET_RETRIES do
		task.wait(BUDGET_RETRY_SECONDS)
		waited += 1
	end
	if session.saving or Logic.isEmpty(session.pending) then
		return not session.saving
	end
	local current = getStore()
	if current == nil then
		return false
	end

	-- Orçamento de requisições: sem ele, adia (a gravação periódica tenta de novo).
	local attempts = 0
	while true do
		local okBudget, budget = pcall(function()
			return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
		end)
		if okBudget and budget > 0 then
			break
		end
		attempts += 1
		if not final or attempts >= BUDGET_RETRIES then
			return false
		end
		task.wait(BUDGET_RETRY_SECONDS)
	end
	if session.saving or Logic.isEmpty(session.pending) then
		return not session.saving
	end

	session.saving = true
	local sent = session.pending
	session.pending = Logic.empty()
	session.dirtySince = nil
	local cancelled = false
	local ok, err = pcall(function()
		current:UpdateAsync(keyOf(player), function(old: any)
			local stored, canWrite = Logic.migrate(old)
			if not canWrite then
				cancelled = true
				return nil
			end
			return Logic.merge(stored, sent)
		end)
	end)
	session.saving = false
	if cancelled then
		session.canWrite = false -- outra versão do jogo é dona do formato: só leitura nesta sessão
		return true
	end
	if not ok then
		session.pending = Logic.merge(session.pending, sent)
		session.dirtySince = session.dirtySince or os.clock()
		onStoreError(err)
		return false
	end
	return true
end

local function onPlayerAdded(player: Player)
	setAttrs(player, -1, -1, false)
	player:SetAttribute(A.DataStatus, "loading")
	task.spawn(function()
		local ok, err = pcall(load, player)
		if not ok then
			warn("[Gincana] erro ao carregar dados salvos: " .. tostring(err))
			if player.Parent == Players then
				player:SetAttribute(A.DataStatus, "off")
			end
		end
	end)
end

local function onPlayerRemoving(player: Player)
	task.spawn(function()
		local ok, err = pcall(save, player, true)
		if not ok then
			warn("[Gincana] erro ao gravar dados salvos: " .. tostring(err))
		end
		sessions[player] = nil
	end)
end

-- Entrou em Loading: cada corredor passa a ver o recorde do mapa e da variação desta rodada.
local function onLoading(folder: Instance)
	local mapName = folder:GetAttribute(State.RoundAttr.MapName)
	local variantId = folder:GetAttribute(State.RoundAttr.VariantId)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(A.InRace) == true then
			local best: number? = nil
			local session = sessions[player]
			if session and type(mapName) == "string" and type(variantId) == "string" then
				best = Logic.bestFor(session.data, variantId, mapName)
			end
			setAttrs(player, best or -1, -1, false)
		end
	end
end

-- Gancho do RoundService (síncrono, sem yield): aplica o registro da rodada a cada corredor com dados.
function PlayerData.onRoundRecord(record: any)
	for _, player in Players:GetPlayers() do
		local session = sessions[player]
		if session and player:GetAttribute(A.DataStatus) == "ok" then
			local ok, result = pcall(Logic.applyRecord, session.data, session.pending, record, player.UserId, Settings.DATA_MIN_RECORD_SECONDS)
			if ok then
				markDirty(session)
				if result then
					player:SetAttribute(A.PreviousBest, result.previous or -1)
					player:SetAttribute(A.PersonalBest, result.time)
					player:SetAttribute(A.NewRecord, true)
				end
			else
				warn("[Gincana] erro ao registrar recorde: " .. tostring(result))
			end
		end
	end
end

local function saveAllAndWait()
	local running = 0
	for player in sessions do
		running += 1
		task.spawn(function()
			pcall(save, player, true)
			running -= 1
		end)
	end
	local startedAt = os.clock()
	while running > 0 and os.clock() - startedAt < CLOSE_WAIT_SECONDS do
		task.wait(0.1)
	end
end

function PlayerData.init()
	if initialized then
		return
	end
	initialized = true

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	game:BindToClose(saveAllAndWait)

	-- Gravação periódica de quem está "sujo" há DATA_SAVE_INTERVAL ou mais.
	task.spawn(function()
		while true do
			task.wait(SAVE_CHECK_SECONDS)
			for player, session in sessions do
				local since = session.dirtySince
				if since ~= nil and os.clock() - since >= Settings.DATA_SAVE_INTERVAL then
					local ok, err = pcall(save, player, false)
					if not ok then
						warn("[Gincana] erro na gravação periódica: " .. tostring(err))
					end
				end
			end
		end
	end)

	-- O RoundService cria RoundState depois; a escuta da fase espera por ele.
	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild(State.ROUND_STATE_FOLDER)
		folder:GetAttributeChangedSignal(State.RoundAttr.Phase):Connect(function()
			if folder:GetAttribute(State.RoundAttr.Phase) == State.Phase.Loading then
				local ok, err = pcall(onLoading, folder)
				if not ok then
					warn("[Gincana] erro ao preparar recordes da rodada: " .. tostring(err))
				end
			end
		end)
	end)
end

return PlayerData
