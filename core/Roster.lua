-- GuildCrown roster: a cached copy of the guild roster, keyed by short name.
-- Fires "ROSTER" after each rebuild.

local _, ns = ...
local Tr = ns.Tr

local Roster = {
    members = {},   -- [shortName] = member
    list = {},      -- array of members
    total = 0,
    online = 0,
    loaded = false,
}
ns.Roster = Roster

local REQUEST_INTERVAL = 30
local lastRequest = 0

function Roster.Request(force)
    if not IsInGuild() then return end
    local now = GetTime()
    if not force and now - lastRequest < REQUEST_INTERVAL then return end
    lastRequest = now
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    elseif GuildRoster then
        GuildRoster()
    end
end

-- The player's own entry. On this server a character has a first name and a
-- surname: UnitName gives "Иван" while the roster and addon messages say
-- "Иван Петров". Match by GUID, else by the first name.
local function FindSelf(list)
    local myGuid = UnitGUID and UnitGUID("player")
    local first = UnitName("player")
    if type(first) ~= "string" or first == "" then return nil end
    local byPrefix
    for _, m in ipairs(list) do
        if myGuid and m.guid == myGuid then return m.name end
        if m.name == first then return m.name end
        if m.online and m.name:sub(1, #first + 1) == first .. " " then
            byPrefix = byPrefix == nil and m.name or false
        end
    end
    return byPrefix or nil
end

local function Rebuild()
    local members, list = {}, {}
    local online = 0
    local total = IsInGuild() and GetNumGuildMembers() or 0
    total = type(total) == "number" and total or 0
    for i = 1, total do
        local fullName, rank, rankIndex, level, className, zone, note, officerNote,
            isOnline, status, classFile, _, _, _, _, _, guid = GetGuildRosterInfo(i)
        local name = ns.ShortName(fullName)
        if name then
            local m = {
                name = name,
                fullName = fullName,
                rank = rank or "",
                rankIndex = rankIndex or 99,
                level = level or 0,
                className = className or "",
                classFile = classFile,
                zone = zone or "",
                note = note or "",
                officerNote = officerNote or "",
                online = isOnline and true or false,
                status = status,
                guid = guid,
                index = i,
            }
            if not m.online and GetGuildRosterLastOnline then
                local y, mo, d, h = GetGuildRosterLastOnline(i)
                m.lastOnlineDays = ns.LastOnlineDays(y, mo, d, h)
                m.lastOnlineText = ns.LastOnlineText(y, mo, d, h)
            else
                m.lastOnlineDays = 0
            end
            if m.online then online = online + 1 end
            members[name] = m
            list[#list + 1] = m
        end
    end
    Roster.members, Roster.list = members, list
    Roster.selfName = FindSelf(list)
    Roster.total, Roster.online = #list, online
    Roster.loaded = #list > 0
    ns.Fire("ROSTER")
end

function Roster.Get(name)
    return Roster.members[ns.ShortName(name) or ""]
end

-- The guild member behind a unit ("raid3", "party1"): by GUID, else by the
-- name, else by a unique "first name + surname" match. Nil for non-members.
function Roster.FindUnit(unit)
    local guid = UnitGUID and UnitGUID(unit)
    local name = GetUnitName and GetUnitName(unit, true) or UnitName(unit)
    if type(name) ~= "string" then return nil end
    local direct = Roster.Get(name)
    if direct and (not guid or not direct.guid or direct.guid == guid) then return direct end
    local first = ns.ShortName(name)
    local found
    for _, m in ipairs(Roster.list or {}) do
        if guid and m.guid == guid then return m end
        if first and m.name:sub(1, #first + 1) == first .. " " then
            if found then found = false else found = found == nil and m or found end
        end
    end
    return found or nil
end

function Roster.IsMember(name)
    return Roster.Get(name) ~= nil
end

function Roster.IsOnline(name)
    local m = Roster.Get(name)
    return m and m.online or false
end

-- Rank index of a member: 0 is the guild master. Nil when not in the roster.
function Roster.RankIndex(name)
    local m = Roster.Get(name)
    return m and m.rankIndex
end

function Roster.NumRanks()
    local n = GuildControlGetNumRanks and GuildControlGetNumRanks()
    if type(n) == "number" and n > 0 then return n end
    local highest = 0
    for _, m in ipairs(Roster.list) do
        if m.rankIndex < 99 and m.rankIndex > highest then highest = m.rankIndex end
    end
    return highest + 1
end

function Roster.RankName(rankIndex)
    -- GuildControlGetRankName counts ranks from 1.
    local name = GuildControlGetRankName and GuildControlGetRankName(rankIndex + 1)
    if type(name) == "string" and name ~= "" then return name end
    for _, m in ipairs(Roster.list) do
        if m.rankIndex == rankIndex and m.rank ~= "" then return m.rank end
    end
    return (Tr["Ранг %d"]):format(rankIndex + 1)
end

-- Members by rank and level stats for the dashboard.
function Roster.Summary()
    local s = { maxLevel = 0, week = 0, away30 = 0 }
    for _, m in ipairs(Roster.list) do
        if m.level >= 60 then s.maxLevel = s.maxLevel + 1 end
        if m.online or m.lastOnlineDays < 7 then s.week = s.week + 1 end
        if not m.online and m.lastOnlineDays >= 30 then s.away30 = s.away30 + 1 end
    end
    return s
end

ns.On("GUILD_ROSTER_UPDATE", Rebuild)
ns.On("PLAYER_GUILD_UPDATE", function(unit)
    if unit == nil or unit == "player" then
        Roster.Request(true)
        Rebuild()
    end
end)
ns.On("PLAYER_LOGIN", function()
    Roster.Request(true)
end)

-- Keep the roster fresh while playing; the server answers at most every 10 s.
C_Timer.NewTicker(60, function() Roster.Request() end)
