-- Tank swaps: who is a tank, the voice for the other one, the window the game fills.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN")
_G.PlaySoundFile = function() return true, 1 end
local T, A = ns.TankWatch, ns.BossAlerts
local me, map, fight, on, id = ns.PlayerName(), 2981, false, {}, 0
local members = {}
local function man(name, unit, role, from) return { name = name, unit = unit, role = role, roleFrom = ns.Tr[from or "игра"] } end
ns.Comp.Members = function() return members end
_G.IsInGroup = function() return #members > 0 end
_G.InCombatLockdown = function() return fight end
_G.GetInstanceInfo = function() return "", "raid", 0, "", 0, 0, false, map end
_G.C_UnitAuras = { AddAuraSound = function(kind, t) id = id + 1 on[id] = t t.kind = kind return id end, RemoveAuraSound = function(h) on[h] = nil end }
_G.C_AddOns = _G.C_AddOns or {}; C_AddOns.IsAddOnLoaded = function() return true end
_G.AnchorUtil = { FlowLayoutAxis = { Horizontal = 0, Vertical = 1 }, FlowDirection = { Left = 0, Right = 1, Up = 2, Down = 3 } }
_G.C_StringUtil = { CreateNumericRuleFormatter = function() return { SetBreakpoints = function(self, r) self.r = r end } end }
local create, noFormat = _G.CreateFrame, false
_G.CreateFrame = function(k, name, parent, template)
  local f = create(k == "AuraContainer" and "Frame" or k, name, parent, template)
  if k == "AuraContainer" then
    f.buttons = {}
    f.SetEnabled = function(self, x) self.on = x end
    f.SetUnit = function(self, u) assert(not fight and type(u) == "string") self.unit = u end
    f.SetFlowLayoutAxis, f.SetFlowLayoutAnchorPoint, f.SetFlowLayoutGrowthDirection = function(_, a) assert(a) end, function(_, a) assert(a) end, function(_, a, b) assert(a and b) end
    f.AddAuraGroup = function(self, _, filter, o)
      self.filter, self.o = filter, o
      for i = 1, 10 do local b = create("Frame", nil, self) self.buttons[i] = b
        b.SetIcon = function(s, x) s.icon = x end b.SetDurationText = function(s, x, y) assert(y) s.left = x end
        b.SetApplicationCount = function(s, x, y) assert(not (noFormat and y.formatter)) s.count, s.rule = x, y.formatter end
        pcall(o.initializeFrame, b) end
    end
  end
  return f
