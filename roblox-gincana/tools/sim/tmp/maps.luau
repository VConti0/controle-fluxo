local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
for _, f in fs.readDir("build/maps") do
  local m = roblox.deserializeModel(fs.readFile("build/maps/"..f))[1]
  local kinds = {}
  for _, d in m:GetDescendants() do if d:HasTag("Obstacle") then local t = d:GetAttribute("Type"); kinds[t] = (kinds[t] or 0) + 1 end end
  local s = {} for k, v in kinds do table.insert(s, k.."x"..v) end
  print(f, m:GetAttribute("Order"), table.concat(s, " "))
end
