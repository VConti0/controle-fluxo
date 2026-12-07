-- Cenário 0: o próprio simulador. O que não existe no Roblox tem de dar erro, e o que existe mas o
-- simulador não implementa tem de dar "não implementado no simulador: Classe.Membro".

local Harness = require("../lib/Harness")

return function()
	local h = Harness.new("0 · fidelidade do simulador")
	local w = h.world
	local ok, err = pcall(function()
		w:startServer()
		local ana = w:addPlayer("Ana", 101)
		w:runFor(0.5)
		local function attempt(side, fn)
			local okRun, message = pcall(function()
				w:runAs(side, fn)
			end)
			return okRun, tostring(message)
		end
		local cases = {
			{ "método do Roblox fora da lista", nil, function()
				w.game:GetService("Workspace"):FindPartOnRay()
			end, "não implementado no simulador: Workspace.FindPartOnRay" },
			{ "evento do Roblox fora da lista", nil, function()
				local _ = w.workspace.Changed
			end, "não implementado no simulador: Workspace.Changed" },
			{ "propriedade que não existe", nil, function()
				local part = w.game:GetService("Workspace"):FindFirstChildWhichIsA("Model")
				part.Velocidade = 1
			end, "Velocidade" },
			{ "classe que não existe", nil, function()
				local env = w:_baseEnv(w.server)
				env.Instance.new("Peca")
			end, "Unable to create an Instance" },
			{ "enum que não existe", nil, function()
				local env = w:_baseEnv(w.server)
				local _ = env.Enum.HumanoidStateType.Voando
			end, "Voando" },
			{ "propriedade somente leitura", nil, function()
				local env = w:_baseEnv(w.server)
				local p = env.Instance.new("Part")
				p.ClassName = "Model"
			end, "read only" },
			{ "RenderStepped no servidor", nil, function()
				w.game:GetService("RunService").RenderStepped:Connect(function() end)
			end, "só pode ser usado no cliente" },
			{ "FireServer no servidor", nil, function()
				w.game:GetService("ReplicatedStorage").Remotes.SetQueued:FireServer(true)
			end, "só pode ser usado no cliente" },
			{ "FireAllClients no cliente", w:sideOf(ana), function()
				w.game:GetService("ReplicatedStorage").Remotes.RaceResults:FireAllClients({})
			end, "só pode ser usado no servidor" },
			{ "SetNetworkOwner em peça ancorada", nil, function()
				local env = w:_baseEnv(w.server)
				local p = env.Instance.new("Part")
				p.Anchored = true
				p.Parent = w.workspace
				p:SetNetworkOwner(nil)
			end, "Anchored" },
		}
		for _, case in cases do
			local okRun, message = attempt(case[2], case[3])
			h:check(not okRun and string.find(message, case[4], 1, true) ~= nil, `{case[1]} dá erro claro`, message)
		end
		h:equal(w:runAs(w:sideOf(ana), function()
			return w.game:GetService("Players").LocalPlayer
		end), w:wrap(w:unwrap(ana)), "LocalPlayer no cliente é o próprio jogador")
		h:equal(w:runAs(nil, function()
			return w.game:GetService("Players").LocalPlayer
		end), nil, "LocalPlayer no servidor é nil")
		h:equal(w:runAs(nil, function()
			return w.game:GetService("RunService"):IsServer()
		end), true, "IsServer no servidor")
	end)
	return h:finish(if ok then nil else err)
end
