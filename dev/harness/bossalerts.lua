-- Warnings during a boss fight: only by events. The rules are sane, every spell is told by its own
-- signs and not by others, nothing comes by the clock, pools are left to the game's own sounds.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local now, class, played, beeps, role, U = 100, "PALADIN", {}, 0, "D", {}
_G.GetTime = function() return now end
_G.strjoin = _G.strjoin or function(s, ...) return table.concat({ ... }, s) end
_G.UnitClass = function() return class, class end
_G.PlaySoundFile = function(p) played[#played + 1] = p return true, 1 end
_G.PlaySound = function() beeps = beeps + 1 end
_G.UnitLevel = function(u) return U[u] and U[u].level or 60 end
_G.UnitCanAttack = function(_, u) return U[u] ~= nil and not U[u].friend end
_G.UnitExists = function(u) local b = U[u:gsub("target$", "")] return b ~= nil and b.has ~= false end
_G.UnitPowerType = function(u) return U[u] and U[u].power or 0 end
_G.UnitAffectingCombat = function(u) return U[u] and U[u].fights or false end
_G.UnitIsUnit = function() return true end
_G.UnitClassification = function() return "elite" end
_G.IsInRaid = function() return true end
_G.GetNumGroupMembers = function() return 10 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local A, G = ns.BossAlerts, ns.BossGuides
ns.Roles.Get = function() return role end
ns.Roster.Get = function() return {} end

local WHO = { tank = true, healer = true, near = true, far = true, rest = true }
local KIND = { "start", "runs", "done", "chan", "ends", "over", "adds", "charm", "emote", "aura", "cotank" }
local files = 0
for id, list in pairs(ns.BossCalls) do
  check("a boss we know: " .. id, G.NPC[id] ~= nil)
  for n, c in ipairs(list) do
    local kinds = 0 for _, k in ipairs(KIND) do if c[k] then kinds = kinds + 1 end end
    check(("rule %d of %s"):format(n, id), c[1] > 0 and type(c[2]) == "string" and (kinds == 1 or c.at and kinds == 0 or kinds == 2 and c.aura and c.mute) and (not c.at or c.every > c.gap) and (not c.who or WHO[c.who]) and (c.aura or c.cotank or c.gap or c.adds), kinds)
    local f = io.open(("%s../../media/voice/calls/%d_ru_%02d.ogg"):format(H, id, n), "rb")
    check(("recording %d of %s"):format(n, id), c.mute and not c.aura or f and f:read(4) == "OggS") if f then f:close() end
  end
end

local function step(s) local till = now + s while now < till - 0.001 do now = math.min(till, now + 0.05) A.Tick() end end
local function rows() local t = {} for _, r in ipairs(A.Frame().rows) do if r:IsShown() then t[#t + 1] = r.text:GetText() end end return t end
local function has(id, n) for _, x in ipairs(rows()) do if x == ns.BossCalls[id][n][2] then return true end end return false end
local function begin(id, units) FireEvent("ENCOUNTER_END", 1) U = units or { nameplate1 = { level = -1 }, target = { level = -1 } } now = now + 100 played, beeps = {}, 0 FireEvent("ENCOUNTER_START", id) end
local function each(e) for u in pairs(U) do FireEvent(e, u) end end
local function one(u, long) FireEvent("UNIT_SPELLCAST_START", u) step(long) FireEvent("UNIT_SPELLCAST_SUCCEEDED", u) FireEvent("UNIT_SPELLCAST_STOP", u) end
local function cast(long) each("UNIT_SPELLCAST_START") step(long) each("UNIT_SPELLCAST_SUCCEEDED") each("UNIT_SPELLCAST_STOP") end
local function said() return #played + beeps end

-- "ON YOU" in red: the game's container
local kind, box, lines = "raid", nil, {}
local oldFrame, oldInfo, oldLock = _G.CreateFrame, _G.GetInstanceInfo, _G.InCombatLockdown
_G.GetInstanceInfo = function() return "", kind, 0, "", 0, 0, false, 0 end
_G.InCombatLockdown = function() return false end
_G.C_AddOns = _G.C_AddOns or {}; C_AddOns.IsAddOnLoaded = function() return true end
_G.AnchorUtil = { FlowLayoutAxis = { Horizontal = 0, Vertical = 1 }, FlowDirection = { Left = 0, Right = 1, Up = 2, Down = 3 } }
_G.C_UnitAuras = { AddAuraSound = function() return 1 end }
_G.CreateFrame = function(k, name, parent, template)
  local f = oldFrame(k == "AuraContainer" and "Frame" or k, name, parent, template)
  if k == "AuraContainer" then
    assert(template == "CustomAuraContainerTemplate")
    box = f
    f.SetEnabled = function(self, on) assert(type(on) == "boolean") self.on = on end
    f.SetUnit = function(self, u) self.unit = u end
    f.SetFlowLayoutAxis, f.SetFlowLayoutAnchorPoint, f.SetFlowLayoutGrowthDirection = function(_, a) assert(a) end, function(_, a) assert(a) end, function(_, a, b) assert(a and b) end
    f.AddAuraGroup = function(self, key, filter, o)
      self.filter, self.o = filter, o
      for i = 1, 10 do local b = oldFrame("Frame", nil, self) b.SetSpellName = function(_, fs) lines[i] = fs end pcall(o.initializeFrame, b) end
    end
  end
  return f
end
_G.DBM = {}; FireEvent("PLAYER_ENTERING_WORLD"); begin(3337); check("with DBM: no red line", not box); FireEvent("ENCOUNTER_END", 3337)
A.Sample(); check("and none in the sample", A.Frame():IsShown() and not A.Frame().sample:IsShown()); A.Stop(); _G.DBM = nil
FireEvent("PLAYER_ENTERING_WORLD")
check("made at the entrance of a raid", box and #lines == 10 and not GuildCrownDB.alertsRedError, GuildCrownDB.alertsRedError)
check("what enemies put on me, off until a fight", box and box.unit == "player" and box.filter == "HARMFUL" and box.o.candidateFilters.isFromPlayerOrPlayerPet == false and not box.o.candidateFilters.includeSpellIDs and box.on == false and not box:IsShown())
begin(3337); check("on in a boss fight", box.on and box:IsShown()); FireEvent("ENCOUNTER_END", 3337); check("off after it", not box.on and not box:IsShown())
begin(3338); check("a boss without calls too", box.on); A.SetOn(false); check("the switch turns it off", not box.on); begin(3338); check("and it stays off", not box.on); A.SetOn(true)
check("the sample shows it", A.Frame().sample:IsShown()); step(12); FireEvent("ENCOUNTER_END", 1); begin(999999); check("not in an unknown fight", not box.on)
begin(3337); check("no sample in a fight", not A.Frame().sample:IsShown()); FireEvent("ENCOUNTER_END", 3337)
_G.CreateFrame, _G.GetInstanceInfo, _G.InCombatLockdown, _G.C_UnitAuras = oldFrame, oldInfo, oldLock, nil

begin(999999); check("an unknown fight: nothing", not A.Frame() or not A.Frame():IsShown())
begin(3491); step(120); check("nothing by the clock", #rows() == 0 and said() == 0)
cast(1.0); step(1); check("the short blow: silent", #rows() == 0)
cast(1.5); check("the snowball, before it flies", has(3491, 1) and #rows() == 1)
check("said once for two units", said() == 1 and (ns.LOCALE == "en" or played[1]:find("calls\\3491_ru_01.ogg", 1, true)), played[1])
step(5); check("gone", #rows() == 0)
each("UNIT_SPELLCAST_CHANNEL_START"); step(0.1); check("the pull", has(3491, 2))
step(5); each("UNIT_SPELLCAST_CHANNEL_START"); step(0.1); check("started anew in the middle: not again", #rows() == 0)
step(4.8); each("UNIT_SPELLCAST_CHANNEL_STOP"); step(0.1); check("its end: the leap", has(3491, 3))
begin(3491); FireEvent("UNIT_SPELLCAST_START", "nameplate1"); step(0.5); FireEvent("UNIT_SPELLCAST_STOP", "nameplate1"); step(3); check("a broken cast: silent", #rows() == 0)
U.nameplate2 = { level = 60 }; one("nameplate2", 1.5); U.raid1 = { level = -1 }; one("raid1", 1.5); check("not a boss, not a watched unit: silent", #rows() == 0)
FireEvent("UNIT_SPELLCAST_START", "target"); FireEvent("PLAYER_TARGET_CHANGED"); step(2); check("the target was changed: silent", #rows() == 0)

begin(3343); cast(0.5); step(0.1); check("the barb: she keeps her target", #rows() == 0)
U.nameplate1.has, U.target.has = false, false; cast(0.5); step(0.1); check("the cone: she lost it", has(3343, 1))
step(6); cast(1.0); step(0.3); check("the arrow: silent", #rows() == 0); cast(3); check("the wind", has(3343, 2) or said() == 2)
begin(3337); role = "H"; cast(2); step(0.1); check("the wrath is no roots", has(3337, 4) and #rows() == 1); step(7); cast(3); step(0.1); check("roots: healers", has(3337, 2))
role = "D"; begin(3337); cast(3); step(0.1); check("roots: not for a fighter", #rows() == 0)
begin(3490); cast(3); check("darkness first", has(3490, 2) and not has(3490, 1)); step(5); cast(3); check("then knives", has(3490, 1) and not has(3490, 2))
begin(3341); cast(2); step(0.1); check("the shield is no pull", #rows() == 0); U.nameplate1.has, U.target.has = false, false; cast(2); step(0.1); check("the pull of the priestess", has(3341, 3))
begin(3339, { nameplate1 = { level = -1, power = 0 }, nameplate2 = { level = -1, power = 1, has = false } }); one("nameplate1", 2); check("not his boulder", #rows() == 0); one("nameplate2", 2); check("the boulder", has(3339, 1))
begin(3487); each("UNIT_SPELLCAST_CHANNEL_START"); step(5); each("UNIT_SPELLCAST_CHANNEL_STOP"); step(1); each("UNIT_SPELLCAST_CHANNEL_START"); step(3); check("a pause of a second is no advance", not has(3487, 3))
each("UNIT_SPELLCAST_CHANNEL_STOP"); step(1.6); check("the advance", has(3487, 3))
begin(3486, {}); U.nameplate5 = { level = 60 }; FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate5"); step(0.1); check("one new enemy: silent", #rows() == 0)
U.nameplate6 = { level = 60 }; FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate6"); step(0.1); check("two at once: totems", has(3486, 1))
begin(3485, { raid2 = {} }); FireEvent("UNIT_FACTION", "raid2"); step(0.3); check("charm", has(3485, 3))
begin(3485, {}); for i = 1, 10 do U["raid" .. i] = {} end; FireEvent("UNIT_FACTION", "raid2"); step(0.3); check("charmed yourself: no call", #rows() == 0)
begin(3489); role = "T"; one("nameplate1", 2); check("the heavy hit: tank", has(3489, 3)); step(9); FireEvent("UNIT_SPELLCAST_CHANNEL_START", "nameplate1"); step(4); one("nameplate1", 4); check("the web of the one who channelled", not has(3489, 3) and said() >= 3); role = "D"
begin(1084, { nameplate3 = { level = 61 } }); FireEvent("CHAT_MSG_MONSTER_EMOTE"); step(0.1); check("the deep breath", has(1084, 1)); step(5)
one("nameplate3", 2); check("the burning weapon: silent", #rows() == 0); one("nameplate3", 5); check("the guard's explosion", said() == 2)
class = "MAGE"; begin(1084, { nameplate3 = { level = 61 } }); one("nameplate3", 5); check("not for a mage", said() == 0); class = "PALADIN"
FireEvent("ENCOUNTER_END", 1084); check("the end: silence", not A.Frame():IsShown()); check("the fight is noted", #GuildCrownDB.alertsLog[1084] > 0 and not GuildCrownDB.alertsLog[1084].err, GuildCrownDB.alertsLog[1084].err)
for id, l in pairs(GuildCrownDB.alertsLog) do check("no hidden failure " .. id, not l.err, l.err) end

-- the marks of the wrath: who got them
local harm, nextID, polls = {}, 0, 0
local function debuff(...) for _, u in ipairs({ ... }) do harm[u] = harm[u] or {} nextID = nextID + 1 table.insert(harm[u], nextID) end end
local function raidUp() harm = {} for i = 1, 10 do debuff("raid" .. i) end debuff("player") end -- everyone has something already
local oldName, oldClass, oldGiven = _G.UnitName, _G.UnitClass, A.Given
_G.UnitName = function(u) local n = tostring(u):match("^raid(%d+)$") if n then return "Игрок" .. n end return oldName(u) end
_G.C_UnitAuras = { GetUnitAuraInstanceIDs = function(u, f) polls = polls + 1 assert(f == "HARMFUL") return { table.unpack(harm[u] or {}) } end }
local function names() return A.Frame().rows[1].names:GetText() or "" end
local function wrath(...) each("UNIT_SPELLCAST_START") step(2) each("UNIT_SPELLCAST_SUCCEEDED") each("UNIT_SPELLCAST_STOP") debuff(...) step(0.1) end
raidUp(); begin(3337); each("UNIT_SPELLCAST_START"); debuff("raid9"); step(1); check("no looking early in a cast", polls == 0); each("UNIT_SPELLCAST_STOP")
wrath("raid2", "raid5", "raid7"); check("the row names the three", has(3337, 4) and names():find("Игрок2|r, ", 1, true) and names():find("Игрок5", 1, true) and names():find("Игрок7", 1, true) and not names():find("Игрок9", 1, true), names())
check("not me: no red", not A.Frame().rows[1].me:IsShown()); step(0.5); check("the voice for all", said() == 1 and (ns.LOCALE == "en" or played[1]:find("3337_ru_04", 1, true)), played[1])
step(4.5); check("stands until it explodes", has(3337, 4)); step(1.5); check("and goes", #rows() == 0); local p = polls; step(5); check("no looking between casts", polls == p)
raidUp(); begin(3337); wrath("raid2"); debuff("raid3"); step(0.05); debuff("raid4"); step(0.1); check("landed in three frames", names():find("Игрок2") and names():find("Игрок3") and names():find("Игрок4"), names())
raidUp(); begin(3337); wrath("raid2", "raid5", "raid7"); debuff("raid8"); step(0.2); check("a debuff of our own after it is left out", names():find("Игрок7") and not names():find("Игрок8"), names())
raidUp(); begin(3337); wrath("raid1", "raid2", "raid3", "raid4", "raid5", "raid6"); check("more than three: no guess", names() == "" and has(3337, 4), names())
raidUp(); begin(3337); A.Given = function() return 0 end; wrath("raid1", "raid2", "player"); local r = A.Frame().rows[1]
check("me: no red window", not r.me:IsShown()); step(0.5); check("the game gives no sound: we say it", ns.LOCALE == "en" or #played == 1 and played[1]:find("3337_ru_03", 1, true), played[1])
raidUp(); begin(3337); A.Given = function() return 3 end; wrath("raid1", "raid2", "player"); step(0.5); check("the game says it: only a signal from us", #played == 0 and beeps == 1); A.Given = oldGiven
step(7); each("UNIT_SPELLCAST_START"); step(3); each("UNIT_SPELLCAST_SUCCEEDED"); each("UNIT_SPELLCAST_STOP"); debuff("raid1"); step(0.3); check("roots name nobody", not has(3337, 4))
begin(3491); cast(1.5); step(0.1); check("the next row is an ordinary one", has(3491, 1) and names() == "")
A.LEADER_TELLS = true -- as in a release
-- the marked, to the whole raid: icons and the chat, only when switched on
local put, chat, forbid, saved = {}, {}, nil, { C_ChatInfo, _G.IsInRaid, _G.IsInGroup, _G.UnitIsGroupLeader }
_G.C_ChatInfo = { SendChatMessage = function(t, c) if forbid then FireEvent("ADDON_ACTION_BLOCKED", "GuildCrown", "SendChatMessage()") else chat[#chat + 1] = c .. " " .. t end end }
_G.SetRaidTarget = function(u, i) if forbid then FireEvent("ADDON_ACTION_FORBIDDEN", "GuildCrown", "SetRaidTarget()") else put[u] = i end end
_G.IsInGroup = function() return true end
_G.UnitIsGroupLeader = function() return true end
raidUp(); begin(3337); wrath("raid2", "raid5", "raid7"); step(0.5); check("switched off: nobody told", #chat == 0 and next(put) == nil)
A.SetTellsRaid(true); raidUp(); begin(3337); wrath("raid2", "raid5", "raid7"); step(0.5)
check("three icons", put.raid2 == 3 and put.raid5 == 7 and put.raid7 == 1)
check("one line in the raid chat with names", #chat == 1 and chat[1]:find("^RAID ") and chat[1]:find("{rt3} Игрок2, {rt7} Игрок5, {rt1} Игрок7", 1, true), chat[1])
step(7); check("the icons go", put.raid2 == 0 and put.raid7 == 0 and #chat == 1)
_G.UnitIsGroupLeader = function() return false end; put = {}; raidUp(); begin(3337); wrath("raid3"); step(3); check("neither leader nor assistant: nothing", next(put) == nil and #chat == 1, #chat)
-- the ravens: seen by the cast; who writes is settled by turns
local same, helpers, now0, who = _G.UnitIsUnit, {}, _G.IsInRaid, 5
_G.IsInRaid = function() return true end
_G.UnitIsGroupAssistant = function(u) if u == "player" then u = "raid" .. who end return helpers[u] == true end
_G.UnitIsUnit = function(a, b) return a == "raid" .. who and b == "player" end
local RAVEN = ns.BossCalls[3342][3][2]
local function ravens(u) begin(3342, u or { target = { level = 62, power = 1 } }) FireEvent("UNIT_SPELLCAST_START", "target") step(1.3) end
ravens({ target = { level = 62, power = 0 } }); check("one with mana is no raven", not has(3342, 3))
ravens({ target = { level = -1, power = 0 } }); check("a huntress is no raven", not has(3342, 3))
ravens(); check("a raven in the target", has(3342, 3) and #chat == 1); step(3); check("a plain member writes nothing", #chat == 1)
-- tank swaps: written by a leader who is no tank himself, by the cast alone
local lead, aimed, lines = _G.UnitIsGroupLeader, nil, #chat
_G.UnitIsGroupLeader = function(u) return u == "player" end
_G.UnitSpellTargetName = function() return aimed end
local function tells(id, n, go) local was = #chat begin(id) go() step(0.5) local text = "RAID " .. ns.BossCalls[id][n][2] local k = 0 for i = was + 1, #chat do if chat[i] == text then k = k + 1 end end return k, #chat - was, has(id, n) end
local function swap(label, id, n, yes, no)
  local k, all, row = tells(id, n, yes) check(label .. ": in the chat once, not on his screen", k == 1 and not row, k .. " of " .. all)
  for i, f in ipairs(no) do check(label .. ": not by another cast " .. i, tells(id, n, f) == 0) end
end
local function len(s) return function() cast(s) end end
swap("Nythus", 3348, 3, len(3), { len(2), len(5) })
swap("Amethrax", 3484, 4, len(1), { len(1.9), len(3) })
swap("Dellynar", 3487, 7, len(3.5), { len(5) })
swap("Sylvestris", 3340, 1, len(4), { len(2) })
swap("Sonya", 3490, 5, function() cast(0.5) step(0.4) cast(0.5) end, { len(0.5), function() cast(0.5) step(3) cast(0.5) end, len(3) })
aimed = "x"; swap("Anara", 3341, 8, len(1.5), { len(2.5), function() aimed = nil cast(1.5) end }); aimed = nil
role = "T"; begin(3348); cast(3); step(1); check("a tank: the row without our voice", has(3348, 3) and said() == 0, said()); role = "D"
while #chat > lines do chat[#chat] = nil end; FireEvent("ENCOUNTER_END", 3348); _G.UnitIsGroupLeader, _G.UnitSpellTargetName = lead, nil
-- by time, when nobody sees them
local function shows(n) local seen = 0 for _, x in ipairs(rows()) do if x == ns.BossCalls[3342][n][2] then seen = seen + 1 end end return seen end
begin(3342, {}); step(35.5); check("not before the time", #rows() == 0); step(0.6); check("the ravens by time", shows(3) == 1 and said() == 1)
step(26); check("the bear by time", shows(4) == 1 and shows(3) == 0); step(3.8); check("the ravens again", shows(3) == 1); step(29.9); check("and again", shows(3) == 1 and said() == 4, said())
begin(3342, { target = { level = 62, power = 1 } }); step(34); FireEvent("UNIT_SPELLCAST_START", "target"); step(1.3); check("seen before the time", shows(3) == 1); step(2); check("not twice", shows(3) == 1 and said() == 1, said())
begin(3337); step(70); check("no times in other fights", #rows() == 0)
helpers = { raid2 = true, raid5 = true }
ravens(); step(0.8); check("the second assistant waits", #chat == 1); step(1.2); check("nobody wrote: he does", #chat == 2 and chat[2] == "RAID " .. RAVEN, chat[2])
ravens(); FireEvent("CHAT_MSG_RAID", RAVEN); step(3); check("written by another: silent", #chat == 2)
ravens(); FireEvent("CHAT_MSG_RAID", "ку"); step(3); check("other talk does not count", #chat == 3)
_G.issecretvalue = function(v) return v == "тайна" end
ravens(); FireEvent("CHAT_MSG_RAID_LEADER", "тайна"); step(3); check("a hidden line counts", #chat == 3); _G.issecretvalue = nil
begin(3342, { target = { level = 62, power = 1 } }); FireEvent("CHAT_MSG_RAID", RAVEN); FireEvent("UNIT_SPELLCAST_START", "target"); step(4); check("written before he saw it himself", #chat == 3)
helpers = { raid1 = true, raid2 = true, raid3 = true, raid4 = true, raid5 = true }; ravens(); step(3); check("the fifth never", #chat == 3)
helpers = {}; _G.UnitIsGroupLeader = function(u) return u == "player" end; ravens(); step(0.4); check("the leader at once", #chat == 4)
A.LEADER_TELLS = false; local was = #chat; ravens(); step(3); check("while tried out: not the leader", #chat == was)
_G.UnitIsGroupLeader = function(u) return u == "raid1" end; helpers = { raid5 = true }; ravens(); step(0.4); check("but the assistant, at once", #chat == was + 1)
helpers = { raid2 = true, raid5 = true }; ravens(); step(0.4); check("the second one waits", #chat == was + 1); step(1); check("and writes when nobody did", #chat == was + 2); A.LEADER_TELLS = true
_G.UnitIsUnit, _G.IsInRaid, _G.UnitIsGroupAssistant = same, now0, function() return false end
for i = #chat, 2, -1 do chat[i] = nil end chat[2] = "x"
_G.UnitIsGroupLeader = function() return true end; forbid = true; raidUp(); begin(3337); wrath("raid2", "raid5"); step(0.5); FireEvent("ENCOUNTER_END", 3337)
check("refused: remembered and noted", GuildCrownDB.marksRefused.icons and GuildCrownDB.marksRefused.chat and table.concat(GuildCrownDB.alertsLog[3337], "\n"):find("raid chat refused") and #chat == 2)
forbid = false; raidUp(); begin(3337); wrath("raid2"); step(0.5); check("not tried again", #chat == 2)
A.SetTellsRaid(true); raidUp(); begin(3337); wrath("raid2"); step(0.5); check("switched on anew: tried", #chat == 3)
A.SetTellsRaid(false); _G.C_ChatInfo, _G.IsInRaid, _G.IsInGroup, _G.UnitIsGroupLeader = saved[1], saved[2], saved[3], saved[4]
C_UnitAuras.GetUnitAuraInstanceIDs = function() error("secret") end; begin(3337); wrath("raid1"); step(0.5); check("the client refuses: the call without names", has(3337, 4) and names() == "" and said() == 1); FireEvent("ENCOUNTER_END", 3337)
check("no failure, the refusal is noted", not GuildCrownDB.alertsLog[3337].err and table.concat(GuildCrownDB.alertsLog[3337], "\n"):find("marks blind"), GuildCrownDB.alertsLog[3337].err)
_G.UnitName, _G.C_UnitAuras = oldName, nil

-- a client that hides everything
_G.issecretvalue = function(v) return v ~= nil and v ~= 3491 end
begin(3491); cast(1.5); each("UNIT_SPELLCAST_CHANNEL_START"); step(1); check("all is hidden: silent, no error", #rows() == 0); FireEvent("ENCOUNTER_END", 3491); _G.issecretvalue = nil

-- the storm of the Council: seen while it is cast, said by the game to the one inside
begin(3347, { nameplate1 = { level = -1, power = 0 }, nameplate2 = { level = -1, power = 1 } })
one("nameplate1", 3); check("Starsong's strike is no storm", #rows() == 0); one("nameplate2", 1.5); check("nor a short cast", #rows() == 0)
one("nameplate2", 3); check("the storm: a row, no voice of ours", has(3347, 1) and said() == 0); step(4); check("it stays", has(3347, 1)); step(3); check("and goes", #rows() == 0); FireEvent("ENCOUNTER_END", 3347)

-- the game's own sounds
local on, map, locked, id = {}, 3052, false, 0
_G.C_UnitAuras = { AddAuraSound = function(kind, t) id = id + 1 on[id] = t t.kind = kind return id end, RemoveAuraSound = function(h) on[h] = nil end }
_G.GetInstanceInfo = function() return "", "raid", 0, "", 0, 0, false, map end
_G.InCombatLockdown = function() return locked end
_G.C_ChatInfo = _G.C_ChatInfo or {}; C_ChatInfo.InChatMessagingLockdown = function() return locked end
local function count() local n = 0 for _ in pairs(on) do n = n + 1 end return n end
local function find(spell) for _, t in pairs(on) do if t.spellID == spell then return t end end end
locked = true; FireEvent("PLAYER_ENTERING_WORLD"); check("in a fight: not given", count() == 0)
locked = false; FireEvent("PLAYER_REGEN_ENABLED"); local all = count()
check("after it: the pools of this raid", all > 5 and find(1311628) and find(1292407) and not find(1263738), all)
check("with our voice", find(1311628).unitToken == "player" and (ns.LOCALE == "en" and find(1311628).soundFileID or find(1311628).soundFileName:find("3491_ru_04", 1, true)))
FireEvent("PLAYER_REGEN_ENABLED"); check("not given twice", count() == all)
map = 2981; FireEvent("ZONE_CHANGED_NEW_AREA"); check("another raid: other pools", find(1263738) and not find(1311628) and not find(1258572) and find(1315237))
role = "T"; FireEvent("PLAYER_REGEN_ENABLED"); check("a tank: his stacks", find(1258572) and find(1258572).kind == 1 and not find(1315237)); role = "D"
GuildCrownDB.bossVoiceOff = true; A.Auras(); check("voice off: none", count() == 0); GuildCrownDB.bossVoiceOff = nil; A.Auras(); check("and back", count() > 5)
map = 0; FireEvent("ZONE_CHANGED_NEW_AREA"); check("out of the raid: none", count() == 0)

-- the switches
GuildCrownDB.bossVoiceOff = true; begin(3491); cast(1.5); check("voice off: a row only", said() == 0 and has(3491, 1)); GuildCrownDB.bossVoiceOff = nil; FireEvent("ENCOUNTER_END", 3491)
A.SetOn(false); begin(3491); cast(1.5); check("off: nothing", not A.Frame():IsShown() and GuildCrownDB.noBossAlerts)
A.SetOn(true); check("on: a sample", A.Frame():IsShown()); step(1); check("with a line", #rows() == 1); step(12); check("it goes away", not A.Frame():IsShown())
begin(3491); A.Sample(); step(1); check("a sample never covers a fight", #rows() == 0); FireEvent("ENCOUNTER_END", 3491)
-- moving the window: stays until "Готово", silent, never in a fight
do
  local before, f = said(), A.Frame()
  check("move", A.Move() and f:IsShown() and f.move:IsShown()); step(30)
  check("stays, all rows, no voice", f:IsShown() and #rows() == 3 and said() == before, #rows())
  f.GetCenter = function() return 700, 500 end
  local px, py = UIParent:GetCenter()
  f.head:GetScript("OnDragStart")(f.head); f.head:GetScript("OnDragStop")(f.head); check("the place is kept", px == nil or GuildCrownDB.alertsAt and GuildCrownDB.alertsAt[1] == math.floor(700 - px + 0.5))
  GuildCrownDB.alertsAt = { 5, 5 }
  f.move.reset:GetScript("OnClick")(f.move.reset); check("back to its place", GuildCrownDB.alertsAt == nil)
  f.move.done:GetScript("OnClick")(f.move.done); check("done", not f:IsShown() and not f.move:IsShown() and not A.Moving())
  -- in a boss fight: the bar on top drags and closes, clicks go through the rest
  local mouse, moving, guarded, lock = {}, 0, false, _G.InCombatLockdown
  _G.InCombatLockdown = function() return true end
  f.EnableMouse = function(_, on) mouse[#mouse + 1] = on end
  f.StartMoving = function() moving = moving + 1 end
  f.IsProtected = function() return guarded end
  local head = f.head
  local function drag() head:GetScript("OnDragStart")(head) local was = f.held head:GetScript("OnDragStop")(head) return was end
  begin(3491); check("the bar is there", head:IsShown() and #mouse == 0)
  check("dragged in a fight", drag() and moving == 1 and not f.held)
  guarded = true; check("guarded by the game: not touched", not drag() and moving == 1); guarded = false
  cast(1.5); check("a row", #rows() == 1)
  head.close:GetScript("OnClick")(head.close); step(0.1); check("closed", #rows() == 0 and not head:IsShown())
  local n = said(); step(30); cast(1.5); check("the voice stays", said() == n + 1 and #rows() == 0, said() - n)
  FireEvent("ENCOUNTER_END", 3491); begin(3491); cast(1.5); check("back in the next fight", head:IsShown() and #rows() == 1); FireEvent("ENCOUNTER_END", 3491)
  check("on trash the move mode works", A.Move() and f.move:IsShown())
  head.close:GetScript("OnClick")(head.close); check("the cross ends it", not f:IsShown() and not A.Moving())
  _G.InCombatLockdown = lock
  A.Move(); begin(3491); check("a boss too", f:IsShown() and not f.move:IsShown() and not A.Moving()); check("not in a fight", not A.Move()); FireEvent("ENCOUNTER_END", 3491)
end
print("ERRORS", ERRORS)
