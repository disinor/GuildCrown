local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local St = ns.Statics
local ok, err, id = St.Create({ name = "A", size = 10, raid = "", schedule = "", note = "", leader = "" })
St.Place(id, "Офицер Второй", 1); ns.OpenStatic(id); local v = ns.StaticsView
local s = v.groups[1].slots[1]
print(xpcall(s:GetScript("OnClick"), debug.traceback, s, "RightButton"))
St.StartCall(id, "x"); v.Refresh()
print(xpcall(s:GetScript("OnClick"), debug.traceback, s, "RightButton"))
print("ERRORS", ERRORS or 0)
