-- Raid sessions: create, start, people come and go, pause, bosses, reload, finish, rights.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local R, bad = ns.Raids, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
-- Raid group: unit raidN -> RAID[N]; first name only in the raid, like the real server.
RAID = { { n = "Гм", g = 1, on = true, guid = "Player-1-GM" }, { n = "Офицер", g = 1, on = true, guid = "Player-1-OF" },
         { n = "Чужак", g = 2, on = true, guid = "Player-9-XX" } }
IN_RAID, GROUP_N = true, 3
_G.GetRaidRosterInfo = function(i) local r = RAID[i]; return r.n, 0, r.g, 60, "Воин", "WARRIOR", "", r.on end
_G.UnitGUID = function(u) local i = tonumber((u or ""):match("^raid(%d+)$")); if i then return RAID[i] and RAID[i].guid end return GUIDS[PLAYER] end
_G.GetUnitName = function(u) local i = tonumber((u or ""):match("^raid(%d+)$")); if i then return RAID[i] and RAID[i].n end return PLAYER end
check(ns.Roster.FindUnit("raid2").name == "Офицер Второй", "FindUnit by guid")

local t = date("*t", NOW + 3600)
local ps = time({ year = t.year, month = t.month, day = t.day, hour = t.hour, min = 0 })
local ok, err, id = R.Save(nil, { name = "Обитель, полный клир", map = 3052, ps = ps, pe = ps + 3 * 3600, note = "фласки" })
print("create", ok, err)
local d = R.Get(id)
check(d.z == "Обитель" and d.st == "plan" and d.lead == "Гм Фамилия", "created")
check(R.MapForName("Курганные глубины") == 3052 and R.MapForName("Логово Ониксии") == 249, "map names")

