-- RBXScriptSignal do simulador. Cada conexão guarda o lado (servidor/cliente) de quem conectou; o
-- disparo pode filtrar por lado (OnClientEvent de um jogador só chega ao cliente dele).
-- Handlers rodam adiados (como Workspace.SignalBehavior = Deferred, o padrão atual do Roblox).

local Signal = {}

local kinds = setmetatable({}, { __mode = "k" }) -- objeto exposto -> "RBXScriptSignal"/"RBXScriptConnection"
Signal.kinds = kinds

export type Internal = {
	name: string,
	connections: { any },
	waiting: { any },
	scheduler: any,
	public: any,
	guard: ((side: any) -> ())?,
	onConnect: ((side: any) -> ())?,
}

local function makeConnection(sig: Internal, conn: any)
	local public = newproxy(true)
	local mt = getmetatable(public)
	mt.__index = function(_, key)
		if key == "Connected" then
			return conn.connected
		elseif key == "Disconnect" then
			return function()
				conn.connected = false
				local i = table.find(sig.connections, conn)
				if i then
					table.remove(sig.connections, i)
				end
			end
		end
		error(`não implementado no simulador: RBXScriptConnection.{key}`, 2)
	end
	mt.__tostring = function()
		return "Connection"
	end
	kinds[public] = "RBXScriptConnection"
	conn.public = public
	return public
end

function Signal.new(scheduler: any, name: string, guard: ((side: any) -> ())?): Internal
	local sig: Internal = {
		name = name,
		connections = {},
		waiting = {},
		scheduler = scheduler,
		public = nil,
		guard = guard,
		onConnect = nil,
	}
	local public = newproxy(true)
	local mt = getmetatable(public)
	mt.__index = function(_, key)
		if key == "Connect" then
			return function(self, fn)
				if self ~= public then
					error(`{name}:Connect precisa ser chamado com ':'`, 2)
				end
				if type(fn) ~= "function" then
					error(`{name}:Connect espera uma função, recebeu {typeof(fn)}`, 2)
				end
				if sig.guard then
					sig.guard(scheduler.current)
				end
				local conn = { fn = fn, side = scheduler.current, connected = true, once = false }
				table.insert(sig.connections, conn)
				return makeConnection(sig, conn)
			end
		elseif key == "Once" then
			return function(self, fn)
				if sig.guard then
					sig.guard(scheduler.current)
				end
				local conn = { fn = fn, side = scheduler.current, connected = true, once = true }
				table.insert(sig.connections, conn)
				return makeConnection(sig, conn)
			end
		elseif key == "Wait" then
			return function(self)
				if sig.guard then
					sig.guard(scheduler.current)
				end
				local co = coroutine.running()
				table.insert(sig.waiting, { co = co, side = scheduler.current })
				return scheduler:suspend()
			end
		end
		error(`não implementado no simulador: RBXScriptSignal.{key} ({name})`, 2)
	end
	mt.__tostring = function()
		return "Signal " .. name
	end
	kinds[public] = "RBXScriptSignal"
	sig.public = public
	return sig
end

-- Dispara para as conexões cujo lado passa no filtro (nil = todas). Argumentos já preparados.
function Signal.fire(sig: Internal, filter: ((side: any) -> boolean)?, ...)
	local snapshot = table.clone(sig.connections)
	for _, conn in snapshot do
		if conn.side and conn.side.dead then
			conn.connected = false
		elseif conn.connected and (filter == nil or filter(conn.side)) then
			if conn.once then
				conn.connected = false
				local i = table.find(sig.connections, conn)
				if i then
					table.remove(sig.connections, i)
				end
			end
			sig.scheduler:defer(conn.side, conn.fn, ...)
		end
	end
	local waiting = sig.waiting
	sig.waiting = {}
	for _, w in waiting do
		if filter == nil or filter(w.side) then
			sig.scheduler:defer(w.side, w.co, ...)
		else
			table.insert(sig.waiting, w)
		end
	end
end

function Signal.disconnectAll(sig: Internal)
	for _, conn in sig.connections do
		conn.connected = false
	end
	sig.connections = {}
end

function Signal.hasListeners(sig: Internal): boolean
	return #sig.connections > 0 or #sig.waiting > 0
end

-- Há conexão (ou espera) de um lado que passa no filtro?
function Signal.hasListenersFor(sig: Internal, filter: (side: any) -> boolean): boolean
	for _, conn in sig.connections do
		if conn.connected and not (conn.side and conn.side.dead) and filter(conn.side) then
			return true
		end
	end
	for _, w in sig.waiting do
		if filter(w.side) then
			return true
		end
	end
	return false
end

return Signal
