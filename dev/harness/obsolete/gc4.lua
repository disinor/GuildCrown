local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _, k in ipairs({"home","guild","statics","groups","polls","events","recruit","stats","settings"}) do
  local ok, e = xpcall(ns.OpenMain, debug.traceback, k) if not ok then print("PAGE FAIL", k, e) end
end
local S = ns.SettingsGame
for _, f in ipairs({"Reload","UpdateRanks","UpdateBank"}) do local ok, e = xpcall(S[f], debug.traceback) print(f, ok, e or "") end
ns.GuildControl.Change(3, function(r) r.flags[4] = true end)
print(xpcall(S.UpdateRanks, debug.traceback))
FireEvent("GUILD_RANKS_UPDATE")
PLAYER = "Офицер"; FireEvent("GUILD_ROSTER_UPDATE"); ns.GuildControl.Load()
print("officer canEdit", ns.GuildControl.CanEdit(), xpcall(S.UpdateBank, debug.traceback))
print("ERRORS", ERRORS or 0)
