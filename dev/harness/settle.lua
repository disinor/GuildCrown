-- The auto-whisper after login: nobody is asked before the answers given while this
-- copy was away have come, and an event's answers are checked with the guild first.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local GM, OF, AN, SI = "Гм Фамилия", "Офицер Второй", "Ответивший Игрок", "Молчащий Игрок"
local R = {
  {GM .. "-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {OF .. "-Realm","Офицер",1,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {AN .. "-Realm","Рядовой",4,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-AN"},
  {SI .. "-Realm","Рядовой",4,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-SI"},
}
_G.GetNumGuildMembers = function() return #R, 4 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN")
local E, W, S = ns.Events, ns.Whisper, ns.Sync
local out = {}
ns.Wire.Send = function(msg, dist, target, opts) out[#out + 1] = { m = msg, dist = dist, to = target } if opts and opts.onSent then opts.onSent() end end
local function sent(t, k) local n = 0 for _, o in ipairs(out) do if o.m.t == t and (not k or o.m.k == k) then n = n + 1 end end return n end
local function hear(msg, dist) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist or "WHISPER", OF) end
local function ticks(seconds) for _ = 1, seconds / 3 do NOW = NOW + 3; W.Tick() end end
local function to(name) local n = 0 for _, w in ipairs(WHISPERS) do if w.to:find(name, 1, true) then n = n + 1 end end return n end

FireEvent("GUILD_ROSTER_UPDATE")
W.SetEnabled(true)
local v = NOW * 1000
-- what this copy still remembers from before: the event, without the answers
hear({ t = "PUT", c = "events", i = "e1", r = { v = v, a = OF, d = { title = "Хиджал", kind = "raid", at = NOW + 14400, note = "", aud = { k = "all" }, by = OF, t = NOW } } }, "GUILD")
S.peers[OF] = nil; R[2][9] = false; FireEvent("GUILD_ROSTER_UPDATE") -- its author has left: the common sender asks
check("the event is known", E.Get("e1") ~= nil and W.ActiveSender() == GM)
check("not settled before the greeting", not S.Settled())
ticks(60); check("nothing goes before the greeting", #WHISPERS == 0, #WHISPERS)

ns.OpenMain("home")
local bar = GuildCrownMainFrame.sync
local function shown(text) bar:Update(); return bar:IsShown() and bar.text:GetText() == text end
check("the window: looking for data", shown("Ищем новые данные"))
RunTimers()
check("greeted", sent("HELLO") > 0)
hear({ t = "BUSY", to = GM, take = true }, "GUILD")
check("the window: the list is coming", shown("Получаем список данных") and ns.SyncStatus.TipText():find(OF, 1, true))
ticks(45); check("nothing while the manifest is on its way", #WHISPERS == 0 and not S.Settled())
hear({ t = "MANIFEST", ver = "1.49.0", p = 2, m = { signup = { ["e1|" .. AN] = { v + 1, OF } }, wlog = { [AN] = { v + 1, OF } } } })
check("the window: nothing has come", shown("Загрузка данных: 0%"))
check("asked for the missing records", sent("REQ") == 1)
ticks(45); check("nothing while the records are on their way", #WHISPERS == 0 and not S.Settled())
local queue = W.Queue()
check("the queue says why", queue[1] and queue[1].why == "сверяем ответы с гильдией", queue[1] and queue[1].why)
hear({ t = "RECS", recs = { { c = "wlog", i = AN, r = { v = v + 1, a = OF, d = { at = NOW } } } } })
check("one portion of two is not all", not S.Settled())
local tip = ns.SyncStatus.TipText()
check("the window: half", shown("Загрузка данных: 50%"))
check("what has come and what has not", tip:find("Автошёпот: |cff59eb4dготово", 1, true) and tip:find("События и ответы: |cffffcc2e0 из 1", 1, true), tip)
hear({ t = "RECS", recs = { { c = "signup", i = "e1|" .. AN, r = { v = v + 1, a = OF, d = { r = "Y", at = NOW } } } } })
check("settled when all have come", S.Settled())
bar:Update(); check("the window: the line is gone", not bar:IsShown() and ns.SyncStatus.TipText() == nil)

out = {}; W.Tick()
check("first the guild is asked about the event", #WHISPERS == 0 and sent("D", "su_ask") == 1)
ticks(60)
check("who has answered is left alone", to(AN) == 0, to(AN))
check("who has not is asked once", to(SI) == 1, to(SI))
check("one question to the guild", sent("D", "su_ask") == 1, sent("D", "su_ask"))

-- records that never come do not hold the whispers forever
hear({ t = "MANIFEST", ver = "1.49.0", p = 2, m = { signup = { ["e1|Нет Такого"] = { v + 9, OF } } } })
check("waits for a new list too", not S.Settled())
hear({ t = "RECS", recs = {} }); NOW = NOW + 200
check("silence ends the wait", S.Settled())
print("ERRORS", ERRORS)
