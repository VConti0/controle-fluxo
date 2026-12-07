-- Roda todos os testes: lune run tests/run.luau
-- Cada arquivo tests/*.spec.luau devolve uma tabela { ["nome do teste"] = function() ... end }.

local fs = require("@lune/fs")
local process = require("@lune/process")

local passed, failed = 0, 0
local files = {}
for _, name in fs.readDir("tests") do
	if name:match("%.spec%.luau$") then
		table.insert(files, name)
	end
end
table.sort(files)

for _, file in files do
	local cases = require("./" .. file:gsub("%.luau$", ""))
	local names = {}
	for name in cases do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local ok, err = pcall(cases[name])
		if ok then
			passed += 1
		else
			failed += 1
			print(`FALHA {file} > {name}\n        {err}`)
		end
	end
end

print(`{passed} passaram, {failed} falharam`)
if failed > 0 or passed == 0 then
	process.exit(1)
end
