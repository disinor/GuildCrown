local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
UnitGUID = function(u) if u == "target" then return "Player-1-OF" end return "Player-1-GM" end
FireEvent("INSPECT_READY", "Player-1-OF")
print("inspected officer", ns.GS.Get("Офицер Второй")); print(ns.GS.Describe("Офицер Второй"))
print("ERRORS", ERRORS or 0)
