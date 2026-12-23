-- When members play and raid: the question at login, officers filling it in, time
-- zones, the filter on "Гильдия", the "Расписание" tab.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
-- The clock of this computer: UTC + ZONE hours, whatever the real one is.
local ZONE, realDate, realTime = 3, os.date, os.time
local function utcTime(t) local y, m = t.year, t.month; if m <= 2 then y, m = y - 1, m + 12 end
  local days = 365 * y + y // 4 - y // 100 + y // 400 + (153 * (m - 3) + 2) // 5 + t.day - 719469
  return days * 86400 + (t.hour or 12) * 3600 + (t.min or 0) * 60 + (t.sec or 0) end
_G.date = function(f, t) t = t or NOW; if f:sub(1, 1) == "!" then return realDate(f, t) end return realDate("!" .. f, t + ZONE * 3600) end
_G.time = function(t) return t and utcTime(t) - ZONE * 3600 or NOW end
local GM, OF, RY, SP = "Гм Фамилия", "Офицер Второй", "Рядовой", "Спящий"
local R = {
  {GM.."-Realm","Глава",0,60,"Воин","","танк","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {OF.."-Realm","Офицер",1,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {RY.."-Realm","Рядовой",4,24,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
  {SP.."-Realm","Рядовой",4,60,"Маг","","","",false,0,"MAGE",0,0,false,false,0,"Player-1-SP"},
}
_G.GetNumGuildMembers = function() return #R, 3 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.IsInInstance = function() return false end
local combat = false; _G.InCombatLockdown = function() return combat end
local function click(b) b:GetScript("OnClick")(b) end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local S, F = ns.Schedule, ns.ScheduleForm
RunTimers()
check("asked at login", F.win and F.win:IsShown() and F.win.name == GM and F.win.never:IsShown())
click(F.win.later); ns.OpenMain("home"); check("later: not at once", not F.win:IsShown())
NOW = NOW + 21 * 3600; combat = true; ns.OpenMain("home"); check("not in combat", not F.win:IsShown())
combat = false; ns.OpenMain("home"); check("asked again next day, on opening the addon", F.win:IsShown())
local w = F.win
click(w.save); check("play time needed", w:IsShown() and w.error:GetText() ~= "")
w.a:SetValue(18); w.b:SetValue(1); click(w.save); check("days needed", w:IsShown())
click(w.days[5]); click(w.days[7]); click(w.save); check("raid time needed", w:IsShown())
w.r:SetValue(22); w.s:SetValue(2); click(w.save); check("saved", not w:IsShown())
local d = ns.Sync.Get("sched", GM)
check("kept in UTC", d.a == 15 and d.b == 22 and d.r == 19 and d.s == 23 and d.d == "57")
ns.OpenMain("home"); check("not asked any more", not w:IsShown())
local t, by = S.Get(GM); check("read back", t.a == 18 and t.b == 1 and t.r == 22 and t.days[5] and t.days[7] and not t.days[6] and by == GM)
ZONE = 10; t = S.Get(GM); check("seven hours east: the next day", t.r == 5 and t.days[6] and t.days[1] and not t.days[5]); ZONE = -6
t = S.Get(GM); check("west", t.r == 13 and t.days[5]); ZONE = 3
check("over midnight", S.Raids(S.Get(GM), 5, 23) and S.Raids(S.Get(GM), 6, 1) and not S.Raids(S.Get(GM), 5, 1) and not S.Raids(S.Get(GM), 6, 23) and S.Raids(S.Get(GM), 1, 0))
check("plays", S.Plays(S.Get(GM), 0) and not S.Plays(S.Get(GM), 1) and S.Plays(S.Get(GM), 18) and not S.Plays(S.Get(GM), 17))
print(S.Text(GM))

-- who may write whose
local n = 0
local function put(who, id, data) n = n + 1; FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "sched", i = id, r = { v = NOW * 1000 + n, a = who, d = data } }), "GUILD", who) end
put(RY, RY, { a = 10, b = 14 }); check("a member their own, no raids", S.Get(RY) and not S.Get(RY).r and not S.Raids(S.Get(RY)))
put(RY, SP, { a = 1, b = 2 }); check("not another's", not S.Get(SP))
put(OF, SP, { a = 15, b = 20, r = 17, s = 20, d = "5" }); check("an officer another's", S.Get(SP) and select(2, S.Get(SP)) == OF)
for _, x in ipairs({ {}, { a = 24, b = 1 }, { a = 1.5, b = 1 }, { a = 1, b = 2, r = 3 }, { a = 1, b = 2, r = 3, s = 4, d = "8" }, { a = 1, b = 2, r = 3, s = 4, d = "" } }) do put(OF, SP, x) end
check("garbage refused", S.Get(SP).a == 18)

