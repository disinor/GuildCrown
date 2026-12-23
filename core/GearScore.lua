-- GuildCrown gear score (GS): the GearScoreLite formula used by Classic
-- GearScore addons, so the numbers match what players see there.
--
-- Where the scores come from:
--   * every copy of GuildCrown scores its own character and shares it through
--     the "gs" sync collection (one record per character, keyed by name);
--   * players without the addon are scored when they are inspected (by
--     core/AutoInspect.lua, by hand or by another addon); those are shared
--     through "gsi" (id = the inspected player, data { s, i, t = when }).

local _, ns = ...
local Tr = ns.Tr

local GS = {}
ns.GS = GS

GS.COLL = "gs"
GS.INSPECTED = "gsi"
GS.FRESH = 3 * 3600            -- an inspected score this old is taken again
local SHARE_GAP = 60           -- at most one new score of the same player a minute
local PUBLISH_DELAY = 5        -- seconds after a gear change
local PUBLISH_MIN_GAP = 60     -- at most one broadcast a minute
local LOOK_AGAIN = 60          -- some items were not loaded: count again
local RESEND = 75              -- after login the score goes out twice
local floor = math.floor

---------------------------------------------------------------------------
-- Formula
---------------------------------------------------------------------------

local SLOT_MOD = {
    INVTYPE_RELIC = 0.3164, INVTYPE_TRINKET = 0.5625, INVTYPE_2HWEAPON = 2.0,
    INVTYPE_WEAPONMAINHAND = 1.0, INVTYPE_WEAPONOFFHAND = 1.0, INVTYPE_RANGED = 0.3164,
    INVTYPE_THROWN = 0.3164, INVTYPE_RANGEDRIGHT = 0.3164, INVTYPE_SHIELD = 1.0,
    INVTYPE_WEAPON = 1.0, INVTYPE_HOLDABLE = 1.0, INVTYPE_HEAD = 1.0, INVTYPE_NECK = 0.5625,
    INVTYPE_SHOULDER = 0.75, INVTYPE_CHEST = 1.0, INVTYPE_ROBE = 1.0, INVTYPE_WAIST = 0.75,
    INVTYPE_LEGS = 1.0, INVTYPE_FEET = 0.75, INVTYPE_WRIST = 0.5625, INVTYPE_HAND = 0.75,
    INVTYPE_FINGER = 0.5625, INVTYPE_CLOAK = 0.5625, INVTYPE_BODY = 0,
}

-- [table][rarity] = { A, B }: score = (ilvl - A) / B * 1.8618 * slot * scale
local FORMULA = {
    high = { [4] = { 91.45, 0.65 }, [3] = { 81.375, 0.8125 }, [2] = { 73.0, 1.0 } },
    mid = { [4] = { 26.0, 1.2 }, [3] = { 0.75, 1.8 }, [2] = { 8.0, 2.0 }, [1] = { 0.0, 2.25 } },
    low = { [4] = { 0.25, 1.6275 } },
}

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetDetailedLevel = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo

local function ItemScore(link)
    local _, _, rarity, baseLevel, _, _, _, _, equipLoc = GetItemInfo(link)
    if not rarity or not baseLevel then return nil end
    local slot = SLOT_MOD[equipLoc]
    if not slot then return 0, 0, equipLoc end
    local level = baseLevel
    if GetDetailedLevel then
        local ok, l = pcall(GetDetailedLevel, link)
        if ok and type(l) == "number" and l > 0 then level = l end
    end
    local scale = 1
    if rarity == 5 or rarity == 6 then
        scale, rarity = 1.3, 4
    elseif rarity == 7 then
        rarity = 3
    elseif rarity <= 1 then
        scale, rarity = 0.005, 2
    end
    local t
    if level < 100 and rarity == 4 then t = FORMULA.low
    elseif (level < 168 and rarity == 4) or (level < 148 and rarity == 3)
        or (level < 138 and rarity == 2) or level <= 120 then t = FORMULA.mid
    else t = FORMULA.high end
    local f = t[rarity] or FORMULA.mid[rarity]
    if not f then return 0, level, equipLoc end
    local score = floor((level - f[1]) / f[2] * 1.8618 * slot * scale)
    return math.max(0, score), level, equipLoc
