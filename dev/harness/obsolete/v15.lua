local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _, k in ipairs({"home","guild","settings"}) do local ok, e = xpcall(ns.OpenMain, debug.traceback, k) if not ok then print("PAGE FAIL", k, e) end end
local A = ns.GuildActions; local m = ns.Roster.members["Рядовой"]
print("canSet 1,2,3,4:", A.CanSetRank(m,1), A.CanSetRank(m,2), A.CanSetRank(m,3), A.CanSetRank(m,4), "change", A.CanChangeRank(m))
print(A.SetRank(m, 1))
local done
A.ConfirmRemove(m, function(ok) done = ok end)
-- find confirm frame: press yes via ns.UI internals is hidden; call Confirm again with test
local hit
ns.UI.Confirm("t", "Да", function() hit = true end)
print("confirm built", hit == nil)
print("officer note view", A.CanViewOfficerNote())
for _, f in ipairs({"Reload","UpdateRanks","UpdateBank"}) do local ok, e = xpcall(ns.SettingsGame[f], debug.traceback) if not ok then print(f, e) end end
for _, a in ipairs(ACTIONS) do print("  action:", a) end
print("ERRORS", ERRORS or 0)
for _, fn in ipairs(TIMERS or {}) do fn() end
for _, a in ipairs(ACTIONS) do print("  action:", a) end
