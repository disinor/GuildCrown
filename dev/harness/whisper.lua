local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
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
print("ERRORS", ERRORS or 0)