end

local HUNTER_MELEE = {
    INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true,
    INVTYPE_WEAPON = true, INVTYPE_HOLDABLE = true,
}
local HUNTER_RANGED = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true }

-- Score of a unit's gear: score, average item level, complete (false while
-- some items are not in the client's cache yet).
function GS.UnitScore(unit)
    local _, class = UnitClass(unit)
    local hunter = class == "HUNTER"
    local total, count, levels, complete = 0, 0, 0, true
    local mh, oh = GetInventoryItemLink(unit, 16), GetInventoryItemLink(unit, 17)
    local titan = 1
    if mh and oh then
        local _, _, _, _, _, _, _, _, l1 = GetItemInfo(mh)
        local _, _, _, _, _, _, _, _, l2 = GetItemInfo(oh)
        if l1 == "INVTYPE_2HWEAPON" or l2 == "INVTYPE_2HWEAPON" then titan = 0.5 end
    end
    for slot = 1, 18 do
        if slot ~= 4 then
            local link = GetInventoryItemLink(unit, slot)
            if link then
                local score, level, loc = ItemScore(link)
                if score then
                    if hunter and HUNTER_MELEE[loc] then score = score * 0.3164
                    elseif hunter and HUNTER_RANGED[loc] then score = score * 5.3224 end
                    if slot == 16 or slot == 17 then score = score * titan end
                    total = total + score
                    count = count + 1
                    levels = levels + level
                else
                    complete = false
                end
            elseif GetInventoryItemID(unit, slot) then
                complete = false
            end
        end
    end
    return floor(total), count > 0 and floor(levels / count) or 0, complete
end

---------------------------------------------------------------------------
-- Shared scores (own character, from the addon) and inspected ones
---------------------------------------------------------------------------

local function ValidData(d)
    return type(d) == "table" and type(d.s) == "number" and d.s >= 0 and d.s < 100000
        and type(d.i) == "number" and d.i >= 0 and d.i < 10000
end

-- A record is the score of its author's own character; anyone may forward it.
ns.Sync.Register(GS.COLL, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        if id ~= author or not ns.Roster.IsMember(author) then return false end
        return data == nil or ValidData(data)
    end,
})

-- Anyone may report the inspected score of any other member.
ns.Sync.Register(GS.INSPECTED, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        return ns.Roster.IsMember(author) and ns.Roster.IsMember(id) and ValidData(data)
            and data.s > 0 and type(data.t) == "number" and data.t > 0 and data.t <= ns.Now() + 600
    end,
})

local function SeenStore()
    local key = ns.GuildKey()
    if not key or type(GuildCrownSync) ~= "table" then return nil end
    GuildCrownSync.gsSeen = GuildCrownSync.gsSeen or {}
    GuildCrownSync.gsSeen[key] = GuildCrownSync.gsSeen[key] or {}
    return GuildCrownSync.gsSeen[key]
end

-- The latest inspected score of a member, our own or a shared one:
-- { s, i, t, partial } or nil. A partial one counts only when there is no other.
function GS.Seen(name)
    local seen = SeenStore()
    local own, shared = seen and seen[name], (ns.Sync.Get(GS.INSPECTED, name))
    if own and shared then return (own.partial or shared.t >= own.t) and shared or own end
    return own or shared
end

-- Does the player's own copy of the addon tell their score? It is always
-- current then: it is sent again whenever the gear changes.
function GS.IsOwn(name)
    return ns.Sync.Get(GS.COLL, name) ~= nil and ns.AddonUsers.Uses(name)
end

-- score, ilvl, source ("addon" | "inspect"), time — or nil.
function GS.Get(name)
    if not name then return nil end
    local d, rec = ns.Sync.Get(GS.COLL, name)
    local s = GS.Seen(name)
    local addonTime = d and floor(rec.v / 1000) or 0
    if s and s.t > addonTime and not GS.IsOwn(name) then return s.s, s.i, "inspect", s.t end
    if d then return d.s, d.i, "addon", addonTime end
