--!strict
-- Ponto de entrada do cliente: queda/retorno, tela e obstáculos animados localmente.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")

require(Shared:WaitForChild("Respawn")).initClient()
require(script:WaitForChild("UI"):WaitForChild("Hud")).start()

-- Os obstáculos são da Equipe 1; uma falha neles não pode derrubar a tela nem a corrida.
local obstacles = script:FindFirstChild("Obstacles")
if obstacles then
	local ok, err = pcall(function()
		(require(obstacles) :: any).init()
	end)
	if not ok then
		warn("[Gincana] Obstacles.init falhou: " .. tostring(err))
	end
end

print("[Gincana] cliente no ar")
