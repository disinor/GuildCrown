local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local b = ns.Pages.settings.Build
ns.Pages.settings.Build = function(p) print("BUILD called") local ok, e = xpcall(b, debug.traceback, p) print("build", ok, e) end
local ok, e = xpcall(ns.OpenMain, debug.traceback, "settings") print(ok, e)
