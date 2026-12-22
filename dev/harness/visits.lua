-- 1.40.0: logins and logouts, and "the addon does not answer".
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
NOW = math.floor(NOW / 86400) * 86400 + 12 * 3600
local GM, OF, RY = "Гм Фамилия", "Офицер Второй", "Рядовой"
local R = {
  {GM.."-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-0AAA"},
  {OF.."-Realm","Офицер",1,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-0BBB"},
  {RY.."-Realm","Рядовой",4,24,"Жрец","","","",false,0,"PRIEST",0,0,false,false,0,"Player-1-0CCC"},
}
GUIDS["Гм"] = "Player-1-0AAA"
_G.GetNumGuildMembers = function() return #R, 2 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
local AWAY = { 0, 0, 0, 0 }
_G.GetGuildRosterLastOnline = function() return unpack(AWAY) end
_G.ERR_FRIEND_ONLINE_SS = "|Hplayer:%s|h[%s]|h входит в игровой мир."
_G.ERR_FRIEND_OFFLINE_S = "%s выходит из игрового мира."
local function roster() FireEvent("GUILD_ROSTER_UPDATE") end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("PLAYER_ENTERING_WORLD", true, false); roster()
local V, T, S, A = ns.Visits, ns.Playtime, ns.Sync, ns.AddonUsers
local function M(n) return ns.Roster.Get(n) end
local function top(n) local d = S.Get(V.COLL, n); return d and d.v[1], d and #d.v or 0 end
local function run(n) for _ = 1, n do NOW = NOW + 60; T.Tick() end end
local function recv(msg, sender, dist) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist or "GUILD", sender) end
local function on(n) FireEvent("CHAT_MSG_SYSTEM", ("|Hplayer:%s|h[%s]|h входит в игровой мир."):format(n, n)) end
local function off(n) FireEvent("CHAT_MSG_SYSTEM", n .. " выходит из игрового мира.") end

local start = NOW
V.Start(); check("own login", top(GM).i == start and V.Login(M(GM)) == start)
T.Tick(); run(3)
check("those already here: the login is unknown", top(OF) == nil and V.Text(M(OF)):find("—", 1, true) ~= nil)

-- by the chat lines
NOW = NOW + 7; on(RY); local came = NOW; R[3][9] = true; roster(); run(5)
check("login written once", top(RY).i == came and select(2, top(RY)) == 1 and V.Text(M(RY)):find("с " .. date("%H:%M", came), 1, true))
print(V.Describe(M(RY)))
NOW = NOW + 3600; T.Tick(); T.Tick(); off(RY); local left = NOW; R[3][9] = false; roster(); run(3)
check("logout written", top(RY).o == left and V.Logout(M(RY)) == left and V.Text(M(RY)) == "до " .. date("%H:%M", left))
print(V.Describe(M(RY)))

-- by the roster only
R[3][9] = true; roster(); run(4); check("no line: login by the roster", top(RY).i > left and not top(RY).o and select(2, top(RY)) == 2)
R[3][9] = false; roster(); run(4); check("no line: logout by the roster", top(RY).o and top(RY).o > left)

-- came and went unseen: the game knows better
NOW = NOW + 86400; AWAY = { 0, 0, 0, 1 }; roster(); check("been here since, unseen", V.Logout(M(RY)) == nil and V.Describe(M(RY)):find("не записано", 1, true))
AWAY = { 0, 0, 1, 0 }; roster(); check("yesterday, with the date", V.Text(M(RY)) == "до " .. date("%d.%m", top(RY).o))
for i = 1, 6 do NOW = NOW + 600; on(RY); NOW = NOW + 600; off(RY) end
check("only the last few kept", select(2, top(RY)) == V.KEEP)
print(V.Describe(M(RY)))
off(RY); check("the same logout once", select(2, top(RY)) == V.KEEP and top(RY).i > 0)

-- a missed logout, and a break with nobody watching
NOW = NOW + 600; on(RY); NOW = NOW + 7200; on(RY); check("a missed logout", S.Get(V.COLL, RY).v[2].o == 0 and top(RY).i == NOW)
R[3][9] = true; roster(); V.Start(); check("a reload does not forget", top(RY).i == NOW)
NOW = NOW + 7200; V.Start(); check("after a break the login is unknown", top(RY).i == 0 and not top(RY).o and V.Login(M(RY)) == nil)
print(V.Describe(M(RY)))
NOW = NOW + 600; on(RY); check("then known again", top(RY).i == NOW and S.Get(V.COLL, RY).v[2].i ~= 0)

-- one writer
recv({ t = "HI", ver = "1.40.0" }, "Аня", "WHISPER"); check("not a member: does not matter", V.IsWriter(RY))
R[4] = {"Аня-Realm","Рядовой",4,24,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-0DDD"}; roster()
recv({ t = "HI", ver = "1.39.0" }, "Аня", "WHISPER"); check("an old version does not write", V.IsWriter(RY))
recv({ t = "HI", ver = "1.40.0" }, "Аня", "WHISPER"); check("the first by name writes", not V.IsWriter(RY) and V.IsWriter("Аня"))
recv({ t = "PUT", c = "visits", i = RY, r = { v = NOW * 1000 + 5e5, a = "Аня", d = { v = { { i = "x" } } } } }, "Аня"); check("garbage refused", top(RY).i == NOW)
recv({ t = "PUT", c = "visits", i = RY, r = { v = NOW * 1000 + 5e5, a = "Аня", d = { v = { { i = NOW - 60, o = NOW } } } } }, "Аня"); check("another's record taken", top(RY).o == NOW)

-- the addon does not answer
recv({ t = "PUT", c = "addonu", i = OF, r = { v = NOW * 1000, a = OF, d = { ver = "1.37.0", at = NOW } } }, OF)
S.peers[OF] = nil
check("online, had it, silent", A.State(OF) == "silent" and select(2, A.State(OF)) == "1.37.0")
R[2][9] = false; roster(); check("offline: known", A.State(OF) == "known")
R[2][9] = true; roster(); check("just came: known", A.State(OF) == "known")
NOW = NOW + 200; check("three minutes later: silent", A.State(OF) == "silent")
recv({ t = "HI", ver = "1.40.0" }, OF, "WHISPER"); check("answers: online", A.State(OF) == "online")
NOW = NOW + 46 * 60; check("quiet for long: silent", A.State(OF) == "silent")
check("never had it", A.State(RY) == nil)

-- pages
ns.OpenMain("guild"); local g = ns.GuildView
for _, h in ipairs(g.headers) do if h.key == "visit" then h:GetScript("OnClick")(h) check("column", h:IsShown()) end end
check("sorted: online first", g.list.items[1].online)
g.Select(M(OF)); check("card: silent, visits", g.Card().addon:GetText():find("не отвечает", 1, true) and g.Card().visits:GetText() == V.Describe(M(OF)))
g.Select(M(GM)); check("card: own login", g.Card().visits:GetText():find("Вошёл", 1, true) and g.Card().addon:GetText():find("включён", 1, true))
ns.OpenMain("stats"); local v = ns.StatsView; v.tabButtons.addon:GetScript("OnClick")(v.tabButtons.addon)
local text; for _, row in ipairs(ns.StatsAddon.list.rows) do if row.item and row.item.m.name == OF then text = row.cells[5]:GetText() end end
check("statistics say so too", text and text:find("не отвечает", 1, true))
print("ERRORS", ERRORS)
