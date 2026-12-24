-- Somebody gathers a group: a notice for four seconds, a sound, a counter at the minimap.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local NAMES = { "Гм Фамилия", "Второй Игрок", "Третий Игрок", "Четвёртый Игрок" }
_G.GetNumGuildMembers = function() return #NAMES, #NAMES end
_G.GetGuildRosterInfo = function(i)
  return NAMES[i] .. "-Realm", "Ранг", i == 1 and 0 or 4, 60, "Маг", "", "", "", true, 0, "MAGE", 0, 0, false, false, 0, "Player-1-" .. (i == 1 and "GM" or i) end
_G.GetNumGroupMembers = function() return 0 end
_G.UnitLevel = function() return 60 end
local fight, sounds = false, {}
_G.InCombatLockdown = function() return fight end
_G.PlaySound = function(id) sounds[#sounds + 1] = id end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local A, B, C, D = ns.GroupAlerts, NAMES[2], NAMES[3], NAMES[4]
local count; local set = ns.SetMinimapGroups
check("the minimap button has a second counter", set ~= nil)
ns.SetMinimapGroups = function(n) count = n; set(n) end
local n = 0
local function post(by, f, from)
  n = n + 1
  local d = { m = f.m or "L", d = f.d or "strat", r = "TH", x = "", lv = 60, n = f.n or 1, t = f.t or NOW, e = (f.t or NOW) + 3600 }
  local r = { v = NOW * 1000 + n, a = by, d = not f.x and d or nil, x = f.x }
  if from then FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "RECS", recs = { { c = "lfg", i = by, r = r } } }), "WHISPER", from)
  else FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "lfg", i = by, r = r }), "GUILD", by) end
end
local function shown() local f = A.Frame() return f ~= nil and f:IsShown() end
local function wait(s) local f = A.Frame() f:GetScript("OnUpdate")(f, s) end

post(B, { m = "S" }); check("looking for a group: nothing", not shown() and count == 0)
post(B, {}); local f = A.Frame()
check("gathering: shown, counted, one sound", shown() and count == 1 and #sounds == 1)
check("says who and where", f.title:GetText():find(B, 1, true) and f.text:GetText():find("Стратхольм", 1, true) and f.text:GetText():find("(1/5)", 1, true), f.text:GetText())
wait(3.9); check("still there before four seconds", shown()); wait(0.2); check("gone after four", not shown())
post(B, { n = 2 }); check("a new player in the group: no second notice", not shown() and count == 1)
post(C, { t = NOW - 1800 }, B); check("an old post after logging in, by relay: only counted", not shown() and count == 2, count)
post(D, { d = "rfc" }); check("not for this level", not shown() and count == 2)
post(B, { x = true }); check("taken down: the counter goes down", count == 1)

NOW = NOW + 700
post(B, {}); post(D, {}); check("two at once wait for each other", f.title:GetText():find(B, 1, true) and shown())
wait(4); check("then the second", shown() and f.title:GetText():find(D, 1, true)); wait(4); check("then nothing", not shown())
NOW = NOW + 700; fight = true; post(B, {}); check("not in combat", not shown()); fight = false
NOW = NOW + 700; local before = #sounds
A.SetMode("silent"); post(B, {}); check("without a sound", shown() and #sounds == before)
f:GetScript("OnClick")(f, "LeftButton"); check("a click opens the board", not shown() and ns.IsPageShown("groups"))
NOW = NOW + 700; A.SetMode("off"); post(B, {}); check("off: only the counter", not shown() and count >= 1)
check("the choice is kept", GuildCrownDB.groupNotice == "off" and A.Mode() == "off")
local own = count; ns.Groups.Post({ m = "L", d = "strat", r = "THD", x = "" }); check("the player's own post is not counted", count == own)
local button = _G.GuildCrownMinimapButton; if button then button:GetScript("OnEnter")(button) end
print("ERRORS", ERRORS)
