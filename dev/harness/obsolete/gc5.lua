local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local G = ns.GuildControl
local calls = 0; local orig = GuildControlSetRank; GuildControlSetRank = function(...) calls = calls + 1 return orig(...) end
ns.OpenMain("settings"); ns.SettingsGame.tab = "ranks"; ns.SettingsGame.Reload()
print("SetRank calls on ranks tab:", calls, "flags", G.flagCount)
ns.SettingsGame.tab = "bank"; ns.SettingsGame.Reload()
print("after bank tab:", calls, "tabs", G.numTabs, "bankLoaded", G.bankLoaded)
G.Change(4, function(r) r.gold = 77 end); print(G.Save(), RANKS[4].gold)
FireEvent("ADDON_ACTION_BLOCKED", "GuildCrown", "Logout()")
ns.SlashCommand("blocked")
print("ERRORS", ERRORS or 0)
