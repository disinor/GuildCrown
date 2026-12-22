-- 1.34.0: how long each member was in the game.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
NOW = math.floor(NOW / 86400) * 86400 + 12 * 3600 -- noon UTC
local GM, OF, RY = "Гм Фамилия", "Офицер Второй", "Рядовой"
local R = {
  {GM.."-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-0AAA"},
  {OF.."-Realm","Офицер",1,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-0BBB"},
  {RY.."-Realm","Рядовой",4,24,"Жрец","","","",false,0,"PRIEST",0,0,false,false,0,"Player-1-0CCC"},
}
GUIDS["Гм"] = "Player-1-0AAA"
_G.GetNumGuildMembers = function() return #R, 2 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local T, S = ns.Playtime, ns.Sync
local function M(n) return ns.Roster.Get(n) end
local function run(minutes) for _ = 1, minutes do NOW = NOW + 60; T.Tick() end end
local function recv(msg, sender, dist) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist or "GUILD", sender) end
local function put(sender, id, d) recv({ t = "PUT", c = "ptime", i = id, r = { v = NOW * 1000, a = sender, d = d } }, sender) end
local today = date("!%Y%m%d", NOW)

T.Tick(); run(1)
check("nothing right after login", S.Count(T.COLL) == 0)
run(30); T.Save()
check("online ones counted", T.Minutes(M(GM)) >= 29 and T.Minutes(M(GM)) <= 31 and T.Minutes(M(OF)) == T.Minutes(M(GM)))
check("offline one not", T.Minutes(M(RY)) == 0 and T.Get(M(RY)) == nil)
local base = T.Minutes(M(GM))
R[3][9] = true; FireEvent("GUILD_ROSTER_UPDATE"); run(10); T.Save()
check("came online later", T.Minutes(M(RY)) == 10 and T.Minutes(M(GM)) == base + 10)
NOW = NOW + 3600; T.Tick(); T.Save()
check("a long gap is not counted", T.Minutes(M(GM)) == base + 10)

