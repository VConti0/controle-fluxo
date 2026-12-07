--!strict
-- Colisão entre jogadores por rodada, com grupos registrados uma vez:
--   PlayersGhost: quem não corre (lobby compartilhado, sem empurra-empurra).
--   RacersGhost: corredores que se atravessam.
--   RacersSolid: corredores que colidem entre si (só consigo mesmo).
-- Os três colidem com Default (pista, obstáculos, lobby). Só se troca de grupo no Loading
-- (antes do teleporte) e na limpeza, nunca durante a corrida.

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")

local Collision = {}

local GHOST = "PlayersGhost"
local RACERS_GHOST = "RacersGhost"
local RACERS_SOLID = "RacersSolid"

local initialized = false
-- Grupo atual de cada jogador; ausente = GHOST.
local groupOf: { [Player]: string } = {}
local characterConnections: { [Player]: { RBXScriptConnection } } = {}

local function setGroup(character: Model, group: string)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = group
		end
	end
end

local function disconnectCharacter(player: Player)
	local list = characterConnections[player]
	if list then
		for _, connection in list do
			connection:Disconnect()
		end
		characterConnections[player] = nil
	end
end

local function watchCharacter(player: Player, character: Model)
	disconnectCharacter(player)
	setGroup(character, groupOf[player] or GHOST)
	-- Acessórios e partes que chegam depois do personagem nascer.
	local connection = character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = groupOf[player] or GHOST
		end
	end)
	characterConnections[player] = { connection }
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
	end)
	if player.Character then
		watchCharacter(player, player.Character)
	end
end

-- Registra os grupos e passa a manter cada personagem no grupo do seu jogador.
function Collision.init()
	if initialized then
		return
	end
	initialized = true

	for _, name in { GHOST, RACERS_GHOST, RACERS_SOLID } do
		-- RegisterCollisionGroup falha se o grupo já existe (reinício no Studio): ignorar.
		pcall(function()
			PhysicsService:RegisterCollisionGroup(name)
		end)
	end
	local groups = { GHOST, RACERS_GHOST, RACERS_SOLID }
	for _, a in groups do
		for _, b in groups do
			local collidable = (a == RACERS_SOLID and b == RACERS_SOLID)
			local ok, err = pcall(function()
				PhysicsService:CollisionGroupSetCollidable(a, b, collidable)
			end)
			if not ok then
				warn("[Gincana] CollisionGroupSetCollidable falhou: " .. tostring(err))
			end
		end
		pcall(function()
			PhysicsService:CollisionGroupSetCollidable(a, "Default", true)
		end)
	end

	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(player)
		disconnectCharacter(player)
		groupOf[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

local function assign(players: { Player }, group: string)
	for _, player in players do
		if player.Parent == Players then
			groupOf[player] = group
			local character = player.Character
			if character then
				setGroup(character, group)
			end
		end
	end
end

-- Põe os corredores no grupo da variação (colidem entre si ou se atravessam).
function Collision.apply(racers: { Player }, collide: boolean)
	assign(racers, if collide then RACERS_SOLID else RACERS_GHOST)
end

-- Devolve os corredores ao grupo de quem não corre.
function Collision.reset(racers: { Player })
	assign(racers, GHOST)
end

return Collision
