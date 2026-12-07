-- Roda todos os testes: lune run tests/run.luau
-- Cada arquivo *.spec.luau devolve uma tabela { ["nome do teste"] = function() ... end }.
-- Procura em tests/ e em tools/maplib/tests/.

local fs = require("@lune/fs")
local process = require("@lune/process")

-- Caminho no disco (a partir da raiz do projeto) e o mesmo lugar visto deste arquivo.
local DIRS = {
	{ disk = "tests", fromHere = "./" },
	{ disk = "tools/maplib/tests", fromHere = "../tools/maplib/tests/" },
}

local passed, failed = 0, 0

for _, dir in DIRS do
	if not fs.isDir(dir.disk) then
		continue
	end
	local files = {}
	for _, name in fs.readDir(dir.disk) do
		if name:match("%.spec%.luau$") then
			table.insert(files, name)
		end
	end
	table.sort(files)

	for _, file in files do
		local label = `{dir.disk}/{file}`
		local loaded, cases = pcall(require, dir.fromHere .. file:gsub("%.luau$", ""))
		if not loaded or type(cases) ~= "table" then
			failed += 1
			print(`FALHA {label} não carregou\n        {cases}`)
			continue
		end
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
				print(`FALHA {label} > {name}\n        {err}`)
			end
		end
	end
end

print(`{passed} passaram, {failed} falharam`)
if failed > 0 or passed == 0 then
	process.exit(1)
end
