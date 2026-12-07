--!strict
-- Horários e curvas de movimento dos obstáculos cíclicos. Módulo puro: só números e
-- strings, para que servidor e clientes calculem a mesma pose a partir do mesmo relógio.
-- Todos os tempos em segundos; `u` é a fase normalizada em [0, 1).

local Motion = {}

export type PushParams = {
	Wait: number,
	Reach: number, -- |Offset|, em studs
	OutSpeed: number,
	HoldOut: number,
	BackSpeed: number,
	Phase: number?,
}

-- O `%` do Luau devolve resultado não negativo para divisor positivo, então t negativo funciona.
function Motion.cycle(t: number, period: number, phase: number): number
	return (t / period + phase) % 1
end

-- Vaivém com pausa nas pontas: verdadeiro quando o alvo é a ponta B.
function Motion.shuttleAtEnd(t: number, travel: number, wait: number, phase: number): boolean
	local full = 2 * (travel + wait)
	local s = Motion.cycle(t, full, phase) * full
	return s >= wait and s < 2 * wait + travel
end

function Motion.swingSign(t: number, period: number, phase: number): number
	if Motion.cycle(t, period, phase) < 0.5 then
		return 1
	end
	return -1
end

-- 0 = prensa no alto, 1 = embaixo.
function Motion.pressDrop(u: number): number
	if u < 0.15 then
		local x = u / 0.15
		return x * x
	elseif u < 0.35 then
		return 1
	elseif u < 0.85 then
		return 1 - (u - 0.35) / 0.5
	end
	return 0
end

function Motion.pressDanger(u: number): boolean
	return u < 0.35
end

-- Piso que some em ondas: cada fileira (slot) usa a onda deslocada de slot/slots.
-- Warning ainda colide; só Gone deixa passar.
function Motion.vanishState(
	t: number,
	period: number,
	slot: number,
	slots: number,
	onFraction: number,
	phase: number
): "Solid" | "Warning" | "Gone"
	local w = (t / period + phase - slot / slots) % 1
	local warn = math.min(0.6 / period, onFraction / 2)
	if w < onFraction - warn then
		return "Solid"
	elseif w < onFraction then
		return "Warning"
	end
	return "Gone"
end

-- `since` = GetServerTimeNow() - TriggeredAt, ou nil se ninguém pisou ainda.
-- Relógio do cliente pode atrasar um pouco: since levemente negativo conta como Shaking.
function Motion.fallingState(since: number?, delay: number, respawn: number): "Idle" | "Shaking" | "Fallen"
	if since == nil then
		return "Idle"
	elseif since < delay then
		return "Shaking"
	elseif since < delay + respawn then
		return "Fallen"
	end
	return "Idle"
end

function Motion.pushCycle(p: PushParams): number
	return p.Wait + p.Reach / p.OutSpeed + p.HoldOut + p.Reach / p.BackSpeed
end

-- Verdadeiro enquanto o bloco deve estar (ou ir) para fora.
function Motion.pushOut(t: number, p: PushParams): boolean
	local full = Motion.pushCycle(p)
	local s = Motion.cycle(t, full, p.Phase or 0) * full
	return s >= p.Wait and s < p.Wait + p.Reach / p.OutSpeed + p.HoldOut
end

function Motion.laserOn(u: number, onFraction: number): boolean
	return u < onFraction
end

-- 0 -> 1 -> 0 suave ao longo do ciclo.
function Motion.sweep(u: number): number
	return 0.5 - 0.5 * math.cos(2 * math.pi * u)
end

-- Aproxima `current` de `target` em no máximo `maxDelta` (aceleração * dt), sem passar do alvo.
function Motion.approach(current: number, target: number, maxDelta: number): number
	if current < target then
		return math.min(current + maxDelta, target)
	end
	return math.max(current - maxDelta, target)
end

-- O mesmo em 2D (gelo: velocidade horizontal). O passo é limitado pelo COMPRIMENTO do vetor, então a
-- aceleração é a mesma em qualquer direção.
function Motion.approach2(x: number, z: number, targetX: number, targetZ: number, maxDelta: number): (number, number)
	local dx, dz = targetX - x, targetZ - z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance <= maxDelta then
		return targetX, targetZ
	end
	local k = maxDelta / distance
	return x + dx * k, z + dz * k
end

-- Ventilador: velocidade vertical a gravar no personagem dentro da Zone, antes do passo de física.
-- O passo seguinte tira `gravity * dt`; por isso a conta soma essa parte de volta, e `accel` vira a
-- aceleração LÍQUIDA rumo a `strength`. Sem a compensação, com Accel 120 < g 196 o personagem
-- nunca subiria (a física tiraria mais do que o ventilador põe).
function Motion.fanVelocity(vy: number, strength: number, accel: number, gravity: number, dt: number): number
	return Motion.approach(vy, strength, accel * dt) + gravity * dt
end

-- Pêndulo: velocidade (rad/s!) do servo da dobradiça. O balanço vai de -Angle a +Angle (2*Angle graus)
-- em meio período; 10% a mais para o servo chegar antes da troca de alvo.
function Motion.pendulumAngularSpeed(angleDegrees: number, period: number): number
	return math.rad(2 * angleDegrees) / (period / 2) * 1.1
end

return Motion