-- one observer: "Аня" is before "Гм"
R[4] = {"Аня-Realm","Рядовой",4,24,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-0DDD"}
FireEvent("GUILD_ROSTER_UPDATE")
recv({ t = "HI", ver = "1.33.0" }, "Аня", "WHISPER"); check("an old version does not observe", T.IsObserver())
recv({ t = "HI", ver = "1.34.0" }, "Аня", "WHISPER"); check("the first by name observes", not T.IsObserver())
run(20); T.Save(); check("the other one does not count", T.Minutes(M(GM)) == base + 10)
put("Аня", today .. "|Аня", { s = 20, p = "0AAA:20,0BBB:20," })
check("observers are added up", T.Minutes(M(GM)) == base + 30)
R[4][9] = false; FireEvent("GUILD_ROSTER_UPDATE"); check("takes over", T.IsObserver())
run(5); T.Save(); check("goes on from where it was", T.Minutes(M(GM)) == base + 35)

-- forged and old records
put("Рядовой", today .. "|Аня", { s = 1000, p = "0AAA:1000," }); check("not in another's name", T.Minutes(M(GM)) == base + 35)
put("Рядовой", "20200101|Рядовой", { s = 10, p = "0AAA:10," }); check("too old refused", S.Get(T.COLL, "20200101|Рядовой") == nil)
put("Рядовой", today .. "|Рядовой", { s = 10, p = "0AAA:10|" }); check("garbage refused", S.Get(T.COLL, today .. "|Рядовой") == nil)

-- days: week, month, midnight
put("Аня", date("!%Y%m%d", NOW - 3 * 86400) .. "|Аня", { s = 600, p = "0AAA:120," })
put("Аня", date("!%Y%m%d", NOW - 20 * 86400) .. "|Аня", { s = 600, p = "0AAA:600," })
local r = T.Get(M(GM))
check("today, week, month", r.today == base + 35 and r.week == base + 155 and r.month == base + 755 and r.days == 3)
print(T.Describe(M(GM)))
check("format", T.Format(45) == "45 мин" and T.Format(320) == "5,3 ч" and T.Format(7200) == "120 ч")
NOW = math.floor(NOW / 86400) * 86400 + 86400 - 120; T.Tick(); run(6); T.Save()
r = T.Get(M(GM)); check("a new day starts from zero", r.today >= 4 and r.today <= 6 and r.month >= base + 760)

-- a crash: our saved numbers are behind the shared record
local id = date("!%Y%m%d", NOW) .. "|" .. GM
local before = S.Get(T.COLL, id).s
GuildCrownSync.playtime = nil; run(1); T.Save()
check("never goes back", S.Get(T.COLL, id).s >= before)

-- /played: asked quietly, shared with the guild
do
  local chat = { on = true, n = 0 }
  function chat:IsEventRegistered() return self.on end
  function chat:UnregisterEvent() self.on = false end
  function chat:RegisterEvent() self.on = true end
  _G.ChatFrame1 = chat
  RunTimers()
  _G.RequestTimePlayed = function() if chat.on then chat.n = chat.n + 1 end FireEvent("TIME_PLAYED_MSG", 10 * 86400 + 4 * 3600 + 59, 7200) end
  T.AskPlayed()
  check("own time shared", T.Played(M(GM)) == 10 * 86400 + 4 * 3600 + 59 and T.PlayedText(M(GM)) == "10 д 4 ч")
  check("chat stays quiet", chat.n == 0); RunTimers(); check("and hears the next /played", chat.on)
  _G.RequestTimePlayed = function() end; T.AskPlayed(); check("no answer: muted", not chat.on); RunTimers(); check("not for long", chat.on)
  local function played(sender, id, t) recv({ t = "PUT", c = "played", i = id, r = { v = NOW * 1000 + 9, a = sender, d = { t = t, at = NOW } } }, sender) end
  played(OF, OF, 3 * 3600 + 5); check("from another player", T.PlayedText(M(OF)) == "3 ч")
  played(OF, RY, 99); check("not for somebody else", T.Played(M(RY)) == nil)
  played(RY, RY, -5); check("nonsense refused", T.Played(M(RY)) == nil)
  check("long format", T.FormatLong(2 * 86400) == "2 д" and T.FormatLong(150 * 86400 + 7200) == "150 д" and T.FormatLong(1800) == "30 мин")
  print(T.Describe(M(GM))); print(T.Describe(M(RY)))
end

-- pages and the right
ns.OpenMain("stats"); local v = ns.StatsView
for _, h in ipairs({ "online" }) do v.sort = h; v.Update() end
check("stats sorted by time played", v.table.items[1].name == GM and v.table.items[2].name == OF)
check("stats cell", v.table.rows[1].cells.online:GetText() == "10 д 4 ч")
ns.OpenMain("guild"); local g = ns.GuildView
local function header() for _, h in ipairs(g.headers) do if h.key == "online" then return h end end end
check("guild column", header():IsShown() and g.list.rows[1].cells.online:IsShown())
header():GetScript("OnClick")(header())
check("guild sorted by online", g.list.items[1].name == GM and g.list.rows[1].cells.online:GetText() == "10 д 4 ч")
local can = ns.Stats.CanSee
ns.Stats.CanSee = function() return false end
ns.Fire("PERMS")
check("no right, no column", not header():IsShown() and not g.list.rows[1].cells.online:IsShown() and g.list.rows[1].cells.online:GetText() == "")
ns.Stats.CanSee = can; ns.Fire("PERMS"); check("right back, column back", header():IsShown())

-- logins and logouts from the chat, to the second
do
  _G.ERR_FRIEND_ONLINE_SS = "|Hplayer:%s|h[%s]|h входит в игровой мир."
  _G.ERR_FRIEND_OFFLINE_S = "%s выходит из игрового мира."
  local function on(n) FireEvent("CHAT_MSG_SYSTEM", ("|Hplayer:%s-Realm|h[%s]|h входит в игровой мир."):format(n, n)) end
  local function off(n) FireEvent("CHAT_MSG_SYSTEM", n .. " выходит из игрового мира.") end
  local function sec(id) return GuildCrownSync.playtime[ns.GuildKey() .. "|" .. GM].p[id] or 0 end
  R[3][9] = false; FireEvent("GUILD_ROSTER_UPDATE"); run(2)
  local a = sec("0CCC")
  NOW = NOW + 20; on(RY); NOW = NOW + 25; off(RY)
  check("a visit between two looks", sec("0CCC") == a + 25)
  NOW = NOW + 15; T.Tick(); check("nothing more after leaving", sec("0CCC") == a + 25)
  NOW = NOW + 10; on(RY); on(RY); NOW = NOW + 50; T.Tick()
  check("from the login, the roster is late", sec("0CCC") == a + 75)
  R[3][9] = true; FireEvent("GUILD_ROSTER_UPDATE"); run(2); check("then as usual", sec("0CCC") == a + 195)
  NOW = NOW + 30; off(RY); NOW = NOW + 30; T.Tick(); check("up to the logout", sec("0CCC") == a + 225)
  R[3][9] = false; FireEvent("GUILD_ROSTER_UPDATE"); run(1); check("gone", sec("0CCC") == a + 225)
  on("Чужой"); off("Чужой"); FireEvent("CHAT_MSG_SYSTEM", "Что-то ещё"); check("strangers and other lines ignored", sec("0CCC") == a + 225)
  R[3][9] = true; FireEvent("GUILD_ROSTER_UPDATE"); run(1); check("no line (switched off): the roster is enough", sec("0CCC") == a + 285)
  local b = sec("0AAA"); run(3); check("others not disturbed", sec("0AAA") == b + 180)
end

-- the whole recorded time outlives the days
do
  T.Save(); T.SumUp()
  local function total(n) return math.floor((T.Recorded(M(n)) or 0) / 60 + 0.5) end
  local gm, day0 = total(GM), date("!%Y%m%d", NOW)
  check("total covers all the days", gm >= T.Minutes(M(GM)))
  T.SumUp(); check("summing twice changes nothing", total(GM) == gm)
  local sum = S.Get(T.ALL, GM); check("today is not in the sum", sum and sum.u < day0)
  NOW = NOW + 86400; T.Tick(); T.Save(); T.SumUp()
  check("the next day: the same total", total(GM) == gm and S.Get(T.ALL, GM).u == day0)
  local anya
  for id in S.Each(T.COLL) do if id:find("|Аня", 1, true) and (not anya or id > anya) then anya = id end end
  NOW = NOW + 45 * 86400
  S.Forget(T.COLL, function(id) return not S.collections[T.COLL].canWrite(id:sub(10), { s = 1, p = "" }, nil, id) end)
  check("own old days dropped, the other's wait for their owner", S.Get(T.COLL, day0 .. "|" .. GM) == nil and S.Get(T.COLL, anya) ~= nil)
  check("the total stays after 45 days", total(GM) == gm and T.Get(M(GM)) == nil)
  recv({ t = "PUT", c = "ptall", i = GM, r = { v = NOW * 1000 + 9e5, a = "Рядовой", d = { u = day0, f = day0, p = "0AAA:1," } } }, "Рядовой")
  check("nobody else writes my sum", total(GM) == gm)
  print(T.Describe(M(GM)))
end

-- the tab and the switch
ns.OpenMain("stats"); local tv = ns.StatsTime
v.tabButtons.time:GetScript("OnClick")(v.tabButtons.time)
check("tab shown alone", tv.frame:IsShown() and not v.content:IsShown() and not ns.StatsAddon.frame:IsShown())
check("both times", tv.list.rows[1].cells.played:GetText() == "10 д 4 ч" and tv.list.items[1].rec > 0 and #tv.list.items == 4)
for _, h in ipairs(tv.headers) do h:GetScript("OnClick")(h) end
tv.search:SetText("рядовой"); tv.Update(); check("search", #tv.list.items == 1); tv.search:SetText("")
print(tv.note:GetText())
v.tabButtons.activity:GetScript("OnClick")(v.tabButtons.activity); check("back", not tv.frame:IsShown())
ns.OpenMain("guild")
check("guild starts with /played", header().text:GetText() == "Наиграно" and g.timeMode:IsShown())
T.SetMode("rec"); ns.Fire("ROSTER")
check("guild shows the recorded one", header().text:GetText() == "Записано" and g.list.rows[1].cells.online:GetText() == T.RecordedText(g.list.items[1]))
for _ = 1, 6 do NOW = NOW + 60; T.Tick() end; T.Save(); T.SumUp(); ns.Fire("ROSTER") -- the clock went 45 days on above
local month; for _, h in ipairs(g.headers) do if h.key == "month" then month = h end end
month:GetScript("OnClick")(month)
local top = g.list.items[1]
check("30 days on the guild page", month:IsShown() and month.text:GetText() == "30 дней" and T.Minutes(top) > 0
    and g.list.rows[1].cells.month:GetText() == T.Format(T.Get(top).month))
for i = 2, #g.list.items do check("most time first " .. i, T.Minutes(g.list.items[i - 1]) >= T.Minutes(g.list.items[i])) end
ns.Stats.CanSee = function() return false end; ns.Fire("PERMS"); check("no right, no switch", not g.timeMode:IsShown())
check("no right, no 30 days", not month:IsShown() and not g.list.rows[1].cells.month:IsShown() and g.list.rows[1].cells.month:GetText() == "")
ns.Stats.CanSee = can; ns.Fire("PERMS")
print("ERRORS", ERRORS)
