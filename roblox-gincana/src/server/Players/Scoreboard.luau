--!strict
-- Placar da sessão na lista de jogadores do Roblox: leaderstats com "Gincana" (pontos) e "Vitórias".
-- Quem nunca correu fica com 0; a tela só mostra quem tem o atributo Raced.

local Players = game:GetService("Players")

local Scoreboard = {}

local POINTS_NAME = "Gincana"
local WINS_NAME = "Vitórias"

local initialized = false

local function ensureStats(player: Player)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		local created = Instance.new("Folder")
		created.Name = "leaderstats"
		created.Parent = player
		stats = created
	end
	assert(stats)
	for _, name in { POINTS_NAME, WINS_NAME } do
		if not stats:FindFirstChild(name) then
			local value = Instance.new("IntValue")
			value.Name = name
			value.Value = 0
			value.Parent = stats
		end
	end
end

function Scoreboard.init()
	if initialized then
		return
	end
	initialized = true
	Players.PlayerAdded:Connect(ensureStats)
	for _, player in Players:GetPlayers() do
		ensureStats(player)
	end
end

-- Soma pontos (e uma vitória, se `win`) ao jogador. Ignora quem já saiu.
function Scoreboard.award(player: Player, points: number, win: boolean)
	if player.Parent ~= Players then
		return
	end
	ensureStats(player)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		return
	end
	local pointsValue = stats:FindFirstChild(POINTS_NAME)
	if pointsValue and pointsValue:IsA("IntValue") then
		pointsValue.Value += points
	end
	if win then
		local winsValue = stats:FindFirstChild(WINS_NAME)
		if winsValue and winsValue:IsA("IntValue") then
			winsValue.Value += 1
		end
	end
end

return Scoreboard
