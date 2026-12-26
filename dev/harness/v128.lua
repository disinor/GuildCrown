-- 1.28.0: auto recruiting, who has the addon + the link whisper, asking a poll again.
local H = (arg[0]:match("^(.*/)") or "./")
local CLOCK = 1000
local ns = dofile(H .. "run2.lua")
SETTLED(ns)
_G.GetTime = function() return CLOCK end
local Ser = LibStub("AceSerializer-3.0")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local GM, OF, RY, SP, NEW = "Гм Фамилия", "Офицер Второй", "Рядовой", "Спящий", "Новенький"
local R = {
  {GM.."-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {OF.."-Realm","Офицер",1,40,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {RY.."-Realm","Рядовой",4,24,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
  {SP.."-Realm","Рядовой",4,60,"Жрец","","","",false,0,"PRIEST",0,0,false,false,0,"Player-1-SP"},
}
_G.GetNumGuildMembers = function() return #R, 3 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.UnitExists = function() return false end
_G.WorldFrame = CreateFrame("Frame")
local function recv(msg, sender, dist) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist or "GUILD", sender) end
local function pass(sec) NOW, CLOCK = NOW + sec, CLOCK + sec end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local A, P, W, S, Rec = ns.AddonUsers, ns.Polls, ns.Whisper, ns.Sync, ns.Recruit

