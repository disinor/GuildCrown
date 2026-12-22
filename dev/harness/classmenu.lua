-- Recruit page, class menu: stays open and in place while classes are ticked.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local bad = 0
local function check(name, ok) print(ok and "ok" or "ERR", name) if not ok then bad = bad + 1 end end
ns.OpenMain("recruit")
local cursor, asked = 100, 0
_G.GetCursorPosition = function() asked = asked + 1 return cursor, cursor end
-- The menu's rows are the buttons created while it opens for the first time
local made, create = {}, CreateFrame
_G.CreateFrame = function(...) local f = create(...) made[#made + 1] = f return f end
local filter = ns.Recruit.Window().classFilter
filter:GetScript("OnClick")(filter)
_G.CreateFrame = create
check("opens at the cursor", asked == 1)
local rows, menu = {}, nil
for _, f in ipairs(made) do if f.item then rows[#rows + 1] = f end if f.buttons and f.lines then menu = f end end
check("menu found", menu ~= nil and #rows > 5)
for i = 3, 5 do
    cursor = cursor + 50
    local before = rows[i].item.checked
    rows[i]:GetScript("OnClick")(rows[i])
    RunTimers()
    check("class toggled " .. i, rows[i].item.checked ~= before)
    check("menu still open " .. i, menu:IsShown())
end
rows[2]:GetScript("OnClick")(rows[2]); check("none ticked", not rows[3].item.checked and menu:IsShown())
rows[1]:GetScript("OnClick")(rows[1]); check("all ticked", rows[3].item.checked and menu:IsShown())
check("menu did not move", asked == 1)
menu:Hide(); filter:GetScript("OnClick")(filter)
check("reopened at the cursor", asked == 2)
-- Ordinary menus still close on a click
ns.UI.ContextMenu("x", { { text = "a", func = function() end } })
rows[1]:GetScript("OnClick")(rows[1]); check("ordinary menu closes", not menu:IsShown())
print("ERRORS", (ERRORS or 0) + bad)