end
-- what the number of stacks looks like by a rule
local function reads(rule, n) local out for _, r in ipairs(rule.r) do if n >= r.threshold then out = r.format end end return out:find("%%d") and out:format(n) or out end
local function sounds(spell, unit) local k = {} for _, t in pairs(on) do if t.spellID == spell and t.unitToken == unit then k[#k + 1] = t.kind end end table.sort(k) return table.concat(k, ",") end
local function enter() FireEvent("GROUP_ROSTER_UPDATE") RunTimers() end

-- who
check("alone: nobody", #T.Tanks() == 0)
members = { man("Другой", "raid1", "T"), man(me, "raid2", "D"), man("Лекарь", "raid3", "H") }; check("not a tank: nothing", #T.Tanks() == 0)
enter(); check("and no voice for others", sounds(1258572, "raid1") == "" and T.Frame() == nil)
members[2].role = "T"; local l = T.Tanks(); check("both, me first", #l == 2 and l[1].unit == "player" and l[2].unit == "raid1")
members[1].roleFrom = ns.Tr["класс"]; ns.Roster.Get = function(n) return { name = n } end; ns.Roles.Get = function(m) return m.name == "Другой" and "D" or "T" end
check("the class alone is not enough", #T.Tanks() == 1)
_G.GetPartyAssignment = function(what, u) return what == "MAINTANK" and u == "raid1" end; check("the main tank of the raid is", #T.Tanks() == 2); _G.GetPartyAssignment = nil
ns.Roles.Get = function() return "T" end; check("and the guild's role", #T.Tanks() == 2); members[1].roleFrom = ns.Tr["игра"]
for i = 4, 8 do members[i] = man("Танк" .. i, "raid" .. i, "T") end; check("not more than fit", #T.Tanks() == 3); for i = 4, 8 do members[i] = nil end

-- the voice
enter(); check("stacking: for the first and for every next", sounds(1258572, "raid1") == "0,1", sounds(1258572, "raid1"))
check("others once", sounds(1290793, "raid1") == "0" and sounds(1270651, "raid1") == "0")
check("not for my own", sounds(1263129, "player") == "" and sounds(1290793, "player") == "0")
check("not of another raid", sounds(1303673, "raid1") == "")
members[1].unit = "raid7"; enter(); check("he moved: the new place only", sounds(1263129, "raid7") == "0" and sounds(1263129, "raid1") == "")
fight = true; members[1].unit = "raid8"; enter(); check("not in a fight", sounds(1263129, "raid7") == "0"); fight = false; FireEvent("PLAYER_REGEN_ENABLED"); check("after it", sounds(1263129, "raid8") == "0")

-- the window
local f, boxes = T.Frame()
check("made before a fight, no errors", f and not f:IsShown() and boxes[0] and boxes[2] and boxes[10] and not GuildCrownDB.tankWatchError, GuildCrownDB.tankWatchError)
local b = boxes[2][2]
check("what enemies put on him", b.unit == "raid8" and boxes[2][1].unit == "player" and b.filter == "HARMFUL" and b.o.candidateFilters.isFromPlayerOrPlayerPet == false and not b.on)
local two, ten = b.buttons[1].rule, boxes[10][1].buttons[1].rule
check("two: the word at once", reads(two, 1) == "" and reads(two, 2):find("2 " .. ns.Tr["СМЕНА"], 1, true) and reads(two, 3):find("3 ", 1, true))
check("ten: a number before it", reads(ten, 1) == "" and reads(ten, 9) == "9" and reads(ten, 10):find(ns.Tr["СМЕНА"], 1, true))
check("no swap by stacks: the game's own number", boxes[0][1].buttons[1].rule == nil and boxes[0][1].buttons[1].count)
fight = true; FireEvent("ENCOUNTER_START", 3344); check("a fight: both rows", f:IsShown() and b:IsShown() and b.on and boxes[2][1].on and not boxes[2][3].on and not boxes[10][1].on and f.rows[2].name:GetText() == "Другой" and not f.rows[3]:IsShown())
FireEvent("ENCOUNTER_END", 3344); check("over", not f:IsShown() and not b.on)
FireEvent("ENCOUNTER_START", 3491); check("by ten there", boxes[10][1].on and not b.on and f.title:GetText():find("10")); FireEvent("ENCOUNTER_END", 3491)
FireEvent("ENCOUNTER_START", 3337); check("elsewhere: only shown", boxes[0][2].on); FireEvent("ENCOUNTER_END", 3337)
FireEvent("ENCOUNTER_START", 5); check("not in an unknown fight", not f:IsShown()); fight = false
A.SetOn(false); FireEvent("ENCOUNTER_START", 3344); check("the switch", not f:IsShown() and next(on) == nil)
A.SetOn(true); check("the sample, to drag", f:IsShown() and f.sample:IsShown())
FireEvent("ENCOUNTER_START", 3344); check("a fight takes its place", f:IsShown() and not f.sample:IsShown() and b.on and f.rows[2].name:GetText() == "Другой"); FireEvent("ENCOUNTER_END", 3344); check("and away", not f:IsShown())
members = { man(me, "raid2", "T") }; enter(); FireEvent("ENCOUNTER_START", 3344); check("the only tank: nothing", not f:IsShown() and sounds(1258572, "raid8") == ""); FireEvent("ENCOUNTER_END", 3344)
for i in pairs(T.SWAP) do check("a boss we know " .. i, ns.BossCalls[i] and ns.BossGuides.NPC[i]) end
print("ERRORS", ERRORS)