-- who has the addon ---------------------------------------------------------
check("own copy reported", S.Get(A.USERS, GM) and S.Get(A.USERS, GM).ver == ns.VERSION)
recv({ t = "HI", ver = "1.27.0" }, OF, "WHISPER")
recv({ t = "RECS", recs = { { c = "addonu", i = SP, r = { v = NOW * 1000, a = SP, d = { ver = "1.28.0", at = NOW } } } } }, OF, "WHISPER")
local n = A.Counts()
check("counts include offline", n.total == 4 and n.online == 3 and n.users == 3 and n.usersOnline == 2)
recv({ t = "PUT", c = "addonu", i = RY, r = { v = NOW * 1000, a = OF, d = { ver = "1", at = NOW } } }, OF)
check("nobody reports for another", A.State(RY) == nil)
ns.OpenMain("stats"); ns.StatsView.tabButtons.addon:GetScript("OnClick")(ns.StatsView.tabButtons.addon)
local V = ns.StatsAddon
check("tab lists all", #V.list.items == 4 and V.frame:IsShown() and not ns.StatsView.content:IsShown())
V.filters.without:GetScript("OnClick")(V.filters.without)
check("filter without", #V.list.items == 1 and V.list.items[1].m.name == RY)
print(V.cards.online:GetText(), V.cards.all:GetText(), V.cards.without:GetText())

-- the link ------------------------------------------------------------------
check("no link yet", not A.Send({ RY }))
check("bad link", not A.SaveConfig("просто текст", "x", false) and not A.SaveConfig("", "x", true))
check("saved", A.SaveConfig(" https://discord.gg/abcdef ", A.DEFAULT_TEXT, true))
WHISPERS = {}
local function drain() for _ = 1, 12 do A.Tick() end end
check("one target", #A.Targets() == 1 and A.Send(A.Targets())); drain()
for _, w in ipairs(WHISPERS) do print("  ", w.to, #w.text, w.text) end
local whole = #WHISPERS >= 2 and WHISPERS[1].text:find("https://discord.gg/abcdef", 1, true)
for _, w in ipairs(WHISPERS) do whole = whole and #w.text <= 255 and w.to:find(RY, 1, true) end
check("link whole, lines fit", whole)
check("not twice", not A.Send({ RY }) and #A.Targets() == 0)
check("again on request", A.Send({ RY }, true)); drain()
WHISPERS = {}
R[5] = {NEW.."-Realm","Рядовой",4,10,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-NW"}
pass(130); FireEvent("GUILD_ROSTER_UPDATE"); FireEvent("GUILD_ROSTER_UPDATE")
S.Put("members", NEW, { j = NOW })
A.CheckNewcomers(); drain()
check("nobody sends while auto-whisper is off", #WHISPERS == 0)
W.SetEnabled(true)
A.CheckNewcomers(); drain(); check("newcomer: waits first", #WHISPERS == 0)
pass(61); A.CheckNewcomers(); drain()
check("newcomer got the link", #WHISPERS >= 2 and WHISPERS[1].to:find(NEW, 1, true))
local count = #WHISPERS
pass(61); A.CheckNewcomers(); drain(); check("only once", #WHISPERS == count)

-- polls ---------------------------------------------------------------------
local _, _, pid = P.Create({ q = "Когда рейд?", o = { "Сб", "Вс" }, aud = { k = "all" }, dur = 3600 })
WHISPERS = {}
local function ticks() for _ = 1, 6 do W.Tick() end end
ticks()
check("both without addon asked", #WHISPERS == 2)
FireEvent("CHAT_MSG_WHISPER", "2", NEW, "", "", "", "", 0, 0, "", 0, 91, "Player-1-NW")
check("answer counted", P.VoteOf(pid, NEW)[1] == 2)
P.MarkPrompted(pid); check("prompted", #P.Pending() == 0)
check("too soon", not P.Repeat(pid))
pass(700); WHISPERS = {}; ticks(); check("no repeat by itself", #WHISPERS == 0)
local s = P.Silent(pid, P.Get(pid))
check("silent", s.popup == 2 and s.whisper == 1 and s.offline == 1)
check("repeat", P.Repeat(pid)); ticks()
check("only the silent one", #WHISPERS == 1 and WHISPERS[1].to:find(RY, 1, true))
check("window again", #P.Pending() == 1)
FireEvent("CHAT_MSG_WHISPER", "1", RY, "", "", "", "", 0, 0, "", 0, 92, "Player-1-RY")
check("answer to the repeat", P.VoteOf(pid, RY) and P.VoteOf(pid, RY)[1] == 1)
P.Close(pid); pass(700)
check("ended poll reopens", P.Repeat(pid) and P.IsOpen(P.Get(pid)))
ns.OpenMain("polls"); ns.PollsView.selected = pid; ns.PollsView.Refresh()
check("silent listed", #ns.PollsView.voters.items == 5 and ns.PollsView.again:IsShown())
do -- the voter list takes the place left under the options, and shows the gear score
  local V = ns.PollsView
  recv({ t = "PUT", c = "gs", i = OF, r = { v = NOW * 1000, a = OF, d = { s = 1234, i = 60 } } }, OF)
  V.Refresh()
  local shown
  for _, row in ipairs(V.voters.rows) do
    if row.item and row.item.name == OF then shown = row.gs:GetText() end
  end
  check("gear score in the list", shown and shown:find("1234", 1, true))
  local function order()
    local o = {} for i, e in ipairs(V.voters.items) do o[i] = e.name end
    return table.concat(o, ",")
  end
  local function click(key)
    for _, h in ipairs(V.heads) do if h.key == key then h:GetScript("OnClick")(h) end end
    return order()
  end
  -- RY answered 1, NEW answered 2; GM and OF are online and silent, SP is offline.
  print("by answer", order())
  check("by answer, silent last, offline last", order() == table.concat({ RY, NEW, OF, GM, SP }, ","))
  check("answers reversed", click("answer") == table.concat({ OF, GM, SP, NEW, RY }, ","))
  recv({ t = "PUT", c = "gs", i = RY, r = { v = NOW * 1000, a = RY, d = { s = 900, i = 50 } } }, RY)
  check("gs, best first", click("gs") == table.concat({ OF, GM, RY, NEW, SP }, ","))
  check("gs, lowest first, unknown last", click("gs") == table.concat({ RY, GM, OF, NEW, SP }, ","))
  check("by name", click("name"):find("^" .. GM))
  check("by answer again", click("answer") == table.concat({ RY, NEW, OF, GM, SP }, ","))
  local function rows(n)
    local o = {} for i = 1, n do o[i] = "в" .. i end
    local _, _, id = P.Create({ q = "Высота " .. n, o = o, aud = { k = "all" }, dur = 3600 })
    V.selected = id; V.Refresh()
    local h = V.voters:GetHeight()
    check("list fits, options " .. n, h <= V.detailH - 96 - n * 36 - 54)
    P.Delete(id)
    return h / 22
  end
  local two, six = rows(2), rows(6)
  print("rows", two, six)
  check("fewer options, longer list", two >= six + 5)
  check("grows back", rows(2) == two)
  V.selected = pid; V.Refresh()
end
pass(700); ns.PollsView.again:GetScript("OnClick")(ns.PollsView.again)
print(ns.UI.ConfirmFrame().text:GetText())

-- auto recruiting -----------------------------------------------------------
WHO = { { fullName = "Первый Игрок", level = 30, classStr = "Маг", filename = "MAGE", area = "Степи", fullGuildName = "" },
        { fullName = "Второй Игрок", level = 20, classStr = "Воин", filename = "WARRIOR", area = "Лес", fullGuildName = "" },
        { fullName = "Занятый", level = 25, classStr = "Воин", filename = "WARRIOR", area = "Лес", fullGuildName = "Другая" } }
C_FriendList.GetNumWhoResults = function() return #WHO, #WHO end
C_FriendList.GetWhoInfo = function(i) return WHO[i] end
local searches = 0
C_FriendList.SendWho = function() searches = searches + 1 end
ns.OpenMain("recruit")
local RW = Rec.Window()
WHISPERS = {}
Rec.AutoWhisper(); check("off by default", #WHISPERS == 0 and not Rec.Auto.on)
RW.auto:GetScript("OnClick")(RW.auto)
check("on, searches at once", Rec.Auto.on and searches == 1)
FireEvent("WHO_LIST_UPDATE")
Rec.AutoWhisper(); Rec.AutoWhisper()
check("one invitation at a time", #WHISPERS == 1 and WHISPERS[1].to == "Первый Игрок")
Rec.AutoScan(); check("no search too early", searches == 1)
pass(31); Rec.AutoWhisper(); pass(31); Rec.AutoWhisper()
check("each once, guilded skipped", #WHISPERS == 2 and WHISPERS[2].to == "Второй Игрок")
pass(200); Rec.AutoScan(); FireEvent("WHO_LIST_UPDATE"); check("list refreshed by a click", searches == 2)
Rec.AutoWhisper(); check("nobody twice", #WHISPERS == 2)
FireEvent("CHAT_MSG_WHISPER", "Нет, спасибо", "Второй Игрок")
FireEvent("CHAT_MSG_WHISPER", "давай!", "Первый")
check("the interested one is on top", #RW.list.items == 1 and RW.list.items[1].reply == "давай!" and Rec.Auto.answered == 2)
RW.prepare:GetScript("OnClick")(RW.prepare)
check("ginvite ready, no second whisper", RW.command:GetText() == "/ginvite Первый Игрок" and #WHISPERS == 2)
RW.auto:GetScript("OnClick")(RW.auto)
pass(300); Rec.AutoScan(); check("switched off", not Rec.Auto.on and searches == 2)
print("ERRORS", ERRORS)
