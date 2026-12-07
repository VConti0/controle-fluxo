-- Validador de travessia (docs/equipe1-pista.md, seção 4): confere se um mapa é atravessável por
-- quem pula de verdade e se cabe 50 jogadores. Devolve a lista de problemas (vazia = ok).
-- Só lê o que o maplib grava: atributos Route* nas peças, etiquetas e o KillY do modelo.

local roblox = require("@lune/roblox")
local jump = require("./jump")

local Vector3 = roblox.Vector3

local SWEEP_STEPS = 10 -- 11 posições: s = 0, 0.1 .. 1
local MIN_PASS_WIDTH = 24 -- largura útil de cada passo para 50 jogadores
local MIN_SAFE_WIDTH = 40 -- Checkpoint e Finish
local MIN_SAFE_DEPTH = 12
local KILL_CLEARANCE = 10 -- todo topo de rota fica pelo menos isto acima de KillY
local DETECT_HEIGHT = 14 -- altura da área de detecção (contrato, seção 2)
local BODY_HEIGHT = 5.5 -- altura do personagem: o corredor do pulo vai até isto acima do topo mais alto
local FLOOR_SKIN = 0.05 -- o corredor começa logo acima do topo mais baixo (o próprio piso não conta)
local RESPAWN_CLEARANCE = 6 -- distância mínima de obstáculo perigoso a um Checkpoint (reaparecer seguro)
local RESPAWN_HEIGHT = 8 -- altura acima do topo do Checkpoint onde a distância vale
local MAX_DRIFT_BACK = 10 -- esteira ou tronco contra o avanço: acima disso quase não se anda
local MAX_DRIFT_SIDE = 6
local EPS = 1e-6

type Rect = { minX: number, maxX: number, minZ: number, maxZ: number, minY: number, maxY: number }

-- O Vector3 do Lune é float32: a 400 studs da origem o canto de uma peça girada sai com erro de
-- ~3e-5 (413,00003 em vez de 413). Os mapas são medidos em milésimos de stud, então os cantos são
-- arredondados ao milésimo antes de comparar.
local function snap(v: number): number
	return math.round(v * 1000) / 1000
end

-- Caixa alinhada aos eixos (no mundo) de uma peça, mesmo girada.
local function aabbOf(part: any): Rect
	local cf, size = part.CFrame, part.Size
	local r = { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge, minY = math.huge, maxY = -math.huge }
	for sx = -1, 1, 2 do
		for sy = -1, 1, 2 do
			for sz = -1, 1, 2 do
				local p = cf:PointToWorldSpace(Vector3.new(sx * size.X / 2, sy * size.Y / 2, sz * size.Z / 2))
				local x, y, z = snap(p.X), snap(p.Y), snap(p.Z)
				r.minX, r.maxX = math.min(r.minX, x), math.max(r.maxX, x)
				r.minY, r.maxY = math.min(r.minY, y), math.max(r.maxY, y)
				r.minZ, r.maxZ = math.min(r.minZ, z), math.max(r.maxZ, z)
			end
		end
	end
	return r
end

local function shifted(r: Rect, dx: number, dy: number, dz: number): Rect
	return { minX = r.minX + dx, maxX = r.maxX + dx, minY = r.minY + dy, maxY = r.maxY + dy, minZ = r.minZ + dz, maxZ = r.maxZ + dz }
end

local function union(a: Rect, b: Rect): Rect
	return {
		minX = math.min(a.minX, b.minX), maxX = math.max(a.maxX, b.maxX),
		minY = math.min(a.minY, b.minY), maxY = math.max(a.maxY, b.maxY),
		minZ = math.min(a.minZ, b.minZ), maxZ = math.max(a.maxZ, b.maxZ),
	}
end

local function overlaps(a: Rect, b: Rect): boolean
	return a.minX < b.maxX - EPS and a.maxX > b.minX + EPS
		and a.minY < b.maxY - EPS and a.maxY > b.minY + EPS
		and a.minZ < b.maxZ - EPS and a.maxZ > b.minZ + EPS
