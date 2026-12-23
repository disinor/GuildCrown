-- 1.27.0: "Хочу" from inside a group, messages relayed by a third player,
-- polls by level, announcements by channel and addon.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local R = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Офицер Второй-Realm","Офицер",1,40,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {"Рядовой-Realm","Рядовой",4,24,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
  {"Спящий-Realm","Рядовой",4,60,"Жрец","","","",false,0,"PRIEST",0,0,false,false,0,"Player-1-SP"},
}
_G.GetNumGuildMembers = function() return #R, 3 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
local GROUP_N = 0
_G.GetNumGroupMembers = function() return GROUP_N end
_G.IsInGroup = function() return GROUP_N > 0 end
_G.IsInRaid = function() return false end
_G.UnitExists = function() return false end
_G.UnitInParty = function() return false end
_G.UnitInRaid = function() return nil end
local function recv(msg, sender, dist) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist or "GUILD", sender) end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local G, M, S, P, N, W = ns.Groups, ns.Messages, ns.Sync, ns.Polls, ns.Announce, ns.Whisper
local me = ns.PlayerName()
local OF, RY = "Офицер Второй", "Рядовой"
local direct, pushes = {}, {}
S.SendTo = function(to, kind, p) direct[#direct + 1] = { to = to, kind = kind, p = p } end
local realPush = S.PushTo
S.PushTo = function(to, coll, ids) pushes[#pushes + 1] = { to = to, n = #ids } return realPush(to, coll, ids) end

-- groups: ask while in a group
recv({ t = "PUT", c = "lfg", i = OF, r = { v = NOW * 1000 + 1, a = OF, d = { m = "L", d = "dm", r = "TH", x = "", n = 1, t = NOW, e = NOW + 3600 } } }, OF)
GROUP_N = 2
ns.OpenMain("groups")
local btn = ns.GroupsView.list.rows[1].action
check("button enabled in a group", btn.IsEnabled == nil or btn:IsEnabled() ~= false)
check("want in a group", G.Want(OF, "H") and direct[1].kind == "lfg_want" and direct[1].p.g == true)
GROUP_N = 0; FireEvent("GROUP_ROSTER_UPDATE"); RunTimers()
check("told the leader after leaving", direct[2] and direct[2].to == OF and direct[2].p.r == "H" and not direct[2].p.g)
FireEvent("GROUP_ROSTER_UPDATE"); RunTimers()
check("told only once", #direct == 2)
-- leader side
check("post", G.Post({ m = "L", d = "dm", r = "H", x = "" }))
recv({ t = "D", k = "lfg_want", p = { r = "H", g = true } }, RY, "WHISPER")
local ok, _, waiting = G.Accept(RY)
check("grouped player asked to leave, request kept", ok and waiting and direct[3].p.g and #G.RequestList() == 1)
recv({ t = "D", k = "lfg_want", p = { r = "H" } }, RY, "WHISPER")
ok, _, waiting = G.Accept(RY)
check("then invited", ok and not waiting and #G.RequestList() == 0)
G.Remove()

-- messages: the author is not the one who hands them over
local id = S.NewId()
recv({ t = "RECS", recs = { { c = "msg", i = id, r = { v = NOW * 1000 + 5, a = OF, d = { to = me, from = OF, text = "ждёт", t = NOW - 60, e = NOW } } } } }, RY, "WHISPER")
RunTimers(); RunTimers()
check("relayed message delivered", GuildCrownDB.msgs[id] and GuildCrownDB.msgs[id].text == "ждёт")
M.Send("Спящий", "привет")
local mid
for i, m in pairs(GuildCrownDB.msgs) do if m.out then mid = i end end
R[4][9] = true; FireEvent("GUILD_ROSTER_UPDATE")
recv({ t = "HELLO", ver = ns.VERSION, dg = {} }, "Спящий")
check("waiting message pushed to the new peer", #pushes == 1 and pushes[1].to:find("Спящий", 1, true) and pushes[1].n == 1)
recv({ t = "RECS", recs = { { c = "msg", i = mid, r = { v = NOW * 1000 + 9000, a = "Спящий", x = true } } } }, RY, "WHISPER")
RunTimers(); RunTimers()
check("relayed delivery mark", GuildCrownDB.msgs[mid].st == "done")

-- audience by level
local A = ns.Audience
check("lo", #A.Members({ k = "all", lo = 40 }) == 3 and #A.Members({ k = "all", lo = 41 }) == 2)
check("hi", #A.Members({ k = "all", hi = 40 }) == 2 and #A.Members({ k = "all", hi = 39 }) == 1)
check("bad level refused", not A.Valid({ k = "all", lo = "40" }))
ns.OpenMain("polls")
local v = ns.PollsView; v.OpenForm()
local _, _, pid = P.Create({ q = "Вопрос", o = { "а", "б" }, aud = { k = "all", hi = 40 }, dur = 3600 })
check("poll keeps the level", P.Get(pid).aud.hi == 40)
check("vote by level", not P.Vote(pid, me, { 1 }) and P.Vote(pid, RY, { 1 }))
print(A.Text(P.Get(pid).aud))

-- announcements: the officer and Спящий have the addon, Рядовой has not
recv({ t = "HI", ver = ns.VERSION }, OF, "WHISPER")
S.peers[RY] = nil; GuildCrownDB.peerSeen[RY] = nil
local shown = 0
ns.Listen("ANNOUNCE", function() shown = shown + 1 end)
local function drain() WHISPERS = {} for _ = 1, 20 do N.Tick() end end
check("recipients", #N.Recipients({ k = "all" }) == 3 and #N.Recipients({ k = "all" }, "with") == 2 and N.Recipients({ k = "all" }, "without")[1] == RY)
WHISPERS = {}
check("pm without", N.Send("Ставьте аддон", { k = "all" }, "pm", "without")); drain(); RunTimers(); RunTimers()
check("one whisper, no window", #WHISPERS == 1 and WHISPERS[1].kind == "WHISPER" and WHISPERS[1].to:find(RY, 1, true) and shown == 0)
check("in the list of last ones", #N.List() == 1)
check("pm with", N.Send(("Сбор "):rep(60), { k = "all" }, "pm", "with")); drain(); RunTimers(); RunTimers()
check("two players, whole lines, window", #WHISPERS == 4 and #WHISPERS[1].text <= 255 and shown == 1)
WHISPERS = {}
check("guild", N.Send("В ги", { k = "all" }, "guild", "without") and #WHISPERS == 1 and WHISPERS[1].kind == "GUILD")
check("without addon needs a channel", not N.Send("x", { k = "all" }, nil, "without"))
S.Put(W.LOG, RY, { out = true })
local names, out = N.Recipients({ k = "all" }, "without")
check("opted out is skipped", #names == 0 and out == 1)
ns.OpenAnnounceForm()
local f = ns.AnnounceView.form
f.guild:SetChecked(false); f.pm:SetChecked(true); f.filterValue = ""; f.Update(); print(f.about:GetText())
print("ERRORS", ERRORS)
