-- The own gear score: sent again a while after login, counted again when items were
-- not loaded, 0 is shown as 0; a whisper the game hides does not break the group board.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local timers = {}
_G.C_Timer.After = function(s, fn) timers[#timers + 1] = { NOW + s, fn } end
local function pass(sec) local stop = NOW + sec
  while NOW < stop do NOW = NOW + 1
    for i = #timers, 1, -1 do local t = timers[i]; if t and t[1] <= NOW then table.remove(timers, i); t[2]() end end end end
local score, complete = 0, false
ns.GS.UnitScore = function() return score, 10, complete end
local sent = 0
ChatThrottleLib.SendAddonMessage = function(_, _, _, text, _, _, _, cb, a)
  local ok, m = Ser:Deserialize(text); if ok and m.t == "PUT" and m.c == "gs" then sent = sent + 1 end
  if cb then cb(a, true) end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local GM = "Гм Фамилия"
pass(25); check("items never loaded: 0 for now", ns.GS.Get(GM) == 0 and ns.GS.Text(GM):find("0|r", 1, true) and sent == 1)
score, complete = 500, true; pass(65); check("counted again by itself", ns.GS.Get(GM) == 500)
pass(20); check("and sent again after login", sent == 3)
pass(600); check("then quiet", sent == 3)
check("unknown is a dash", ns.GS.Text("Рядовой"):find("—", 1, true))
local secret = setmetatable({}, {}); _G.issecretvalue = function(v) return v == secret end
local before = ERRORS; FireEvent("CHAT_MSG_WHISPER", secret, "Рядовой"); check("a hidden whisper", ERRORS == before)
print("ERRORS", ERRORS)
