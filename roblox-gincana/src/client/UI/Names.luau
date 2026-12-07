--!strict
-- Nomes de rede das Etapas 2 e 3 (docs/equipe2-etapas2-3.md, seção 4), lidos de forma tolerante.
-- Ficam aqui, como texto, e não em State.PlayerAttr/State.Remote, para a tela funcionar com o
-- servidor da Etapa 1 (que não tem estes nomes) e com o das Etapas 2 e 3. Nada aqui assume que o
-- recurso existe: remote ausente = recurso desligado; atributo ausente = "sem informação".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)

local Names = {}

-- Atributos de RoundState.
Names.Round = table.freeze({
	VoteOptionCount = "VoteOptionCount", -- 0 ou ausente = sem votação
})

-- Atributos do Player.
Names.Player = table.freeze({
	VotedOption = "VotedOption", -- 0 = não votou
	DuoPartnerId = "DuoPartnerId", -- 0 = sem dupla formada
	PersonalBest = "PersonalBest", -- segundos; -1 = sem recorde
	PreviousBest = "PreviousBest", -- recorde antes desta rodada; -1 = não havia
	NewRecord = "NewRecord", -- boolean
	DataStatus = "DataStatus", -- "loading" | "ok" | "off"
})

-- RemoteEvent dentro de ReplicatedStorage.Remotes.
Names.Remote = table.freeze({
	Vote = "Vote",
	DuoRequest = "DuoRequest",
	DuoUpdate = "DuoUpdate",
})

-- Mesma regra de State.voteAttr: kind ∈ Map, MapName, Variant, VariantName, Count.
function Names.voteAttr(kind: string, index: number): string
	return "Vote" .. kind .. tostring(index)
end

-- Entrega o RemoteEvent `name` a `callback` assim que ele existir (agora ou quando o servidor o
-- criar). Se o servidor nunca o criar, `callback` nunca roda e nada quebra. Sem espera infinita:
-- ouve ChildAdded em vez de WaitForChild.
function Names.onRemote(name: string, callback: (RemoteEvent) -> ())
	task.spawn(function()
		local ok, err = pcall(function()
			local folder = ReplicatedStorage:WaitForChild(State.REMOTES_FOLDER)
			local found = folder:FindFirstChild(name)
			if found and found:IsA("RemoteEvent") then
				callback(found)
				return
			end
			local connection: RBXScriptConnection? = nil
			connection = folder.ChildAdded:Connect(function(child: Instance)
				if child.Name == name and child:IsA("RemoteEvent") then
					local current = connection
					if current then
						current:Disconnect()
					end
					callback(child)
				end
			end)
		end)
		if not ok then
			warn("[Gincana] remote " .. name .. " indisponível: " .. tostring(err))
		end
	end)
end

return Names
