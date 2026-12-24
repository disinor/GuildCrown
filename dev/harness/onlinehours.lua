-- Hours of the online chart come from everybody: nobody writes over the others' hours.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local NAMES = { "Гм Фамилия", "Рядовой Второй", "Рядовой Третий" }
local COUNT = 3
_G.GetNumGuildMembers = function() return #NAMES, #NAMES end
_G.GetGuildRosterInfo = function(i)
  return NAMES[i] .. "-Realm", "Ранг", i == 1 and 0 or 4, 60, "Маг", "", "", "", i <= COUNT, 0, "MAGE", 0, 0, false, false, 0, "Player-1-" .. (i == 1 and "GM" or i) end
_G.GetNumGroupMembers = function() return 0 end
NOW = NOW - NOW % 86400 + 10 * 3600 + 60 -- 10:01 UTC
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local S, ME, B, C = ns.Stats, NAMES[1], NAMES[2], NAMES[3]
local day = date("!%Y%m%d", NOW)
local n = 0
local function recs(id, by, h, from)
  n = n + 1
  FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "RECS", recs = { { c = "online", i = id, r = { v = NOW * 1000 + n, a = by, d = { h = h, m = 3 } } } } }), "WHISPER", from or C)
end
local function hours() local _, _, t = S.Online() return t.hours, t.peak end
local start = hours()
check("nothing yet", start == 0, start)

S.SampleOnline()
check("own record", ns.Sync.Get("online", day .. "|" .. ME).h[11] == 3 and hours() == 1)
recs(day .. "|" .. B, B, { [2] = 40, [3] = 35 })
recs(day .. "|" .. C, C, { [3] = 38, [5] = 20 })
check("hours of all are added up", hours() == 4, hours())
check("the most counts", select(2, hours()) == 40)
-- an old copy that knows only its own hour writes the shared record
recs(day, B, { [6] = 12, [7] = 13 }); check("an old copy's record is read", hours() == 6, hours())
recs(day, C, { [8] = 9 })
check("when it loses hours, ours stay", hours() == 5, hours())

NOW = NOW + 3600
recs(day .. "|" .. B, B, { [2] = 40, [3] = 35, [12] = 3 })
S.SampleOnline()
check("an hour already seen is not written twice", ns.Sync.Get("online", day .. "|" .. ME).h[12] == nil)
recs(day, B, { [13] = 50 }); NOW = NOW + 3600; S.SampleOnline()
check("a shared record does not count as seen", ns.Sync.Get("online", day .. "|" .. ME).h[13] == 3)
check("own earlier hours stay", ns.Sync.Get("online", day .. "|" .. ME).h[11] == 3)

recs(day .. "|" .. B, C, { [1] = 1 }); check("nobody writes for another", ns.Sync.Get("online", day .. "|" .. B).h[1] == nil)
local old = date("!%Y%m%d", NOW - 40 * 86400)
recs(old .. "|" .. B, B, { [1] = 1 }); check("too old is refused", ns.Sync.Get("online", old .. "|" .. B) == nil)
ns.OpenMain("stats")
print("ERRORS", ERRORS)
