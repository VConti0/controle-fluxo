--!strict
-- Piso que some em ondas, calculado no cliente pelo relógio da rodada: todos veem o mesmo piso, e o
-- que o jogador vê é exatamente o que o sustenta. O servidor não faz nada.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Obstacles = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles")
local Motion = require(Obstacles:WaitForChild("Motion"))
local Schema = require(Obstacles:WaitForChild("Schema"))

type Ctx = {
	root: Model,
	params: { [string]: any },
	elapsed: () -> number?,
	onStep: (fn: (dt: number) -> ()) -> (),
	own: (thing: Instance | RBXScriptConnection | () -> ()) -> (),
}

local BLINK_HZ = 6
local WARNING_TRANSPARENCY = 0.5
local GONE_TRANSPARENCY = 0.85

type TileState = {
	part: BasePart,
	slot: number,
	transparency: number,
	collide: boolean,
	key: string,
}

local DisappearingFloor = {}

function DisappearingFloor.start(ctx: Ctx)
	local params = ctx.params
	local period = params.Period :: number
	local slots = params.Slots :: number
	local onFraction = params.OnFraction :: number
	local phase = params.Phase :: number

	local tiles: { TileState } = {}
	for _, instance in Schema.partsNamed(ctx.root, "Tile") do
		local part = instance :: BasePart
		table.insert(tiles, {
			part = part,
			slot = part:GetAttribute("Slot") :: number,
			transparency = part.Transparency,
			collide = part.CanCollide,
			key = "Solid",
		})
	end

	local function apply(tile: TileState, key: string, transparency: number, collide: boolean)
		if tile.key == key then
			return
		end
		tile.key = key
		tile.part.Transparency = transparency
		tile.part.CanCollide = collide
	end

	ctx.onStep(function()
		-- Antes de existir RoundStart, fica na pose de repouso.
		local t = ctx.elapsed()
		for _, tile in tiles do
			if t == nil then
				apply(tile, "Solid", tile.transparency, tile.collide)
				continue
			end
			local state = Motion.vanishState(t, period, tile.slot, slots, onFraction, phase)
			if state == "Solid" then
				apply(tile, "Solid", tile.transparency, tile.collide)
			elseif state == "Warning" then
				-- Pisca entre o normal e meio transparente; continua sólido.
				local on = math.floor(t * BLINK_HZ * 2) % 2 == 0
				if on then
					apply(tile, "WarningA", tile.transparency, tile.collide)
				else
					apply(tile, "WarningB", math.max(tile.transparency, WARNING_TRANSPARENCY), tile.collide)
				end
			else
				apply(tile, "Gone", math.max(tile.transparency, GONE_TRANSPARENCY), false)
			end
		end
	end)

	ctx.own(function()
		for _, tile in tiles do
			tile.part.Transparency = tile.transparency
			tile.part.CanCollide = tile.collide
		end
	end)
end

return DisappearingFloor
