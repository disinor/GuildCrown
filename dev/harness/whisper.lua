local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
SETTLED(ns)
local Ser = LibStub("AceSerializer-3.0")
local R = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","Оргриммар","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Офицер Второй-Realm","Офицер",1,60,"Маг","Оргриммар","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {"Рядовой-Realm","Рядовой",4,42,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
  {"Новичок Тест-Realm","Новичок",4,30,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-NT"},
}
_G.GetNumGuildMembers = function() return #R, 4 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local St, W = ns.Statics, ns.Whisper
-- officer has the addon
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "HI", ver = "1.10.0" }), "WHISPER", "Офицер Второй")
local ok, err, id = St.Create({ name = "Основа", size = 10, raid = "Огненные Недра", schedule = "Ср", note = "", leader = "" })
for i, n in ipairs({ "Гм Фамилия", "Офицер Второй", "Рядовой", "Новичок Тест" }) do St.Place(id, n, i) end
print("start", St.StartCall(id, "Ср 20:00"))
print("enable", W.SetEnabled(true), "active", W.IsActive())
W.Tick(); print("after tick (grace) whispers:", #WHISPERS)
NOW = NOW + 100
W.Tick(); W.Tick()
for _, w in ipairs(WHISPERS) do print("SENT", w.kind, w.to, #w.text, w.text) end
print("queue:"); for _, q in ipairs(W.Queue()) do print("  ", q.item.to, q.why) end
-- Новичок answers 1 (event then filter)
WHISPERS = {}
FireEvent("CHAT_MSG_WHISPER", "1", "Новичок Тест-Realm", "", "", "", "", 0, 0, "", 0, 5, "Player-1-NT")
print("filter hides handled:", FILTERS.CHAT_MSG_WHISPER[1](nil, "CHAT_MSG_WHISPER", "1", "Новичок Тест-Realm", "", "", "", "", 0, 0, "", 0, 5, "Player-1-NT"))
print("filter keeps other:", FILTERS.CHAT_MSG_WHISPER[1](nil, "CHAT_MSG_WHISPER", "привет", "Офицер Второй", "", "", "", "", 0, 0, "", 0, 6, "Player-1-OF"))
print("answer Новичок:", St.Answer(id, St.Get(id), "Новичок Тест"))
for _, w in ipairs(WHISPERS) do print("REPLY", w.to, w.text) end
-- Рядовой: 7 (out of range), then 0, then +
WHISPERS = {}
FireEvent("CHAT_MSG_WHISPER", "7", "Рядовой", "", "", "", "", 0, 0, "", 0, 7, nil)
FireEvent("CHAT_MSG_WHISPER", "0", "Рядовой", "", "", "", "", 0, 0, "", 0, 8, nil)
print("out:", W.Log("Рядовой").out)
FireEvent("CHAT_MSG_WHISPER", "+", "Рядовой", "", "", "", "", 0, 0, "", 0, 9, nil)
print("out after +:", W.Log("Рядовой").out)
for _, w in ipairs(WHISPERS) do print("REPLY", w.to, w.text) end
print("outgoing filter hides own:", FILTERS.CHAT_MSG_WHISPER_INFORM[1](nil, "x", WHISPERS[1].text))
-- same question not asked again
WHISPERS = {}; NOW = NOW + 700; W.Tick(); print("re-ask same call:", #WHISPERS)
-- new call → Рядовой asked again (Новичок too)
St.EndCall(id); NOW = NOW + 5; St.StartCall(id, "Чт 21:00"); W.Tick(); NOW = NOW + 3; W.Tick()
for _, w in ipairs(WHISPERS) do print("SENT2", w.to, w.text) end
-- static line
ns.OpenStatic(id); print("callText:", ns.StaticsView.callText:GetText())
-- forged wlog from a member without the right
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "wlog", i = "Новичок Тест", r = { v = NOW*1000+5000, a = "Рядовой", d = { out = true } } }), "GUILD", "Рядовой")
print("forged out accepted?", W.Log("Новичок Тест").out)
-- long text → two messages
local parts = W.Compose({ text = ("Очень длинный вопрос "):rep(12), options = { "да", "нет", "может быть" } })
print("compose parts", #parts, #parts[1], #parts[2])
-- UI
ns.OpenMain("settings")
local list, t = W.Journal(); print("journal", #list, t.asked, t.answered, t.open, t.out)
ns.SettingsWhisper.Update()
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = (ERRORS or 0) + 1 end end
-- the description shows the real texts
local V = ns.SettingsWhisper.view
V.more:GetScript("OnClick")(V.more)
local help = V.help.text:GetText()
print(help)
check("help opens with the texts", V.help:IsShown() and help:find(W.REPLIES.out, 1, true) and help:find("1 - буду, 2 - опоздаю", 1, true))
-- a player with the addon is not whispered by a copy that has just reloaded
local OF = "Офицер Второй"
St.EndCall(id); NOW = NOW + 5; St.StartCall(id, "Пт 21:00")
local function asked() WHISPERS = {} for _ = 1, 8 do NOW = NOW + 3; W.Tick() end
  for _, w in ipairs(WHISPERS) do if w.to:find(OF, 1, true) then return true end end return false end
NOW = NOW + 700
ns.Sync.peers = {}
check("known from before the reload", ns.Sync.SeenLately(OF) and not asked())
GuildCrownDB.peerSeen = {}
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "RECS", recs = { { c = "addonu", i = OF, r = { v = NOW * 1000, a = OF, d = { ver = "1.30.0", at = NOW } } } } }), "WHISPER", OF)
check("any message of the addon proves it is on", ns.Sync.HasAddon(OF))
ns.Sync.peers = {}; GuildCrownDB.peerSeen = {}
check("known from the shared record", not ns.Sync.HasAddon(OF) and ns.AddonUsers.Uses(OF) and not asked())
NOW = NOW + 3 * 86400
check("asked once the addon is long gone", not ns.AddonUsers.Uses(OF) and asked())
-- deleted polls, events and statics leave the queue
do
  local P, E = ns.Polls, ns.Events
  St.EndCall(id); NOW = NOW + 1000
  ns.OpenMain("settings"); V.panel:GetParent():Show()
  local function shown(label) local n = 0
    for _, e in ipairs(V.list.items) do if e.queued and e.item.label:find(label, 1, true) then n = n + 1 end end return n end
  local function case(name, label, create, delete)
    WHISPERS = {}
    local x = create(); RunTimers()
    check(name .. " queued", shown(label) > 0)
    check(name .. " deleted", delete(x)); RunTimers()
    check(name .. " left the queue on the page", shown(label) == 0)
    for _ = 1, 10 do NOW = NOW + 3; W.Tick() end
    check(name .. " never sent", #WHISPERS == 0)
    NOW = NOW + 1000
  end
  local function poll() local _, _, x = P.Create({ q = "Удалят?", o = { "Да", "Нет" }, aud = { k = "all" }, dur = 86400 }) return x end
  case("poll", "Удалят?", poll, P.Delete)
  case("event", "Отменят", function() local _, _, x = E.Save(nil, { title = "Отменят", kind = "raid", at = NOW + 90000, note = "", aud = { k = "all" } }) return x end, E.Delete)
  case("static", "Времянка", function()
    local _, _, x = St.Create({ name = "Времянка", size = 10, raid = "", schedule = "", note = "", leader = "" })
    St.Place(x, "Рядовой", 1); St.StartCall(x, "Сб 20:00") return x end, St.Delete)
  -- asked already, then deleted: not waited for, and a late reply is told so
  local x = poll(); W.Tick(); NOW = NOW + 3; W.Tick()
  local _, before = W.Journal()
  check("asked and waiting", before.open > 0)
  P.Delete(x); RunTimers()
  local list2, after = W.Journal()
  check("nobody is waited for", after.open == 0)
  local who for _, e in ipairs(list2) do if e.gone and e.name == "Рядовой" then who = e.name end end
  WHISPERS = {}
  FireEvent("CHAT_MSG_WHISPER", "1", "Рядовой", "", "", "", "", 0, 0, "", 0, 77, "Player-1-RY")
  check("late reply gets an explanation", who and #WHISPERS == 1 and WHISPERS[1].text:find(W.REPLIES.closed, 1, true))
end
-- everyone answers a copy that has just loaded, even twice in ten minutes
local sent = 0
local AceComm = LibStub("AceComm-3.0")
local old = ns.Sync.SendHello
local real = ChatThrottleLib.SendAddonMessage
ChatThrottleLib.SendAddonMessage = function(self, prio, prefix, text, dist, to, ...)
  if text:find("HI", 1, true) and dist == "WHISPER" then sent = sent + 1 end
  return real(self, prio, prefix, text, dist, to, ...)
end
local function hello(new) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "HELLO", ver = "1.32.0", new = new, dg = {} }), "GUILD", OF) end
hello(true); hello(true); check("both reloads answered", sent == 2)
hello(nil); check("regular hello is still limited", sent == 2)
print("ERRORS", ERRORS or 0)
