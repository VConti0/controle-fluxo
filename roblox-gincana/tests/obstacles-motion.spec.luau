-- Curvas e horários dos obstáculos: bordas de fase, t negativo e a janela comum do piso que some.

local Motion = require("../src/shared/Obstacles/Motion")

local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-9)
end

local tests = {}

tests["cycle: fase e t negativo ficam em [0,1)"] = function()
	assert(near(Motion.cycle(0, 4, 0), 0))
	assert(near(Motion.cycle(1, 4, 0), 0.25))
	assert(near(Motion.cycle(4, 4, 0), 0), "periodo inteiro volta a 0")
	assert(near(Motion.cycle(1, 4, 0.5), 0.75))
	assert(near(Motion.cycle(3, 4, 0.5), 0.25), "fase empurra para além de 1")
	assert(near(Motion.cycle(-1, 4, 0), 0.75), "t negativo")
	assert(near(Motion.cycle(-5, 4, 0), 0.75))
	for _, t in { -7.3, -0.001, 0, 3.3, 100.01 } do
		local u = Motion.cycle(t, 3, 0.9)
		assert(u >= 0 and u < 1, `u fora de [0,1): {u}`)
	end
end

tests["shuttleAtEnd: troca nos limites do ciclo (travel 2, wait 1, C = 6)"] = function()
	-- s em [0,1): espera em A; [1,4): rumo a B e espera em B; [4,6): volta para A.
	assert(Motion.shuttleAtEnd(0, 2, 1, 0) == false)
	assert(Motion.shuttleAtEnd(0.999, 2, 1, 0) == false)
	assert(Motion.shuttleAtEnd(1, 2, 1, 0) == true, "borda inferior inclusiva")
	assert(Motion.shuttleAtEnd(3.999, 2, 1, 0) == true)
	assert(Motion.shuttleAtEnd(4, 2, 1, 0) == false, "borda superior exclusiva")
	assert(Motion.shuttleAtEnd(5.999, 2, 1, 0) == false)
	assert(Motion.shuttleAtEnd(6, 2, 1, 0) == false, "novo ciclo")
	assert(Motion.shuttleAtEnd(7, 2, 1, 0) == true)
end

tests["shuttleAtEnd: fase desloca e t negativo repete"] = function()
	-- phase 0.5 de um ciclo de 6 = 3 s adiantado.
	assert(Motion.shuttleAtEnd(0, 2, 1, 0.5) == true, "s = 3")
	assert(Motion.shuttleAtEnd(1, 2, 1, 0.5) == false, "s = 4")
	assert(Motion.shuttleAtEnd(-2.5, 2, 1, 0) == Motion.shuttleAtEnd(3.5, 2, 1, 0))
	assert(Motion.shuttleAtEnd(-4.5, 2, 1, 0) == Motion.shuttleAtEnd(1.5, 2, 1, 0))
end

tests["swingSign: metade do periodo para cada lado"] = function()
	assert(Motion.swingSign(0, 4, 0) == 1)
	assert(Motion.swingSign(1.999, 4, 0) == 1)
	assert(Motion.swingSign(2, 4, 0) == -1, "u = 0.5 ja e negativo")
	assert(Motion.swingSign(3.999, 4, 0) == -1)
	assert(Motion.swingSign(4, 4, 0) == 1)
	assert(Motion.swingSign(0, 4, 0.5) == -1, "fase 0.5")
	assert(Motion.swingSign(-1, 4, 0) == -1, "t negativo: u = 0.75")
end

tests["pressDrop e pressDanger: pontos de quebra"] = function()
	assert(near(Motion.pressDrop(0), 0))
	assert(near(Motion.pressDrop(0.075), 0.25), "(0.5)^2")
	assert(near(Motion.pressDrop(0.15), 1), "fim da descida")
	assert(near(Motion.pressDrop(0.34), 1), "parada embaixo")
	assert(near(Motion.pressDrop(0.35), 1), "inicio da subida ainda embaixo")
	assert(near(Motion.pressDrop(0.6), 0.5), "meio da subida")
	assert(near(Motion.pressDrop(0.85), 0))
	assert(near(Motion.pressDrop(0.99), 0))
	assert(Motion.pressDanger(0) == true)
	assert(Motion.pressDanger(0.3499) == true)
	assert(Motion.pressDanger(0.35) == false)
	assert(Motion.pressDanger(0.9) == false)
end

