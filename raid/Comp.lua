-- GuildCrown raid composition: who is in the group, their roles and classes,
-- what the chosen static asks for and what is missing, moving players
-- between raid groups. There are no separate templates: the static is the plan.
--
-- A player's role: the one the leader set here, else the role in the static,
-- else the role chosen in the game (group roles), else by class.

local _, ns = ...
local Tr = ns.Tr

local Comp = {}
ns.Comp = Comp

Comp.ROLE_TEXT = { T = Tr["Танк"], H = Tr["Лекарь"], D = Tr["Боец"] }

-- Classes of the game client (class file -> localized name).
function Comp.ClassName(file)
    local names = LOCALIZED_CLASS_NAMES_MALE or {}
    return names[file] or file
end
Comp.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- The static of the raid that is going on now, if any.
function Comp.ActiveStatic()
    local id = ns.Raids.MyActive()
    local s = id and ns.Raids.Get(id)
    return s and s.s and ns.Statics.Get(s.s) and s.s or nil
end

-- Slot or bench entry of `name` in static `st` (a bare first name matches too).
local function StaticEntry(st, name)
    if not st then return nil end
    for _, e in pairs(st.slots) do if ns.Loot.SameName(e.n, name) then return e end end
    for _, e in ipairs(st.bench) do if ns.Loot.SameName(e.n, name) then return e end end
    return nil
end
Comp.StaticEntry = StaticEntry

---------------------------------------------------------------------------
-- Roles
---------------------------------------------------------------------------

local GAME_ROLE = { TANK = "T", HEALER = "H", DAMAGER = "D" }

-- Roles set by the leader on this client: GuildCrownDB.roles[name] = "T"|"H"|"D".
function Comp.SetRole(name, role)
    GuildCrownDB.roles = GuildCrownDB.roles or {}
    GuildCrownDB.roles[name] = Comp.ROLE_TEXT[role] and role or nil
    ns.Fire("COMP_CHANGED")
end

-- role, source ("лидер" | "статик" | "игра" | "класс"). `st` is the static data or nil.
function Comp.RoleOf(name, unit, st)
    local own = GuildCrownDB.roles and GuildCrownDB.roles[name]
    if own then return own, Tr["лидер"] end
    local e = StaticEntry(st, name)
    if e then return e.r, Tr["статик"] end
    local game = unit and UnitGroupRolesAssigned and GAME_ROLE[UnitGroupRolesAssigned(unit)]
    if game then return game, Tr["игра"] end
    return ns.Statics.DefaultRole(name), Tr["класс"]
end

---------------------------------------------------------------------------
-- The group now
---------------------------------------------------------------------------

-- { { name, unit, index, group, class, role, roleFrom, online } }
function Comp.Members(st)
    local list = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local raw, _, group, _, _, classFile, _, online = GetRaidRosterInfo(i)
            if raw then
                local unit = "raid" .. i
                local m = ns.Roster.FindUnit(unit)
                local name = m and m.name or ns.ShortName(raw)
                local role, from = Comp.RoleOf(name, unit, st)
                list[#list + 1] = { name = name, unit = unit, index = i, group = group or 1,
                    class = classFile or (m and m.classFile), role = role, roleFrom = from, online = online ~= false }
            end
        end
    else
        for name, unit in pairs(ns.Loot.GroupNames()) do
            local _, classFile = UnitClass(unit)
            local role, from = Comp.RoleOf(name, unit, st)
            list[#list + 1] = { name = name, unit = unit, group = 1, class = classFile, role = role, roleFrom = from,
                online = UnitIsConnected(unit) ~= false }
        end
    end
    table.sort(list, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        return a.name < b.name
    end)
    return list
end

-- { roles = { T, H, D }, classes = { [CLASS] = n }, total }
function Comp.Counts(members)
    local c = { roles = { T = 0, H = 0, D = 0 }, classes = {}, total = #members }
    for _, m in ipairs(members) do
        c.roles[m.role] = (c.roles[m.role] or 0) + 1
        if m.class then c.classes[m.class] = (c.classes[m.class] or 0) + 1 end
    end
    return c
end

-- What static `st` asks for and the group lacks.
-- Returns lines, extra (in the group, not in the static), absent (in the static's slots, not in the group).
function Comp.Warnings(members, st)
    local out, extra, absent = {}, {}, {}
    if not st then return out, extra, absent end
    local c = Comp.Counts(members)
    if c.total < st.size then out[#out + 1] = (Tr["Игроков %d из %d."]):format(c.total, st.size) end
    if st.need then
        if c.roles.T < (st.need.T or 0) then out[#out + 1] = (Tr["Танков %d из %d."]):format(c.roles.T, st.need.T) end
        if c.roles.H < (st.need.H or 0) then out[#out + 1] = (Tr["Лекарей %d из %d."]):format(c.roles.H, st.need.H) end
    end
    for _, m in ipairs(members) do
        if not StaticEntry(st, m.name) then extra[#extra + 1] = m.name end
    end
    for i = 1, st.size do
        local e = st.slots[i]
        if e then
            local here = false
            for _, m in ipairs(members) do if ns.Loot.SameName(m.name, e.n) then here = true end end
            if not here then absent[#absent + 1] = e.n end
        end
    end
    table.sort(extra)
    table.sort(absent)
    return out, extra, absent
end

---------------------------------------------------------------------------
-- Moving players between raid groups
---------------------------------------------------------------------------

function Comp.CanMove()
    if not IsInRaid() then return false, Tr["Группы есть только в рейде."] end
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
        return false, Tr["Двигать игроков может лидер или помощник рейда."]
    end
    if InCombatLockdown() then return false, Tr["В бою группы менять нельзя."] end
    return true
end

-- Moves raid member `index` to `group`; when the group is full, swaps with `with` (a raid index) or its last member.
function Comp.Move(index, group, with)
    local ok, err = Comp.CanMove()
    if not ok then return false, err end
    local count, last = 0, nil
    for i = 1, GetNumGroupMembers() do
        local _, _, g = GetRaidRosterInfo(i)
        if g == group then
            count = count + 1
            last = i
        end
    end
    local _, _, from = GetRaidRosterInfo(index)
    if from == group then return true end
    if count < 5 then
        SetRaidSubgroup(index, group)
    else
        SwapRaidSubgroup(index, with or last)
    end
    return true
end

ns.On("GROUP_ROSTER_UPDATE", function() ns.Fire("COMP_CHANGED") end)
