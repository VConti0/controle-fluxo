--!strict
-- Ponto de entrada do servidor: liga os sistemas na ordem em que dependem uns dos outros.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local maps = ServerStorage:WaitForChild("Maps"):GetChildren()
print(`[Gincana] servidor no ar: {#maps} mapa(s), até {Config.MAX_PLAYERS} jogadores`)

-- Os remotes precisam existir antes de qualquer módulo que os use.
require(ReplicatedStorage.Shared.Net.Remotes).initServer()
require(script.Players.Collision).init()
require(script.Players.Queue).init()
require(script.Players.Scoreboard).init()
require(ReplicatedStorage.Shared.Respawn).initServer()
-- Sistemas opcionais (Etapas 2 e 3): se um deles falhar ao ligar, o jogo segue sem ele.
local function optional(label: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warn(`[Gincana] {label} desligado: {err}`)
	end
end
local RoundService = require(script.Round.RoundService)
optional("Duplas", function()
	require(script.Players.Duos).init()
end)
optional("Votação", function()
	require(script.Round.MapVote).init()
end)
optional("Dados salvos", function()
	local PlayerData = require(script.Data.PlayerData)
	PlayerData.init()
	RoundService.onRoundFinished(PlayerData.onRoundRecord)
end)
-- Não bloqueia: a rodada roda em sua própria tarefa.
RoundService.start()
