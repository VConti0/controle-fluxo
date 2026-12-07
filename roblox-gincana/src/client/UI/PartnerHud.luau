--!strict
-- Linha do parceiro de dupla durante a corrida, abaixo do "Checkpoint k/N":
--   "Parceiro: Bia · CP 3/5"  /  "Bia chegou · 0:58.10"  /  "Bia saiu".
-- O parceiro desta corrida vem do atributo PartnerUserId (escrito pelo RoundService); o progresso
-- dele, dos atributos replicados Checkpoint, Finished e FinishTime. Sem dupla, a linha não aparece.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format") :: ModuleScript)
local Theme = require(script.Parent.Theme)

local PartnerHud = {}

PartnerHud.LINE_Y = 92 -- logo abaixo da linha de checkpoint (62 + 30)

function PartnerHud.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local R = State.RoundAttr
	local P = State.PlayerAttr
	local Phase = State.Phase

	local line = Theme.label(gui, "PartnerLine", 20)
	line.AnchorPoint = Vector2.new(0.5, 0)
	line.Position = UDim2.new(0.5, 0, 0, PartnerHud.LINE_Y)
	line.Size = UDim2.new(0.5, 0, 0, 28)
	line.TextStrokeTransparency = 0.5
	line.Visible = false
	Theme.limit(line, Vector2.new(220, 24), Vector2.new(560, 34))

	local lastName = "Parceiro"

	return {
		update = function(_now: number)
			local partnerId = math.floor(ctx.meNumber(P.PartnerUserId, 0))
			local show = partnerId ~= 0 and ctx.meBool(P.InRace, false) and ctx.phase() == Phase.Racing
			ctx.flags.partnerLine = show
			if not show then
				Theme.setVisible(line, false)
				return
			end

			local partner = Players:GetPlayerByUserId(partnerId)
			local text: string
			if partner == nil then
				text = lastName .. " saiu"
			else
				lastName = partner.DisplayName
				local finishTime = partner:GetAttribute(P.FinishTime)
				if partner:GetAttribute(P.Finished) == true then
					text = lastName .. " chegou"
					if type(finishTime) == "number" and finishTime >= 0 then
						text ..= " · " .. Format.time(finishTime)
					end
				else
					local checkpoint = partner:GetAttribute(P.Checkpoint)
					local total = ctx.roundNumber(R.CheckpointCount, 0)
					text = "Parceiro: " .. lastName
					if type(checkpoint) == "number" then
						text ..= string.format(" · CP %d/%d", checkpoint, total)
					end
				end
			end
			Theme.setText(line, text)
			Theme.setVisible(line, true)
		end,
	}
end

return PartnerHud