-- the guild page
ns.OpenMain("guild"); local g = ns.GuildView; click(g.onlineToggle)
local function names() local l = {} for _, i in ipairs(g.list.items) do l[#l + 1] = i.name end table.sort(l) return table.concat(l, ",") end
local function set(p, day, h) g.when.play:SetValue(p); g.when:SetSlot(day, h); ns.Fire("ROSTER"); return names() end
local both = GM .. "," .. SP
check("all", #g.list.items == 4)
check("plays at 19", set(19) == both and set(14) == RY)
check("raid day", set("", 5) == both and set("", 7) == GM)
check("raid hour", set("", nil, 22) == both and set("", nil, 1) == GM)
check("day and hour", set("", 6, 1) == GM and set("", 5, 21) == SP)
check("not filled in", set("none") == OF)
click(g.filter.reset); check("reset clears it", #g.list.items == 4 and g.when.play.value == "")
g.Select(ns.Roster.Get(SP)); local c = g.Card()
check("card", c.sched:GetText() == S.Text(SP) and c.schedEdit:IsShown() and c:GetHeight() + 4 <= c:GetParent():GetHeight())
click(c.schedEdit); check("officer opens it filled in", w:IsShown() and w.name == SP and w.a.value == 18 and w.days[5].checked and not w.never:IsShown())
click(w.noRaid); NOW = NOW + 10; click(w.save); check("changed to no raids", not S.Get(SP).r and S.Get(SP).a == 18 and select(2, S.Get(SP)) == GM)
NOW = NOW + 10; put(OF, SP, { a = 15, b = 20, r = 17, s = 20, d = "5" })
local can = ns.Perms.Can; ns.Perms.Can = function(who, k) return k ~= "roles" and can(who, k) end
g.Select(nil); g.Select(ns.Roster.Get(SP)); check("no right: only to read", not c.schedEdit:IsShown() and not S.CanSet(SP) and S.CanSet(GM)); ns.Perms.Can = can

-- the tab
ns.OpenMain("stats"); local v, V = ns.StatsView, ns.StatsSchedule; click(v.tabButtons.sched)
check("tab", V.frame:IsShown() and not v.content:IsShown() and #V.list.items == 4 and V.list.items[4].name == OF)
print(V.summary:GetText())
check("grid", V.cells[5][22].n == 2 and V.cells[5][20].n == 1 and V.cells[6][1].n == 1 and V.cells[2][20].n == 0)
check("best time", V.summary:GetText():find("3 из 4", 1, true) and V.summary:GetText():find("Пт, 22:00", 1, true))
click(V.cells[5][22]); check("a cell shows its players", #V.list.items == 2 and V.cells[5][22].sel:IsShown())
click(V.cells[5][22]); check("again: everyone", #V.list.items == 4)
V.filter.class:SetValue("MAGE"); V.Update(); check("the grid follows the filter", V.cells[5][22].n == 1 and #V.list.items == 2); click(V.filter.reset)
for _, h in ipairs(V.headers) do click(h) end
click(V.list.rows[1]); check("a row opens the form", w:IsShown())
local bottom = V.list:GetHeight() + 28; check("the list fits", bottom <= V.list:GetParent():GetHeight() and #V.list.rows >= 8)

-- never
ns.Sync.Delete("sched", GM); GuildCrownDB.schedLater = nil; w:Hide(); ns.OpenMain("home"); check("asked", w:IsShown())
click(w.never); NOW = NOW + 9 * 86400; ns.OpenMain("home"); check("never again", not w:IsShown())
print("ERRORS", ERRORS)
