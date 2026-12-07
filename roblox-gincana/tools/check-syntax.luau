-- Compila todo arquivo .luau do projeto para pegar erro de sintaxe sem abrir o Studio.
-- Uso: lune run tools/check-syntax.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local ROOTS = { "src", "tools", "maps", "tests" }
local checked, failed = 0, 0

local function walk(dir: string)
	local names = fs.readDir(dir)
	table.sort(names)
	for _, name in names do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			walk(path)
		elseif name:match("%.luau$") then
			checked += 1
			local ok, err = pcall(luau.compile, fs.readFile(path))
			if not ok then
				failed += 1
				print(`ERRO {path}\n        {err}`)
			end
		end
	end
end

for _, root in ROOTS do
	if fs.isDir(root) then
		walk(root)
	end
end

print(`{checked - failed} de {checked} arquivo(s) sem erro de sintaxe`)
if failed > 0 then
	process.exit(1)
end
