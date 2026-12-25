-- "Не уверен" in events and raids; polls hidden from those they are not for.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local function timers() for _ = 1, 3 do RunTimers() end end
timers()
ERRORS = 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local E, P, R, Rep = ns.Events, ns.Polls, ns.Raids, ns.RaidReport
local ME, OF, MB = "Гм Фамилия", "Офицер Второй", "Рядовой"
local function as(name, fn) local real = ns.PlayerName; ns.PlayerName = function() return name end fn() ns.PlayerName = real end

local ps = NOW + 7200
local _, _, rid = R.Save(nil, { name = "Рейд", map = 0, ps = ps, pe = ps + 7200, note = "" })
local ok, err, ev = Rep.CreateEvent(rid, { k = "all" })
check("event " .. tostring(err), ok)
check("answered: not sure", E.Answer(ev, ME, "M") and E.AnswerOf(ev, ME) == "M")
E.Answer(ev, OF, "N"); E.Answer(ev, MB, "M")
local n, list = E.Signups(ev, E.Get(ev))
check("counted, before those who refuse", n.M == 2 and n.N == 1 and list[3].name == OF)
check("not asked any more", #E.Unanswered() == 0)
NOW = NOW + 60; E.AskAgain(ev)
check("asked again when the event is announced again", #E.Unanswered() == 1)
E.Answer(ev, ME, "M"); check("until the next time", #E.Unanswered() == 0)
ns.OpenMain("events"); local v = ns.EventsView; v.selected = ev; v.Refresh()
check("the page", v.signup.buttons.M:IsShown() and v.signup.buttons.M.sel:IsShown() and v.signup.counts:GetText():find("Не уверены |cff73bfff2|r", 1, true))
v.signup.buttons.Y:GetScript("OnClick")(v.signup.buttons.Y); check("changed", E.AnswerOf(ev, ME) == "Y")
ns.OpenMain("home")
ns.OpenMain("raids"); local rv = ns.RaidsView; rv.OpenRaid(rid)
rv.signup.buttons.M:GetScript("OnClick")(rv.signup.buttons.M)
check("the raid page", E.AnswerOf(ev, ME) == "M" and rv.signup.buttons.M.sel:IsShown() and rv.signup.counts:GetText():find("Не уверены |cff73bfff2|r", 1, true))
E.Answer(ev, ME, "Y")
check("statics' calls know no such answer", ns.Statics.ANSWER_NAMES.M == nil)

-- the saved plan can be read by older copies
R.Start(rid); local d = R.Get(rid)
local codes = true
for _, c in pairs(d.pl) do if c == "M" then codes = false end end
check("kept apart in the record", codes and d.pm and d.pm[1] == MB)
NOW = NOW + 60; R.Finish(rid); E.Delete(ev); d = R.Get(rid)
check("still in the plan afterwards", Rep.Plan(d)[MB] == "M" and Rep.Plan(d)[OF] == "N")
local rows, c = Rep.PlanFact(d)
local cat = {} for _, r in ipairs(rows) do cat[r.name] = r.cat end
check("not sure and did not come: warned", cat[MB] == "warned" and c.warned == 2)
Rep.Text(rid); rv.OpenRaid(rid)
NOW = ps + 100; ns.Stats.Attendance()

-- the auto-whisper: 4 is "not sure", 1-3 mean what they did
local _, _, ev2 = E.Save(nil, { title = "Сбор", kind = "raid", at = NOW + 7200, note = "", aud = { k = "all" } })
local src = ns.Whisper.sources and ns.Whisper.sources.event
if src then check("digits", src.Answer("event|" .. ev2, MB, 4) and E.AnswerOf(ev2, MB) == "M" and src.Answer("event|" .. ev2, MB, 3) and E.AnswerOf(ev2, MB) == "N") else print("no sources") end
ns.Notice.CheckQuestions()

-- polls
local function poll(q, aud, priv) local o, e2, id = P.Create({ q = q, o = { "Да", "Нет" }, aud = aud, dur = 3600, priv = priv }) check("poll " .. tostring(e2), o) return id end
local cls = ns.Roster.Get(OF).classFile
local open, hidden = poll("Открытый", { k = "all", c = cls }), poll("Скрытый", { k = "all", c = cls }, true)
local function sees(id) for _, i in ipairs(P.List()) do if i.id == id then return true end end return false end
check("the author sees both", sees(open) and sees(hidden))
as(OF, function() check("its audience sees it", sees(hidden)) end)
as(MB, function()
  check("another player: only the open one", sees(open) and not sees(hidden))
  ns.OpenMain("polls"); ns.PollsView.selected = hidden; ns.PollsView.Refresh()
  check("nor by a link", ns.PollsView.selected ~= hidden)
end)
local pv = ns.PollsView; ns.OpenMain("polls"); pv.selected = hidden; pv.Refresh()
check("said in the details", pv.meta:GetText():find("скрыт от остальных", 1, true))
P.Close(hidden); check("closing keeps it hidden", P.Get(hidden).priv)
pv.OpenForm(); local f = pv.form
check("hidden by default, all classes", f.priv.checked and f.classes.text:GetText() == "Все классы")
for _, b in ipairs(f.classes.buttons) do if b.item.value == cls then b:GetScript("OnClick")(b) end end
f.q:SetText("Вопрос"); f.o[1]:SetText("А"); f.o[2]:SetText("Б"); f.save:GetScript("OnClick")(f.save)
local made = P.Get(pv.selected)
check("made for one class", made.q == "Вопрос" and made.priv and made.aud.c == cls)
print("ERRORS", ERRORS)
