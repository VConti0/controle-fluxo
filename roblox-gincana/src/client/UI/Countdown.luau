--!strict
-- Número enorme 3, 2, 1 e "VAI!" por 1 s. Só para quem está na corrida.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format") :: ModuleScript)
local Names = require(script.Parent.Names)
local Theme = require(script.Parent.Theme)

local Countdown = {}

local GO_SECONDS = 1

function Countdown.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local R = State.RoundAttr
	local P = State.PlayerAttr
	local Phase = State.Phase

	-- 100 é o maior tamanho de texto que o Roblox desenha; acima disso não muda nada.
	local label = Theme.label(gui, "Countdown", 100)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.new(0.5, 0, 0.4, 0)
	label.Size = UDim2.new(0, 220, 0, 180)
	label.TextStrokeTransparency = 0.4
	label.Visible = false

	-- "Seu recorde: 1:02.35" logo abaixo do número (mapa e variação desta rodada).
	local record = Theme.label(gui, "CountdownRecord", 22)
	record.AnchorPoint = Vector2.new(0.5, 0)
	record.Position = UDim2.new(0.5, 0, 0.4, 96)
	record.Size = UDim2.new(0.6, 0, 0, 30)
	record.TextStrokeTransparency = 0.5
	record.TextColor3 = Theme.GOLD
	record.Visible = false
	Theme.limit(record, Vector2.new(240, 26), Vector2.new(560, 36))

	return {
		update = function(now: number)
			local inRace = ctx.meBool(P.InRace, false)
			local phase = ctx.phase()
			local text = ""
			local color = Theme.TEXT
			if inRace and phase == Phase.Countdown then
				local endsAt = ctx.roundNumber(R.PhaseEndsAt, 0)
				if endsAt > 0 then
					-- No mínimo 1: se o relógio passar do fim antes da fase mudar, não mostra 0.
					text = tostring(math.max(1, math.ceil(endsAt - now)))
				end
			elseif inRace and phase == Phase.Racing then
				local startAt = ctx.roundNumber(R.RaceStartAt, 0)
				if startAt > 0 and now >= startAt and now - startAt < GO_SECONDS then
					text = "VAI!"
					color = Theme.GREEN
				end
			end
			-- Recorde só na contagem, e só com dados salvos funcionando (DataStatus "off" = nada).
			local best = ctx.meNumber(Names.Player.PersonalBest, -1)
			local showRecord = inRace
				and phase == Phase.Countdown
				and best >= 0
				and ctx.meString(Names.Player.DataStatus, "ok") ~= "off"
			if showRecord then
				Theme.setText(record, "Seu recorde: " .. Format.time(best))
			end
			Theme.setVisible(record, showRecord)
			Theme.setVisible(label, text ~= "")
			if text ~= "" then
				Theme.setText(label, text)
				Theme.setColor(label, color)
			end
		end,
	}
end

return Countdown
