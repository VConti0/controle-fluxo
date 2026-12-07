-- Relógio virtual e linhas de execução do simulador. Cada linha (coroutine) pertence a um "lado"
-- (servidor ou um cliente); sinais e `task.*` herdam o lado de quem os criou.
-- Nada aqui espera tempo real: `step(dt)` avança o relógio e acorda quem estava esperando.

local Scheduler = {}
Scheduler.__index = Scheduler

export type Side = { kind: string, name: string, player: any? }

function Scheduler.new(onError: (side: Side?, message: string, traceback: string) -> ())
	local self = setmetatable({}, Scheduler)
	self.now = 0
	self.frame = 0
	self.sleeping = {} -- { { co, wakeAt, start, seq, args? } }
	self.deferred = {} -- { { co, args } }
	self.threadSide = setmetatable({}, { __mode = "k" })
	self.current = nil :: Side?
	self.depth = 0
	self.seq = 0
	self.onError = onError
	self.cancelled = setmetatable({}, { __mode = "k" })
	return self
end

function Scheduler:sideOf(co: thread): Side?
	return self.threadSide[co]
end

-- Retoma uma linha no lado dela. Erros viram relatório (como o Roblox: a linha morre, o jogo segue).
function Scheduler:resume(co: thread, ...)
	if self.cancelled[co] or coroutine.status(co) == "dead" then
		return
	end
	local side = self.threadSide[co]
	if side and side.dead then
		return -- jogador saiu: as linhas do cliente dele param
	end
	local previous = self.current
	self.current = self.threadSide[co]
	self.depth += 1
	local ok, err = coroutine.resume(co, ...)
	self.depth -= 1
	self.current = previous
	if not ok then
		self.onError(self.threadSide[co], tostring(err), debug.traceback(co))
	end
	if self.depth == 0 then
		self:flush()
	end
end

function Scheduler:create(side: Side?, fn: (...any) -> ...any): thread
	local co = coroutine.create(fn)
	self.threadSide[co] = side
	return co
end

-- task.spawn: roda já, no lado indicado.
function Scheduler:spawn(side: Side?, fnOrThread: any, ...): thread
	local co = if type(fnOrThread) == "thread" then fnOrThread else self:create(side, fnOrThread)
	if self.threadSide[co] == nil then
		self.threadSide[co] = side
	end
	self:resume(co, ...)
	return co
end

-- task.defer e sinais (comportamento "Deferred" do Roblox): roda no próximo ponto de retomada.
function Scheduler:defer(side: Side?, fnOrThread: any, ...): thread
	local co = if type(fnOrThread) == "thread" then fnOrThread else self:create(side, fnOrThread)
	if self.threadSide[co] == nil then
		self.threadSide[co] = side
	end
	table.insert(self.deferred, { co = co, args = table.pack(...) })
	return co
end

function Scheduler:delay(side: Side?, seconds: number, fnOrThread: any, ...): thread
	local co = if type(fnOrThread) == "thread" then fnOrThread else self:create(side, fnOrThread)
	if self.threadSide[co] == nil then
		self.threadSide[co] = side
	end
	self.seq += 1
	table.insert(self.sleeping, {
		co = co,
		wakeAt = self.now + math.max(seconds or 0, 0),
		start = self.now,
		seq = self.seq,
		args = table.pack(...),
		raw = true,
	})
	return co
end

function Scheduler:cancel(co: thread)
	self.cancelled[co] = true
	for i = #self.sleeping, 1, -1 do
		if self.sleeping[i].co == co then
			table.remove(self.sleeping, i)
		end
	end
	if coroutine.status(co) == "suspended" then
		pcall(coroutine.close, co)
	end
end

-- task.wait: só dentro de linha do simulador. Mínimo de um quadro, como no Roblox.
function Scheduler:wait(seconds: number?): number
	local co = coroutine.running()
	if self.threadSide[co] == nil then
		-- coroutine criada pelo próprio jogo dentro de uma linha do simulador: herda o lado
		if self.current == nil then
			error("task.wait chamado fora de uma linha do simulador", 2)
		end
		self.threadSide[co] = self.current
	end
	self.seq += 1
	table.insert(self.sleeping, {
		co = co,
		wakeAt = self.now + math.max(seconds or 0, 0),
		start = self.now,
		seq = self.seq,
	})
	return coroutine.yield()
end

-- Suspende a linha atual até `resumeFn` ser chamada por alguém (sinal :Wait, WaitForChild).
function Scheduler:suspend(): ...any
	local co = coroutine.running()
	if self.threadSide[co] == nil then
		if self.current == nil then
			error("espera chamada fora de uma linha do simulador", 3)
		end
		self.threadSide[co] = self.current
	end
	return coroutine.yield()
end

function Scheduler:flush()
	local guard = 0
	while #self.deferred > 0 do
		guard += 1
		if guard > 100000 then
			error("simulador: fila de eventos adiados não esvazia (laço infinito de sinais?)")
		end
		local item = table.remove(self.deferred, 1)
		self:resume(item.co, table.unpack(item.args, 1, item.args.n))
	end
end

-- Avança o relógio e acorda quem venceu, em ordem de horário.
function Scheduler:advance(dt: number)
	self.now += dt
	self.frame += 1
	local due = {}
	local keep = {}
	for _, item in self.sleeping do
		if item.wakeAt <= self.now + 1e-9 then
			table.insert(due, item)
		else
			table.insert(keep, item)
		end
	end
	self.sleeping = keep
	table.sort(due, function(a, b)
		if a.wakeAt ~= b.wakeAt then
			return a.wakeAt < b.wakeAt
		end
		return a.seq < b.seq
	end)
	for _, item in due do
		if item.raw then
			self:resume(item.co, table.unpack(item.args, 1, item.args.n))
		else
			self:resume(item.co, self.now - item.start)
		end
	end
	self:flush()
end

return Scheduler
