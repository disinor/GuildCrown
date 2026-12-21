local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local calls = 0; GuildControlSetRank = function() calls = calls + 1 end
for _, k in ipairs({"home","guild","settings"}) do local ok, e = xpcall(ns.OpenMain, debug.traceback, k) if not ok then print("FAIL", e) end end
local ok, e = xpcall(ns.SettingsGame.Reload, debug.traceback) print("reload", ok, e or "", "flags", ns.GuildControl.flagCount, "SetRank calls", calls)
FireEvent("GUILD_RANKS_UPDATE")
print("ERRORS", ERRORS or 0)
