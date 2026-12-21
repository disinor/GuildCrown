-- Delayed help: shows only after the delay, not on a quick pass.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local UI, bad = ns.UI, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local shown
GameTooltip.SetText = function(_, t) shown = t end
local f = CreateFrame("Frame", nil, UIParent)
UI.Help(f, "PR")
f:GetScript("OnEnter")(f); f:GetScript("OnLeave")(f); RunTimers()
check(shown == nil, "quick pass shows nothing")
f:GetScript("OnEnter")(f); RunTimers()
check(shown == "PR - приоритет на лут", "after the delay " .. tostring(shown))
for k, e in pairs(UI.GLOSSARY) do check(#e == 2 and #e[2] > 20, "entry " .. k) end
ns.OpenMain("raids"); ns.RaidsView.ShowTab("epgp"); ns.RaidsView.ShowTab("loot"); ns.Loot.OpenLooter()
print("ERRORS", bad + (ERRORS or 0))
