-- A newcomer logs in while the author is offline: events and polls come from whoever
-- answers the greeting, also from a member without any rights.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local R = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Офицер Второй-Realm","Офицер",1,60,"Маг","","","",false,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {"Рядовой Третий-Realm","Рядовой",4,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-RY"},
}
_G.GetNumGuildMembers = function() return #R, 2 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local OF, RY = "Офицер Второй", "Рядовой Третий"
local function recs(c, i, rec)
  FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "RECS", recs = { { c = c, i = i, r = rec } } }), "WHISPER", RY)
end
local function event(by) return { title = "УБРС", kind = "raid", at = NOW + 7200, note = "", aud = { k = "all" }, by = by, t = NOW } end
local function poll(by) return { q = "Когда?", o = { "мск", "сибирь" }, aud = { k = "all" }, by = by, t = NOW, e = NOW + 7200 } end
local v = NOW * 1000

recs("events", "e1", { v = v, a = OF, d = event(OF) })
check("a relayed event arrives", ns.Events.Get("e1") ~= nil)
check("and the player is asked", #ns.Events.Pending() == 1)
recs("polls", "p1", { v = v, a = OF, d = poll(OF) })
check("a relayed poll arrives", ns.Polls.Get("p1") ~= nil)
recs("events", "e1", { v = v + 1, a = OF, x = true })
check("a relayed delete arrives", ns.Events.Get("e1") == nil)

recs("events", "e2", { v = v, a = RY, d = event(RY) })
check("an event of an author without the right is refused", ns.Events.Get("e2") == nil)
recs("polls", "p2", { v = v, a = RY, d = poll(RY) })
check("a poll of an author without the right is refused", ns.Polls.Get("p2") == nil)
recs("events", "e3", { v = v, a = OF, d = event("Гм Фамилия") })
check("an event under another name is refused", ns.Events.Get("e3") == nil)
local GM = "Гм Фамилия"
recs("events", "e4", { v = v, a = GM, d = event(OF) })
check("an event changed by the guild master arrives", ns.Events.Get("e4") ~= nil)
recs("polls", "p4", { v = v, a = GM, d = poll(OF) })
check("a poll changed by the guild master arrives", ns.Polls.Get("p4") ~= nil)
print("ERRORS", ERRORS)