tests["vanishState: bordas de Solid, Warning e Gone"] = function()
	-- period 4, slot 0 de 2, onFraction 0.65: warn = min(0.15, 0.325) = 0.15
	assert(Motion.vanishState(0, 4, 0, 2, 0.65, 0) == "Solid")
	assert(Motion.vanishState(1.99, 4, 0, 2, 0.65, 0) == "Solid", "u = 0.4975 < 0.5")
	assert(Motion.vanishState(2, 4, 0, 2, 0.65, 0) == "Warning", "u = 0.5")
	assert(Motion.vanishState(2.59, 4, 0, 2, 0.65, 0) == "Warning")
	assert(Motion.vanishState(2.6, 4, 0, 2, 0.65, 0) == "Gone", "u = 0.65")
	assert(Motion.vanishState(3.99, 4, 0, 2, 0.65, 0) == "Gone")
	assert(Motion.vanishState(4, 4, 0, 2, 0.65, 0) == "Solid")
end

tests["vanishState: slot e fase deslocam a onda; t negativo"] = function()
	-- slot 1 de 2 comeca meio ciclo depois: em t=0 e w = 0.5 (Warning)
	assert(Motion.vanishState(0, 4, 1, 2, 0.65, 0) == "Warning")
	assert(Motion.vanishState(2, 4, 1, 2, 0.65, 0) == "Solid")
	assert(Motion.vanishState(0, 4, 0, 2, 0.65, 0.5) == "Warning", "fase equivale a slot")
	assert(Motion.vanishState(-2, 4, 0, 2, 0.65, 0) == Motion.vanishState(2, 4, 0, 2, 0.65, 0))
	-- aviso limitado a onFraction/2 quando o periodo e curto: warn = min(0.3, 0.15) = 0.15
	assert(Motion.vanishState(0.31, 2, 0, 1, 0.3, 0) == "Warning", "u = 0.155 ja e aviso")
	assert(Motion.vanishState(0.29, 2, 0, 1, 0.3, 0) == "Solid", "u = 0.145")
end

tests["vanishState: fileiras vizinhas sempre tem janela comum com OnFraction >= 1/Slots + 0.1"] = function()
	for slots = 2, 6 do
		for _, extra in { 0.1, 0.15, 0.25 } do
			local onFraction = 1 / slots + extra
			if onFraction > 0.9 then
				continue
			end
			for _, period in { 2, 4, 12 } do
				for _, phase in { 0, 0.37 } do
					for slot = 0, slots - 1 do
						local nextSlot = (slot + 1) % slots
						local both, steps = 0, 2000
						for i = 0, steps - 1 do
							local t = i / steps * period
							local a = Motion.vanishState(t, period, slot, slots, onFraction, phase)
							local b = Motion.vanishState(t, period, nextSlot, slots, onFraction, phase)
							-- Warning ainda tem colisao: so Gone deixa passar.
							if a ~= "Gone" and b ~= "Gone" then
								both += 1
							end
						end
						local fraction = both / steps
						assert(
							fraction >= extra - 0.01,
							`slots {slots} onFraction {onFraction} period {period} slot {slot}: janela comum {fraction}`
						)
					end
				end
			end
		end
	end
end

tests["vanishState: sem a regra do OnFraction a janela comum pode ser zero"] = function()
	-- Documenta por que a regra existe: 2 slots com onFraction 0.5 nunca coexistem.
	local both = 0
	for i = 0, 999 do
		local t = i / 1000 * 4
		local a = Motion.vanishState(t, 4, 0, 2, 0.5, 0)
		local b = Motion.vanishState(t, 4, 1, 2, 0.5, 0)
		if a ~= "Gone" and b ~= "Gone" then
			both += 1
		end
	end
	assert(both == 0, `esperava 0, veio {both}`)
end

tests["fallingState: Idle, Shaking, Fallen e volta a Idle"] = function()
	assert(Motion.fallingState(nil, 0.8, 4) == "Idle")
	assert(Motion.fallingState(-0.05, 0.8, 4) == "Shaking", "relogio levemente atrasado")
	assert(Motion.fallingState(0, 0.8, 4) == "Shaking")
	assert(Motion.fallingState(0.799, 0.8, 4) == "Shaking")
	assert(Motion.fallingState(0.8, 0.8, 4) == "Fallen")
	assert(Motion.fallingState(4.799, 0.8, 4) == "Fallen")
	assert(Motion.fallingState(4.8, 0.8, 4) == "Idle")
	assert(Motion.fallingState(100, 0.8, 4) == "Idle")
end

