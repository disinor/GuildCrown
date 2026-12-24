-- The player's own recipes: without the profession window, and from a window opened by hand.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local ME = "Гм Фамилия"
_G.GetNumGuildMembers = function() return 1, 1 end
_G.GetGuildRosterInfo = function() return ME .. "-Realm", "Глава", 0, 60, "Воин", "", "", "", true, 0, "WARRIOR", 0, 0, false, false, 0, "Player-1-GM" end
local SK = { [197] = { rank = 251, maxRank = 300 }, [165] = { rank = 10, maxRank = 75 }, [393] = { rank = 5, maxRank = 75 } }
_G.C_SkillInfo = { GetSkillLineInfoByID = function(id) return SK[id] end }
local SPELLS, INFO, LINKED, READY, BASE, infos = { [3849] = true, [2963] = true, [133] = true }, {}, false, true, 165, 0
_G.IsPlayerSpell = function(id) return SPELLS[id] or false end
_G.C_TradeSkillUI = {
  GetAllRecipeIDs = function() return READY and { 2152, 2149 } or {} end,
  GetRecipeInfo = function(id) infos = infos + 1 return { learned = INFO[id] or false } end,
  IsTradeSkillLinked = function() return LINKED end, IsTradeSkillReady = function() return READY end,
  GetBaseProfessionInfo = function() return { professionID = BASE } end,
}
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _ = 1, 3 do RunTimers() end
local P, S = ns.Professions, ns.Sync
local function n(skill) local d = S.Get("prof", ME .. "|" .. skill) return d and d.l and #P.Decode(d.l) or nil end
check("no window: the known spells are the recipes", n(197) == 2, n(197))
check("nothing known: no empty list", n(165) == nil and S.Get("prof", ME .. "|165") ~= nil)
check("no recipes for skinning", n(393) == nil)
SPELLS[18416] = true; P.ReadOwn(); check("a new one is found", n(197) == 3)

local before = infos; P.ReadOwn(); check("the slow way is not repeated at once", infos == before, infos - before)
INFO[2152] = true
LINKED = true; FireEvent("TRADE_SKILL_SHOW"); RunTimers(); NOW = NOW + 1000
P.ReadOwn(); check("somebody's window was shown: its recipes are not mine", n(165) == nil)

-- a window opened by hand, the list comes later and without an event
LINKED, READY = false, false
FireEvent("TRADE_SKILL_SHOW"); RunTimers(); check("not loaded yet", n(165) == nil)
READY = true; RunTimers(); RunTimers(); check("read when it is", n(165) == 1, n(165))
SPELLS, INFO = {}, {}; P.ReadOwn(); check("silence does not take them away", n(165) == 1 and n(197) == 3)

SK[165] = nil; NOW = NOW + 1000; P.ReadOwn(); NOW = NOW + 61; P.ReadOwn(); SK[165] = { rank = 1, maxRank = 75 }
INFO[2149] = true; P.ReadOwn(); NOW = NOW + 1000; P.ReadOwn()
check("the second way, when spells say nothing", n(165) == 1, n(165))
local said = 0; ns.Print = function() said = said + 1 end
check("/gcrown recipes", ns.SlashCommand("recipes") and said == 2, said)

-- groups from the game data, no window needed
local function group(id) local _, name, order = P.Group(id) return name, order end
check("enchants by slot", group(7418) == "Чары для наручей" and group(7420) == "Чары для нагрудника", group(7418))
check("tailoring too", group(3849) == "Наплечья", group(3849))
local _, first = group(7420) local _, second = group(7418); check("in the order of the window", first < second)
local lost, season = 0, 0
for skill, text in pairs(ns.Data.Recipes) do for _, id in ipairs(P.Decode(text)) do
  local key, name = P.Group(id)
  if type(key) ~= "number" or name == "" then lost = lost + 1 end
  if skill == 333 and key == 2595 then season = season + 1 end
end end
check("every recipe has its group", lost == 0, lost)
check("the season's enchants are with their slots", season == 27, season)
print("ERRORS", ERRORS)
