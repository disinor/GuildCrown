-- Raid preparation: enchants from links, buff kinds, requirements, unknown != missing,
-- inspect queue (pause, timeout, retries, someone else's inspect), reports from addons, UI.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local Prep, bad = ns.Prep, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local GM, OF = "Гм Фамилия", "Офицер Второй"
RAID = { { n = "Гм", g = 1, on = true, guid = "Player-1-GM" }, { n = "Офицер", g = 1, on = true, guid = "Player-1-OF" },
         { n = "Чужак", g = 2, on = true, guid = "Player-9-XX" } }
IN_RAID, GROUP_N = true, 3
local function Idx(u) return tonumber((u or ""):match("^raid(%d+)$")) end
_G.GetRaidRosterInfo = function(i) local r = RAID[i]; return r.n, 0, r.g, 60, "Воин", "WARRIOR", "", r.on end
_G.UnitGUID = function(u) local i = Idx(u); if i then return RAID[i] and RAID[i].guid end return GUIDS[PLAYER] end
_G.GetUnitName = function(u) local i = Idx(u); if i then return RAID[i] and RAID[i].n end return PLAYER end
_G.UnitExists = function() return true end
_G.UnitIsConnected = function() return true end
_G.UnitIsVisible = function(u) return Idx(u) ~= 3 end -- the stranger is far away
_G.UnitIsUnit = function(a, b) return (a == "raid1" or a == "player") and b == "player" end
_G.CanInspect = function() return true end
_G.CheckInteractDistance = function() return true end
local NOTIFIED = {}
_G.NotifyInspect = function(u) NOTIFIED[#NOTIFIED + 1] = u end
_G.ClearInspectPlayer = function() end
_G.InCombatLockdown = function() return false end
-- gear: wrist with enchant 1883, chest without, back unknown item not loaded
local GEAR = {
  player = { [9] = "item:100:1883:::::::60", [5] = "item:101::::::::60", [15] = "item:102:7665:::::::60" },
  raid2 = { [9] = "item:100:::::::60", [5] = "item:101:2504::::::::60" },
}
_G.GetInventoryItemLink = function(u, slot) local g = GEAR[u == "raid1" and "player" or u]; return g and g[slot] end
_G.GetInventoryItemID = function(u, slot) local l = GetInventoryItemLink(u, slot); return l and tonumber(l:match("item:(%d+)")) end
-- buffs: me flask + food, officer 1 elixir
local BUFFS = { player = { 17626, 1248380 }, raid1 = { 17626, 1248380 }, raid2 = { 2367 } }
C_UnitAuras = C_UnitAuras or {}
C_UnitAuras.GetAuraDataByIndex = function(u, i) local b = BUFFS[u]; return b and b[i] and { spellId = b[i] } end
_G.C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 2 or 0 end,
  GetContainerItemInfo = function(bag, slot) if slot == 1 then return { itemID = 13510, stackCount = 3 } end return { itemID = 2454, stackCount = 5 } end }
local SENT = {}
Prep.Send = function(msg, to) SENT[#SENT + 1] = { msg = msg, to = to } end

check(Prep.EnchantOf("item:100:1883:::") == 1883 and Prep.EnchantOf("item:100::::") == 0, "enchant from link")
local k = Prep.BuffKinds({ 17626, 2367, 1248380 })
check(k.flask and #k.elixirs == 1 and k.food, "buff kinds " .. tostring(k.flask) .. " " .. tostring(k.food))
-- requirements: wrist, chest, back; flask; food
check(Prep.SaveConfig({ slots = { 9, 5, 15 }, flask = true, elixirs = 0, food = true }), "save requirements")
-- nothing known yet: unknown, not missing
local r = Prep.Check(OF)
check(r.ench.unknown == 3 and r.ench.ok == 0 and r.flask == "unknown" and not r.ready and r.problems == 0, "unknown is not missing")
-- start: me read directly, others asked
Prep.Start()
check(SENT[1].msg.t == "Q" and SENT[1].to == nil, "asked the raid")
r = Prep.Check(GM)
check(r.ench.ok == 2 and r.ench.need == 3 and r.flask == "ok" and r.food == "ok", "me: 2 of 3 enchants, flask, food " .. r.ench.ok)
print("me:", r.enchants[1].name, r.enchants[2].state, r.enchants[3].name)
-- officer answers with his addon
Prep.Receive({ t = "A", g = { [9] = "item:100:::::::60", [5] = "item:101:2504::::::::60" }, b = { flask = 0, elixir = 2, potion = 4, food = 1, scroll = 0 } }, "Офицер Второй")
r = Prep.Check(OF)
check(r.from == "self" and r.ench.ok == 1 and r.ench.need == 2 and r.bags.elixir == 2, "officer report (back empty)")
check(r.flask == "missing" and r.food == "missing", "officer has an elixir, no flask, no food")
-- a forged report: not in the group
Prep.Receive({ t = "A", g = { [9] = "item:1:1:::" } }, "Рядовой")
check(Prep.facts["Рядовой"] == nil, "report from outside the group ignored")
Prep.Receive({ t = "A", g = { [99] = "x" } }, "Офицер Второй")
check(Prep.Check(OF).ench.ok == 1, "bad report ignored")
-- after 4 s: the stranger (no addon) goes to the inspect queue, the officer does not
RunTimers()
check(Prep.IsQueued("Чужак") and not Prep.IsQueued(OF), "queue: only who did not answer")
-- inspect window open: paused
_G.InspectFrame = { IsShown = function() return true end }
NOW = NOW + 2; Prep.InspectTick()
check(#NOTIFIED == 0 and Prep.QueueState().paused == "открыто окно осмотра", "paused while Inspect is open")
_G.InspectFrame = nil
NOW = NOW + 2; Prep.InspectTick()
check(NOTIFIED[1] == "raid3", "inspect the stranger")
-- someone else's inspect result is ignored
Prep.OnInspectReady("Player-1-OF")
check(Prep.IsQueued("Чужак"), "other inspect ignored")
-- timeout -> retry
NOW = NOW + 6; Prep.InspectTick()
check(Prep.IsQueued("Чужак") and Prep.facts["Чужак"].inspect.tries == 1, "timeout, queued again")
NOW = NOW + 2; Prep.InspectTick()
GEAR.raid3 = { [9] = "item:100:1883:::::::60", [5] = "item:101:2504::::::::60", [15] = "item:102:7665:::::::60" }
Prep.OnInspectReady("Player-9-XX")
r = Prep.Check("Чужак")
check(r.from == "inspect" and r.ench.ok == 3 and r.flask == "unknown", "stranger inspected: 3/3, buffs unknown (far)")
-- right-click re-inspect of the officer replaces the report
check(Prep.Enqueue(OF, true), "re-inspect")
NOW = NOW + 2; Prep.InspectTick(); Prep.OnInspectReady("Player-1-OF")
check(Prep.Check(OF).from == "inspect", "inspect replaces the report")
-- report lines
local lines = Prep.ReportLines()
for _, l in ipairs(lines) do print("  chat:", l) end
check(#lines == 2, "two players with problems")
-- answering a Q
SENT = {}
Prep.Receive({ t = "Q" }, "Офицер Второй")
check(SENT[1] and SENT[1].msg.t == "A" and SENT[1].to == "Офицер Второй" and SENT[1].msg.b.flask == 3 and SENT[1].msg.b.elixir == 5, "answer Q with gear and bags")
-- UI
ns.OpenMain("raids"); ns.RaidsView.ShowTab("prep")
local v = ns.RaidPrepView
print("summary:", v.summary:GetText()); print("req:", v.req:GetText())
for _, row in ipairs(v.list.rows) do if row:IsShown() and row.item then local c = row.cells
  print("  ", c.name:GetText(), c.ench:GetText(), c.flask:GetText(), c.elixirs:GetText(), c.food:GetText(), c.world:GetText(), c.bags:GetText(), c.from:GetText()) end end
v.reqFrame:Open(); check(v.reqFrame:IsShown(), "requirements open")
print("ERRORS", bad + (ERRORS or 0))
local f = v.reqFrame
f:Open(); f.elix:SetText("3"); f.save:GetScript("OnClick")(f.save)
check(ns.Prep.Config().elixirs == 3, "elixirs typed: 3")
f:Open(); check(f.elix:GetText() == "3", "shown back")
f.elix:SetText("11"); f.save:GetScript("OnClick")(f.save)
check(ns.Prep.Config().elixirs == 3 and f.status:GetText():find("от 0 до 10"), "11 refused")
print("ERRORS3", bad + (ERRORS or 0))
