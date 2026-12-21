local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local St = ns.Statics
local ok, err, id = St.Create({ name = "A", size = 10, raid = "", schedule = "", note = "", leader = "" })
ns.OpenStatic(id)
local v = ns.StaticsView
local function click(s, b) local fn = s:GetScript("OnClick"); local ok, e = xpcall(fn, debug.traceback, s, b or "LeftButton") if not ok then print("CLICK ERR", e) end end
local g1 = v.groups[1]
click(g1.slots[1])                               -- empty → picker
print("picker shown", v.picker.__shown)
-- click first picker row
local prow = nil
-- picker list rows are inside; find via StaticsView? use St.Place directly to emulate selection
St.Place(id, "Гм Фамилия", 1); St.Place(id, "Офицер Второй", 2); v.Refresh()
click(g1.slots[1]); print("picked", v.picked and v.picked.n)
click(v.groups[2].slots[3]); local d = St.Get(id); print("moved to 8:", d.slots[8] and d.slots[8].n)
click(v.groups[1].slots[2], "RightButton")
click(v.bench.slots[1])   -- empty bench → picker
v.OpenForm(id)
print("ERRORS", ERRORS or 0)