end

-- Distância entre os retângulos em XZ (0 se encostam ou se sobrepõem).
local function gapBetween(a: Rect, b: Rect): number
	local dx = math.max(0, a.minX - b.maxX, b.minX - a.maxX)
	local dz = math.max(0, a.minZ - b.maxZ, b.minZ - a.maxZ)
	return math.sqrt(dx * dx + dz * dz)
end

local function fmt(n: number): string
	local text = string.format("%.2f", n)
	text = text:gsub("0+$", ""):gsub("%.$", "")
	return text
end

type Piece = {
	part: any,
	label: string,
	step: number,
	rect: Rect, -- em repouso
	sweep: any?, -- Vector3
	launch: number?,
	climbs: boolean, -- rampa ou volume: entra pela base e sai pelo topo
	volume: boolean, -- zona de corrente de ar: sai sem pulo, só caindo
	rampLift: number, -- rampa: altura do topo da ponta baixa acima do minY da caixa
	drift: any?, -- Vector3 (mundo): esteira ou tronco que carrega quem anda nela
	slippery: number?, -- gelo: profundidade mínima em Z para frear
}

-- Posições possíveis da peça: repouso, ou 11 pontos do repouso até repouso + RouteSweep.
local function positions(piece: Piece): { Rect }
	if not piece.sweep then
		return { piece.rect }
	end
	local list = {}
	for k = 0, SWEEP_STEPS do
		local s = k / SWEEP_STEPS
		table.insert(list, shifted(piece.rect, piece.sweep.X * s, piece.sweep.Y * s, piece.sweep.Z * s))
	end
	return list
end

local function entryY(piece: Piece, r: Rect): number
	if piece.volume then
		return r.minY
	elseif piece.climbs then
		return r.minY + piece.rampLift
	end
	return r.maxY
end

-- Velocidade horizontal ao pular de `a` (em `ra`) para `rb`: 16, menos a parte da deriva (esteira,
-- tronco) que aponta contra o pulo. Deriva a favor não alarga o vão.
local function horizontalSpeed(a: Piece, ra: Rect, rb: Rect): number
	local drift = a.drift
	if drift == nil then
		return jump.WALK_SPEED
	end
	local ux = (rb.minX + rb.maxX) / 2 - (ra.minX + ra.maxX) / 2
	local uz = (rb.minZ + rb.maxZ) / 2 - (ra.minZ + ra.maxZ) / 2
	local len = math.sqrt(ux * ux + uz * uz)
	if len < EPS then
		return jump.WALK_SPEED
	end
	local along = (drift.X * ux + drift.Z * uz) / len
	return jump.WALK_SPEED + math.min(0, along)
end

local function exitY(_piece: Piece, r: Rect): number
	return r.maxY
end

type Verdict = { ok: boolean, reason: string }
type Solid = { part: any, rect: Rect }

-- Intervalo "entre" dois intervalos: a sobreposição, se houver; senão o vão entre eles.
local function between(lo1: number, hi1: number, lo2: number, hi2: number): (number, number)
	if hi1 > lo2 and hi2 > lo1 then
		return math.max(lo1, lo2), math.min(hi1, hi2)
	elseif hi1 <= lo2 then
		return hi1, lo2
	end
	return hi2, lo1
end

-- Corredor por onde o personagem passa ao pular de `ra` para `rb`: em XZ, o espaço entre as bordas
-- que se encaram; em Y, do topo mais baixo até a altura do corpo acima do topo mais alto. Parede ou
-- teto sólido nesse corredor bloqueia o pulo mesmo que o vão em XZ caiba.
local function corridor(ra: Rect, rb: Rect, y1: number, y2: number): Rect
	local minX, maxX = between(ra.minX, ra.maxX, rb.minX, rb.maxX)
	local minZ, maxZ = between(ra.minZ, ra.maxZ, rb.minZ, rb.maxZ)
	return {
		minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ,
		minY = math.min(y1, y2) + FLOOR_SKIN, maxY = math.max(y1, y2) + BODY_HEIGHT,
	}
