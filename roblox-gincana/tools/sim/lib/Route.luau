-- Percurso genérico de qualquer mapa: linha reta do ponto atual ao centro de cada checkpoint, na ordem, e à
-- chegada, com a raiz 3 studs acima do topo de cada peça (de pé sobre ela). Sem física: anda no ar por cima
-- dos buracos e sobe junto com o mapa. Vários jogadores andam ao mesmo tempo, cada um com sua meta.
-- Se um obstáculo derruba o jogador, ele espera um instante (diferente a cada vez, para cair noutro ponto do
-- ciclo do obstáculo) e anda de novo do ponto de retorno; da 3ª tentativa em diante "pula": sobe JUMP_LIFT e
-- segue nessa altura (feixes que varrem rente ao chão, como na Estação, só passam pulando).

local roblox = require("@lune/roblox")

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame

local Route = {}

Route.SPEED = 16
Route.MAX_TRIES = 8
Route.JUMP_LIFT = 4.5

local function standOn(w, raw)
	local part = w:wrap(raw)
	return (part.CFrame * CFrame.new(0, part.Size.Y / 2 + 3, 0)).Position
end

export type Target = { label: string, index: number, point: any }

-- Metas do mapa carregado: checkpoints 1..N e a chegada (índice N + 1). Também devolve o ponto do StartPad.
function Route.targets(h): ({ Target }, any)
	local w = h.world
	local map = h:map()
	assert(map, "sem mapa carregado")
	local byIndex = {}
	local count = 0
	for _, c in map:FindFirstChild("Checkpoints"):GetChildren() do
		local index = c:GetAttribute("Index")
		if type(index) == "number" then
			byIndex[index] = c
			count = math.max(count, index)
		end
	end
	local list: { Target } = {}
	for i = 1, count do
		table.insert(list, { label = `checkpoint {i}`, index = i, point = standOn(w, byIndex[i]) })
	end
	local finish = nil
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and d:HasTag("Finish") then
			finish = d
		end
	end
	table.insert(list, { label = "chegada", index = count + 1, point = standOn(w, finish) })
	return list, standOn(w, map.PrimaryPart)
end

export type Job = { player: any, to: number, speed: number? }
export type Outcome = { done: boolean, reached: number, falls: { string }, jumped: { string } }

-- Anda com cada jogador de onde está até a meta `to` (índice de checkpoint; N + 1 = chegada), todos ao mesmo
-- tempo. Devolve, por jogador, se chegou, até onde chegou, as quedas (motivo do Fell) e os trechos pulados.
function Route.run(h, jobs: { Job }, timeout: number?): { Outcome }
	local w = h.world
	local targets = Route.targets(h)
	local count = #targets - 1
	local states = {}
	local fellBefore = #w:clientRequests("Fell")
	for i, job in jobs do
		local current = w:attr(job.player, "Checkpoint") or 0
		states[i] = {
			job = job,
			next = math.min(current, count) + 1,
			try = 1,
			readyAt = w:now(),
			walking = false,
			result = nil,
			settleUntil = nil,
			failed = false,
			jumped = {},
		}
	end

	local function reached(s, index): boolean
		if index > count then
			return w:attr(s.job.player, "Finished") == true
		end
		return (w:attr(s.job.player, "Checkpoint") or 0) >= index
	end

	local function step(s): boolean -- true = terminou (chegou à meta ou desistiu)
		if s.failed or s.next > s.job.to then
			return true
		end
		local now = w:now()
		if s.walking then
			if s.result == nil then
				return false
			end
			if s.settleUntil == nil then
				-- O servidor confere a passagem a cada quadro: um instante de folga para o atributo.
				s.settleUntil = now + 0.3
			end
			if now < s.settleUntil then
				return false
			end
			s.walking = false
			s.settleUntil = nil
			if s.result == "arrived" and reached(s, s.next) then
				s.next += 1
				s.try = 1
				s.readyAt = now
			else
				s.try += 1
				if s.try > Route.MAX_TRIES then
					s.failed = true
					return true
				end
				s.readyAt = now + 0.8 + 0.45 * s.try
			end
			return false
		end
		if now < s.readyAt then
			return false
		end
		local target = targets[s.next]
		local points = { target.point }
		if s.try > 2 then
			local lift = Vector3.new(0, Route.JUMP_LIFT, 0)
			points = { w:wrap(w:rootOf(s.job.player)).Position + lift, target.point + lift }
			s.jumped[target.label] = true
		end
		s.walking = true
		s.result = nil
		w:walk(s.job.player, points, s.job.speed or Route.SPEED, function(r)
			s.result = r
		end)
		return false
	end

	w:runUntil(function()
		local all = true
		for _, s in states do
			if not step(s) then
				all = false
			end
		end
		return all
	end, timeout or 240, "percursos terminarem")

	local outcomes: { Outcome } = {}
	for i, s in states do
		local falls = {}
		local name = w:unwrap(s.job.player).Name
		for k, r in w:clientRequests("Fell") do
			if k > fellBefore and r.player == name then
				table.insert(falls, tostring(r.args[1]))
			end
		end
		local jumped = {}
		for label in s.jumped do
			table.insert(jumped, label)
		end
		table.sort(jumped)
		outcomes[i] = { done = not s.failed, reached = s.next - 1, falls = falls, jumped = jumped }
	end
	return outcomes
end

return Route
