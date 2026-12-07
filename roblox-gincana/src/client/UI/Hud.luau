--!strict
-- Monta a ScreenGui "GincanaHud" e roda o único RenderStepped que atualiza todas as partes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared:WaitForChild("Net"):WaitForChild("State") :: ModuleScript)
local Theme = require(script.Parent.Theme)
local TopBar = require(script.Parent.TopBar)
local QueueButton = require(script.Parent.QueueButton)
local Countdown = require(script.Parent.Countdown)
local RaceHud = require(script.Parent.RaceHud)
local Results = require(script.Parent.Results)
local Scoreboard = require(script.Parent.Scoreboard)
local FallFlash = require(script.Parent.FallFlash)
local VotePanel = require(script.Parent.VotePanel)
local DuoPanel = require(script.Parent.DuoPanel)
local PartnerHud = require(script.Parent.PartnerHud)
local Spectate = require(script.Parent.Spectate)

local Hud = {}

local gui: ScreenGui? = nil
local started = false
local wantedVisible = true -- setVisible pode ser chamado antes de a tela existir

-- Leituras tolerantes: o RoundState e os atributos do jogador podem ainda não ter replicado.
local function makeContext(player: Player): Theme.Context
	local function roundValue(name: string): any
		local folder = ReplicatedStorage:FindFirstChild(State.ROUND_STATE_FOLDER)
		if folder then
			return folder:GetAttribute(name)
		end
		return nil
	end
	local ctx: Theme.Context
	ctx = {
		player = player,
		serverNow = function(): number
			return workspace:GetServerTimeNow()
		end,
		phase = function(): string
			local value = roundValue(State.RoundAttr.Phase)
			return if type(value) == "string" then value else State.Phase.Waiting
		end,
		roundNumber = function(name: string, default: number): number
			local value = roundValue(name)
			return if type(value) == "number" then value else default
		end,
		roundString = function(name: string, default: string): string
			local value = roundValue(name)
			return if type(value) == "string" then value else default
		end,
		meNumber = function(name: string, default: number): number
			local value = player:GetAttribute(name)
			return if type(value) == "number" then value else default
		end,
		meBool = function(name: string, default: boolean): boolean
			local value = player:GetAttribute(name)
			return if type(value) == "boolean" then value else default
		end,
		meString = function(name: string, default: string): string
			local value = player:GetAttribute(name)
			return if type(value) == "string" then value else default
		end,
		flags = { resultsOpen = false, scoreboardOpen = false, voteHeight = 0, partnerLine = false },
	}
	return ctx
end

local function build()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screen = Instance.new("ScreenGui")
	screen.Name = "GincanaHud"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	screen.DisplayOrder = 10
	screen.Enabled = wantedVisible
	screen.Parent = playerGui
	gui = screen

	local ctx = makeContext(player)

	-- Resultado antes do botão da fila e do placar: eles leem a bandeira resultsOpen.
	local builders: { { name: string, build: (ScreenGui, Theme.Context) -> Theme.Part } } = {
		{ name = "TopBar", build = TopBar.new },
		{ name = "RaceHud", build = RaceHud.new },
		{ name = "Countdown", build = Countdown.new },
		{ name = "Results", build = Results.new },
		-- VotePanel antes de DuoPanel: o convite e os avisos descem por baixo da votação.
		{ name = "VotePanel", build = VotePanel.new },
		{ name = "DuoPanel", build = DuoPanel.new },
		{ name = "PartnerHud", build = PartnerHud.new },
		{ name = "Spectate", build = Spectate.new },
		{ name = "QueueButton", build = QueueButton.new },
		{ name = "Scoreboard", build = Scoreboard.new },
		{ name = "FallFlash", build = FallFlash.new },
	}

	local parts: { { name: string, part: Theme.Part, failed: boolean } } = {}
	for _, entry in builders do
		-- Uma parte que falha ao montar não derruba as outras.
		local ok, result = pcall(entry.build, screen, ctx)
		if ok then
			table.insert(parts, { name = entry.name, part = result, failed = false })
		else
			warn("[Gincana] HUD: falha ao montar " .. entry.name .. ": " .. tostring(result))
		end
	end

	RunService.RenderStepped:Connect(function()
		local now = ctx.serverNow()
		for _, entry in parts do
			if not entry.failed then
				local ok, err = pcall(entry.part.update, now)
				if not ok then
					-- Desliga só a parte quebrada, para não repetir o erro 60 vezes por segundo.
					entry.failed = true
					warn("[Gincana] HUD: " .. entry.name .. " parou: " .. tostring(err))
				end
			end
		end
	end)
end

-- Não bloqueia quem chama: PlayerGui e atributos podem demorar a existir.
function Hud.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local ok, err = pcall(build)
		if not ok then
			warn("[Gincana] HUD não subiu: " .. tostring(err))
		end
	end)
end

-- O lobby de modos esconde a tela da gincana ao abrir outro modo.
function Hud.setVisible(visible: boolean)
	wantedVisible = visible
	local screen = gui
	if screen then
		screen.Enabled = visible
	end
end

return Hud
