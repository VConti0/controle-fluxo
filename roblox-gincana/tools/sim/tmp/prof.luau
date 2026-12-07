local World = require("../lib/World")
local w = World.new({})
local prof = {}
local orig = w._fireRun
w._fireRun = function(self, name, ...)
  local t = os.clock(); orig(self, name, ...); prof[name] = (prof[name] or 0) + os.clock() - t
end
for _, n in {"_moveWalkers","_touches"} do local o = w[n]; w[n] = function(self, ...) local t=os.clock(); o(self, ...); prof[n]=(prof[n] or 0)+os.clock()-t end end
local oa = w.sched.advance
w.sched.advance = function(s, dt) local t=os.clock(); oa(s, dt); prof.advance=(prof.advance or 0)+os.clock()-t end
w:startServer()
local ps = {}
for i = 1, 6 do ps[i] = w:addPlayer("P"..i, i) end
w:runFor(1)
for _, p in ps do w:click(p, "GincanaHud.QueueButton") end
local t0 = os.clock()
w:runFor(40)
print("total", os.clock() - t0, w:phase())
for k, v in prof do print(k, v) end
