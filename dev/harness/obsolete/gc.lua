local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local G = ns.GuildControl
ns.OpenMain("settings")
print("loaded", G.Load(), "ranks", G.NumRanks(), "flags", G.flagCount, "tabs", G.numTabs, "canEdit", G.CanEdit())
G.Change(4, function(r) r.flags[5] = true; r.name = "Рядовой+"; r.gold = 250; r.tabs[2].deposit = true; r.tabs[2].withdraw = 3 end)
print(G.Save())
local r = RANKS[4]; print("rank4", r.name, r.flags[5], r.flags[3], r.gold, r.tabs[2][2], r.tabs[2][4], "rank3 untouched", RANKS[3].flags[5])
print("canDel", G.CanDeleteLast())
-- UI: switch tabs
for _, b in pairs({"ranks","bank","addon"}) do end
print("ERRORS", ERRORS or 0)
