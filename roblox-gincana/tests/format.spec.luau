-- Formatação de textos da tela: tempos, relógio, ordinais e nomes.

local Format = require("../src/shared/Logic/Format")

local tests = {}

tests["time: zero"] = function()
	assert(Format.time(0) == "0:00.00", Format.time(0))
end

tests["time: 59.999 arredonda e vira minuto"] = function()
	assert(Format.time(59.999) == "1:00.00", Format.time(59.999))
end

tests["time: 62.35 mantem centesimos"] = function()
	assert(Format.time(62.35) == "1:02.35", Format.time(62.35))
end

tests["time: 58.1"] = function()
	assert(Format.time(58.1) == "0:58.10", Format.time(58.1))
end

tests["time: uma hora ou mais"] = function()
	assert(Format.time(3600) == "1:00:00.00", Format.time(3600))
	assert(Format.time(3725.5) == "1:02:05.50", Format.time(3725.5))
end

tests["time: negativo vira zero"] = function()
	assert(Format.time(-1) == "0:00.00", Format.time(-1))
end

tests["clock: arredonda para cima"] = function()
	assert(Format.clock(31.2) == "0:32", Format.clock(31.2))
	assert(Format.clock(32) == "0:32", Format.clock(32))
	assert(Format.clock(0.01) == "0:01", Format.clock(0.01))
end

tests["clock: zero e negativo"] = function()
	assert(Format.clock(0) == "0:00", Format.clock(0))
	assert(Format.clock(-5) == "0:00", Format.clock(-5))
end

tests["clock: minutos e horas"] = function()
	assert(Format.clock(72) == "1:12", Format.clock(72))
	assert(Format.clock(3600) == "1:00:00", Format.clock(3600))
end

tests["ordinal"] = function()
	assert(Format.ordinal(1) == "1º", Format.ordinal(1))
	assert(Format.ordinal(3) == "3º", Format.ordinal(3))
	assert(Format.ordinal(50) == "50º", Format.ordinal(50))
	assert(Format.ordinal(0) == "–", Format.ordinal(0))
end

tests["names: vazio, um, dois e tres"] = function()
	assert(Format.names({}) == "")
	assert(Format.names({ "Ana" }) == "Ana")
	assert(Format.names({ "Ana", "Bia" }) == "Ana & Bia")
	assert(Format.names({ "Ana", "Bia", "Cid" }) == "Ana, Bia & Cid")
end

return tests
