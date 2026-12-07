--!strict
-- Botão "Entrar na gincana" / "Sair da gincana". A participação é opcional: quem não entra
-- só vê a barra do topo e o resultado.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes") :: ModuleScript)
local Theme = require(script.Parent.Theme)

local QueueButton = {}

-- O servidor aceita no máximo 2 pedidos por segundo; 0,6 s entre toques fica abaixo disso.
local CLICK_COOLDOWN = 0.6

function QueueButton.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local P = State.PlayerAttr
	local Phase = State.Phase

	local button = Theme.button(gui, "QueueButton", "Entrar na gincana", Theme.GREEN)
	-- Meio da borda esquerda: o canto inferior esquerdo é do direcional do celular e o
	-- superior esquerdo é do menu do Roblox.
	button.AnchorPoint = Vector2.new(0, 0.5)
	button.Position = UDim2.new(0, 12, 0.5, 0)
	button.Size = UDim2.new(0.2, 0, 0, 48)
	Theme.limit(button, Vector2.new(140, Theme.BUTTON_HEIGHT), Vector2.new(220, 56))
	button.Visible = false

	-- O remote pode ainda não ter replicado; WaitForChild fora do fluxo principal.
	local remote: RemoteEvent? = nil
	task.spawn(function()
		local ok, result = pcall(function()
			return Remotes.get(State.Remote.SetQueued) :: RemoteEvent
		end)
		if ok then
			remote = result
		else
			warn("[Gincana] botão da fila sem remote SetQueued: " .. tostring(result))
		end
	end)

	local lastClick = -math.huge
	button.Activated:Connect(function()
		local clock = os.clock()
		if clock - lastClick < CLICK_COOLDOWN then
			return
		end
		local target = remote
		if not target then
			return
		end
		lastClick = clock
		target:FireServer(not ctx.meBool(P.Queued, false))
	end)

	return {
		update = function(_now: number)
			local queued = ctx.meBool(P.Queued, false)
			local inRace = ctx.meBool(P.InRace, false)
			local phase = ctx.phase()
			local midRound = phase == Phase.Loading or phase == Phase.Countdown or phase == Phase.Racing
			-- Quem não está na pista sempre pode entrar ou sair da fila (inclusive quem entrou na fila
			-- no meio da rodada e desistiu); quem corre não vê o botão até a corrida acabar (no Results,
			-- depois de fechar o painel, já pode sair da fila).
			local show = not ctx.flags.resultsOpen and not (inRace and midRound)
			Theme.setVisible(button, show)
			if not show then
				return
			end
			Theme.setText(button, if queued then "Sair da gincana" else "Entrar na gincana")
			local color = if queued then Theme.DANGER else Theme.GREEN
			if button.BackgroundColor3 ~= color then
				button.BackgroundColor3 = color
			end
		end,
	}
end

return QueueButton
