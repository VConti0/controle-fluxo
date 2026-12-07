--!strict
-- Nomes de rede das Etapas 2 e 3 (docs/equipe2-etapas2-3.md, seção 4), tirados de State: uma fonte só
-- para servidor e tela (antes eram cópias em texto, para a tela rodar com o servidor da Etapa 1; agora
-- State já tem os nomes, e uma cópia que divergisse quebraria em silêncio). Nada aqui assume que o
-- recurso funciona: atributo ausente = "sem informação" (leituras tolerantes do Theme.Context).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)

local Names = {}

-- Atributos de RoundState.
Names.Round = table.freeze({
	VoteOptionCount = State.RoundAttr.VoteOptionCount, -- 0 ou ausente = sem votação
})

-- Atributos do Player.
Names.Player = table.freeze({
	VotedOption = State.PlayerAttr.VotedOption, -- 0 = não votou
	DuoPartnerId = State.PlayerAttr.DuoPartnerId, -- 0 = sem dupla formada; ausente = duplas desligadas
	PersonalBest = State.PlayerAttr.PersonalBest, -- segundos; -1 = sem recorde
	PreviousBest = State.PlayerAttr.PreviousBest, -- recorde antes desta rodada; -1 = não havia
	NewRecord = State.PlayerAttr.NewRecord, -- boolean
	DataStatus = State.PlayerAttr.DataStatus, -- "loading" | "ok" | "off"
})

-- RemoteEvent dentro de ReplicatedStorage.Remotes.
Names.Remote = table.freeze({
	Vote = State.Remote.Vote,
	DuoRequest = State.Remote.DuoRequest,
	DuoUpdate = State.Remote.DuoUpdate,
})

-- kind ∈ Map, MapName, Variant, VariantName, Count (State.voteAttr).
Names.voteAttr = State.voteAttr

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