end

local function blocker(a: Piece, b: Piece, box: Rect, solids: { Solid }): any?
	for _, solid in solids do
		if solid.part ~= a.part and solid.part ~= b.part and overlaps(solid.rect, box) then
			return solid.part
		end
	end
	return nil
end

-- `b` paira sobre `a` e cobre toda a área de `a`: não há borda por onde subir (bate a cabeça).
local function coveredBy(ra: Rect, rb: Rect, aTop: number): boolean
	return rb.minY > aTop + FLOOR_SKIN
		and ra.minX >= rb.minX - EPS and ra.maxX <= rb.maxX + EPS
		and ra.minZ >= rb.minZ - EPS and ra.maxZ <= rb.maxZ + EPS
end

-- Pode-se ir de `a` para `b`? Avalia todas as posições de uma e da outra e vale a melhor.
-- Sem sucesso, devolve o motivo da combinação mais próxima de passar.
local function canReach(a: Piece, b: Piece, gravity: number, solids: { Solid }): Verdict
	local bestOvershoot = math.huge
	local reason = ""
	for _, ra in positions(a) do
		for _, rb in positions(b) do
			local gap = gapBetween(ra, rb)
			local dh = entryY(b, rb) - exitY(a, ra)
			-- de uma corrente de ar sai-se sem pulo (launch 0): só se cai
			local launch = if a.volume then 0 else a.launch
			local vh = if a.volume then jump.WALK_SPEED else horizontalSpeed(a, ra, rb)
			local limit = jump.maxGap(dh, gravity, launch, vh)
			if not b.climbs and coveredBy(ra, rb, exitY(a, ra)) then
				if bestOvershoot > 500 then
					bestOvershoot = 500
					reason = `{a.label} fica inteiro embaixo de {b.label}: não há borda para subir`
				end
			elseif limit == nil then
				local over = 1000 + dh
				if over < bestOvershoot then
					bestOvershoot = over
					reason = `subida de {fmt(dh)} de {a.label} a {b.label} (máx {fmt(jump.maxRise(gravity, launch))})`
				end
			elseif gap <= limit + 1e-9 then
				local hit = blocker(a, b, corridor(ra, rb, exitY(a, ra), entryY(b, rb)), solids)
				if hit == nil then
					return { ok = true, reason = "" }
				end
				if bestOvershoot > 100 then
					bestOvershoot = 100
					reason = `{hit.Name} bloqueia o caminho de {a.label} a {b.label}`
				end
			else
				local over = gap - limit
				if over < bestOvershoot then
					bestOvershoot = over
					reason = `vão de {fmt(gap)} entre {a.label} e {b.label} (máx {fmt(limit)})`
				end
			end
		end
	end
	return { ok = false, reason = reason }
end

local DANGER_KINDS: { [string]: boolean } = { Sweeper = true, Pendulum = true, PushWall = true, Press = true, Laser = true }

local function hasTag(inst: any, tag: string): boolean
	return inst:HasTag(tag)
end

local function labelOf(part: any, map: any): string
	local parent = part.Parent
	if parent and parent ~= map and parent:IsA("Model") and hasTag(parent, "Obstacle") then
		return `{parent.Name}.{part.Name}`
	end
	return part.Name
end

-- Quanto da largura do passo é pista de verdade (união dos intervalos X) e a extensão total.
local function widthOf(pieces: { Piece }): (number, number)
	local intervals = {}
	local lo, hi = math.huge, -math.huge
	for _, piece in pieces do
		table.insert(intervals, { piece.rect.minX, piece.rect.maxX })
		lo, hi = math.min(lo, piece.rect.minX), math.max(hi, piece.rect.maxX)
	end
	table.sort(intervals, function(a, b)
		return a[1] < b[1]
	end)
	local covered, curLo, curHi = 0, nil, nil
	for _, iv in intervals do
		if curHi == nil or iv[1] > curHi then
			if curHi ~= nil then
				covered += curHi - curLo
			end
			curLo, curHi = iv[1], iv[2]
		else
			curHi = math.max(curHi, iv[2])
		end
	end
	if curHi ~= nil then
		covered += curHi - curLo
	end
	return covered, hi - lo
