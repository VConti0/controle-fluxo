--!strict
-- Votação do próximo mapa no intervalo: até MAX_CARDS cartões "mapa · variação · votos".
-- Quem está na fila toca num cartão para votar (pode trocar até o fim do intervalo); quem está
-- fora vê os mesmos cartões sem poder votar. Só aparece se o servidor publicar VoteOptionCount ≥ 1.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format") :: ModuleScript)
local Names = require(script.Parent.Names)
local Theme = require(script.Parent.Theme)

local VotePanel = {}

local TOP_Y = 62 -- logo abaixo da barra do topo (8 + 48 de altura + folga)
local CARD_HEIGHT = 72
local HINT_HEIGHT = 24
local GAP = 6
local MAX_CARDS = 5
-- O servidor aceita no máximo 4 votos por segundo; 0,3 s entre toques fica abaixo disso.
local CLICK_COOLDOWN = 0.3

type Card = {
	button: TextButton,
	stroke: UIStroke,
}

function VotePanel.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local P = Names.Player
	local Phase = State.Phase

	local holder = Instance.new("Frame")
	holder.Name = "VotePanel"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, TOP_Y)
	holder.Size = UDim2.new(0.9, 0, 0, CARD_HEIGHT + HINT_HEIGHT)
	holder.Visible = false
	holder.Parent = gui
	Theme.limit(holder, Vector2.new(280, CARD_HEIGHT), Vector2.new(600, CARD_HEIGHT + HINT_HEIGHT))

	local hint = Theme.label(holder, "Hint", 18)
	hint.AnchorPoint = Vector2.new(0, 1)
	hint.Position = UDim2.new(0, 0, 1, 0)
	hint.Size = UDim2.new(1, 0, 0, HINT_HEIGHT - 2)
	hint.TextColor3 = Theme.MUTED
	hint.TextStrokeTransparency = 0.5

	-- O remote Vote só existe num servidor com votação; sem ele os cartões ficam sem ação.
	local voteRemote: RemoteEvent? = nil
	local lastClick = -math.huge
	Names.onRemote(Names.Remote.Vote, function(remote: RemoteEvent)
		voteRemote = remote
	end)

	local cards: { Card } = {}
	local function cardAt(index: number): Card
		local existing = cards[index]
		if existing then
			return existing
		end
		local button = Theme.button(holder, "Card" .. index, "", Theme.PANEL_COLOR)
		button.BackgroundTransparency = Theme.PANEL_TRANSPARENCY
		button.Size = UDim2.new(1, -GAP, 0, CARD_HEIGHT)
		button.Visible = false
		local stroke = Instance.new("UIStroke")
		stroke.Color = Theme.GOLD
		stroke.Thickness = 3
		stroke.Enabled = false
		stroke.Parent = button
		local card: Card = { button = button, stroke = stroke }
		cards[index] = card
		button.Activated:Connect(function()
			-- O toque só vale para quem está na fila e enquanto o intervalo corre.
			if not ctx.meBool(State.PlayerAttr.Queued, false) or ctx.phase() ~= Phase.Intermission then
				return
			end
			local now = os.clock()
			local remote = voteRemote
			if remote == nil or now - lastClick < CLICK_COOLDOWN then
				return
			end
			lastClick = now
			remote:FireServer(index)
		end)
		return card
	end

	-- Texto de uma opção, ou nil se o servidor ainda não publicou os atributos dela.
	local function optionText(index: number, votes: number): string?
		local mapName = ctx.roundString(Names.voteAttr("MapName", index), "")
		if mapName == "" then
			return nil
		end
		local variantName = ctx.roundString(Names.voteAttr("VariantName", index), "")
		local lines = mapName
		if variantName ~= "" then
			lines ..= "\n" .. variantName
		end
		return lines .. "\n" .. Format.votes(votes)
	end

	return {
		update = function(_now: number)
			local count = math.min(MAX_CARDS, math.floor(ctx.roundNumber(Names.Round.VoteOptionCount, 0)))
			local show = count >= 1 and ctx.phase() == Phase.Intermission and not ctx.flags.resultsOpen
			if not show then
				Theme.setVisible(holder, false)
				ctx.flags.voteHeight = 0
				return
			end

			local queued = ctx.meBool(State.PlayerAttr.Queued, false)
			local voted = math.floor(ctx.meNumber(P.VotedOption, 0))
			local shown = 0
			for index = 1, count do
				local card = cardAt(index)
				local text = optionText(index, math.floor(ctx.roundNumber(Names.voteAttr("Count", index), 0)))
				if text then
					shown += 1
					card.button.Position = UDim2.new((index - 1) / count, GAP / 2, 0, 0)
					card.button.Size = UDim2.new(1 / count, -GAP, 0, CARD_HEIGHT)
					Theme.setText(card.button, text)
					local mine = queued and voted == index
					if card.stroke.Enabled ~= mine then
						card.stroke.Enabled = mine
					end
					-- Fora da fila o cartão é só informação: sem realce ao tocar.
					if card.button.AutoButtonColor ~= queued then
						card.button.AutoButtonColor = queued
					end
					if card.button.Active ~= queued then
						card.button.Active = queued
					end
				end
				Theme.setVisible(card.button, text ~= nil)
			end
			for index = count + 1, #cards do
				Theme.setVisible(cards[index].button, false)
			end

			local hintText = if queued then "" else "Entre na gincana para votar"
			Theme.setText(hint, hintText)
			Theme.setVisible(hint, hintText ~= "")
			local height = CARD_HEIGHT + (if hintText ~= "" then HINT_HEIGHT else 0)
			if holder.Size.Y.Offset ~= height then
				holder.Size = UDim2.new(0.9, 0, 0, height)
			end
			Theme.setVisible(holder, shown > 0)
			ctx.flags.voteHeight = if shown > 0 then height else 0
		end,
	}
end

return VotePanel