end

---------------------------------------------------------------------------
-- Colour: GearScoreLite's grey > white > green > blue > purple > orange,
-- on a scale that widens with the best score in the guild (like the
-- Forever GearScore addon does), so a top raider reads as orange.
---------------------------------------------------------------------------

local QUALITY = {
    { 0.55, 0.55, 0.55 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 },
}

local function Bracket()
    local best = 0
    for _, d in ns.Sync.Each(GS.COLL) do if d.s > best then best = d.s end end
    for _, d in ns.Sync.Each(GS.INSPECTED) do if d.s > best then best = d.s end end
    local seen = SeenStore()
    if seen then for _, s in pairs(seen) do if s.s > best then best = s.s end end end
    local size = math.ceil(best / 5.5 / 25) * 25
    return math.min(325, math.max(200, size))
end

local cachedBracket, bracketAt = 200, 0
function GS.Color(score)
    if not score or score <= 0 then return QUALITY[1] end
    if score > 2000 then return { 1, 0.41, 0.71 } end
    local now = ns.Now()
    if now - bracketAt > 10 then
        cachedBracket, bracketAt = Bracket(), now
    end
    local q = math.min(6, math.max(1, math.ceil(score / cachedBracket)))
    return QUALITY[q]
end

-- "1234" coloured, or a grey dash.
function GS.Text(name)
    local s = GS.Get(name)
    if not s then return "|cff666666—|r" end
    if s <= 0 then return "|cff6666660|r" end -- known: grey and white items give nothing
    return "|c" .. ns.UI.Hex(GS.Color(s)) .. s .. "|r"
end

function GS.Describe(name)
    local s, i, source, t = GS.Get(name)
    if not s then return Tr["ГС неизвестен: нет GuildCrown и не осматривали"] end
    local age = ns.Now() - t
    local when = age < 3600 and Tr["только что"] or age < 86400 and (floor(age / 3600) .. Tr[" ч. назад"])
        or (floor(age / 86400) .. Tr[" дн. назад"])
    return (Tr["ГС %d, ур. предметов %d (%s, %s)"]):format(s, i,
        source == "addon" and Tr["из GuildCrown"] or Tr["по осмотру"], when)
end

---------------------------------------------------------------------------
-- Own score: computed after login and gear changes, broadcast when it moves.
---------------------------------------------------------------------------

local lastPublished, lastPublishAt, pendingTimer = nil, 0, false

local function Publish(attempt)
    pendingTimer = false
    if not IsInGuild() or not ns.Roster.loaded then return end
    local score, ilvl, complete = GS.UnitScore("player")
    if not complete and (attempt or 0) < 5 then
        pendingTimer = true
        C_Timer.After(2, function() Publish((attempt or 0) + 1) end)
        return
    end
    if not complete and (attempt or 0) < 15 then
        C_Timer.After(LOOK_AGAIN, function() Publish((attempt or 0) + 1) end)
    end
    local me = ns.PlayerName()
    local d = ns.Sync.Get(GS.COLL, me)
    if d and d.s == score and d.i == ilvl then return end
    local now = ns.Now()
    if now - lastPublishAt < PUBLISH_MIN_GAP then
        pendingTimer = true
        C_Timer.After(PUBLISH_MIN_GAP - (now - lastPublishAt) + 1, Publish)
        return
    end
    if ns.Sync.Put(GS.COLL, me, { s = score, i = ilvl }) then lastPublishAt, lastPublished = now, score end
end

local function Schedule()
    if pendingTimer then return end
    pendingTimer = true
    C_Timer.After(PUBLISH_DELAY, function() Publish(0) end)
end

ns.On("PLAYER_EQUIPMENT_CHANGED", Schedule)
ns.Listen("ROSTER", function()
    if ns.Roster.loaded and not lastPublished and not pendingTimer then Schedule() end
end)