end

-- Caixa que uma peça sólida ocupa ao longo do ciclo do obstáculo (balanço, curso, queda).
local function solidReach(part: any, root: any?): Rect
	local rect = aabbOf(part)
	local sweep = part:GetAttribute("RouteSweep")
	if typeof(sweep) == "Vector3" then
		rect = union(rect, shifted(rect, sweep.X, sweep.Y, sweep.Z))
	end
	if root and root:IsA("Model") then
		local kind = root:GetAttribute("Type")
		if kind == "Sweeper" and part.Name == "Arm" then
			local hub = root:FindFirstChild("Hub")
			if hub and hub:IsA("BasePart") then
				local c, r = hub.CFrame.Position, part.Size.X / 2
				rect.minX, rect.maxX = c.X - r, c.X + r
				rect.minZ, rect.maxZ = c.Z - r, c.Z + r
			end
		elseif kind == "Press" and part.Name == "Head" then
			local drop = root:GetAttribute("Drop")
			if type(drop) == "number" then
				rect = union(rect, shifted(rect, 0, -drop, 0))
			end
		elseif kind == "PushWall" then
			local offset = root:GetAttribute("Offset")
			if typeof(offset) == "Vector3" then
				rect = union(rect, shifted(rect, offset.X, offset.Y, offset.Z))
			end
		elseif kind == "Laser" then
			-- sem colisão, mas perigoso: o feixe e o fim do curso do Sweep
			local offset = root:GetAttribute("Offset")
			if typeof(offset) == "Vector3" then
				rect = union(rect, shifted(rect, offset.X, offset.Y, offset.Z))
			end
		elseif kind == "Pendulum" then
			local pivot = root:FindFirstChild("Pivot")
			if pivot and pivot:IsA("BasePart") then
				-- O plano do balanço depende da orientação do Pivot (eixo = LookVector, balança em X
				-- quando o Pivot não é girado). Limite seguro: a esfera com o maior alcance a partir do
				-- pivô, aplicada nos três eixos.
				local p = pivot.CFrame.Position
				local reach = 0
				for _, x in { rect.minX, rect.maxX } do
					for _, y in { rect.minY, rect.maxY } do
						for _, z in { rect.minZ, rect.maxZ } do
							reach = math.max(reach, math.sqrt((x - p.X) ^ 2 + (y - p.Y) ^ 2 + (z - p.Z) ^ 2))
						end
					end
				end
				rect = {
					minX = p.X - reach, maxX = p.X + reach,
					minY = p.Y - reach, maxY = p.Y + reach,
					minZ = p.Z - reach, maxZ = p.Z + reach,
				}
			end
		end
	end
	return rect
end

-- Agrupa as peças de rota por passo (RouteStep). `fail` recebe os problemas de formato.
local function collect(map: any, fail: (string) -> ()): ({ Piece }, { [number]: { Piece } }, number)
	local pieces: { Piece } = {}
	local byStep: { [number]: { Piece } } = {}
	local maxStep = -1
	for _, inst in map:GetDescendants() do
		if not inst:IsA("BasePart") then
			continue
		end
		local step = inst:GetAttribute("RouteStep")
		if step == nil then
			continue
		end
		if type(step) ~= "number" or step % 1 ~= 0 or step < 0 then
			fail(`RouteStep de {inst.Name} deve ser inteiro >= 0`)
			continue
		end
		local sweep = inst:GetAttribute("RouteSweep")
		local launch = inst:GetAttribute("RouteLaunch")
		local drift = inst:GetAttribute("RouteDrift")
		local slippery = inst:GetAttribute("RouteSlippery")
		local isVolume = inst:GetAttribute("RouteVolume") == true
		local isRamp = inst:GetAttribute("RouteRamp") == true
		local piece: Piece = {
			part = inst,
			label = labelOf(inst, map),
			step = step,
			rect = aabbOf(inst),
			sweep = if typeof(sweep) == "Vector3" then sweep else nil,
			launch = if type(launch) == "number" then launch else nil,
			climbs = isRamp or isVolume,
			volume = isVolume,
			-- rampa: o topo da ponta baixa fica Size.Y * cos(inclinação) acima do minY da caixa
			rampLift = if isRamp and not isVolume then inst.Size.Y * inst.CFrame.UpVector.Y else 0,
			drift = if typeof(drift) == "Vector3" then drift else nil,
			slippery = if type(slippery) == "number" then slippery else nil,
		}
		table.insert(pieces, piece)
		byStep[step] = byStep[step] or {}
		table.insert(byStep[step], piece)
		maxStep = math.max(maxStep, step)
	end
	return pieces, byStep, maxStep
