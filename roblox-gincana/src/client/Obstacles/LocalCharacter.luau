--!strict
-- O personagem do jogador local e a queda dele. Os obstáculos de cliente (Press, Trampoline...) só
-- mexem no próprio personagem, que este cliente simula.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalCharacter = {}

-- Depois de uma queda, ignora novos perigos por este tempo (a volta ao checkpoint leva um instante).
local LOCK_SECONDS = 1.5
-- Fora da corrida `Respawn.fall` não faz nada e não arma trava; este intervalo só evita chamá-la
-- a cada quadro enquanto o jogador (no lobby) fica sob um perigo.
local IDLE_LOCK_SECONDS = 0.5

local player = Players.LocalPlayer
local lockedUntil = 0
local warnedMissing = false
local respawnModule: { fall: (character: Model, reason: string) -> () }? = nil

-- Personagem vivo, raiz e humanoide, ou nil. Sem alocar tabela: é chamado a cada quadro.
function LocalCharacter.get(): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if character == nil then
		return nil, nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, root, humanoid
end

-- Procura o módulo da Equipe 2 só na hora de usar: ele pode chegar depois.
local function getRespawn(): { fall: (character: Model, reason: string) -> () }?
	if respawnModule then
		return respawnModule
	end
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local module = if shared then shared:FindFirstChild("Respawn") else nil
	if module == nil or not module:IsA("ModuleScript") then
		if not warnedMissing then
			warnedMissing = true
			warn("[Obstacles] ReplicatedStorage.Shared.Respawn não existe; as quedas serão ignoradas")
		end
		return nil
	end
	local ok, result = pcall(require, module)
	if not ok then
		if not warnedMissing then
			warnedMissing = true
			warn(`[Obstacles] não foi possível carregar Respawn: {result}`)
		end
		return nil
	end
	respawnModule = result
	return respawnModule
end

-- Derruba o próprio personagem (contrato §3). Vários perigos no mesmo quadro contam uma vez só.
function LocalCharacter.fall(reason: string)
	local now = os.clock()
	if now < lockedUntil then
		return
	end
	local character = LocalCharacter.get()
	if character == nil then
		return
	end
	local respawn = getRespawn()
	if respawn == nil then
		lockedUntil = now + IDLE_LOCK_SECONDS
		return
	end
	-- Erro dentro de Respawn não pode desligar o passo do obstáculo que chamou (o laço desliga
	-- passos que dão erro): avisa e segue.
	local ok, err = pcall(respawn.fall, character, reason)
	if not ok then
		warn(`[Obstacles] Respawn.fall falhou ({reason}): {err}`)
	end
	lockedUntil = now + (if player:GetAttribute("InRace") == true then LOCK_SECONDS else IDLE_LOCK_SECONDS)
end

return LocalCharacter
