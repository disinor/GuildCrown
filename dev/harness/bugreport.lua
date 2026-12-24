-- The beetle button: the window with the address and the facts to copy.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
_G.GetBuildInfo = function() return "1.60.1", "71542" end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local B = ns.BugReport
check("the address is empty or a Discord invitation", B.URL == "" or B.URL:find("^https://discord%.gg/[%w%-]+$") ~= nil
  or B.URL:find("^https://discord%.com/[%w/%-]+$") ~= nil, B.URL)
local real = B.URL
B.URL = ""; B.Open(); check("no address: no window", B.win == nil)
B.URL = real ~= "" and real or "https://discord.gg/test"
ns.OpenMain("home")
local bug = GuildCrownMainFrame and GuildCrownMainFrame.bug
check("the button is in the title bar", bug ~= nil)
if bug then bug:GetScript("OnClick")(bug) end
check("the window opens with the address", B.win and B.win:IsShown() and B.win.url:GetText() == B.URL)
check("and the version", B.win.facts:GetText():find("GuildCrown " .. ns.VERSION, 1, true) ~= nil, B.win.facts:GetText())
B.win.url:SetText("x"); B.win.url:GetScript("OnTextChanged")(B.win.url, true)
check("typing does not change it", B.win.url:GetText() == B.URL)
local f = io.open(arg[1] .. "/media/bug.tga", "rb"); local s = f and f:read("*a") or ""; if f then f:close() end
check("the picture is whole", #s == 18 + 64 * 64 * 4 and s:byte(3) == 2 and s:byte(17) == 32)
ns.OpenMain("settings")
local v = ns.PageSettingsView
v.tabButtons.about:GetScript("OnClick")(v.tabButtons.about)
check("settings: the tab about the addon", v.subs.about:IsShown() and not v.subs.addon:IsShown() and not v.subs.ranks:IsShown())
check("its links", ns.SettingsAbout.support:GetText() == "https://boosty.to/disinor" and ns.SettingsAbout.bugs:GetText() == B.URL)
v.tabButtons.ranks:GetScript("OnClick")(v.tabButtons.ranks); check("the ranks tab still opens", v.subs.ranks:IsShown() and not v.subs.about:IsShown())
print("ERRORS", ERRORS)
