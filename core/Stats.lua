-- GuildCrown statistics: online over time, who joined and left, raid attendance.
-- Data is gathered by every copy of the addon and shared, so it keeps growing
-- while anyone in the guild plays with GuildCrown.
--
-- Sync collections:
--   online   id = "YYYYMMDD|<author>" (UTC day): { h = { [hour + 1] = most members
--            online }, m = members }. Everyone writes only their own record and the most
--            of all counts; an hour somebody else has already seen as full is not written.
--            Copies up to 1.46.0 shared one record a day, id "YYYYMMDD": whoever had not
--            synced yet wrote over the hours of the others. Still read, not written.
--   members  id = name: { j = joined, l = left }  — only changes are written: every
--            copy compares the roster with its own last snapshot.
--   raids    id = Sync.NewId(): { t = start, e = last seen, z = instance, p = { names }, by,
--            k = "raid" | "party" | "pvp" (nil — raid) }
--            Group content with guild members: raids (5+ of the guild), dungeons
--            (2+), battlegrounds (3+). Written by one player of the group: its
--            leader, or else the first guild member in it with the addon. A raid
--            counts once per (day, instance); a dungeon or battleground once per
--            (instance, half hour), so a record split in two counts once.

local _, ns = ...
local Tr = ns.Tr

local S = {}
ns.Stats = S

S.ONLINE = "online"
S.MEMBERS = "members"
S.RAIDS = "raids"
S.DAYS = 30

local SAMPLE = 600         -- seconds between online samples
local SETTLE = 120         -- after login, wait for the sync before comparing the roster
local RAID_TICK = 60
-- Kinds of group content recorded: instance type -> how many guild members
-- (the player included) make it a guild run.
S.KINDS = {
    raid = { min = 5, text = Tr["Рейды"] },
    party = { min = 2, text = Tr["Подземелья"] },
    pvp = { min = 3, text = Tr["Поля боя"] },
}
local RAID_GAP = 15 * 60   -- a pause longer than this starts a new record
local RAID_SAVE = 5 * 60   -- write the record at most this often (unless someone new came)

---------------------------------------------------------------------------
-- Collections
---------------------------------------------------------------------------

local function DayKey(t)
    return date("!%Y%m%d", t)
end

-- Records of single players are let go when the page no longer shows them.
function S.FreshDay(day)
    local now = ns.Now()
    return day >= DayKey(now - (S.DAYS + 2) * 86400) and day <= DayKey(now + 86400)
end

local function ValidOnline(d)
    if type(d) ~= "table" or type(d.h) ~= "table" then return false end
    for k, v in pairs(d.h) do
        if type(k) ~= "number" or k < 1 or k > 24 or type(v) ~= "number" or v < 0 or v > 2000 then return false end
    end
    return d.m == nil or type(d.m) == "number"
end

ns.Sync.Register(S.ONLINE, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        if not ns.Roster.IsMember(author) or type(id) ~= "string" then return false end
        local day, by = id:match("^(%d%d%d%d%d%d%d%d)|(.+)$")
        if day then
            if by ~= author or not S.FreshDay(day) then return false end
        elseif not id:match("^%d%d%d%d%d%d%d%d$") then
            return false
        end
        return data == nil or ValidOnline(data)
    end,
})

ns.Sync.Register(S.MEMBERS, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        if not ns.Roster.IsMember(author) or type(id) ~= "string" or #id > 64 then return false end
        if data == nil then return true end
        return type(data) == "table" and (data.j == nil or type(data.j) == "number")
            and (data.l == nil or type(data.l) == "number")
    end,
})

ns.Sync.Register(S.RAIDS, {
    openRelay = true,
    canWrite = function(author, data, old)
        if not ns.Roster.IsMember(author) then return false end
        local od = old and not old.x and old.d or nil
        if od and od.by ~= author then return false end
        if data == nil then return od ~= nil end
        if type(data) ~= "table" or data.by ~= author or type(data.t) ~= "number" or type(data.e) ~= "number" then
            return false
        end
        if type(data.z) ~= "string" or #data.z > 120 or type(data.p) ~= "table" or #data.p > 40 then return false end
        if data.k ~= nil and not S.KINDS[data.k] then return false end
        for _, n in ipairs(data.p) do if type(n) ~= "string" or #n > 64 then return false end end
        return true
    end,
})

function S.CanSee()
    return ns.Perms.ICan("stats")
