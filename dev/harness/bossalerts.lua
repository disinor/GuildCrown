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
_G.IsInRaid = function() return true end
_G.GetNumGroupMembers = function() return 10 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local A, G = ns.BossAlerts, ns.BossGuides
ns.Roles.Get = function() return role end
ns.Roster.Get = function() return {} end

local WHO = { tank = true, healer = true, near = true, far = true, rest = true }
local KIND = { "start", "runs", "done", "chan", "ends", "over", "adds", "charm", "emote", "aura" }
local files = 0
for id, list in pairs(ns.BossCalls) do
  check("a boss we know: " .. id, G.NPC[id] ~= nil)
  for n, c in ipairs(list) do
    local kinds = 0 for _, k in ipairs(KIND) do if c[k] then kinds = kinds + 1 end end
    check(("rule %d of %s"):format(n, id), c[1] > 0 and type(c[2]) == "string" and kinds == 1 and (not c.who or WHO[c.who]) and (c.aura or c.gap or c.adds), kinds)
    local f = io.open(("%s../../media/voice/calls/%d_ru_%02d.ogg"):format(H, id, n), "rb")
    check(("recording %d of %s"):format(n, id), f and f:read(4) == "OggS") if f then f:close() end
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
begin(3337); role = "H"; cast(2); step(0.1); check("the wrath is no roots", #rows() == 0); cast(3); step(0.1); check("roots: healers", has(3337, 2))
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

-- a client that hides everything
_G.issecretvalue = function(v) return v ~= nil and v ~= 3491 end
begin(3491); cast(1.5); each("UNIT_SPELLCAST_CHANNEL_START"); step(1); check("all is hidden: silent, no error", #rows() == 0); FireEvent("ENCOUNTER_END", 3491); _G.issecretvalue = nil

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
print("ERRORS", ERRORS)
