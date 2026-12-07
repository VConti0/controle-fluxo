-- Física de pulo usada pelo validador de travessia (docs/equipe1-pista.md, seção 4).
-- Módulo puro: só aritmética, sem Roblox.

local jump = {}

-- Padrões do Roblox e do contrato (seção 5): Humanoid.WalkSpeed, JumpHeight, Workspace.Gravity.
jump.WALK_SPEED = 16
jump.JUMP_HEIGHT = 7.2
jump.GRAVITY = 196.2
-- Folga para reação humana, pulo atrasado e o tamanho do pé (ignorado de propósito, a favor da segurança).
jump.GAP_MARGIN = 0.75
jump.RISE_MARGIN = 0.7

-- Velocidade vertical de saída do pulo normal. Com JumpHeight fixo, gravidade menor
-- dá velocidade menor mas o mesmo pico; o alcance horizontal cresce porque o voo dura mais.
function jump.takeoffSpeed(gravity: number?): number
	local g = gravity or jump.GRAVITY
	return math.sqrt(2 * g * jump.JUMP_HEIGHT)
end

-- Alcance horizontal até pousar numa altura `dh` acima da partida (negativo = abaixo).
-- `launch` troca a velocidade de saída (trampolim: RouteLaunch; 0 = só queda, como sair de uma corrente
-- de ar). `vh` troca a velocidade horizontal (esteira ou tronco contra o pulo: 16 - deriva).
-- Zero se o pico não chega a `dh`.
function jump.reach(dh: number, gravity: number?, launch: number?, vh: number?): number
	local g = gravity or jump.GRAVITY
	local v0 = launch or jump.takeoffSpeed(g)
	local discriminant = v0 * v0 - 2 * g * dh
	if discriminant < 0 then
		return 0
	end
	return math.max(vh or jump.WALK_SPEED, 0) * (v0 + math.sqrt(discriminant)) / g
end

-- Maior subida permitida (com a folga).
function jump.maxRise(gravity: number?, launch: number?): number
	local g = gravity or jump.GRAVITY
	local v0 = launch or jump.takeoffSpeed(g)
	return jump.RISE_MARGIN * v0 * v0 / (2 * g)
end

-- Maior vão permitido para uma diferença de altura `dh`; nil se a subida já é demais.
function jump.maxGap(dh: number, gravity: number?, launch: number?, vh: number?): number?
	if dh > jump.maxRise(gravity, launch) + 1e-9 then
		return nil
	end
	return jump.GAP_MARGIN * jump.reach(dh, gravity, launch, vh)
end

function jump.canJump(gap: number, dh: number, gravity: number?, launch: number?, vh: number?): boolean
	local limit = jump.maxGap(dh, gravity, launch, vh)
	return limit ~= nil and gap <= limit + 1e-9
end

return jump
