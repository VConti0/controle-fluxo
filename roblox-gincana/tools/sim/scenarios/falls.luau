-- Cenário 2: quedas de um jogador sozinho — abaixo do KillY, na água (peça Kill), botão Redefinir,
-- morte com personagem novo no meio da corrida, e o que NÃO pode contar como queda.

local Harness = require("../lib/Harness")
local Pier = require("../lib/Pier")

local function countRemote(w, name: string, since: number): number
	local n = 0
	for _, r in w.remoteLog do
		if r.remote == name and r.t >= since then
			n += 1
		end
	end
	return n
end

return function()
	local h = Harness.new("2 · solo, quedas", { config = Harness.PIER })
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		w:runFor(1)

		-- Fora da corrida: Redefinir é o padrão do Roblox (morre e renasce no lobby), sem Fell.
		w:runFor(1)
		local callback = w:pressReset(ana)
		h:equal(callback, "true", "fora da corrida o Redefinir é o padrão do Roblox")
		local oldCharacter = w:unwrap(ana).Character
		w:runUntil(function()
			return w:unwrap(ana).Character ~= oldCharacter
		end, 7, "personagem novo depois do Redefinir no lobby")
		h:equal(countRemote(w, "Fell", 0), 0, "Redefinir no lobby não manda Fell")

		h:joinQueue(ana)
		h:waitPhase("Countdown", 30)
		w:runFor(0.5)
		local before = w:rootOf(ana).CFrame.Position
		local cb = w:pressReset(ana)
		h:equal(cb, "BindableEvent", "na corrida o Redefinir chama o BindableEvent do jogo")
		w:runFor(0.5)
		h:check((w:rootOf(ana).CFrame.Position - before).Magnitude < 0.01, "Redefinir no Countdown não move o corredor")
		h:equal(w:attr(ana, "Falls"), 0, "Redefinir no Countdown não conta queda")

		h:waitPhase("Racing", 4)
		-- Queda antes do CP1: volta ao StartPad.
		h:walkMap(ana, { { 6.5, 3.5, 40 } })
		local t0 = w:now()
		w:teleport(ana, h:mapPoint(6.5, -60, 40))
		w:runFor(0.5)
		local p = h:rootMapPosition(ana)
		h:check(math.abs(p.Z) <= 14 and math.abs(p.Y - 3.5) < 0.6, "abaixo do KillY antes do CP1: volta ao StartPad", tostring(p))
		h:equal(countRemote(w, "Fell", t0), 1, "um Fell (KillY)")
		h:equal(w:attr(ana, "Falls"), 1, "Falls = 1")

		w:runFor(1.2)
		h:walkMap(ana, Pier.toCheckpoint1)
		w:runFor(0.3)
		h:equal(w:attr(ana, "RespawnIndex"), 1, "RespawnIndex 1 depois do CP1")

		-- Abaixo do KillY depois do CP1.
		h:walkMap(ana, { { 6.5, 3.5, 120 } })
		t0 = w:now()
		w:teleport(ana, h:mapPoint(6.5, -45, 120))
		w:runFor(0.5)
		p = h:rootMapPosition(ana)
		h:check(p.Z >= 89 and p.Z <= 101 and math.abs(p.Y - 3.5) < 0.6, "KillY: volta ao CP1", tostring(p))
		h:equal(countRemote(w, "Fell", t0), 1, "um Fell só (KillY)")
		h:equal(w:attr(ana, "Falls"), 2, "Falls = 2")

		-- Água: peça Kill (Touched no cliente).
		w:runFor(1.2)
		h:walkMap(ana, { { 6.5, 3.5, 120 } })
		t0 = w:now()
		w:teleport(ana, h:mapPoint(30, -8.5, 120))
		w:runFor(0.5)
		p = h:rootMapPosition(ana)
		h:check(p.Z >= 89 and p.Z <= 101 and math.abs(p.Y - 3.5) < 0.6, "água (Kill): volta ao CP1", tostring(p))
		h:equal(countRemote(w, "Fell", t0), 1, "um Fell só (Kill)")
		h:equal(w:attr(ana, "Falls"), 3, "Falls = 3")
		local reasons = {}
		for _, r in w.remoteLog do
			if r.remote == "Fell" then
				table.insert(reasons, tostring(r.args[1]))
			end
		end
		h:note("motivos dos Fell: " .. table.concat(reasons, ", "))

		-- Redefinir na corrida.
		w:runFor(1.2)
		h:walkMap(ana, { { 6.5, 3.5, 125 } })
		t0 = w:now()
		w:pressReset(ana)
		w:runFor(0.5)
		p = h:rootMapPosition(ana)
		h:check(p.Z >= 89 and p.Z <= 101, "Redefinir na corrida: volta ao CP1 sem morrer", tostring(p))
		h:equal(countRemote(w, "Fell", t0), 1, "um Fell (Reset)")
		h:equal(w:attr(ana, "Falls"), 4, "Falls = 4")
		local humanoid = w:unwrap(ana).Character:FindFirstChildOfClass("Humanoid")
		h:check(w:wrap(humanoid).Health > 0, "Redefinir na corrida não mata")

		-- Morte por outro motivo: o personagem novo nasce no lobby e o servidor o leva ao checkpoint.
		w:runFor(1.2)
		local character = w:unwrap(ana).Character
		w:setHealth(character:FindFirstChildOfClass("Humanoid"), 0)
		w:runUntil(function()
			return w:unwrap(ana).Character ~= character
		end, 7, "personagem novo depois da morte")
		w:runFor(0.5)
		p = h:rootMapPosition(ana)
		h:check(p.Z >= 89 and p.Z <= 101, "personagem novo volta ao CP1 (RoundService + Respawn)", tostring(p))
		h:equal(w:attr(ana, "InRace"), true, "continua na corrida")
		h:note(string.format("Falls depois da morte: %d", w:attr(ana, "Falls")))

		-- Duas quedas no mesmo instante (água + Redefinir) contam uma vez.
		w:runFor(1.2)
		local falls = w:attr(ana, "Falls")
		t0 = w:now()
		w:teleport(ana, h:mapPoint(30, -8.5, 120))
		w:pressReset(ana)
		w:runFor(0.6)
		h:equal(countRemote(w, "Fell", t0), 1, "queda dupla no mesmo quadro manda um Fell só")
		h:equal(w:attr(ana, "Falls"), falls + 1, "queda dupla conta uma vez")
	end)
	return h:finish(if ok then nil else err)
end
