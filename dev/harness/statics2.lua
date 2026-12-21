local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
local Ser = LibStub("AceSerializer-3.0")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local St = ns.Statics
local ok, err, id = St.Create({ name = "A", size = 20, raid = "", schedule = "", note = "", leader = "Офицер Второй" })
local base = St.Get(id)
local function put(sender, d, v) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "statics", i = id, r = { v = v, a = sender, d = d } }), "GUILD", sender) end
-- officer rank 1 has statics_any by default → can change leader. Make leader someone without rights: Рядовой
St.Update(id, { name = "A", size = 20, raid = "", schedule = "", note = "", leader = "Рядовой" })
print("leader now", St.Get(id).leader)
local d = { name = "A2", size = 20, owner = base.owner, leader = "Рядовой", slots = { [3] = { n = "Рядовой", r = "D" } }, bench = {}, raid = "", schedule = "", note = "" }
put("Рядовой", d, ns.Now() * 1000 + 100); print("leader edit roster:", St.Get(id).name)
local d2 = { name = "A3", size = 20, owner = base.owner, leader = "Офицер Второй", slots = {}, bench = {}, raid = "", schedule = "", note = "" }
put("Рядовой", d2, ns.Now() * 1000 + 200); print("leader changes leader (should stay A2):", St.Get(id).name)
local bad = { name = "B", size = 25, owner = base.owner, leader = "Рядовой", slots = {}, bench = {}, raid = "", schedule = "", note = "" }
put("Рядовой", bad, ns.Now() * 1000 + 300); print("invalid size (stay A2):", St.Get(id).name)
for _, k in ipairs({"statics"}) do ns.OpenMain(k) end
print(xpcall(ns.OpenStatic, debug.traceback, nil))
print("ERRORS", ERRORS or 0)
