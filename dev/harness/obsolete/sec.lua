local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _, k in ipairs({"home","guild","settings"}) do local ok, e = xpcall(ns.OpenMain, debug.traceback, k) if not ok then print("FAIL", e) end end
local A = ns.GuildActions; local m = ns.Roster.members["Рядовой"]
print(A.RankMacro(m, 1)); print(A.RankMacro(m, 0)); print(A.RemoveMacro(m))
local long = { name = string.rep("Я", 40), rankIndex = 9 }
local orig = A.CanSetRank; A.CanSetRank = function() return true end
local mac, d, t = A.RankMacro(long, 1); print("long", #mac, d, t); A.CanSetRank = orig
local ok, e = xpcall(A.ConfirmRemove, debug.traceback, m, function() end) print("confirm", ok, e or "")
print("ERRORS", ERRORS or 0)
