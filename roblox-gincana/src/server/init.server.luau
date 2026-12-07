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
-- Não bloqueia: a rodada roda em sua própria tarefa.
require(script.Round.RoundService).start()
