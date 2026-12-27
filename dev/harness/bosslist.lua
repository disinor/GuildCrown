-- The list of bosses on the tactics tab: raids folded, opened at a boss or at a raid.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local v = ns.BossesView
-- the tab: folded at first
ns.OpenMain("raids"); ns.RaidsView.ShowTab("bosses")
local heads = 0
for _, item in ipairs(v.list.items) do check("folded", item.head ~= nil) heads = heads + 1 end
check("three raids", heads == 3, heads)
local function Row(head) for _, r in ipairs(v.list.rows) do if r.item and r.item.head == head then return r end end end
local last = v.list.items[3].head
Row(last):GetScript("OnClick")(Row(last)); check("a click unfolds", #v.list.items > 3, #v.list.items)
Row(last):GetScript("OnClick")(Row(last)); check("and folds", #v.list.items == 3)
v.OpenBoss(1084); check("opened at the boss, his raid unfolded", v.boss.id == 1084 and v.open[v.boss.raid] and #v.list.items == 4 and ns.IsPageShown("raids"), #v.list.items)
-- from the list of raids
local R, view = ns.Raids, ns.RaidsView
R.CanCreate = function() return true end
local at = time() + 3600
local _, _, deeps = R.Save(nil, { name = "Deeps", map = 3052, ps = at, pe = at + 3600 })
local _, _, other = R.Save(nil, { name = "Other", map = 0, zone = "x", ps = at, pe = at + 3600 })
check("two raids", deeps and other)
view.ShowTab("sessions")
local function RaidRow(id) for _, r in ipairs(view.list.rows) do if r.item and r.item.id == id then return r end end end
check("the button only where tactics are", RaidRow(deeps).tactics:IsShown() and not RaidRow(other).tactics:IsShown())
RaidRow(deeps).tactics:GetScript("OnClick")(RaidRow(deeps).tactics)
local open = 0 for _ in pairs(v.open) do open = open + 1 end
check("it opens the tactics, only this raid unfolded", view.tab == "bosses" and v.boss.map == 3052 and open == 1 and v.open[v.boss.raid] and #v.list.items > 3)
check("a raid without tactics: no jump", v.OpenMap(0) == false)
v.OpenBoss(1084)
check("nobody offers tactics by himself", ns.BossOffer == nil and v.offer == nil)
print("ERRORS", ERRORS)
