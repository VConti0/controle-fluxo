-- Cenário 6: obstáculos (Equipe 1) rodando de verdade. No servidor: Obstacles.start/stop no Píer e
-- em todos os mapas de ServerStorage.Maps, criando e desfazendo constraints. No cliente: prensa,
-- piso que some, tábua que cai e trampolim com o personagem posicionado para disparar cada um.
-- Sem física: constraints são criadas mas nada se move por elas.

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")

local CONSTRAINTS = { "HingeConstraint", "PrismaticConstraint", "NoCollisionConstraint", "WeldConstraint", "Attachment" }

local function count(root, className: string): number
	local n = 0
	for _, d in root:GetDescendants() do
		if d.ClassName == className then
			n += 1
		end
	end
	return n
end

local function census(root): string
	local parts = {}
	for _, c in CONSTRAINTS do
		table.insert(parts, `{c}={count(root, c)}`)
	end
	local unanchored = 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and not d.Anchored then
			unanchored += 1
		end
	end
	table.insert(parts, `soltas={unanchored}`)
	return table.concat(parts, " ")
end

local function snapshot(root)
	local map = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			map[d] = { cf = d.CFrame, anchored = d.Anchored, collide = d.CanCollide }
		end
	end
	return map
end

return function()
	local h = Harness.new("6 · obstáculos")
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		w:runFor(1)
		local obstaclesModule = w:wrap(w.gameRaw:GetService("ServerScriptService").Server.Obstacles)

		-- start/stop direto em cada mapa (fora da rodada), para conferir que stop desfaz o que start fez.
		local maps = w.gameRaw:GetService("ServerStorage").Maps:GetChildren()
		table.sort(maps, function(a, b)
			return a.Name < b.Name
		end)
		for _, template in maps do
			local warnsBefore = #w:logsOf("warn")
			local clone = template:Clone()
			w:pivotTo(clone, h.CFrame.new(0, 500, -3000))
			w:_setParent(clone, w.workspaceRaw)
			local before = snapshot(clone)
			local constraintsBefore = census(clone)
			w:runAs(nil, function(require)
				local api = require(obstaclesModule)
				w:wrap(clone):SetAttribute("RoundStart", w.game.Workspace:GetServerTimeNow())
				api.start(w:wrap(clone))
			end)
			w:runFor(3)
			local during = census(clone)
			local released = {}
			for _, d in clone:GetDescendants() do
				if d:IsA("BasePart") and not d.Anchored then
					released[d] = true
				end
			end
			w:runAs(nil, function(require)
				require(obstaclesModule).stop(w:wrap(clone))
			end)
			w:runFor(0.1)
			local after = census(clone)
			local restored = true
			local bad = nil
			for part, state in before do
				if released[part] and (part.Anchored ~= state.anchored or part.CFrame ~= state.cf) then
					restored = false
					bad = part:GetFullName()
				end
			end
			local warns = #w:logsOf("warn") - warnsBefore
			h:note(`{template.Name}: antes [{constraintsBefore}] durante [{during}] depois [{after}] avisos={warns}`)
			h:check(after == constraintsBefore, `{template.Name}: stop remove o que start criou`, after)
			h:check(restored, `{template.Name}: peças soltas pela física voltam ancoradas à pose original`, bad)
			w:_destroy(clone)
		end

		-- Rodada de verdade no Píer.
		h:joinQueue(ana)
		h:waitPhase("Racing", 30)
		local map = h:map()
		h:note("Píer na rodada: " .. census(map))
		h:check(count(map, "HingeConstraint") == 1 and count(map, "PrismaticConstraint") == 3, "Píer: 1 dobradiça (varredor) e 3 prismáticos (barcos)")
		local arm = map.Obstacles.Sweeper_1.Arm
		h:check(not arm.Anchored, "braço do varredor solto")
		local owner = w.data[arm] and w.data[arm].networkOwner
		h:check(w.data[arm] ~= nil and owner == nil, "SetNetworkOwner(nil) chamado no braço")

		-- Prensa: cabeça anima no cliente; parado embaixo dela, cai.
		local head = map.Obstacles.Press_2.Head
		local ys = {}
		for _ = 1, 30 do
			w:runFor(0.1)
			ys[math.floor(head.CFrame.Position.Y * 10 + 0.5)] = true
		end
		local distinct = 0
		for _ in ys do
			distinct += 1
		end
		h:check(distinct >= 5, "cabeça da prensa se move no cliente", `{distinct} alturas diferentes`)
		h:walkMap(ana, Pier.toCheckpoint1)
		w:runFor(1.2)
		local fellBefore = #w.remoteLog
		w:teleport(ana, h:mapPoint(0, 3.5, 161))
		local pressed = w:runUntil(function()
			for i = fellBefore + 1, #w.remoteLog do
				local r = w.remoteLog[i]
				if r.remote == "Fell" and r.args[1] == "Press" then
					return true
				end
			end
			return false
		end, 4, "prensa esmagar")
		h:check(pressed <= 3.1, "embaixo da prensa: Fell 'Press' em até um período", string.format("%.2f s", pressed))
		w:runFor(0.2)
		local p = h:rootMapPosition(ana)
		h:check(p.Z >= 89 and p.Z <= 101, "esmagado volta ao CP1", tostring(p))
		w:runFor(1.6)
		w:teleport(ana, h:mapPoint(6.5, 3.5, 161))
		local count0 = #w.remoteLog
		w:runFor(3.2)
		local hit = false
		for i = count0 + 1, #w.remoteLog do
			if w.remoteLog[i].remote == "Fell" then
				hit = true
			end
		end
		h:check(not hit, "na faixa entre as prensas (x = 6,5) ninguém é esmagado")

		-- Tábua que cai: pisar dispara o relógio no servidor; cai e volta.
		local tile = map.Obstacles.FallingPlatform_3.Tile
		local tileRoot = map.Obstacles.FallingPlatform_3
		h:walkMap(ana, { { 6.5, 3.5, 189 }, { 8, 3.5, 195 }, { 8, 3.5, 229 }, { 5, 3.5, 250 }, { 5, 3.5, 283 } })
		w:runFor(0.1)
		h:check(type(tileRoot:GetAttribute("TriggeredAt")) == "number", "tábua: TriggeredAt gravado pelo servidor ao pisar")
		local originalY = tile.CFrame.Position.Y
		w:runFor(0.4)
		local shaking = math.abs(tile.CFrame.Position.X - (map.PrimaryPart.CFrame * h.CFrame.new(5, 0, 283)).Position.X) > 1e-3
		h:check(shaking, "tábua treme no cliente antes de cair")
		w:runFor(0.7)
		h:check(tile.CanCollide == false, "tábua sem colisão depois do atraso (0,8 s)")
		w:runFor(1.2)
		h:check(tile.CFrame.Position.Y < originalY - 3, "tábua desceu no cliente", tostring(tile.CFrame.Position.Y - originalY))
		w:teleport(ana, h:mapPoint(6.5, 3.5, 271))
		w:runFor(3)
		h:check(tile.CanCollide == true and tileRoot:GetAttribute("TriggeredAt") == nil, "tábua volta depois de Respawn (4 s)")
		h:check(math.abs(tile.CFrame.Position.Y - originalY) < 1e-3, "tábua de volta à altura original")

		-- Piso que some: em um período (4 s) cada fileira some e volta.
		local states = {}
		local tiles = {}
		for _, d in map.Obstacles.DisappearingFloor_1:GetChildren() do
			if d.Name == "Tile" then
				table.insert(tiles, d)
			end
		end
		local transparent = true
		for _ = 1, 50 do
			w:runFor(0.1)
			for _, t in tiles do
				local key = `{t:GetAttribute("Slot")}:{if t.CanCollide then "sólido" else "sumido"}`
				states[key] = true
				if not t.CanCollide and t.Transparency < 0.85 then
					transparent = false
				end
			end
		end
		h:check(states["0:sólido"] and states["0:sumido"] and states["1:sólido"] and states["1:sumido"], "piso que some: as duas fileiras somem e voltam")
		h:check(transparent, "fileira sumida fica transparente (>= 0,85)")

		-- Trampolim: de pé no pad, impulso vertical e estado Jumping.
		local stateCount = #w.humanoidStates
		w:teleport(ana, h:mapPoint(12, 4.5, 366))
		local root = w:rootOf(ana)
		root.AssemblyLinearVelocity = h.Vector3.zero
		w:runFor(0.1)
		h:check(root.AssemblyLinearVelocity.Y == 90, "trampolim: velocidade vertical = Power (90)", tostring(root.AssemblyLinearVelocity))
		local jumped = false
		for i = stateCount + 1, #w.humanoidStates do
			if w.humanoidStates[i].state == h.Enum.HumanoidStateType.Jumping then
				jumped = true
			end
		end
		h:check(jumped, "trampolim: ChangeState(Jumping)")
		root.AssemblyLinearVelocity = h.Vector3.new(0, 30, 0)
		local before = #w.humanoidStates
		w:runFor(0.6)
		h:equal(#w.humanoidStates, before, "subindo (vel. Y > 1) não salta de novo")

		-- Fim da rodada: tudo do mapa sai com ele.
		w:runFor(1)
		local arenaWarns = #w:logsOf("warn")
		h:waitPhase("Results", 200)
		h:waitPhase("Intermission", 12)
		w:runFor(0.5)
		h:equal(#w:logsOf("warn"), arenaWarns, "descarga do mapa sem avisos")
	end)
	return h:finish(if ok then nil else err)
end
