-- /gcrown api builds its report without errors.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN")
_G.GetBuildInfo = function() return "1.60.1", "71542", "Dec 1 2026", 16001 end
_G.GetInventoryItemLink = function(_, slot) if slot == 1 then return "|cffa335ee|Hitem:16921:2545:0:0|h[Шлем]|h|r" end end
_G.UnitAura = function(_, i) if i == 1 then return "Бодрость", nil, 0, nil, 0, 0, "player", false, false, 25694 end end
local text
ns.UI.CopyWindow = function(title, t) text = t end
ns.SlashCommand("api")
print(text)
print("ERRORS", ERRORS or 0)
