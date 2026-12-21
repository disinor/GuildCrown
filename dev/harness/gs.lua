local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
local Ser = LibStub("AceSerializer-3.0")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
print("unit score", ns.GS.UnitScore("player"))
for _, fn in ipairs(TIMERS or {}) do fn() end; TIMERS = {}
for _, fn in ipairs(TIMERS or {}) do fn() end
print("own record", ns.GS.Get("Гм Фамилия"))
-- officer's GS via PUT
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "gs", i = "Офицер Второй", r = { v = ns.Now()*1000, a = "Офицер Второй", d = { s = 2100, i = 80 } } }), "GUILD", "Офицер Второй")
print("officer", ns.GS.Get("Офицер Второй"), ns.GS.Text("Офицер Второй"))
-- forged: Рядовой puts officer's gs
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "gs", i = "Офицер Второй", r = { v = ns.Now()*1000+5, a = "Рядовой", d = { s = 1, i = 1 } } }), "GUILD", "Рядовой")
print("after forge", ns.GS.Get("Офицер Второй"))
-- relay of officer record by Рядовой (openRelay)
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "RECS", recs = { { c = "gs", i = "Офицер Второй", r = { v = ns.Now()*1000+9, a = "Офицер Второй", d = { s = 2200, i = 81 } } } } }), "WHISPER", "Рядовой")
print("after relay", ns.GS.Get("Офицер Второй"))
print(ns.GS.Describe("Офицер Второй")); print(ns.GS.Describe("Рядовой"))
for _, k in ipairs({"home","guild","statics"}) do local ok, e = xpcall(ns.OpenMain, debug.traceback, k) if not ok then print("FAIL", k, e) end end
local St = ns.Statics; local ok, err, id = St.Create({ name = "A", size = 10, raid = "", schedule = "", note = "", leader = "" })
St.Place(id, "Офицер Второй", 1); St.Place(id, "Гм Фамилия", 2); ns.OpenStatic(id)
print("ERRORS", ERRORS or 0)
