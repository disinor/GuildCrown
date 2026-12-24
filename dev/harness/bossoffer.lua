-- The offer to see a boss's tactics when he comes into view, and the folded list of raids.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local O, v, G = ns.BossOffer, ns.BossesView, ns.BossGuides
local UNIT, dead, fight, SECRET = {}, false, false, {}
_G.UnitGUID = function(u) return UNIT[u] end
_G.UnitIsDead = function() return dead end
_G.InCombatLockdown = function() return fight end
_G.issecretvalue = function(x) return x == SECRET end
local function Npc(id) return "Creature-0-1-249-7-" .. id .. "-00001A" end
local function Shown() return O.Frame() ~= nil and O.Frame():IsShown() end
local function See(id) UNIT.nameplate1 = id and Npc(id) FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1") end
See(12129); check("an ordinary creature: nothing", not Shown())
UNIT.target = "Player-1-10184"; FireEvent("PLAYER_TARGET_CHANGED"); check("a player: nothing", not Shown())
UNIT.target = SECRET; FireEvent("PLAYER_TARGET_CHANGED"); check("a hidden name: nothing", not Shown())
UNIT.target = nil; FireEvent("PLAYER_TARGET_CHANGED"); FireEvent("UPDATE_MOUSEOVER_UNIT"); check("nobody: nothing", not Shown())
for id, npc in pairs(G.NPC) do if not G.list[id] then See(npc) check("no tactics - no offer " .. id, not Shown()) end end
for npc, id in pairs(G.ALSO) do check("helper " .. npc, G.NPC[id] ~= nil) end
fight = true; See(10184); check("not in combat", not Shown()); fight = false
dead = true; See(10184); check("not over a body", not Shown()); dead = false
See(10184); check("a boss: offered", Shown() and O.Frame().title:GetText() ~= "")
FireEvent("PLAYER_REGEN_DISABLED"); check("combat hides it", not Shown())
See(10184); check("not answered: offered again", Shown())
local esc = false
for _, n in ipairs(UISpecialFrames) do if n == "GuildCrownBossOffer" then esc = true end end
check("Esc closes it", esc and _G.GuildCrownBossOffer == O.Frame())
O.Frame().close:GetScript("OnClick")(O.Frame().close); check("the cross closes it", not Shown())
See(10184); check("once per boss", not Shown())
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
-- the buttons
local function Fresh() -- as after a login
  local env = loadfile(H .. "../../raid/BossOffer.lua"); env("GuildCrown", ns); O = ns.BossOffer
end
Fresh(); O.Try("nameplate1"); check("already reading about him: nothing", not Shown())
v.Select({ id = 1, name = "x", raid = "x", npc = 1 }); Fresh(); O.Try("nameplate1"); check("offered", Shown())
O.Frame().look:GetScript("OnClick")(O.Frame().look); check("look opens the tactics", v.boss.id == 1084 and not Shown())
v.Select({ id = 1, name = "x", raid = "x", npc = 1 }); Fresh(); O.Try("nameplate1")
O.Frame().never:GetScript("OnClick")(O.Frame().never)
check("never: closed, saved, the switch follows", not Shown() and GuildCrownDB.noBossOffer == true and v.offer.on == false)
Fresh(); O.Try("nameplate1"); check("never means never", not Shown())
v.offer:GetScript("OnClick")(v.offer); check("the switch brings it back", GuildCrownDB.noBossOffer == nil)
O.Try("nameplate1"); check("offered again", Shown())
O.Frame():GetScript("OnUpdate")(O.Frame(), 31); check("goes away by itself", not Shown())
print("ERRORS", ERRORS)