end

local function check(map: any): { string }
	local problems: { string } = {}
	local function fail(message: string)
		table.insert(problems, message)
	end

	local gravityAttr = map:GetAttribute("Gravity")
	local gravity: number = if type(gravityAttr) == "number" then gravityAttr else jump.GRAVITY

	-- 1. Agrupa as peças de rota por passo.
	local pieces, byStep, maxStep = collect(map, fail)
	if #pieces == 0 then
		fail("nenhuma peça tem RouteStep: o mapa não tem rota")
		return problems
	end

	for n = 0, maxStep do
		if not byStep[n] then
			fail(`buraco na numeração dos passos: falta o passo {n} (0..{maxStep})`)
		end
	end
	if byStep[0] then
		if #byStep[0] ~= 1 or not hasTag(byStep[0][1].part, "StartPad") then
			fail("o passo 0 deve conter só o StartPad")
		end
	end
	if byStep[maxStep] then
		if #byStep[maxStep] ~= 1 or not hasTag(byStep[maxStep][1].part, "Finish") then
			fail(`o último passo ({maxStep}) deve conter só o Finish`)
		end
	end

	local checkpoints: { any } = {}
	for _, inst in map:GetDescendants() do
		if inst:IsA("BasePart") and hasTag(inst, "Checkpoint") then
			table.insert(checkpoints, inst)
		end
	end
	table.sort(checkpoints, function(a, b)
		return (a:GetAttribute("Index") or 0) < (b:GetAttribute("Index") or 0)
	end)
	local previous: any = nil
	for _, cp in checkpoints do
		local step = cp:GetAttribute("RouteStep")
		if type(step) ~= "number" then
			fail(`{cp.Name} não tem RouteStep`)
		else
			if previous and step <= previous.step then
				fail(`{cp.Name} (passo {step}) deveria vir depois de {previous.name} (passo {previous.step})`)
			end
			previous = { name = cp.Name, step = step }
		end
	end

	-- Peças sólidas fixas que podem bloquear um pulo (parede, teto, grade). Ficam de fora as peças de
	-- obstáculo (o movimento delas é o desafio, não um bloqueio permanente) e o StartGate (some na largada).
	local staticSolids: { Solid } = {}
	for _, inst in map:GetDescendants() do
		if inst:IsA("BasePart") and inst.CanCollide and not hasTag(inst, "StartGate") then
			local insideObstacle = false
			local ancestor = inst.Parent
			while ancestor and ancestor ~= map do
				if hasTag(ancestor, "Obstacle") then
					insideObstacle = true
					break
				end
				ancestor = ancestor.Parent
			end
			if not insideObstacle then
				table.insert(staticSolids, { part = inst, rect = aabbOf(inst) })
			end
		end
	end

	-- 2 a 4. Cada passo k se liga ao k+1, sem peça inútil e sem beco.
	for k = 0, maxStep - 1 do
		local from, to = byStep[k], byStep[k + 1]
		if not from or not to then
			continue
		end
		for _, b in to do
			local reached = false
			local lastReason = ""
			for _, a in from do
				local verdict = canReach(a, b, gravity, staticSolids)
				if verdict.ok then
					reached = true
					break
				end
				lastReason = verdict.reason
			end
			if not reached then
				fail(`{b.label} (passo {k + 1}) é inalcançável: {lastReason}`)
			end
		end
		for _, a in from do
			local exits = false
			local lastReason = ""
			for _, b in to do
				local verdict = canReach(a, b, gravity, staticSolids)
				if verdict.ok then
					exits = true
					break
				end
				lastReason = verdict.reason
			end
			if not exits then
				fail(`beco sem saída em {a.label} (passo {k}): {lastReason}`)
			end
		end
	end

	-- 4b. Esteira e tronco: andar contra a deriva precisa ser possível; gelo precisa de pista para frear.
	for _, piece in pieces do
		local d = piece.drift
		if d ~= nil and (d.Z < -MAX_DRIFT_BACK - 1e-9 or math.abs(d.X) > MAX_DRIFT_SIDE + 1e-9) then
			fail(
				`esteira forte demais em {piece.label}: deriva ({fmt(d.X)}, {fmt(d.Z)}), o máximo é {MAX_DRIFT_BACK} contra o avanço e {MAX_DRIFT_SIDE} de lado`
			)
		end
		local s = piece.slippery
		if s ~= nil then
			local depth = piece.rect.maxZ - piece.rect.minZ
			if depth < s - 1e-9 then
				fail(`pouso em gelo curto: {piece.label} tem {fmt(depth)} de profundidade < {fmt(s)}`)
			end
		end
	end

	-- 5. Largura para 50 jogadores.
	for n = 0, maxStep do
		local group = byStep[n]
		if not group then
			continue
		end
		local covered, extent = widthOf(group)
		if not (covered >= MIN_PASS_WIDTH - 1e-9 or (#group >= 3 and extent >= MIN_PASS_WIDTH - 1e-9)) then
			fail(`passo {n} estreito demais para 50 jogadores: {fmt(covered)} de pista em {#group} peça(s), o mínimo é {MIN_PASS_WIDTH}`)
		end
	end
	local safeParts: { any } = {}
	for _, piece in pieces do
		if hasTag(piece.part, "Checkpoint") or hasTag(piece.part, "Finish") then
			table.insert(safeParts, piece)
			local width, depth = piece.rect.maxX - piece.rect.minX, piece.rect.maxZ - piece.rect.minZ
			if width < MIN_SAFE_WIDTH - 1e-9 or depth < MIN_SAFE_DEPTH - 1e-9 then
				fail(`{piece.label} tem {fmt(width)} x {fmt(depth)}, o mínimo é {MIN_SAFE_WIDTH} x {MIN_SAFE_DEPTH} para reaparecer com colisão`)
			end
		end
	end

	-- 6. Distância da água/vazio.
	local pad = map.PrimaryPart
	local killY = map:GetAttribute("KillY")
	local lowestTop = math.huge
	for _, piece in pieces do
		for _, r in positions(piece) do
			lowestTop = math.min(lowestTop, r.maxY, entryY(piece, r))
		end
	end
	if type(killY) == "number" and pad then
		local absolute = pad.CFrame.Position.Y + killY
		if lowestTop - absolute < KILL_CLEARANCE - 1e-9 then
			fail(`o topo de rota mais baixo ({fmt(lowestTop)}) fica a {fmt(lowestTop - absolute)} do KillY ({fmt(absolute)}), o mínimo é {KILL_CLEARANCE}`)
		end
	end
	for _, inst in map:GetDescendants() do
		if inst:IsA("BasePart") and hasTag(inst, "Kill") then
			local top = aabbOf(inst).maxY
			if top >= lowestTop - 1e-9 then
				fail(`o plano Kill {inst.Name} (topo {fmt(top)}) não fica abaixo de todo topo de rota ({fmt(lowestTop)})`)
			end
		end
	end

	-- 7. Área de detecção de Checkpoint e Finish livre de peças sólidas.
	local solids: { { part: any, rect: Rect } } = {}
	for _, inst in map:GetDescendants() do
		if inst:IsA("BasePart") and inst.CanCollide then
			local root = inst.Parent
			if root and not (root:IsA("Model") and hasTag(root, "Obstacle")) then
				root = nil
			end
			table.insert(solids, { part = inst, rect = solidReach(inst, root) })
		end
	end
	for _, safe in safeParts do
		local box = {
			minX = safe.rect.minX, maxX = safe.rect.maxX,
			minZ = safe.rect.minZ, maxZ = safe.rect.maxZ,
			minY = safe.rect.maxY, maxY = safe.rect.maxY + DETECT_HEIGHT,
		}
		for _, solid in solids do
			if solid.part ~= safe.part and overlaps(solid.rect, box) then
				fail(
					`{labelOf(solid.part, map)} (de {fmt(solid.rect.minY)} a {fmt(solid.rect.maxY)}) invade os {DETECT_HEIGHT} studs acima de {safe.label}`
				)
			end
		end
	end

	-- 8. Reaparecer seguro: nenhum obstáculo perigoso alcança menos de 6 studs de um Checkpoint.
	for _, root in map:GetDescendants() do
		if not (root:IsA("Model") and hasTag(root, "Obstacle")) then
			continue
		end
		local kind = root:GetAttribute("Type")
		if not (type(kind) == "string" and DANGER_KINDS[kind]) then
			continue
		end
		for _, cp in checkpoints do
			local cr = aabbOf(cp)
			local nearest = math.huge
			for _, part in root:GetChildren() do
				if part:IsA("BasePart") and part.Name:sub(1, 4) ~= "Deco" then
					local reach = solidReach(part, root)
					if reach.maxY > cr.maxY + EPS and reach.minY < cr.maxY + RESPAWN_HEIGHT - EPS then
						nearest = math.min(nearest, gapBetween(reach, cr))
					end
				end
			end
			if nearest < RESPAWN_CLEARANCE - 1e-9 then
				fail(
					`{root.Name} chega a {fmt(nearest)} de {cp.Name}: o mínimo é {RESPAWN_CLEARANCE} studs para reaparecer com segurança`
				)
			end
		end
	end

	return problems
end

-- Maior vão "melhor caso" entre passos vizinhos: para cada peça do passo k+1, o menor vão até
-- alguma peça do passo k (com os movimentos); devolve o maior desses números e onde ocorre. Devolve
-- também a maior subida (melhor caso, da saída de k à entrada de k+1) e o número de passos.
local function largestGap(map: any): (number, string, number, number)
	local pieces, byStep, maxStep = collect(map, function() end)
	local worst, where, rise = 0, "", 0
	if #pieces == 0 then
		return worst, where, rise, 0
	end
	for k = 0, maxStep - 1 do
		local from, to = byStep[k], byStep[k + 1]
		if not from or not to then
			continue
		end
		for _, b in to do
			local best, lowest = math.huge, math.huge
			for _, a in from do
				for _, ra in positions(a) do
					for _, rb in positions(b) do
						best = math.min(best, gapBetween(ra, rb))
						lowest = math.min(lowest, entryY(b, rb) - exitY(a, ra))
					end
				end
			end
			if best > worst then
				worst, where = best, `{b.label} (passo {k + 1})`
			end
			rise = math.max(rise, lowest)
		end
	end
	return worst, where, rise, maxStep + 1
end

-- Topo mais alto de rota (sem contar zonas de corrente de ar, que são volume e não piso).
local function highestTop(map: any): number
	local pieces = collect(map, function() end)
	local top = -math.huge
	for _, piece in pieces do
		if not piece.volume then
			for _, r in positions(piece) do
				top = math.max(top, r.maxY)
			end
		end
	end
	return top
end

-- O módulo é chamável (check(map)) e expõe largestGap e highestTop para relatórios e testes.
return setmetatable({ check = check, largestGap = largestGap, highestTop = highestTop }, {
	__call = function(_, map: any): { string }
		return check(map)
	end,
})
