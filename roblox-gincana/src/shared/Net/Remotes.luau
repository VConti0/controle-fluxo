--!strict
-- Cria (servidor) e busca (cliente) os RemoteEvent da Equipe 2. Os nomes vêm de State.Remote.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local State = require(script.Parent.State)

local Remotes = {}

-- Servidor: cria a pasta e um RemoteEvent por nome. Pode ser chamada mais de uma vez.
function Remotes.initServer()
	local folder: Instance? = ReplicatedStorage:FindFirstChild(State.REMOTES_FOLDER)
	if not folder then
		local created = Instance.new("Folder")
		created.Name = State.REMOTES_FOLDER
		created.Parent = ReplicatedStorage
		folder = created
	end
	assert(folder)
	for _, name in State.Remote :: { [string]: string } do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
end

-- Cliente: espera o remote existir (o servidor o cria no início). Servidor: erro claro se faltar.
function Remotes.get(name: string): RemoteEvent
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(State.REMOTES_FOLDER)
		local remote = folder and folder:FindFirstChild(name)
		assert(remote and remote:IsA("RemoteEvent"), `[Gincana] remote {name} não existe: chame Remotes.initServer() antes`)
		return remote :: RemoteEvent
	end
	local folder = ReplicatedStorage:WaitForChild(State.REMOTES_FOLDER)
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
