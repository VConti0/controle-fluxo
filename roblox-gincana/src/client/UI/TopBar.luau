--!strict
-- Barra do topo (centro): a linha principal de estado, para todos os jogadores.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Format = require(Shared:WaitForChild("Logic"):WaitForChild("Format") :: ModuleScript)
local Names = require(script.Parent.Names)
local Theme = require(script.Parent.Theme)

local TopBar = {}

function TopBar.new(gui: ScreenGui, ctx: Theme.Context): Theme.Part
	local R = State.RoundAttr
	local P = State.PlayerAttr
	local Phase = State.Phase

	-- Fica no centro e estreito: o canto superior esquerdo é do menu do Roblox.
	local bar = Theme.panel(gui, "TopBar")
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 8)
	bar.Size = UDim2.new(0.5, 0, 0, 48)
	Theme.limit(bar, Vector2.new(240, 44), Vector2.new(560, 64))

	local text = Theme.label(bar, "Text", 24)
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.new(0.5, 0, 0.5, 0)
	text.Size = UDim2.new(1, -16, 1, -8)

	local function mapLine(): string
		local map = ctx.roundString(R.MapDisplayName, "")
		local variant = ctx.roundString(R.VariantName, "")
		if map ~= "" and variant ~= "" then
			return map .. " · " .. variant
		end
		return map
	end

	-- Tempo restante da rodada em curso, quando o servidor já definiu o prazo.
	local function raceRemaining(now: number): string
		local deadline = ctx.roundNumber(R.Deadline, 0)
		if deadline > now then
			return " · " .. Format.clock(deadline - now)
		end
		return ""
	end

	local function compute(now: number): string
		local phase = ctx.phase()
		local queued = ctx.meBool(P.Queued, false)
		local inRace = ctx.meBool(P.InRace, false)
		local finished = ctx.meBool(P.Finished, false)
		local midRound = phase == Phase.Loading or phase == Phase.Countdown or phase == Phase.Racing

		if phase == Phase.Results then
			local map = ctx.roundString(R.MapDisplayName, "")
			if map ~= "" then
				return "Resultado — " .. map
			end
			return "Resultado"
		end

		if inRace and midRound then
			if phase ~= Phase.Racing then
				local line = mapLine()
				return if line ~= "" then line else "Preparando a largada"
			end
			if finished then
				local place = ctx.meNumber(P.Place, 0)
				local finishTime = ctx.meNumber(P.FinishTime, -1)
				-- Dupla em "o segundo chega": quem chegou primeiro espera o parceiro (Place ainda 0).
				local partner = Players:GetPlayerByUserId(math.floor(ctx.meNumber(P.PartnerUserId, 0)))
				if place < 1 and partner ~= nil and partner:GetAttribute(P.Finished) ~= true then
					local deadline = ctx.roundNumber(R.Deadline, 0)
					local waiting = "Você chegou! Esperando " .. partner.DisplayName .. "…"
					if deadline > now then
						waiting ..= " " .. Format.clock(deadline - now)
					end
					return waiting
				end
				local parts = "Você chegou!"
				if place >= 1 then
					parts ..= " " .. Format.ordinal(place)
				end
				if finishTime >= 0 then
					parts ..= " · " .. Format.time(finishTime)
				end
				return parts
			end
			local startAt = ctx.roundNumber(R.RaceStartAt, 0)
			local elapsed = if startAt > 0 then math.max(0, now - startAt) else 0
			-- Décimos no relógio ao vivo (corta o último dígito dos centésimos): fica menos
			-- agitado de ler do que centésimos piscando.
			local full = Format.time(elapsed)
			return string.sub(full, 1, -2)
		end

		if midRound then
			if queued then
				return "Rodada em andamento — você entra na próxima" .. raceRemaining(now)
			end
			return "Corrida em andamento"
		end

		if phase == Phase.Intermission then
			local endsAt = ctx.roundNumber(R.PhaseEndsAt, 0)
			local clock = if endsAt > 0 then Format.clock(endsAt - now) else ""
			if queued then
				local variant = ctx.roundString(R.VariantName, "")
				local line = "Próxima rodada em " .. clock
				if clock == "" then
					line = "Próxima rodada"
				end
				-- Com votação aberta o mapa e a variação ainda não estão decididos.
				local options = math.floor(ctx.roundNumber(Names.Round.VoteOptionCount, 0))
				if options >= 2 then
					return if clock == "" then "Vote no próximo mapa" else "Vote no próximo mapa · " .. clock
				elseif options == 1 then
					local mapName = ctx.roundString(Names.voteAttr("MapName", 1), "")
					variant = ctx.roundString(Names.voteAttr("VariantName", 1), "")
					if mapName ~= "" then
						line ..= " · " .. mapName
					end
				end
				if variant ~= "" then
					line ..= " · " .. variant
				end
				return line
			end
			if clock == "" then
				return "Gincana: próxima rodada"
			end
			return "Gincana: próxima rodada em " .. clock
		end

		-- Waiting, ou atributos que ainda não chegaram.
		if queued then
			return "Esperando jogadores na gincana"
		end
		return "Ninguém na gincana — aperte Entrar"
	end

	return {
		update = function(now: number)
			Theme.setText(text, compute(now))
		end,
	}
end

return TopBar
