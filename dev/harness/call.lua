local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
local Ser = LibStub("AceSerializer-3.0")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local St = ns.Statics
local ok, err, id = St.Create({ name = "Основа", size = 10, raid = "Огненные Недра", schedule = "Ср 20:00", note = "фласки", leader = "", need = { T = 2, H = 3 } })
print("create", ok, err)
St.Place(id, "Гм Фамилия", 1); St.Place(id, "Офицер Второй", 2); St.Place(id, "Рядовой", 7)
print("vacancy:", St.VacancyText(St.Get(id)))
ns.OpenStatic(id); local v = ns.StaticsView
v.OpenCallForm(); v.callForm = nil
print("start", St.StartCall(id, "Ср 20:00"))
for _, fn in ipairs(TIMERS or {}) do pcall(fn) end; TIMERS = {}
print("pending for me", #St.PendingCalls())
print("respond", St.Respond(id, "Гм Фамилия", "Y"))
print("leader marks Рядовой", St.Respond(id, "Рядовой", "N"))
-- officer answers via network
local c = St.Get(id).call
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "rsvp", i = id .. "|Офицер Второй", r = { v = ns.Now()*1000+1, a = "Офицер Второй", d = { k = c.k, r = "L" } } }), "GUILD", "Офицер Второй")
-- Рядовой forging answer for Офицер (not editor) 
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "rsvp", i = id .. "|Офицер Второй", r = { v = ns.Now()*1000+2, a = "Рядовой", d = { k = c.k, r = "N" } } }), "GUILD", "Рядовой")
local n = St.CallCounts(id, St.Get(id)); print("counts Y L N none", n.Y, n.L, n.N, n.none)
v.Refresh()
print("end", St.EndCall(id))
-- arrange: raid with three, wrong groups
IN_RAID = true; GROUP_N = 3
-- like the server: the raid roster has bare first names
RAID = { { n = "Гм", g = 3 }, { n = "Офицер", g = 1 }, { n = "Рядовой", g = 1 } }
_G.GetUnitName = function(u) local i = tonumber((u or ""):match("^raid(%d+)$")); if i then return RAID[i].n end return PLAYER end
_G.UnitGUID = function(u) if (u or ""):match("^raid") then return nil end return GUIDS[PLAYER] end
print("arrange", St.ArrangeRaid(id))
for k = 1, 10 do FireEvent("GROUP_ROSTER_UPDATE"); for _, fn in ipairs(TIMERS or {}) do pcall(fn) end; TIMERS = {} end
for _, r in ipairs(RAID) do print("  raid", r.n, r.g) end
if not (RAID[1].g == 1 and RAID[2].g == 1 and RAID[3].g == 2) then print("FAIL arrange by first names"); ERRORS = (ERRORS or 0) + 1 end
for _, a in ipairs(ACTIONS) do print("  action:", a) end
print("ERRORS", ERRORS or 0)
