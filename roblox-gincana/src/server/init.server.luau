--!strict
-- Ponto de entrada do servidor. Na Etapa 0 ele só confere que o jogo foi montado direito.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local maps = ServerStorage:WaitForChild("Maps"):GetChildren()
print(`[Gincana] servidor no ar: {#maps} mapa(s), até {Config.MAX_PLAYERS} jogadores`)