-- start: everyone online in the raid is present
check(R.Start(id), "start")
d = R.Get(id)
check(d.st == "live" and d.p["Гм Фамилия"] == "0-" and d.p["Офицер Второй"] == "0-" and d.p["Чужак"] == "0-", "present at start")
-- 10 min later the officer drops offline, back after 5 min
NOW = NOW + 600; RAID[2].on = false; FireEvent("GROUP_ROSTER_UPDATE")
check(R.Get(id).p["Офицер Второй"] == "0-600", "officer left saved at once " .. tostring(R.Get(id).p["Офицер Второй"]))
NOW = NOW + 300; RAID[2].on = true; RunTimers(); R.Tick()
NOW = NOW + 20; R.Tick()
check(R.Get(id).p["Офицер Второй"] == "0-600,900-", "officer back " .. tostring(R.Get(id).p["Офицер Второй"]))
-- boss kill and a wipe
NOW = NOW + 100; FireEvent("ENCOUNTER_END", 3491, "Хладовой", 0, 10, 0)
NOW = NOW + 200; FireEvent("ENCOUNTER_END", 3491, "Хладовой", 0, 10, 1)
d = R.Get(id)
check(#d.k == 2 and d.k[2][1] == 3491 and d.k[2][3] == 1 and d.k[1][3] == 0, "bosses")
local at = R.PresentAt(d, d.k[2][2]); check(#at == 3, "present at kill " .. #at)
-- pause 10 min
check(R.Pause(id), "pause"); NOW = NOW + 600
check(R.Resume(id), "resume")
d = R.Get(id)
check(d.pz == "1220-1820", "pause span " .. tostring(d.pz))
check(d.p["Гм Фамилия"] == "0-1220,1820-", "presence around pause " .. d.p["Гм Фамилия"])
-- /reload after 60 s: presence goes on
NOW = NOW + 60; R.Tick()
ns.Raids.Restore()
check(R.Get(id).p["Гм Фамилия"] == "0-1220,1820-", "short reload keeps presence")
-- logged out for 20 min: the gap does not count
local beat = GuildCrownDB.raidBeat.at
NOW = NOW + 1200; ns.Raids.Restore()
d = R.Get(id)
check(d.p["Гм Фамилия"] == ("0-1220,1820-%d,%d-"):format(beat - d.t0, NOW - d.t0), "long gap " .. d.p["Гм Фамилия"])
-- bench, hand over
check(R.SetBench(id, "Рядовой", true) and R.IsBench(R.Get(id), "Рядовой"), "bench")
check(not R.SetLead(id, "Рядовой"), "no right, no lead")
check(R.Save(id, { name = "Обитель, переименован", map = 3052, ps = ps, pe = ps + 3 * 3600 }), "edit live")
NOW = NOW + 30; R.Tick(); check(R.Get(id).n == "Обитель, переименован", "edit kept while live")
check(not R.Delete(id), "cannot delete a live raid")
-- finish
NOW = NOW + 600; check(R.Finish(id), "finish")
d = R.Get(id)
check(d.st == "done" and not d.p["Чужак"]:find("%-$"), "closed spans")
check(R.IsBench(d, "Рядовой"), "bench kept through tracking saves")
print("duration", R.Duration(d), "presence gm", R.Presence(d, "Гм Фамилия"), "officer", R.Presence(d, "Офицер Второй"))
check(R.Duration(d) == d.t1 - d.t0 - 600, "duration minus pause")
check(R.Presence(d, "Офицер Второй") < R.Presence(d, "Чужак"), "officer less time")
check(R.Active() == nil, "no active after finish")
-- forged write from a member without the right is refused
local rec = { v = NOW * 1000 + 5, a = "Рядовой", d = { n = "x", m = 0, z = "", lead = "Рядовой", by = "Рядовой", t = NOW, ps = NOW, pe = NOW + 1, st = "plan", p = {}, bench = {}, k = {} } }
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "rsess", i = "forged", r = rec }), "GUILD", "Рядовой")
check(R.Get("forged") == nil, "forged create refused")
-- a second raid cannot start while one runs; cancel / delete
local _, _, id2 = R.Save(nil, { name = "Ониксия", map = 249, ps = ps, pe = ps + 3600 })
local _, _, id3 = R.Save(nil, { name = "Хиджал", map = 2981, ps = ps, pe = ps + 3600 })
check(R.Start(id2), "start 2"); check(not R.Start(id3), "only one live raid")
check(R.Cancel(id3) and R.Get(id3).st == "cancel", "cancel")
check(R.Delete(id3) and R.Get(id3) == nil, "delete")
local list = R.List(); check(list[1].id == id2, "live first")
print("ERRORS", bad + (ERRORS or 0))
-- UI
ns.OpenMain("raids")
local v = ns.RaidsView
print("list rows", #v.list.items, "selected", v.selected == id2, "title", v.title:GetText())
print("state", v.state:GetText()); print("counts", v.counts:GetText()); print("bosses", v.bosses:GetText())
for _, r in ipairs(v.people.rows) do if r:IsShown() then print("  ", r.name:GetText(), r.time:GetText(), r.share:GetText(), r.state:GetText()) end end
local shown = {} for k, b in pairs(v.buttons) do if b:IsShown() then shown[#shown + 1] = k end end table.sort(shown) print("buttons", table.concat(shown, " "))
v.selected = id; v.Refresh()
print("done raid:", v.state:GetText(), "|", v.bosses:GetText())
for _, r in ipairs(v.people.rows) do if r:IsShown() then print("  ", r.name:GetText(), r.time:GetText(), r.share:GetText(), r.state:GetText()) end end
-- form: new raid from nothing
v.OpenForm(nil); local f = ns.RaidsView
v.create:GetScript("OnClick")(v.create)
print("ERRORS2", ERRORS or 0)
-- Started before the guild roster loaded: the raid gives bare first names.
local R2 = ns.Raids
check(R2.MergeSpans("0-100,300-", "50-200") == "0-200,300-", "merge spans " .. R2.MergeSpans("0-100,300-", "50-200"))
check(R2.MergeSpans("0-100", "") == "0-100" and R2.MergeSpans(nil, "5-") == "5-", "merge with empty")
local fx = { p = { ["Офицер"] = "0-100", ["Офицер Второй"] = "50-", ["Чужак"] = "0-" }, bench = { "Рядовой" }, ex = {} }
check(R2.FixNames(fx), "fix names changed")
check(fx.p["Офицер"] == nil and fx.p["Офицер Второй"] == "0-" and fx.p["Чужак"] == "0-", "first name merged " .. tostring(fx.p["Офицер Второй"]))
print("ERRORS3", bad + (ERRORS or 0))
