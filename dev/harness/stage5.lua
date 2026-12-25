local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
local R = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","Оргриммар","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Офицер Второй-Realm","Офицер",1,60,"Маг","Оргриммар","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {"Рядовой-Realm","Рядовой",4,24,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
}
_G.GetNumGuildMembers = function() return #R, 3 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.UnitLevel = function() return 60 end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "HI", ver = "1.13.0" }), "WHISPER", "Офицер Второй")
local P, E, N, W = ns.Polls, ns.Events, ns.Announce, ns.Whisper
-- polls
print("poll bad", P.Create({ q = "Когда рейд?", o = { "Сб", "" }, aud = { k = "all" }, dur = 3600 }))
local ok, err, pid = P.Create({ q = "Когда рейд?", o = { "Суббота 20:00", "Воскресенье 19:00", "", "Пятница" }, aud = { k = "all" }, dur = 3600 })
print("poll", ok, err, #P.Get(pid).o)
print("vote me", P.Vote(pid, "Гм Фамилия", { 2 }))
print("vote multi on single", P.Vote(pid, "Гм Фамилия", { 1, 2 }))
-- officer votes over network
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "votes", i = pid .. "|Офицер Второй", r = { v = NOW*1000+1, a = "Офицер Второй", d = { c = { 1 }, at = NOW } } }), "GUILD", "Офицер Второй")
local c, voters, total, aud = P.Results(pid, P.Get(pid)); print("results", c[1], c[2], c[3], total, aud)
-- autowhisper Рядовой
W.SetEnabled(true); NOW = NOW + 40; W.Tick()
for _, w in ipairs(WHISPERS) do print("SENT", w.to, w.text) end
FireEvent("CHAT_MSG_WHISPER", "3", "Рядовой", "", "", "", "", 0, 0, "", 0, 11, "Player-1-RY")
c = P.Results(pid, P.Get(pid)); print("after whisper", c[1], c[2], c[3])
for _, w in ipairs(WHISPERS) do print("W", w.to, w.text) end
WHISPERS = {}
-- events
local t = date("*t", NOW + 86400)
local at = time({ year = t.year, month = t.month, day = t.day, hour = 20, min = 0 })
local ok2, err2, eid = E.Save(nil, { title = "Хиджал", kind = "raid", at = at, note = "фласки", aud = { k = "rank", r = 1 } })
print("event", ok2, err2, E.WhenText(at), E.LeftText(at), ns.Audience.Text(E.Get(eid).aud))
print("answer Рядовой (not in audience)", E.Answer(eid, "Рядовой", "Y"))
print("answer me", E.Answer(eid, "Гм Фамилия", "L"))
local n = E.Signups(eid, E.Get(eid)); print("signups", n.Y, n.L, n.N, n.none)
-- reminders
NOW = at - 3500; E.CheckReminders(); NOW = at - 800; E.CheckReminders(); E.CheckReminders()
-- announce
print("ann", N.Send("Сбор у Хиджала!", { k = "all" }, "guild"))
for _, w in ipairs(WHISPERS) do print("CHAT", w.kind, w.text) end
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "ann", i = "x1", r = { v = NOW*1000+9, a = "Офицер Второй", d = { text = "Всем онлайн!", aud = { k = "all" }, by = "Офицер Второй", t = NOW, e = NOW + 3600 } } }), "GUILD", "Офицер Второй")
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "ann", i = "x2", r = { v = NOW*1000+9, a = "Рядовой", d = { text = "спам", aud = { k = "all" }, by = "Рядовой", t = NOW, e = NOW + 3600 } } }), "GUILD", "Рядовой")
RunTimers()
-- questions popup
local P2ok, _, pid2 = P.Create({ q = "Нужен ли ДКП?", o = { "Да", "Нет" }, multi = true, aud = { k = "all" }, dur = 86400 })
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "polls", i = "p9", r = { v = NOW*1000+11, a = "Офицер Второй", d = { q = "Офицерский вопрос", o = { "А", "Б", "В" }, aud = { k = "all" }, by = "Офицер Второй", t = NOW, e = NOW + 3600 } } }), "GUILD", "Офицер Второй")
RunTimers(); RunTimers()
print("pending polls", #P.Pending(), "popup shown:", ns.Notice and "ok")
-- UI
ns.OpenMain("polls"); local pv = ns.PollsView; pv.selected = pid; pv.Refresh()
print("poll detail:", pv.q:GetText(), "|", pv.meta:GetText(), "|", pv.hint:GetText(), "| opt2", pv.options[2].count:GetText())
pv.options[1]:GetScript("OnClick")(pv.options[1]); print("changed vote:", P.VoteOf(pid, "Гм Фамилия")[1])
pv.OpenForm(); print("form aud items", #ns.Audience.Items())
ns.OpenMain("events"); local ev = ns.EventsView; ev.selected = eid; ev.Refresh()
print("event detail:", ev.title:GetText(), "|", ev.when:GetText(), "|", ev.signup.counts:GetText())
ev.OpenForm(eid); print("edit form day", ns.EventsView and "ok")
do -- the level limit in the event and poll forms (levels in the guild: 60, 60, 24)
  local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = (ERRORS or 0) + 1 end end
  local f = ev.form
  local function save() f.save:GetScript("OnClick")(f.save) end
  ev.OpenForm(nil)
  check("any level by default", f.level.value == "" and f.level.count:GetText() == "игроков: 3")
  f.title:SetText("Только 60"); f.day = 1
  f.level.value = "lo"; f.level.box:SetText(""); save()
  check("level number needed", f.status:GetText() == "Укажите уровень числом." and f.frame:IsShown())
  f.level.box:SetText("60"); f.level:Update()
  check("count follows the level", f.level.count:GetText() == "игроков: 2")
  save()
  local id = ev.selected
  check("saved with the level", E.Get(id).title == "Только 60" and E.Get(id).aud.lo == 60)
  local _, list = E.Signups(id, E.Get(id))
  check("only 60 in the list", #list == 2)
  check("lower level cannot sign up", not E.Answer(id, "Рядовой", "Y") and E.Answer(id, "Офицер Второй", "Y"))
  ev.OpenForm(id)
  check("level shown when editing", f.level.value == "lo" and tonumber(f.level.box:GetText()) == 60)
  check("date in words", E.DateText(time({ year = 2026, month = 12, day = 22, hour = 20, min = 5 })) == "Вторник, 22 декабря, 20:05")
  check("date in the form", f.whenText:GetText():find(E.DateText(E.Get(id).at), 1, true) == 1)
  check("date in the event", ev.when:GetText():find(E.DateText(E.Get(id).at), 1, true))
  local before = f.whenText:GetText()
  f.dayPick.buttons[4]:GetScript("OnClick")(f.dayPick.buttons[4])
  check("date follows the day", f.whenText:GetText() ~= before)
  f.title:SetText("Другое имя"); save()
  check("level kept after editing", E.Get(id).title == "Другое имя" and E.Get(id).aud.lo == 60)
  ev.OpenForm(id); f.level:Set(nil); save()
  check("level removed", E.Get(id).aud.lo == nil)
  ns.OpenMain("polls"); local pf = pv.form
  pv.OpenForm(); pf.q:SetText("Уровень?"); pf.o[1]:SetText("Да"); pf.o[2]:SetText("Нет")
  pf.level.value = "hi"; pf.level.box:SetText("30"); pf.save:GetScript("OnClick")(pf.save)
  check("poll form still limits by level", P.Get(pv.selected).q == "Уровень?" and P.Get(pv.selected).aud.hi == 30)
  ns.OpenMain("events")
end
ns.OpenAnnounceForm()
print("ERRORS", ERRORS or 0)