end

---------------------------------------------------------------------------
-- Online samples
---------------------------------------------------------------------------

-- { [day] = { [hour + 1] = most members online } } from everybody's records.
-- own: without the shared records of old copies, which may lose their hours again.
local function Hours(own)
    local days = {}
    for id, d in ns.Sync.Each(S.ONLINE) do
        if not own or #id > 8 then
            local key = id:sub(1, 8)
            local h = days[key] or {}
            days[key] = h
            for hour, v in pairs(d.h) do h[hour] = math.max(h[hour] or 0, v) end
        end
    end
    return days
end

function S.SampleOnline()
    if not ns.Roster.loaded or not ns.GuildKey() then return end
    local now = ns.Now()
    local id, hour = DayKey(now), tonumber(date("!%H", now)) + 1
    local online, total = ns.Roster.online, ns.Roster.total
    local seen = Hours(true)[id]
    if seen and (seen[hour] or -1) >= online then return end
    local me = ns.PlayerName()
    if not ns.Roster.IsMember(me) then return end
    id = id .. "|" .. me
    local old = ns.Sync.Get(S.ONLINE, id)
    local d = { h = {}, m = total }
    if old then for k, v in pairs(old.h) do d.h[k] = v end end
    d.h[hour] = math.max(d.h[hour] or 0, online)
    ns.Sync.Put(S.ONLINE, id, d)
end

C_Timer.NewTicker(SAMPLE, function() S.SampleOnline() end)

