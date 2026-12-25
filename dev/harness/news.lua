-- "Что нового": once after an update, not in combat, off for good with a button.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local N, number = ns.News, ns.Sync.VersionNumber
local toc for l in io.lines(arg[1] .. "/GuildCrown.toc") do toc = toc or l:match("^## Version:%s*([%d%.]+)") end
local known, last = false, math.huge
for _, e in ipairs(N.list) do
  known = known or e.ver == toc
  check("newest first, with text: " .. e.ver, number(e.ver) < last and (e.new or e.fixed)); last = number(e.ver)
end
check("the version of the toc has its news", known, toc)
local fight = false
_G.InCombatLockdown = function() return fight end
local function Shown() return N.Frame() ~= nil and N.Frame():IsShown() end
local function Text() local t = {} for _, l in ipairs(N.Frame().lines) do if l:IsShown() then t[#t + 1] = l:GetText() end end return table.concat(t, "\n") end
ns.VERSION = "1.48.0"; N.list[1].ver = "9.0.0"; fight = true
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("PLAYER_REGEN_ENABLED"); check("not before the login is over", not Shown())
RunTimers(); check("not in combat", not Shown() and GuildCrownSync.newsSeen == nil)
fight = false; FireEvent("PLAYER_REGEN_ENABLED"); check("after the fight", Shown() and GuildCrownSync.newsSeen == "1.48.0")
check("ours and older, not a later one", Text():find("1.48.0", 1, true) and Text():find("1.47.0", 1, true) and not Text():find("9.0.0", 1, true))
N.Frame().ok:GetScript("OnClick")(N.Frame().ok); check("closed", not Shown())
N.Check(); check("only once", not Shown())
ns.VERSION = "9.0.0"; N.Check(); check("an update: only what is new since", Shown() and Text():find("9.0.0", 1, true) and not Text():find("1.48.0", 1, true)); N.Frame().close:GetScript("OnClick")(N.Frame().close)
ns.VERSION = "9.0.1"; N.Check(); check("an update without news: no window", not Shown() and GuildCrownSync.newsSeen == "9.0.1")
GuildCrownSync.newsSeen = "1.48.0"; N.Check(); check("shown", Shown())
ns.OpenMain("settings"); local v, S = ns.PageSettingsView, ns.SettingsAbout
v.tabButtons.about:GetScript("OnClick")(v.tabButtons.about); check("the switch is on", S.news.on)
N.Frame().never:GetScript("OnClick")(N.Frame().never); check("never: closed, the switch follows", not Shown() and not N.IsOn() and not S.news.on)
GuildCrownSync.newsSeen = "1.48.0"; N.Check(); check("never means never", not Shown())
S.whatsNew:GetScript("OnClick")(S.whatsNew); check("by hand it still opens", Shown())
S.news:GetScript("OnClick")(S.news); check("the switch brings it back", N.IsOn())
local esc = false for _, n in ipairs(UISpecialFrames) do esc = esc or n == "GuildCrownNewsFrame" end check("Esc closes it", esc)
print("ERRORS", ERRORS)
