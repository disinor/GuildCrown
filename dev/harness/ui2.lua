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
N.Send("Сбор у Хиджала!", { k = "all" })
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

do -- texts change only after a confirmation
  local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = (ERRORS or 0) + 1 end end
  local function click(b) b:GetScript("OnClick")(b) end
  local function confirm() return ns.UI.ConfirmFrame() end
  for _, k in ipairs({ { "whisperText", "whisperTextStatus" }, { "announcementText", "announcementStatus" } }) do
    local box, status = RW[k[1]], RW[k[2]]
    local before = box:GetText()
    check(k[1] .. " ready by default", before:find("Тестовая гильдия", 1, true) and before:find("ведёт набор", 1, true) and before:find("свой аддон GuildCrown", 1, true) and #before <= 255)
    local function type_(text) box:GetScript("OnEditFocusGained")(box); box:SetText(text); box:GetScript("OnTextChanged")(box, true) end
    check(k[1] .. " locked at first", not box.editing and box.edit:IsShown() and not box.save:IsShown())
    type_("Новый текст"); ns.Recruit.Refresh()
    check("draft stays, not saved", box:GetText() == "Новый текст" and GuildCrownDB[k[1]] == nil and status:GetText():find("Не сохранено", 1, true))
    click(box.cancel); check("cancel puts the old one back", box:GetText() == before and not box.editing)
    type_("Новый текст"); click(box.save)
    check("asks, shows both", confirm():IsShown() and confirm().text:GetText():find(before, 1, true) and confirm().text:GetText():find("Новый текст", 1, true))
    click(confirm().no); check("no: still a draft", GuildCrownDB[k[1]] == nil and box.editing and box:GetText() == "Новый текст")
    box:GetScript("OnEnterPressed")(box); click(confirm().yes)
    check("yes: saved", GuildCrownDB[k[1]] == "Новый текст" and not box.editing and box:GetText() == "Новый текст")
    type_(("я"):rep(200)); click(box.save)
    check("too long: refused", not confirm():IsShown() and status:GetText():find("255", 1, true) and GuildCrownDB[k[1]] == "Новый текст")
    click(box.cancel)
    click(box.fill); check("ready text: asks first", confirm():IsShown() and GuildCrownDB[k[1]] == "Новый текст" and confirm().text:GetText():find(before, 1, true))
    click(confirm().yes); check("ready text put in", GuildCrownDB[k[1]] == before and box:GetText() == before)
    click(box.fill); check("already there: no question", not confirm():IsShown() and not box.editing)
    local guild = GetGuildInfo
    GetGuildInfo = function() return ("Ж"):rep(24) end
    click(box.fill); check("longest guild name fits", confirm():IsShown() and #box:GetText() <= 255 and box:GetText():find("аддон", 1, true)); print("  ", #box:GetText(), box:GetText()); click(confirm().no); click(box.cancel)
    if k[1] == "announcementText" then
      GuildCrownDB.communityID = 5; click(box.fill)
      check("room for the link", #box:GetText() + 130 <= 255); print("  ", #box:GetText(), box:GetText()); click(confirm().no); click(box.cancel); GuildCrownDB.communityID = nil
    end
    GetGuildInfo = guild
    GuildCrownDB[k[1]] = "Новый текст"; ns.Recruit.Refresh()
    box:GetScript("OnEditFocusGained")(box); box:GetScript("OnEditFocusLost")(box)
    check("left without a change", not box.editing)
  end
  local a = RW.announcementText
  a:GetScript("OnEditFocusGained")(a); a:SetText(""); click(a.save); check("empty announcement refused", not confirm():IsShown() and a.problem); click(a.cancel)
  local w = RW.whisperText
  w:GetScript("OnEditFocusGained")(w); w:SetText(""); click(w.save); click(confirm().yes); check("empty whisper switches it off", GuildCrownDB.whisperText == "")
  local done
  ns.Recruit.SetAnnouncement("Нужны танки", function() done = true end)
  check("from a static: asks too", confirm():IsShown() and GuildCrownDB.announcementText == "Новый текст" and not done)
  click(confirm().yes)
  -- the same text as a yell
  local general = C_ChatInfo.GetGeneralChannelLocalID
  C_ChatInfo.GetGeneralChannelLocalID = function() return nil end
  WHISPERS = {}; click(RW.yell)
  check("yelled, no channel needed", #WHISPERS == 1 and WHISPERS[1].kind == "YELL" and WHISPERS[1].text == "Нужны танки" and WHISPERS[1].to == nil)
  C_ChatInfo.GetGeneralChannelLocalID = function() return 1 end
  ns.Recruit.Refresh(); check("status", RW.announcementStatus:GetText() == "Крикнули.")
  WHISPERS = {}; click(RW.announce)
  check("General still works", #WHISPERS == 1 and WHISPERS[1].kind == "CHANNEL" and WHISPERS[1].text == "Нужны танки")
  C_ChatInfo.GetGeneralChannelLocalID = general
  check("then replaces", GuildCrownDB.announcementText == "Нужны танки" and a:GetText() == "Нужны танки" and done)
end

ns.OpenMain("stats")
local v = ns.StatsView
v.tabButtons.comp:GetScript("OnClick")(v.tabButtons.comp)
print("comp:", v.compSummary:GetText())
for i, r in ipairs(v.levelRows) do print("  ", r.label:GetText(), r.value:GetText()) end
print("  class WARRIOR", v.classRows.WARRIOR.value:GetText(), v.classRows.WARRIOR.names)
v.compOnlineBtn:GetScript("OnClick")(v.compOnlineBtn)
print("online:", v.compSummary:GetText(), v.classRows.PRIEST.value:GetText())
do -- level filter and class order
  local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = (ERRORS or 0) + 1 end end
  local function click(b) b:GetScript("OnClick")(b) end
  local function n(cf) return tonumber(v.classRows[cf].value:GetText():match("^%d+")) end
  local function sort(key) v.classSort = key; v.UpdateComposition() end
  click(v.compAll)
  check("all levels", n("PRIEST") == 1 and n("MAGE") == 1)
  R[4] = {"Второй Маг-Realm","Рядовой",4,30,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-M2"}
  FireEvent("GUILD_ROSTER_UPDATE"); RunTimers(); v.UpdateComposition()
  check("most first", v.classOrder[1] == "MAGE" and n("MAGE") == 2)
  sort("least"); check("least first", v.classOrder[#v.classOrder] == "MAGE")
  sort("name"); check("by name keeps all", #v.classOrder == 9)
  sort("most")
  click(v.levelTop); check("only 60", n("MAGE") == 1 and n("WARRIOR") == 1 and n("PRIEST") == 0)
  v.levelFrom:SetText("20"); v.levelTo:SetText("30"); v.UpdateComposition()
  check("20 to 30", n("MAGE") == 1 and n("PRIEST") == 1 and n("WARRIOR") == 0)
  v.levelFrom:SetText("30"); v.levelTo:SetText("20"); v.UpdateComposition()
  check("reversed range", n("MAGE") == 1 and n("PRIEST") == 1)
  v.levelFrom:SetText("30"); v.levelTo:SetText(""); v.UpdateComposition()
  check("from only", n("MAGE") == 2 and n("PRIEST") == 0)
  click(v.levelAll); check("filter cleared", n("MAGE") == 2 and n("PRIEST") == 1)
end
v.tabButtons.activity:GetScript("OnClick")(v.tabButtons.activity)
print("activity shown", v.content:IsShown(), v.comp:IsShown())
ns.OpenMain("home")
print("ERRORS", ERRORS or 0)
local RW2 = ns.Recruit.Window()
print("page", RW2:GetParent():GetWidth(), RW2:GetParent():GetHeight(), "rows", #RW2.list.rows)
