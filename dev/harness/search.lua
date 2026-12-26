-- Replies with other words around the digit; search by player name on the pages.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
SETTLED(ns)
local Ser = LibStub("AceSerializer-3.0")
local GM, VET, RY, NT = "Гм Фамилия", "Ветеран Третий", "Рядовой", "Новичок Тест"
local R = {
  {GM .. "-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {VET .. "-Realm","Ветеран",2,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-VT"},
  {RY .. "-Realm","Рядовой",4,60,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
  {NT .. "-Realm","Новичок",4,30,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-NT"},
}
GUIDS["Ветеран"] = "Player-1-VT"
GUILD_INFO = ""
_G.GetNumGuildMembers = function() return #R, 4 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
local bad = 0
local function check(c, what) print(c and "ok  " or "FAIL", what) if not c then bad = bad + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local W, P, E = ns.Whisper, ns.Polls, ns.Events
W.SetEnabled(true)
local line, pid = 500, nil
-- A new poll of three options is whispered to RY, who replies `text`.
-- Returns the option taken (or nil), is the line hidden from the chat, our reply.
local function reply(text)
  NOW = NOW + 700
  local _
  _, _, pid = P.Create({ q = "Вопрос " .. line, o = { "а", "б", "в" }, aud = { k = "all" }, dur = 86400 })
  WHISPERS = {}
  for _ = 1, 8 do NOW = NOW + 3; W.Tick() end
  local asked = false
  for _, w in ipairs(WHISPERS) do if w.to:find(RY, 1, true) then asked = true end end
  if not asked then print("FAIL", "not asked", text) bad = bad + 1 end
  WHISPERS = {}; line = line + 1
  FireEvent("CHAT_MSG_WHISPER", text, RY, "", "", "", "", 0, 0, "", 0, line, "Player-1-RY")
  local hidden = FILTERS.CHAT_MSG_WHISPER[1](nil, "CHAT_MSG_WHISPER", text, RY, "", "", "", "", 0, 0, "", 0, line, "Player-1-RY")
  local v = P.VoteOf(pid, RY)
  local said = WHISPERS[1] and WHISPERS[1].text
  if W.Log(RY).out then W.Allow(RY) end
  P.Delete(pid)
  return v and v[1], hidden and true or false, said, #WHISPERS
end
local function is(said, text) return said ~= nil and said:find(text, 1, true) ~= nil end
local function takes(text, want, wantHidden)
  local got, hidden, said, n = reply(text)
  check(got == want and hidden == wantHidden and n == (want and 1 or 0), ("%s -> %s"):format(text, tostring(got)))
end
takes("1", 1, true); takes("2.", 2, true)
takes("1 товарищ майор", 1, false); takes("Ответ: 2!", 2, false); takes("давай 3", 3, false)
takes("«2»", 2, false); takes("2, буду в 20:00", 2, false); takes("1й", 1, false); takes("+1", 1, false); takes("1 1 1", 1, false)
takes("3 |cff0070dd|Hitem:12345:1:2|h[Меч 2]|h|r", 3, false)
takes("привет", nil, false); takes("буду в 20:00", nil, false); takes("мне 25 лет", nil, false)
takes("шмот Т2", nil, false); takes("T2", nil, false); takes("дойду за 8", nil, false); takes("тут 0 проблем", nil, false)
takes("|cff0070dd|Hitem:1:1:2|h[Меч 2]|h|r", nil, false)
local got, hidden, said = reply("1 или 2")
check(not got and not hidden and is(said, W.REPLIES.range:format(3)), "two options: asked for one")
got, hidden, said = reply("0 не пишите")
check(not got and not hidden and is(said, W.REPLIES.out), "0 with words stops the whispers")
got, hidden, said = reply("7"); check(not got and hidden and is(said, W.REPLIES.range:format(3)), "a lone wrong digit as before")

-- answers given for a player
do
  local menu, title
  local realMenu = ns.UI.ContextMenu
  ns.UI.ContextMenu = function(t, items) title, menu = t, items end
  local V = ns.PollsView
  local function open(who)
    menu = nil
    for _, row in ipairs(V.voters.rows) do
      if row.item and row.item.name == who then row:GetScript("OnClick")(row, "RightButton") end
    end
    return menu
  end
  local function pick(text) for _, i in ipairs(menu or {}) do if i.text and i.text:find(text, 1, true) then i.func() return i end end end
  local function vote(id, who) local c = P.VoteOf(id, who) return c and table.concat(c, ",") end
  local _, _, one = P.Create({ q = "За других", o = { "суббота", "воскресенье" }, aud = { k = "all" }, dur = 3600 })
  ns.OpenMain("polls"); V.selected = one; V.Refresh()
  check(open(RY) and title == RY and pick("суббота") and vote(one, RY) == "1", "an answer for a player")
  open(RY); check(pick("воскресенье") and vote(one, RY) == "2", "changed")
  NOW = NOW + 4000; V.Refresh()
  check(not P.IsOpen(P.Get(one)) and not P.Vote(one, NT, { 1 }), "ended: players cannot answer")
  open(NT); pick("суббота"); check(vote(one, NT) == "1", "ended: the author still can")
  open(NT); pick("Убрать ответ"); check(not vote(one, NT), "taken away")
  check(not P.VoteFor(one, NT, { 5 }) and not P.VoteFor(one, "Чужак", { 1 }), "wrong option, stranger")
  local _, _, many = P.Create({ q = "Дни", o = { "пн", "вт", "ср" }, multi = true, aud = { k = "all" }, dur = 3600 })
  V.selected = many; V.Refresh()
  open(RY); pick("ср"); pick("пн"); check(vote(many, RY) == "1,3" and #menu > 3, "several answers, the menu is redrawn")
  pick("пн"); pick("ср"); check(not vote(many, RY), "all ticks removed: no answer")
  -- somebody else's poll: no rank rights, only a whisper
  local master = P.CanManage
  P.CanManage = function() return false end
  open(RY); check(menu and #menu == 1, "others only whisper")
  check(not P.VoteFor(many, RY, { 1 }), "others cannot answer for a player")
  P.CanManage = master
  P.Delete(one); P.Delete(many); ns.UI.ContextMenu = realMenu
end

-- search
local function names(list) local o = {} for _, i in ipairs(list.items) do o[#o + 1] = i.name end table.sort(o) return table.concat(o, ",") end
local function type_(box, text) box:SetText(text); box:GetScript("OnTextChanged")(box, true) end
local function search(what, box, list, empty)
  local all = #list.items
  check(all >= 2, what .. ": players listed " .. all)
  list.offset = 3
  type_(box, " ВЕТЕРАН "); check(names(list) == VET and list.offset == 0, what .. ": found in any case")
  type_(box, "нетакого"); check(#list.items == 0, what .. ": nobody")
  if empty then check(empty:IsShown() and (empty:GetText() or ""):find("Никого не найдено", 1, true), what .. ": says so") end
  type_(box, ""); check(#list.items == all, what .. ": all again")
end
local _, _, poll = P.Create({ q = "Поиск", o = { "а", "б" }, aud = { k = "all" }, dur = 86400 })
ns.OpenMain("polls"); local v = ns.PollsView; v.selected = poll; v.Refresh()
search("polls", v.search, v.voters, v.votersNote)
do -- levels
  local function row(list, who) for _, r in ipairs(list.rows) do if r.item and r.item.name == who then return r end end end
  check(tostring(row(v.voters, NT).level:GetText()) == "30", "polls: level shown")
end
local _, _, eid = E.Save(nil, { title = "Обитель", kind = "raid", at = NOW + 7200, note = "", aud = { k = "all" } })
ns.OpenMain("events"); v = ns.EventsView; v.selected = eid; v.Refresh()
search("events", v.signup.search, v.signup.list)
for _, r in ipairs(v.signup.list.rows) do if r.item and r.item.name == NT then check(tostring(r.level:GetText()) == "30", "events: level shown") end end
check(not v.signup.empty:IsShown(), "events: no note without a search")
local ps = NOW + 7200
local _, _, rid = ns.Raids.Save(nil, { name = "Обитель", map = 3052, ps = ps, pe = ps + 7200, note = "", event = eid })
E.Answer(eid, VET, "Y"); E.Answer(eid, RY, "N")
ns.OpenMain("raids"); ns.RaidsView.ShowTab("sessions"); ns.RaidsView.OpenRaid(rid); v = ns.RaidsView
search("raids", v.signup.search, v.signup.list)
-- a finished raid for the attendance, points for EPGP
ns.EPGP.Award("ep", { GM, VET, RY }, 100, "Старт")
ns.RaidsView.ShowTab("epgp"); v = ns.RaidEPGPView
search("epgp", v.search, v.list, v.empty)
local real = ns.Attendance.Summary
ns.Attendance.Summary = function()
  local rows = {}
  for i, n in ipairs({ GM, VET, RY }) do rows[i] = { name = n, attended = 1, raids = 1, late = 0, early = 0, bench = 0, excused = 0, sec = 60, kills = 0, killsTotal = 0 } end
  return rows, 1
end
ns.RaidsView.ShowTab("attendance"); v = ns.RaidAttView
search("attendance", v.search, v.list, v.empty); check(#v.rows == 3, "export keeps everybody")
ns.Attendance.Summary = real
ns.OpenMain("stats"); ns.StatsView.tabButtons.addon:GetScript("OnClick")(ns.StatsView.tabButtons.addon); v = ns.StatsAddon
search("addon users", v.search, v.list)
ns.OpenMain("settings"); ns.SettingsWhisper.Update(); v = ns.SettingsWhisper.view
type_(v.search, "ветеран"); check(#v.list.items > 0 and v.list.items[1].name == VET, "journal: found")
type_(v.search, "нетакого"); check(#v.list.items == 0 and v.empty:IsShown(), "journal: nobody")
print("ERRORS", bad + (ERRORS or 0))
