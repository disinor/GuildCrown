-- Several classes at once in the filter of "Гильдия" and "Статистика".
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local CLASS = { "WARRIOR", "MAGE", "PRIEST", "MAGE", "DRUID" }
_G.GetNumGuildMembers = function() return #CLASS, #CLASS end
_G.GetGuildRosterInfo = function(i)
  return "Игрок" .. i .. "-Realm", "Ранг", i == 1 and 0 or 4, 60, CLASS[i], "", "", "", true, 0, CLASS[i], 0, 0, false, false, 0, "Player-1-" .. (i == 1 and "GM" or i) end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
ns.OpenMain("guild"); local v = ns.GuildView; v.ShowTab("roster")
local d = v.filter.class
local function pick(value) for _, b in ipairs(d.buttons) do if b.item.value == value then b:GetScript("OnClick")(b) return b end end end
local function n() return #v.list.items end
check("all at first", n() == 5 and d.text:GetText() == "Все классы", n())
pick("MAGE"); check("one class", n() == 2, n())
local b = pick("PRIEST"); check("two classes", n() == 3 and b.item.checked, n())
check("the button tells what is chosen", d.text:GetText() ~= "Все классы" and d.text:GetText() ~= "", d.text:GetText())
pick("DRUID"); pick("WARRIOR"); check("many: their number", n() == 5 and d.text:GetText() == "Классов: 4", d.text:GetText())
pick("MAGE"); check("a tick taken off", n() == 3, n())
pick(""); check("all classes clears the ticks", n() == 5 and not b.item.checked and d.text:GetText() == "Все классы")
pick("DRUID"); pick("MAGE"); v.filter.reset:GetScript("OnClick")(v.filter.reset)
check("so does the reset button", n() == 5 and d.text:GetText() == "Все классы")
local shown = false
GameTooltip.Show = function() shown = true end
d:GetScript("OnEnter")(d); check("no empty tooltip", not shown)
pick("DRUID"); pick("MAGE"); d:GetScript("OnEnter")(d); check("a tooltip with the chosen classes", shown)
print("ERRORS", ERRORS)