-- days = { { key, t = its noon, avg, peak, hours, h = { [0..23] = online } } ... }
-- oldest first (last S.DAYS days), byHour[0..23] = average of the busiest count in
-- that hour, and totals. Records are by UTC; days and hours here are the player's.
function S.Online()
    local now = ns.Now()
    local today = date("*t", now)
    local noon = time({ year = today.year, month = today.month, day = today.day, hour = 12 })
    local days, byKey, hourSum, hourN = {}, {}, {}, {}
    for h = 0, 23 do hourSum[h], hourN[h] = 0, 0 end
    for i = S.DAYS - 1, 0, -1 do
        local t = noon - i * 86400
        local entry = { key = date("%Y%m%d", t), t = t, avg = nil, peak = 0, hours = 0, sum = 0, h = {} }
        days[#days + 1], byKey[entry.key] = entry, entry
    end
    local sum, n, peak = 0, 0, 0
    local seen = Hours()
    for i = S.DAYS, 0, -1 do
        local start = (math.floor(now / 86400) - i) * 86400
        for hour, v in pairs(seen[DayKey(start)] or {}) do
            local at = start + (hour - 1) * 3600
            local entry, lh = byKey[date("%Y%m%d", at)], tonumber(date("%H", at))
            if entry then
                entry.h[lh] = math.max(entry.h[lh] or 0, v)
                entry.sum, entry.hours = entry.sum + v, entry.hours + 1
                entry.peak = math.max(entry.peak, v)
                hourSum[lh], hourN[lh] = hourSum[lh] + v, hourN[lh] + 1
                sum, n, peak = sum + v, n + 1, math.max(peak, v)
            end
        end
    end
    for _, entry in ipairs(days) do
        if entry.hours > 0 then entry.avg = entry.sum / entry.hours end
    end
    local byHour = {}
    for h = 0, 23 do byHour[h] = hourN[h] > 0 and hourSum[h] / hourN[h] or nil end
    return days, byHour, { avg = n > 0 and sum / n or nil, peak = peak, hours = n }
end

---------------------------------------------------------------------------
-- Activity: how many members were in the game lately (from the guild roster,
-- so it works at once, without gathered data).
---------------------------------------------------------------------------

S.PERIODS = {
    { days = 1, text = Tr["24 часа"] },
    { days = 3, text = Tr["3 дня"] },
    { days = 7, text = Tr["неделю"] },
    { days = 14, text = Tr["2 недели"] },
    { days = 30, text = Tr["месяц"] },
}

-- Members who were in the game during the last `days` days, and who were not
-- (longest away first): seen, away (lists of roster members).
function S.Activity(days)
    local seen, away = {}, {}
    for _, m in ipairs(ns.Roster.list) do
        local d = m.online and 0 or (m.lastOnlineDays or 999)
        if d < days then seen[#seen + 1] = m else away[#away + 1] = m end
    end
    table.sort(away, function(a, b) return (a.lastOnlineDays or 0) > (b.lastOnlineDays or 0) end)
    return seen, away
end

---------------------------------------------------------------------------
-- Joined and left: compare the roster with this copy's last snapshot
---------------------------------------------------------------------------

local function Snapshot()
    GuildCrownSync = type(GuildCrownSync) == "table" and GuildCrownSync or {}
    GuildCrownSync.snapshots = GuildCrownSync.snapshots or {}
    local key = ns.GuildKey()
    return key and GuildCrownSync.snapshots, key
end

local settledAt

function S.CompareRoster()
    if not ns.Roster.loaded or not settledAt or ns.Now() < settledAt then return end
    local all, key = Snapshot()
    if not all then return end
    local now = ns.Now()
    local current = {}
    for _, m in ipairs(ns.Roster.list) do current[m.name] = true end
    local before = all[key]
    if before then
        local had, missing = 0, {}
        for name in pairs(before) do
            had = had + 1
            if not current[name] then missing[#missing + 1] = name end
        end
        -- A roster that lost a tenth at once is more likely incomplete than real.
        if #missing <= math.max(3, had / 10) then
            for _, name in ipairs(missing) do
                local rec = ns.Sync.Get(S.MEMBERS, name)
                if not (rec and rec.l and (not rec.j or rec.l >= rec.j)) then
                    ns.Sync.Put(S.MEMBERS, name, { j = rec and rec.j, l = now })
                end
            end
        end
        for name in pairs(current) do
            if not before[name] then
                local rec = ns.Sync.Get(S.MEMBERS, name)
                if not rec or (rec.l and (not rec.j or rec.l >= rec.j)) then
                    ns.Sync.Put(S.MEMBERS, name, { j = now })
                end
            end
        end
    end
    all[key] = current
end

ns.Listen("ROSTER", function()
    if ns.Roster.loaded and not settledAt then
        settledAt = ns.Now() + SETTLE
        C_Timer.After(SETTLE + 1, S.CompareRoster)
        C_Timer.After(90, function() -- the others' records come first
            ns.Sync.Forget(S.ONLINE, function(id) return #id > 8 and not S.FreshDay(id:sub(1, 8)) end)
            S.SampleOnline()
        end)
        return
    end
    S.CompareRoster()
end)

-- Joined and left during the last `days` days: { { name, t } ... } newest first.
function S.Changes(days)
    local limit = ns.Now() - (days or S.DAYS) * 86400
    local joined, left = {}, {}
    for name, d in ns.Sync.Each(S.MEMBERS) do
        if d.j and d.j >= limit and (not d.l or d.l < d.j) then joined[#joined + 1] = { name = name, t = d.j } end
        if d.l and d.l >= limit and (not d.j or d.l >= d.j) then left[#left + 1] = { name = name, t = d.l } end
    end
    table.sort(joined, function(a, b) return a.t > b.t end)
    table.sort(left, function(a, b) return a.t > b.t end)
    return joined, left
end

---------------------------------------------------------------------------
-- Raid attendance
---------------------------------------------------------------------------

local session -- { id, d, saved, count }

-- Guild members in the group, and who should record it.
local function GroupInfo()
    local names, leader = {}, nil
    local function Add(name, isLeader)
        name = ns.ShortName(name)
        if name and ns.Roster.IsMember(name) then
            names[#names + 1] = name
            if isLeader then leader = name end
        end
    end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, rank = GetRaidRosterInfo(i)
            Add(name, rank == 2)
        end
    else
        Add(ns.PlayerName(), UnitIsGroupLeader("player"))
        for i = 1, 4 do
            local unit = "party" .. i
            if UnitExists(unit) then
                local name, realm = UnitName(unit)
                if realm and realm ~= "" then name = name .. "-" .. realm end
                -- On this server UnitName gives the first name only: match the roster.
                local m = ns.Roster.Get(name)
                if not m and name then
                    for _, r in ipairs(ns.Roster.list) do
                        if r.name:sub(1, #name + 1) == name .. " " and (not UnitGUID or r.guid == UnitGUID(unit)) then
                            m = r
                            break
                        end
                    end
                end
                if m then Add(m.name, UnitIsGroupLeader(unit)) end
            end
        end
    end
    table.sort(names)
    local recorder
    if leader and ns.Sync.HasAddon(leader) then
        recorder = leader
    else
        for _, n in ipairs(names) do
            if ns.Sync.HasAddon(n) then recorder = n break end
        end
    end
    return names, recorder
end

function S.RaidTick()
    local inInstance, kind = IsInInstance()
    local info = inInstance and S.KINDS[kind]
    if not info or not IsInGroup() or not ns.Roster.loaded then
        session = nil
        return
    end
    local names, recorder = GroupInfo()
    if #names < info.min or not recorder or not ns.IsMe(recorder) then
        session = nil
        return
    end
    local zone = GetInstanceInfo and GetInstanceInfo() or GetRealZoneText() or "?"
    local now = ns.Now()
    if not session or session.d.z ~= zone or session.d.k ~= kind or now - session.d.e > RAID_GAP then
        session = { id = ns.Sync.NewId(), d = { t = now, e = now, z = zone, k = kind, p = {}, by = ns.PlayerName() }, saved = 0 }
    end
    local d = session.d
    local seen, added = {}, false
    for _, n in ipairs(d.p) do seen[n] = true end
    for _, n in ipairs(names) do
        if not seen[n] and #d.p < 40 then
            d.p[#d.p + 1] = n
            added = true
        end
    end
    d.e = now
    if added or now - session.saved >= RAID_SAVE then
        local copy = { t = d.t, e = d.e, z = d.z, k = d.k, by = d.by, p = {} }
        for i, n in ipairs(d.p) do copy.p[i] = n end
        if ns.Sync.Put(S.RAIDS, session.id, copy) then session.saved = now end
    end
end

C_Timer.NewTicker(RAID_TICK, function() S.RaidTick() end)

-- Raids in the last `days` days, newest first: { { id, d } }.
function S.RaidList(days)
    local limit = ns.Now() - (days or S.DAYS) * 86400
    local list = {}
    for id, d in ns.Sync.Each(S.RAIDS) do
        if d.t >= limit then list[#list + 1] = { id = id, d = d } end
    end
    table.sort(list, function(a, b) return a.d.t > b.d.t end)
    return list
end

-- Key under which a record counts: one per (day, instance) for raids,
-- one per (instance, half hour) for dungeons and battlegrounds.
local function RunKey(d)
    -- The place by map: players with another game language record another name.
    local place = ns.Data.PlaceID(d.z) or d.z
    if (d.k or "raid") == "raid" then return DayKey(d.t) .. "|" .. place end
    return place .. "|" .. math.floor(d.t / 1800)
end

-- Attendance per member over the last S.DAYS days:
-- { name, m, raid, party, pvp, Y, L, N, silent }, run counts by kind, number of events.
function S.Attendance()
    local now = ns.Now()
    local limit = now - S.DAYS * 86400
    local runs, perPlayer = {}, {}
    for kind in pairs(S.KINDS) do runs[kind], perPlayer[kind] = {}, {} end
    for _, item in ipairs(S.RaidList(S.DAYS)) do
        local kind = item.d.k or "raid"
        local key = RunKey(item.d)
        runs[kind][key] = true
        for _, n in ipairs(item.d.p) do
            perPlayer[kind][n] = perPlayer[kind][n] or {}
            perPlayer[kind][n][key] = true
        end
    end
    local counts = {}
    for kind in pairs(S.KINDS) do
        counts[kind] = 0
        for _ in pairs(runs[kind]) do counts[kind] = counts[kind] + 1 end
    end

    local E = ns.Events
    local past = {}
    for id, d in ns.Sync.Each(E.COLL) do
        if d.at >= limit and d.at <= now then past[#past + 1] = { id = id, d = d } end
    end

    local rows = {}
    for _, m in ipairs(ns.Roster.list) do
        local r = { name = m.name, m = m, Y = 0, L = 0, M = 0, N = 0, silent = 0, invited = 0 }
        for kind in pairs(S.KINDS) do
            r[kind] = 0
            for _ in pairs(perPlayer[kind][m.name] or {}) do r[kind] = r[kind] + 1 end
        end
        for _, ev in ipairs(past) do
            if ns.Audience.Includes(ev.d.aud, m.name) then
                r.invited = r.invited + 1
                local a = E.AnswerOf(ev.id, m.name)
                if a then r[a] = r[a] + 1 else r.silent = r.silent + 1 end
            end
        end
        rows[#rows + 1] = r
    end
    return rows, counts, #past
end
