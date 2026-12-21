-- GuildCrown raid composition: who is in the group, their roles and classes,
-- what a composition template asks for and what is missing, moving players
-- between raid groups.
--
-- A player's role: the one the leader set here, else the role in the raid's
-- static, else the role chosen in the game (group roles), else by class.
-- Templates ("rcomp" collection): { n, size, need = { T, H }, cls = { [CLASS] = min }, note }.

local _, ns = ...

local Comp = {}
ns.Comp = Comp

Comp.COLL = "rcomp"
Comp.ROLE_TEXT = { T = "Танк", H = "Лекарь", D = "Боец" }

-- Classes of the game client (class file -> localized name).
function Comp.ClassName(file)
    local names = LOCALIZED_CLASS_NAMES_MALE or {}
    return names[file] or file
end
Comp.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local function CanEdit(name)
    name = name or ns.PlayerName()
    return ns.Roster.RankIndex(name) == 0 or ns.Perms.Can(name, "raids")
end
Comp.CanEdit = CanEdit

function Comp.ValidTemplate(d)
    if type(d) ~= "table" or type(d.n) ~= "string" or #d.n == 0 or #d.n > 50 then return false end
    if type(d.size) ~= "number" or d.size < 5 or d.size > 40 then return false end
    if type(d.need) ~= "table" then return false end
    for _, k in ipairs({ "T", "H" }) do
        local v = d.need[k]
        if type(v) ~= "number" or v < 0 or v > 40 then return false end
    end
    if type(d.cls) ~= "table" then return false end
    for k, v in pairs(d.cls) do
        if type(k) ~= "string" or #k > 20 or type(v) ~= "number" or v < 0 or v > 40 then return false end
    end
    return d.note == nil or (type(d.note) == "string" and #d.note <= 300)
end

ns.Sync.Register(Comp.COLL, {
    canWrite = function(author, data)
        if not CanEdit(author) then return false end
        return data == nil or Comp.ValidTemplate(data)
    end,
})

function Comp.Templates()
    local list = {}
    for id, d in ns.Sync.Each(Comp.COLL) do list[#list + 1] = { id = id, d = d } end
    table.sort(list, function(a, b) return a.d.n < b.d.n end)
    return list
end

function Comp.SaveTemplate(id, d)
    if not CanEdit() then return false, "Шаблоны меняют глава и те, кто проводит рейды." end
    if not Comp.ValidTemplate(d) then return false, "Проверьте шаблон: название, размер 5-40, числа ролей." end
    id = id or ns.Sync.NewId()
    local ok, err = ns.Sync.Put(Comp.COLL, id, d)
    return ok, err, id
end

function Comp.DeleteTemplate(id)
    if not CanEdit() then return false, "Шаблоны меняют глава и те, кто проводит рейды." end
    return ns.Sync.Delete(Comp.COLL, id)
end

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

local function StaticRole(name)
    local id = ns.Raids.MyActive()
    local s = id and ns.Raids.Get(id)
    local st = s and s.s and ns.Statics.Get(s.s)
    if not st then return nil end
    for _, e in pairs(st.slots) do if e.n == name then return e.r end end
    for _, e in ipairs(st.bench) do if e.n == name then return e.r end end
    return nil
end

-- role, source ("лидер" | "статик" | "игра" | "класс")
function Comp.RoleOf(name, unit)
    local own = GuildCrownDB.roles and GuildCrownDB.roles[name]
    if own then return own, "лидер" end
    local st = StaticRole(name)
    if st then return st, "статик" end
    local game = unit and UnitGroupRolesAssigned and GAME_ROLE[UnitGroupRolesAssigned(unit)]
    if game then return game, "игра" end
    return ns.Statics.DefaultRole(name), "класс"
end

---------------------------------------------------------------------------
-- The group now
---------------------------------------------------------------------------

-- { { name, unit, index, group, class, role, roleFrom, online } }
function Comp.Members()
    local list = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local raw, _, group, _, _, classFile, _, online = GetRaidRosterInfo(i)
            if raw then
                local unit = "raid" .. i
                local m = ns.Roster.FindUnit(unit)
                local name = m and m.name or ns.ShortName(raw)
                local role, from = Comp.RoleOf(name, unit)
                list[#list + 1] = { name = name, unit = unit, index = i, group = group or 1,
                    class = classFile or (m and m.classFile), role = role, roleFrom = from, online = online ~= false }
            end
        end
    else
        for name, unit in pairs(ns.Loot.GroupNames()) do
            local _, classFile = UnitClass(unit)
            local role, from = Comp.RoleOf(name, unit)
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

-- What the template asks for and the group lacks: { text } lines.
function Comp.Warnings(members, t)
    local out = {}
    if not t then return out end
    local c = Comp.Counts(members)
    if c.total < t.size then out[#out + 1] = ("Игроков %d из %d."):format(c.total, t.size) end
    if c.total > t.size then out[#out + 1] = ("Игроков %d, в шаблоне %d."):format(c.total, t.size) end
    if c.roles.T < t.need.T then out[#out + 1] = ("Танков %d из %d."):format(c.roles.T, t.need.T) end
    if c.roles.H < t.need.H then out[#out + 1] = ("Лекарей %d из %d."):format(c.roles.H, t.need.H) end
    local cls = {}
    for k in pairs(t.cls) do cls[#cls + 1] = k end
    table.sort(cls)
    for _, k in ipairs(cls) do
        local have = c.classes[k] or 0
        if have < t.cls[k] then out[#out + 1] = ("%s: %d из %d."):format(Comp.ClassName(k), have, t.cls[k]) end
    end
    return out
end

---------------------------------------------------------------------------
-- Moving players between raid groups
---------------------------------------------------------------------------

function Comp.CanMove()
    if not IsInRaid() then return false, "Группы есть только в рейде." end
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
        return false, "Двигать игроков может лидер или помощник рейда."
    end
    if InCombatLockdown() then return false, "В бою группы менять нельзя." end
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