tests["pushOut: janela de fora e fase"] = function()
	-- Reach 12, OutSpeed 6 (2 s), BackSpeed 4 (3 s), Wait 1, HoldOut 1: ciclo 7 s; fora em [1, 4).
	local p = { Wait = 1, Reach = 12, OutSpeed = 6, HoldOut = 1, BackSpeed = 4 }
	assert(Motion.pushCycle(p) == 7)
	assert(Motion.pushOut(0, p) == false)
	assert(Motion.pushOut(0.999, p) == false)
	assert(Motion.pushOut(1, p) == true)
	assert(Motion.pushOut(3.999, p) == true)
	assert(Motion.pushOut(4, p) == false)
	assert(Motion.pushOut(6.999, p) == false)
	assert(Motion.pushOut(8.5, p) == true, "proximo ciclo")
	assert(Motion.pushOut(-5.5, p) == true, "t negativo = t + 7")
	local shifted = { Wait = 1, Reach = 12, OutSpeed = 6, HoldOut = 1, BackSpeed = 4, Phase = 1 / 7 }
	assert(Motion.pushOut(0, shifted) == true, "fase de 1 s")
end

tests["laserOn e sweep"] = function()
	assert(Motion.laserOn(0, 0.5) == true)
	assert(Motion.laserOn(0.4999, 0.5) == true)
	assert(Motion.laserOn(0.5, 0.5) == false)
	assert(near(Motion.sweep(0), 0))
	assert(near(Motion.sweep(0.25), 0.5))
	assert(near(Motion.sweep(0.5), 1))
	assert(near(Motion.sweep(0.75), 0.5))
	assert(near(Motion.sweep(0.9999999), 0, 1e-6))
end

tests["approach: aproxima sem passar do alvo"] = function()
	assert(near(Motion.approach(0, 10, 3), 3))
	assert(near(Motion.approach(9, 10, 3), 10), "nao ultrapassa")
	assert(near(Motion.approach(10, 10, 3), 10))
	assert(near(Motion.approach(5, -10, 3), 2), "desce")
	assert(near(Motion.approach(-9, -10, 3), -10))
	assert(near(Motion.approach(1, 2, 0), 1), "passo zero")
end

tests["approach2: limita pelo comprimento do vetor"] = function()
	local x, z = Motion.approach2(0, 0, 3, 4, 2.5)
	assert(near(x, 1.5) and near(z, 2), `{x}, {z}`)
	x, z = Motion.approach2(0, 0, 3, 4, 5)
	assert(near(x, 3) and near(z, 4), "chega exato")
	x, z = Motion.approach2(0, 0, 3, 4, 100)
	assert(near(x, 3) and near(z, 4), "nao passa")
	x, z = Motion.approach2(10, 0, 0, 0, 4)
	assert(near(x, 6) and near(z, 0), "freia")
	x, z = Motion.approach2(1, 1, 1, 1, 0)
	assert(near(x, 1) and near(z, 1), "ja no alvo com passo zero")
	-- aceleracao igual em qualquer direcao: 10 passos de 1 chegam a distancia 10
	x, z = 0, 0
	for _ = 1, 10 do
		x, z = Motion.approach2(x, z, 6, 8, 1)
	end
	assert(near(x, 6) and near(z, 8), `{x}, {z}`)
end

tests["fanVelocity: sobe com Accel menor que a gravidade e para em Strength"] = function()
	-- Simula o laço do cliente: grava a velocidade, depois a física tira g*dt.
	local g, dt = 196.2, 1 / 60
	local vy, height = 0, 0
	for _ = 1, 60 do
		local set = Motion.fanVelocity(vy, 40, 120, g, dt)
		height += set * dt
		vy = set - g * dt
	end
	assert(near(vy, 40, 1e-6), `velocidade depois de 1 s: {vy}`)
	assert(height > 25, `subiu só {height} em 1 s`)
	-- sem compensação (gravidade 0 na conta) o personagem cairia
	vy = 0
	for _ = 1, 60 do
		vy = Motion.fanVelocity(vy, 40, 120, 0, dt) - g * dt
	end
	assert(vy < 0, "a conta sem gravidade não sustenta")
	-- entrando rápido de cima para baixo: freia com Accel líquida
	vy = -30
	local set = Motion.fanVelocity(vy, 40, 120, g, dt)
	assert(near(set - g * dt, -30 + 120 * dt, 1e-9))
	-- gravidade baixa (Station): a mesma aceleração líquida
	assert(near(Motion.fanVelocity(0, 40, 120, 80, dt) - 80 * dt, 2, 1e-9))
end

tests["pendulumAngularSpeed: rad/s, 10% de folga"] = function()
	-- Angle 55, Period 3: 110 graus em 1.5 s = 73.33 graus/s = 1.2799 rad/s; x1.1
	local expected = math.rad(110) / 1.5 * 1.1
	assert(near(Motion.pendulumAngularSpeed(55, 3), expected, 1e-12))
	assert(Motion.pendulumAngularSpeed(55, 3) < 3, "rad/s, nao graus/s")
	assert(near(Motion.pendulumAngularSpeed(10, 1.5), math.rad(20) / 0.75 * 1.1, 1e-12))
end

return tests
