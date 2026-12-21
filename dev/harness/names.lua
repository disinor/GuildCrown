local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
local Ser = LibStub("AceSerializer-3.0")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN")
-- own HELLO echo before roster loads
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({t="HELLO", ver="1.2.0", dg={}}), "GUILD", "Гм Фамилия-Realm")
FireEvent("GUILD_ROSTER_UPDATE")
print("PlayerName:", ns.PlayerName(), "IsMe:", ns.IsMe("Гм Фамилия-Realm"), ns.IsMe("Офицер Второй"))
print("GM can recruit:", ns.Perms.ICan("recruit"), "rank:", ns.Roster.RankIndex(ns.PlayerName()), "edit table:", ns.Perms.CanEditTable())
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({t="HELLO", ver="1.2.0", dg={}}), "GUILD", "Офицер Второй-Realm")
local names = {} for n in pairs(ns.Sync.peers) do names[#names+1]=n end
print("peers:", table.concat(names, ", "), "HasAddon officer:", ns.Sync.HasAddon("Офицер Второй"), "self:", ns.Sync.HasAddon("Гм Фамилия"))
ns.OpenMain("settings"); ns.OpenMain("recruit"); ns.OpenMain("home")
print("ERRORS", ERRORS or 0)
