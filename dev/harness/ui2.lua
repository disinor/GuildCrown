-- Home without recruiting, new recruit page, stats "Состав" tab.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local R = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","Оргриммар","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Офицер Второй-Realm","Офицер",1,60,"Маг","Оргриммар","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {"Рядовой-Realm","Рядовой",4,24,"Жрец","","","",false,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
}
_G.GetNumGuildMembers = function() return #R, 2 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.UnitLevel = function() return 60 end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local E, P, N = ns.Events, ns.Polls, ns.Announce
local t = date("*t", NOW + 86400)
local at = time({ year = t.year, month = t.month, day = t.day, hour = 20, min = 0 })
local _, _, eid = E.Save(nil, { title = "Хиджал", kind = "raid", at = at, note = "фласки", aud = { k = "all" } })
E.Answer(eid, "Гм Фамилия", "Y")
local _, _, pid = P.Create({ q = "Когда рейд?", o = { "Сб", "Вс" }, aud = { k = "all" }, dur = 3600 })
N.Send("Сбор у Хиджала!", { k = "all" }, false)
RunTimers()
ns.OpenMain("home")
local function shown(p) local n = 0 for _, r in ipairs(p.rows) do if r:IsShown() then n = n + 1 print("  ", r.name:GetText(), "|", r.info:GetText()) end end return n end
local hv = ns.HomeView
print("events", shown(hv.events), "polls", shown(hv.polls), "ann", shown(hv.ann), "card", hv.cards.events:GetText())
hv.events.rows[1]:GetScript("OnClick")(hv.events.rows[1]); print("opened event", ns.EventsView.selected == eid, ns.IsPageShown("events"))
ns.OpenMain("home"); hv.polls.rows[1]:GetScript("OnClick")(hv.polls.rows[1]); print("opened poll", ns.PollsView.selected == pid)
-- Find panels through upvalue-free route: OpenMain and walk Update
ns.OpenMain("recruit")
WHO = { { fullName = "Новичок", level = 20, classStr = "Маг", filename = "MAGE", area = "Степи", fullGuildName = "" },
        { fullName = "Второй", level = 30, classStr = "Воин", filename = "WARRIOR", area = "Ясеневый лес", fullGuildName = "" } }
_G.C_FriendList.GetNumWhoResults = function() return #WHO, #WHO end
_G.C_FriendList.GetWhoInfo = function(i) return WHO[i] end
ns.Recruit.Refresh()
local RW = ns.Recruit.Window()
RW.import:GetScript("OnClick")(RW.import)
print("recruit:", RW.count:GetText(), "|", RW.scanResult:GetText(), "|", RW.empty:IsShown())
for _, r in ipairs(RW.list.rows) do if r:IsShown() then print("  ", r.name:GetText(), r.level:GetText(), r.class:GetText(), r.area:GetText(), r.sel:IsShown()) end end
_G.CanGuildInvite = function() return true end
RW.prepare:GetScript("OnClick")(RW.prepare)
print("prepared:", RW.command:GetText(), "|", RW.inviteStatus:GetText())
for _, w in ipairs(WHISPERS) do print("  W", w.kind, w.to, w.text) end
RW.mark:GetScript("OnClick")(RW.mark)
print("after mark:", RW.count:GetText())
RW.skip:GetScript("OnClick")(RW.skip)
print("after skip:", RW.count:GetText(), RW.empty:IsShown())
RW.classFilter:GetScript("OnClick")(RW.classFilter)
RW.community:GetScript("OnClick")(RW.community)
print("texts:", RW.whisperText:GetText(), "|", RW.announcementText:GetText(), "|", RW.announcementStatus:GetText())

ns.OpenMain("stats")
local v = ns.StatsView
v.tabButtons.comp:GetScript("OnClick")(v.tabButtons.comp)
print("comp:", v.compSummary:GetText())
for i, r in ipairs(v.levelRows) do print("  ", r.label:GetText(), r.value:GetText()) end
print("  class WARRIOR", v.classRows.WARRIOR.value:GetText(), v.classRows.WARRIOR.names)
v.compOnlineBtn:GetScript("OnClick")(v.compOnlineBtn)
print("online:", v.compSummary:GetText(), v.classRows.PRIEST.value:GetText())
v.tabButtons.activity:GetScript("OnClick")(v.tabButtons.activity)
print("activity shown", v.content:IsShown(), v.comp:IsShown())
ns.OpenMain("home")
print("ERRORS", ERRORS or 0)
local RW2 = ns.Recruit.Window()
print("page", RW2:GetParent():GetWidth(), RW2:GetParent():GetHeight(), "rows", #RW2.list.rows)