-- The first broadcast leaves seconds after login. A copy that missed it would show
-- no score until the next exchange of data, up to 20 minutes later.
local resent = false
ns.Listen("ROSTER", function()
    if resent or not ns.Roster.loaded then return end
    resent = true
    C_Timer.After(RESEND, function() ns.Sync.Resend(GS.COLL, ns.PlayerName()) end)
end)

---------------------------------------------------------------------------
-- Inspected guild members
---------------------------------------------------------------------------

local UNITS = { "target", "mouseover", "focus" }
for i = 1, 4 do UNITS[#UNITS + 1] = "party" .. i end
for i = 1, 40 do UNITS[#UNITS + 1] = "raid" .. i end
for i = 1, 40 do UNITS[#UNITS + 1] = "nameplate" .. i end
GS.UNITS = UNITS

local function UnitByGuid(guid)
    for _, unit in ipairs(UNITS) do
        local ok, g = pcall(UnitGUID, unit)
        if ok and g ~= nil then
            local okEq, same = pcall(function() return g == guid end)
            if okEq and same then return unit end
        end
    end
end

local function MemberByGuid(guid)
    for _, m in ipairs(ns.Roster.list) do
        if m.guid == guid then return m end
    end
end

local function Capture(guid, attempt)
    local m = MemberByGuid(guid)
    if not m then return end
    local unit = UnitByGuid(guid)
    if not unit then return end
    local score, ilvl, complete = GS.UnitScore(unit)
    if not complete and attempt < 4 then
        C_Timer.After(0.5, function() Capture(guid, attempt + 1) end)
        return
    end
    if score <= 0 then return end
    local seen = SeenStore()
    if not seen then return end
    -- Some items never loaded: too low, so it does not replace a full score.
    local old = seen[m.name]
    if not complete and old and not old.partial then return end
    seen[m.name] = { s = score, i = ilvl, t = ns.Now(), partial = not complete or nil }
    ns.Fire("GS_CHANGED", m.name)
end

ns.On("INSPECT_READY", function(guid)
    if type(guid) ~= "string" then return end
    local ok = pcall(function() return guid == "" end)
    if not ok or not ns.Roster.loaded then return end
    Capture(guid, 0)
end)

-- Is our score of this member news for the guild: the first one, a changed one,
-- or the same after the shared one went stale?
local function IsNews(name, s)
    if s.partial or not ns.Roster.IsMember(name) or GS.IsOwn(name) then return false end
    local d, rec = ns.Sync.Get(GS.INSPECTED, name)
    if not d then return true end
    if s.t <= d.t then return false end
    if s.t - d.t >= GS.FRESH then return true end
    return (s.s ~= d.s or s.i ~= d.i) and ns.Now() - rec.v / 1000 >= SHARE_GAP
end

-- Tells the guild one inspected score at a time.
function GS.ShareNext()
    local seen = SeenStore()
    if not seen or not ns.Roster.loaded then return end
    for name, s in pairs(seen) do
        if IsNews(name, s) then
            ns.Sync.Put(GS.INSPECTED, name, { s = s.s, i = s.i, t = s.t })
            return
        end
    end
end

-- Starts a minute after login, when the others have sent what they know.
local sharing = false
ns.Listen("ROSTER", function()
    if sharing or not ns.Roster.loaded then return end
    sharing = true
    C_Timer.After(60, function() C_Timer.NewTicker(5, function() GS.ShareNext() end) end)
end)

ns.Listen("SYNC_CHANGED", function(coll, id)
    if coll == GS.INSPECTED then ns.Fire("GS_CHANGED", id) end
end)

-- Forget inspected scores of players who left the guild.
ns.Listen("ROSTER", function()
    local seen = SeenStore()
    if not seen or not ns.Roster.loaded then return end
    for name in pairs(seen) do
        if not ns.Roster.IsMember(name) then seen[name] = nil end
    end
    ns.Sync.Forget(GS.INSPECTED, function(name) return not ns.Roster.IsMember(name) end)
end)
