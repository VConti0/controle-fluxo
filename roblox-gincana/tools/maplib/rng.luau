-- Gerador pseudoaleatório com semente fixa (MINSTD). O mapa precisa sair igual a cada build,
-- então nada de math.random: quem quer variação usa maplib.rng(seed).

local MODULUS = 2147483647 -- 2^31 - 1
local FACTOR = 48271 -- 48271 * 2^31 cabe com folga nos 53 bits de um double

local rng = {}

export type Rng = {
	next: (self: Rng) -> number,
	range: (self: Rng, low: number, high: number) -> number,
	int: (self: Rng, low: number, high: number) -> number,
	pick: (self: Rng, list: { any }) -> any,
}

function rng.new(seed: number): Rng
	local state = math.floor(math.abs(seed)) % MODULUS
	if state == 0 then
		state = 1 -- zero travaria o gerador
	end
	local self = {} :: any
	-- Devolve um número em [0, 1).
	function self.next(_self: any): number
		state = (state * FACTOR) % MODULUS
		return (state - 1) / (MODULUS - 1)
	end
	function self.range(me: any, low: number, high: number): number
		return low + me:next() * (high - low)
	end
	-- Inteiro em [low, high], extremos incluídos.
	function self.int(me: any, low: number, high: number): number
		return low + math.floor(me:next() * (high - low + 1))
	end
	function self.pick(me: any, list: { any }): any
		return list[me:int(1, #list)]
	end
	return self :: Rng
end

return rng
