local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _, k in ipairs({"home","guild","statics","groups","polls","events","recruit","stats","settings"}) do local ok, e = xpcall(ns.OpenMain, debug.traceback, k) if not ok then print("FAIL", k, e) end end
print("ERRORS", ERRORS or 0)
