--!strict
-- Durante a corrida: checkpoint atual, prazo depois da 1ª chegada, aviso de quem chegou e
-- "Aguardando os outros" para quem já chegou.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format") :: ModuleScript)
local Theme = require(script.Parent.Theme)

local RaceHud = {}

local ANNOUNCE_SECONDS = 3
local SCAN_INTERVAL = 0.25 -- varrer os jogadores 4x por segundo basta e poupa quadro

local function makeLine(gui: ScreenGui, name: string, y: number, maxSize: number): TextLabel
	local label = Theme.label(gui, name, maxSize)
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, y)
	label.Size = UDim2.new(0.5, 0, 0, 28)
	label.TextStrokeTransparency = 0.5
	label.Visible = false
	Theme.limit(label, Vector2.new(220, 24), Vector2.new(560, 34))
	return label
end

function RaceHud.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local R = State.RoundAttr
	local P = State.PlayerAttr
	local Phase = State.Phase
	local localPlayer = ctx.player

	-- Abaixo da barra do topo (8 + 48 de altura), empilhados.
	local checkpointLine = makeLine(gui, "CheckpointLine", 62, 22)
	local deadlineLine = makeLine(gui, "DeadlineLine", 92, 24)
	local announceLine = makeLine(gui, "AnnounceLine", 122, 20)
	deadlineLine.TextColor3 = Theme.RED
	announceLine.TextColor3 = Theme.GOLD

	local waiting = Theme.label(gui, "WaitingLine", 28)
	waiting.AnchorPoint = Vector2.new(0.5, 0.5)
	waiting.Position = UDim2.new(0.5, 0, 0.45, 0)
	waiting.Size = UDim2.new(0.6, 0, 0, 40)
	waiting.TextStrokeTransparency = 0.5
	waiting.Visible = false
	Theme.limit(waiting, Vector2.new(240, 36), Vector2.new(600, 48))

	local announced: { [number]: boolean } = {} -- quem já foi anunciado nesta rodada
	local lastRoundId = -1
	local queue: { string } = {}
	local currentUntil = 0
	local lastScan = -math.huge

	local function scanFinishers()
		for _, other in Players:GetPlayers() do
			if other ~= localPlayer and not announced[other.UserId] then
				local place = other:GetAttribute(P.Place)
				-- Só anuncia com a colocação já gravada: "chegou em 0º" seria pior que atrasar.
				if
					other:GetAttribute(P.InRace) == true
					and other:GetAttribute(P.Finished) == true
					and type(place) == "number"
					and place >= 1
				then
					announced[other.UserId] = true
					table.insert(queue, other.DisplayName .. " chegou em " .. Format.ordinal(place) .. "!")
				end
			end
		end
	end

	return {
		update = function(now: number)
			local phase = ctx.phase()
			local inRace = ctx.meBool(P.InRace, false)
			local racing = inRace and phase == Phase.Racing
			local finished = ctx.meBool(P.Finished, false)

			-- Rodada nova: esquece quem já foi anunciado.
			local roundId = ctx.roundNumber(R.RoundId, 0)
			if roundId ~= lastRoundId then
				lastRoundId = roundId
				announced = {}
				queue = {}
				currentUntil = 0
			end

			-- Com a linha do parceiro na tela (30 px), prazo e aviso descem.
			local shift = if ctx.flags.partnerLine then 30 else 0
			if deadlineLine.Position.Y.Offset ~= 92 + shift then
				deadlineLine.Position = UDim2.new(0.5, 0, 0, 92 + shift)
				announceLine.Position = UDim2.new(0.5, 0, 0, 122 + shift)
				waiting.Position = UDim2.new(0.5, 0, if shift > 0 then 0.56 else 0.45, 0)
			end

			if not racing then
				Theme.setVisible(checkpointLine, false)
				Theme.setVisible(deadlineLine, false)
				Theme.setVisible(announceLine, false)
				Theme.setVisible(waiting, false)
				queue = {}
				currentUntil = 0
				return
			end

			local deadline = ctx.roundNumber(R.Deadline, 0)
			local firstFinish = ctx.roundNumber(R.FirstFinishAt, 0)
			local remaining = deadline - now

			-- Checkpoint (some depois de chegar).
			if finished then
				Theme.setVisible(checkpointLine, false)
			else
				local total = ctx.roundNumber(R.CheckpointCount, 0)
				local current = ctx.meNumber(P.Checkpoint, 0)
				Theme.setText(checkpointLine, string.format("Checkpoint %d/%d", current, total))
				Theme.setVisible(checkpointLine, true)
			end

			-- Prazo curto depois da 1ª chegada, em vermelho, para quem ainda corre.
			if not finished and firstFinish > 0 and deadline > 0 then
				Theme.setText(deadlineLine, "Restam " .. Format.clock(remaining) .. "!")
				Theme.setVisible(deadlineLine, true)
			else
				Theme.setVisible(deadlineLine, false)
			end

			-- Quem já chegou espera os outros.
			if finished then
				local text = "Aguardando os outros…"
				if deadline > now then
					text ..= " " .. Format.clock(remaining)
				end
				Theme.setText(waiting, text)
				Theme.setVisible(waiting, true)
			else
				Theme.setVisible(waiting, false)
			end

			-- Avisos de chegada de outros corredores, um de cada vez por 3 s.
			if now - lastScan >= SCAN_INTERVAL or now < lastScan then
				lastScan = now
				scanFinishers()
			end
			if now >= currentUntil then
				local nextText = table.remove(queue, 1)
				if nextText then
					Theme.setText(announceLine, nextText)
					currentUntil = now + ANNOUNCE_SECONDS
					Theme.setVisible(announceLine, true)
				else
					Theme.setVisible(announceLine, false)
				end
			end
		end,
	}
end

return RaceHud
