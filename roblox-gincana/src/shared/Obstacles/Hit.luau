--!strict
-- Testes geométricos de perigo e de pad, feitos no cliente com a pose que ele acabou de
-- desenhar. Módulo puro: recebe CFrame/Vector3 prontos e usa só métodos e aritmética
-- (o Lune não tem Vector3 global, então nenhuma função cria vetor).
--
-- O personagem é amostrado em 3 pontos: pés (raiz - 2.5), raiz e cabeça (raiz + 2).

local Hit = {}

local FEET_DROP = 2.5
local HEAD_RISE = 2

-- p no espaço da caixa: |x| <= size.X/2 + margin etc.
function Hit.pointInBox(cf: CFrame, size: Vector3, p: Vector3, margin: number): boolean
	local lp = cf:PointToObjectSpace(p)
	return math.abs(lp.X) <= size.X / 2 + margin
		and math.abs(lp.Y) <= size.Y / 2 + margin
		and math.abs(lp.Z) <= size.Z / 2 + margin
end

-- Algum dos 3 pontos do personagem dentro da caixa.
function Hit.characterInBox(cf: CFrame, size: Vector3, rootPos: Vector3, margin: number): boolean
	-- Deslocar o ponto `dy` no eixo Y do mundo muda o ponto local em dy * (linha Y da rotação),
	-- o que evita construir um Vector3 aqui. O eixo Z do objeto é o oposto de LookVector.
	local base = cf:PointToObjectSpace(rootPos)
	local rx, ry, rz = cf.RightVector.Y, cf.UpVector.Y, -cf.LookVector.Y
	local hx, hy, hz = size.X / 2 + margin, size.Y / 2 + margin, size.Z / 2 + margin
	for _, dy in { -FEET_DROP, 0, HEAD_RISE } do
		if
			math.abs(base.X + dy * rx) <= hx
			and math.abs(base.Y + dy * ry) <= hy
			and math.abs(base.Z + dy * rz) <= hz
		then
			return true
		end
	end
	return false
end

-- Prensa: raiz na projeção XZ da cabeça (encolhida 0,5 de cada lado), o fundo da cabeça já a menos
-- de 2,5 acima da raiz (quase tocando a cabeça do personagem) e a raiz abaixo do TOPO da cabeça.
-- Usar o topo (e não o fundo) cobre o quadro perdido: com FPS baixo a cabeça pode passar da cabeça
-- do personagem para dentro dele num quadro só; raiz dentro da cabeça também esmaga. Quem está em pé
-- em cima da cabeça tem a raiz acima do topo e não é esmagado.
function Hit.pressCrushes(headCF: CFrame, headSize: Vector3, rootPos: Vector3): boolean
	local lp = headCF:PointToObjectSpace(rootPos)
	if math.abs(lp.X) > headSize.X / 2 - 0.5 or math.abs(lp.Z) > headSize.Z / 2 - 0.5 then
		return false
	end
	local bottom = headCF.Position.Y - headSize.Y / 2
	local top = headCF.Position.Y + headSize.Y / 2
	return rootPos.Y < top and bottom < rootPos.Y + 2.5
end

-- Trampolim: XZ dentro do topo (+0,5) e pés (raiz - 3) entre topo - 0,5 e topo + 1.
function Hit.onPad(padCF: CFrame, padSize: Vector3, rootPos: Vector3): boolean
	local lp = padCF:PointToObjectSpace(rootPos)
	if math.abs(lp.X) > padSize.X / 2 + 0.5 or math.abs(lp.Z) > padSize.Z / 2 + 0.5 then
		return false
	end
	local top = padCF.Position.Y + padSize.Y / 2
	local feet = rootPos.Y - 3
	return feet >= top - 0.5 and feet <= top + 1.0
end

return Hit
