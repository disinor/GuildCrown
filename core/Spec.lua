-- GuildCrown specs: which talent tree a player of the group has the most points in.
--
-- On WoW Forever every class has one spec id for the whole game client, so
-- GetInspectSpecialization says nothing. The talents are one trait tree split in
-- three groups (Arms / Fury / Protection), and the group with the most points is
-- the spec. A spec is written as the id of that group everywhere.
--
-- Where it comes from:
--   * the player's own talents;
--   * an inspect, ours or anyone else's (INSPECT_READY);
--   * DBM and other addons with LibSpecialization: they tell the group by themselves
--     (prefix "LibSpec", "<group id>,<talents>");
--   * GuildCrown of a player who rolls (raid/Roll.lua).
-- Nothing is saved: talents change.

local _, ns = ...
local Tr = ns.Tr

local S = {}
ns.Spec = S

-- [group id] = { class, name }
S.TREES = {
    [11650] = { "WARRIOR", Tr["Оружие"] }, [11657] = { "WARRIOR", Tr["Неистовство"] }, [11670] = { "WARRIOR", Tr["Защита"] },
    [11486] = { "PALADIN", Tr["Свет"] }, [11541] = { "PALADIN", Tr["Защита"] }, [11559] = { "PALADIN", Tr["Воздаяние"] },
    [11372] = { "HUNTER", Tr["Повелитель зверей"] }, [11371] = { "HUNTER", Tr["Стрельба"] }, [11370] = { "HUNTER", Tr["Выживание"] },
    [11580] = { "ROGUE", Tr["Ликвидация"] }, [11573] = { "ROGUE", Tr["Бой"] }, [11572] = { "ROGUE", Tr["Скрытность"] },
    [11608] = { "PRIEST", Tr["Послушание"] }, [11615] = { "PRIEST", Tr["Свет"] }, [11622] = { "PRIEST", Tr["Тьма"] },
    [11326] = { "SHAMAN", Tr["Стихии"] }, [11363] = { "SHAMAN", Tr["Совершенствование"] }, [11362] = { "SHAMAN", Tr["Исцеление"] },
    [11582] = { "MAGE", Tr["Тайная магия"] }, [11594] = { "MAGE", Tr["Огонь"] }, [11601] = { "MAGE", Tr["Лёд"] },
    [11629] = { "WARLOCK", Tr["Колдовство"] }, [11636] = { "WARLOCK", Tr["Демонология"] }, [11637] = { "WARLOCK", Tr["Разрушение"] },
    [11328] = { "DRUID", Tr["Баланс"] }, [11347] = { "DRUID", Tr["Сила зверя"] }, [11340] = { "DRUID", Tr["Исцеление"] },
}

-- The value of a game call; nil when it fails or the client hides it.
local function Plain(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end

local function Num(v)
    if issecretvalue and issecretvalue(v) then return 0 end
    return type(v) == "number" and v or 0
end

---------------------------------------------------------------------------
-- Reading talents
---------------------------------------------------------------------------

-- The known group with the most points, or nil without any.
local function Most(points)
    local best, most = nil, 0
    for group, n in pairs(points) do
        if S.TREES[group] and (n > most or n == most and best and group < best) then best, most = group, n end
    end
    return best
end

-- The spec of a talent build, or nil.
function S.Read(configID)
    local T = C_Traits
    if not configID or not T then return nil end
    local config = Plain(T.GetConfigInfo, configID)
    local tree = type(config) == "table" and type(config.treeIDs) == "table" and config.treeIDs[1]
    if not tree then return nil end

    local groups, points = {}, {}
    for _, d in ipairs(Plain(T.GetGroupDisplayInfoByTreeID, tree) or {}) do
        if d.groupID then groups[#groups + 1] = d.groupID end
    end
    for _, g in ipairs(#groups > 0 and Plain(T.GetGroupCurrencyInfo, configID, groups) or {}) do
        local c = g.currencyInfos and g.currencyInfos[1]
        if c and g.traitNodeGroupID then points[g.traitNodeGroupID] = Num(c.spent) end
    end
    local spec = Most(points)
    if spec then return spec end

    -- No totals (the build of an inspected player may have none): talent by talent.
    points = {}
    for _, nodeID in ipairs(Plain(T.GetTreeNodes, tree) or {}) do
        local node = Plain(T.GetNodeInfo, configID, nodeID)
        if type(node) == "table" and type(node.groupIDs) == "table" then
            local rank = Num(node.ranksPurchased)
            if rank == 0 then rank = Num(node.activeRank) end
            for _, group in ipairs(node.groupIDs) do points[group] = (points[group] or 0) + rank end
        end
    end
    return Most(points)
end

function S.Own()
    local id = C_ClassTalents and Plain(C_ClassTalents.GetActiveConfigID)
    if not id and C_SpecializationInfo then
        local group = Plain(C_SpecializationInfo.GetActiveSpecGroup)
        id = group and Plain(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, group)
    end
    return S.Read(id)
end

---------------------------------------------------------------------------
-- What is known about others
---------------------------------------------------------------------------

local byGuid, byName = {}, {} -- { spec, at }

local function Learn(store, key, spec)
    if not key or not S.TREES[spec] then return end
    local old = store[key]
    store[key] = { spec = spec, at = GetTime() }
    if not old or old.spec ~= spec then ns.Fire("SPEC_CHANGED") end
end

-- A player told their spec: `name` as addon messages write it.
function S.Tell(name, spec)
    Learn(byName, ns.ShortName(name), tonumber(spec))
end

-- The spec (group id) of a group member, or nil.
function S.Of(name, unit)
    if ns.IsMe(name) then return S.Own() end
    local told = byName[name]
    if not told then
        for n, k in pairs(byName) do
            if ns.Loot.SameName(n, name) and (not told or k.at > told.at) then told = k end
        end
    end
    local seen = unit and byGuid[Plain(UnitGUID, unit) or ""]
    local k = told and seen and (told.at >= seen.at and told or seen) or told or seen
    if not k then return nil end
    -- Two players may share a first name: the class tells a wrong one.
    local class = unit and UnitClass and select(2, UnitClass(unit))
    if class and S.TREES[k.spec][1] ~= class then return nil end
    return k.spec
end

function S.Name(spec)
    return S.TREES[spec] and S.TREES[spec][2]
end

-- Runs before the handlers of the raid check, which end the inspect.
ns.On("INSPECT_READY", function(guid)
    if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) or guid == "" then return end
    local id = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or -1
    local spec = S.Read(id)
    -- The inspect build is one for all: only the class shows that it is this player's.
    local _, class = nil, nil
    if GetPlayerInfoByGUID then _, class = GetPlayerInfoByGUID(guid) end
    if spec and (not class or S.TREES[spec][1] == class) then Learn(byGuid, guid, spec) end
end)

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, "LibSpec")
end
ns.On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
    if prefix ~= "LibSpec" or channel ~= "RAID" and channel ~= "PARTY" and channel ~= "INSTANCE_CHAT" then return end
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return end
    S.Tell(sender, text:match("^(%d+),"))
end)
