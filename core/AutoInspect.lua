-- GuildCrown auto-inspect: quietly inspects guild members nearby who have no
-- fresh gear score, so players without the addon get one too. The answer is
-- read by the INSPECT_READY handler in core/GearScore.lua.
--
-- The game inspects only through a unit: target, mouse-over, focus, group and
-- visible nameplates. One request at a time, never in combat, and it gives way
-- to the inspect window, the raid preparation queue and other addons.

local _, ns = ...

local A = {}
ns.AutoInspect = A

A.SCAN = 2          -- seconds between looks around
A.GAP = 3           -- seconds after any inspect request, ours or not
A.RETRY = 60        -- the same player after a request without a result

local lastRequest = -math.huge -- GetTime of the last NotifyInspect by anyone
local asked = {}               -- [name] = time of our last request
local byGuid = {}              -- [guid] = roster member

-- The value of a game call; nil when it fails or the client hides it.
local function Plain(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end

function A.IsOn()
    return not (GuildCrownDB and GuildCrownDB.noAutoInspect)
end

function A.SetOn(on)
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.noAutoInspect = not on or nil
end

local function Busy()
    if not A.IsOn() or not ns.Roster.loaded or not NotifyInspect then return true end
    if InCombatLockdown and InCombatLockdown() then return true end
    if InspectFrame and InspectFrame:IsShown() then return true end
    if GetTime() - lastRequest < A.GAP then return true end
    local q = ns.Prep.QueueState()
    return q.queued > 0 or q.pending ~= nil
end

-- Does this member need an inspect now?
function A.Needs(name)
    local now = ns.Now()
    if asked[name] and now - asked[name] < A.RETRY then return false end
    if ns.GS.IsOwn(name) then return false end
    local s = ns.GS.Seen(name) -- ours or shared by someone else
    return not s or s.partial or now - s.t >= ns.GS.FRESH
end

-- Inspects the unit when it is a guild member in range who needs it.
local function Request(unit)
    local guid = Plain(UnitGUID, unit)
    local m = guid and byGuid[guid]
    if not m or guid == Plain(UnitGUID, "player") or not A.Needs(m.name) then return false end
    if not Plain(CanInspect, unit) then return false end
    if CheckInteractDistance and not Plain(CheckInteractDistance, unit, 1) then return false end
    asked[m.name] = ns.Now()
    lastRequest = GetTime()
    NotifyInspect(unit)
    return true
end

function A.Try(unit)
    return not Busy() and Request(unit)
end

-- Inspects any player in range, guild member or not (specs for a roll).
function A.Look(unit)
    local guid = Plain(UnitGUID, unit)
    if not guid or Busy() then return false end
    if asked[guid] and ns.Now() - asked[guid] < A.RETRY then return false end
    if not Plain(CanInspect, unit) then return false end
    if CheckInteractDistance and not Plain(CheckInteractDistance, unit, 1) then return false end
    asked[guid] = ns.Now()
    lastRequest = GetTime()
    NotifyInspect(unit)
    return true
end

function A.Scan()
    if Busy() then return end
    for _, unit in ipairs(ns.GS.UNITS) do
        if Request(unit) then return end
    end
end

ns.Listen("ROSTER", function()
    byGuid = {}
    for _, m in ipairs(ns.Roster.list) do
        if m.guid then byGuid[m.guid] = m end
    end
end)

-- A second request cancels the first one: note those of other addons.
if NotifyInspect and hooksecurefunc then
    hooksecurefunc("NotifyInspect", function() lastRequest = GetTime() end)
end

ns.On("UPDATE_MOUSEOVER_UNIT", function() A.Try("mouseover") end)
ns.On("PLAYER_TARGET_CHANGED", function() A.Try("target") end)
C_Timer.NewTicker(A.SCAN, function() A.Scan() end)
