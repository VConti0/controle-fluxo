-- Confere todos os mapas gerados em build/maps contra docs/CONTRATO.md.
-- Uso: lune run tools/validate-maps.luau   (depois de tools/build.sh)

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local check = require("./lib/contract-check")

local DIR = "build/maps"
local failed = 0
local total = 0
local orders: { [number]: string } = {}

local names = fs.readDir(DIR)
table.sort(names)
for _, name in names do
	if not name:match("%.rbxm$") then
		continue
	end
	total += 1
	local roots = roblox.deserializeModel(fs.readFile(`{DIR}/{name}`))
	local problems = {}
	if #roots ~= 1 or roots[1].ClassName ~= "Model" then
		table.insert(problems, "o arquivo deve conter exatamente um Model")
	else
		local map = roots[1]
		problems = check(map)
		local order = map:GetAttribute("Order")
		if type(order) == "number" and order > 0 then
			if orders[order] then
				table.insert(problems, `Order {order} já é usado por {orders[order]}`)
			end
			orders[order] = map.Name
		end
	end
	if #problems == 0 then
		print(`ok    {name}`)
	else
		failed += 1
		print(`FALHA {name}`)
		for _, problem in problems do
			print(`        - {problem}`)
		end
	end
end

print(`{total - failed} de {total} mapa(s) passaram`)
if total == 0 or failed > 0 then
	process.exit(1)
end
