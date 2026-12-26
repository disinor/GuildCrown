-- Without a guild: the raid tabs that need none, and back after joining one.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local GUILD = false
_G.IsInGuild = function() return GUILD end
_G.GetGuildInfo = function() return GUILD and "Тест" or nil, "Глава", 0 end
_G.GetNumGuildMembers = function() return 0, 0 end
_G.UnitIsConnected = _G.UnitIsConnected or function() return true end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("PLAYER_ENTERING_WORLD", true, false); RunTimers()
local FREE = { prep = true, supplies = true, comp = true, bosses = true }
ns.OpenMain("home"); check("the home page needs a guild", ns.IsPageShown("allies"))
ns.OpenMain("raids"); check("the raids open", ns.IsPageShown("raids"))
local R = ns.RaidsView
check("on the first of its own tabs", R.tab == "supplies" and R.subs.supplies:IsShown() and not R.subs.sessions:IsShown())
local n = 0
for key, b in pairs(R.tabButtons) do n = n + 1; check("button " .. key, b:IsShown() == (FREE[key] or false)) end
check("ten tabs", n == 10, n)
for key in pairs(FREE) do
  local ok, err = pcall(function() R.ShowTab(key) RunTimers() end)
  check("tab " .. key, ok and R.tab == key and R.subs[key]:IsShown(), err)
end
R.ShowTab("epgp"); check("a tab of the guild does not open", R.tab == "supplies")
local v = ns.SuppliesView
check("consumables", #v.list.items > 5)
v.SetMode("enchants"); check("enchants", #v.enchants.items > 5 and v.enchants.rows[2].cells.who.text:GetText() == "" and not v.whoHeads[1]:IsShown())
local boss
for _, b in ipairs(ns.BossGuides.Bosses()) do if b.guide then boss = b break end end
local ok, err = pcall(ns.BossesView.OpenBoss, boss.id)
check("tactics of a boss near you", ok and R.tab == "bosses" and ns.IsPageShown("raids"), err)
ok, err = pcall(function() ns.BossesView.simButton:GetScript("OnClick")(ns.BossesView.simButton) RunTimers() end)
check("the fight plays", ok and ns.BossSimWindow.win and ns.BossSimWindow.win:IsShown(), err)
GUILD = true; FireEvent("PLAYER_GUILD_UPDATE", "player")
check("joined: all tabs", R.tabButtons.epgp:IsShown() and R.tabButtons.sessions:IsShown() and R.tab == "bosses")
R.ShowTab("epgp"); check("and they open", R.tab == "epgp")
GUILD = false; FireEvent("PLAYER_GUILD_UPDATE", "player")
check("left: back to what is allowed", R.tab == "supplies" and not R.tabButtons.epgp:IsShown())
print("ERRORS", ERRORS)
