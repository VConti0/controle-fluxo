--!strict
-- Esteira: técnica clássica de peça ancorada com velocidade própria; o Humanoid é levado pela
-- velocidade do piso. Configurada uma vez no start, sem passo por quadro.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Obstacles = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Obstacles")
local Schema = require(Obstacles:WaitForChild("Schema"))
local Physics = require(script.Parent.Parent.Physics)

local Conveyor = {}

function Conveyor.start(ctx: Physics.Ctx)
	local velocity = ctx.params.Velocity :: Vector3 -- local ao Belt
	local belts = Schema.partsNamed(ctx.root, "Belt")
	for _, instance in belts do
		local belt = instance :: BasePart
		-- O mapa foi movido com PivotTo: a direção vem do CFrame atual da peça.
		belt.AssemblyLinearVelocity = belt.CFrame:VectorToWorldSpace(velocity)
	end
	ctx.own(function()
		for _, instance in belts do
			(instance :: BasePart).AssemblyLinearVelocity = Vector3.zero
		end
	end)
end

return Conveyor
