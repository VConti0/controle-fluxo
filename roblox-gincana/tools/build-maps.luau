-- Gera build/maps/<Nome>.rbxm a partir de cada arquivo em maps/.
-- Cada arquivo de mapa devolve uma função sem argumentos que devolve o Model do mapa.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local MAPS_DIR = "maps"
local OUT_DIR = "build/maps"

if fs.isDir(OUT_DIR) then
	fs.removeDir(OUT_DIR)
end
fs.writeDir(OUT_DIR)

local files = {}
for _, name in fs.readDir(MAPS_DIR) do
	if name:match("%.luau$") then
		table.insert(files, name)
	end
end
table.sort(files)

for _, name in files do
	local build = require("../" .. MAPS_DIR .. "/" .. name:gsub("%.luau$", ""))
	assert(type(build) == "function", `{name} precisa devolver uma função`)
	local map = build()
	assert(map.ClassName == "Model", `{name} precisa devolver um Model`)
	fs.writeFile(`{OUT_DIR}/{map.Name}.rbxm`, roblox.serializeModel({ map }))
	print(`mapa {map.Name} <- {MAPS_DIR}/{name} ({#map:GetDescendants()} instâncias)`)
end
print(`{#files} mapa(s) gerado(s) em {OUT_DIR}`)
