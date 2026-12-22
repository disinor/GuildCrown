-- GuildCrown: how long each member has played.
--
-- 1. The whole time played, as /played shows it (collection "played", id = name:
--    { t = seconds, l = seconds at this level, at }). The game tells it only to
--    the character itself, so every copy asks for its own and shares it; members
--    without the addon have none.
-- 2. The last 30 days, for everyone, counted by watching the roster:
--
-- The game tells only who is online now, so somebody with the addon has to be
-- looking. Of the copies online one is the observer (the first by name, every
-- copy picks the same one): once a minute it adds the time passed to everyone
-- online in the roster. While nobody with the addon plays, nothing is counted.
--
-- Sync collection "ptime", id "YYYYMMDD|<observer>" (UTC day), written only by
-- that observer, so records never fight and the days are simply added up:
--   { s = minutes observed, p = "<id>:<minutes>,..." }
-- <id> is the last part of the character's GUID: three times shorter than a
-- name, and it survives a rename. Records older than KEEP days are dropped by
-- every copy for itself.

local _, ns = ...

local T = {}
ns.Playtime = T

T.COLL = "ptime"
T.DAYS = 30
local KEEP = 32
local TICK = 60
local SETTLE = 60           -- after login other copies must answer first
local SAVE = 15 * 60        -- share the numbers this often
local MIN_VERSION = "1.34.0" -- older copies do not observe
local MAX_BYTES = 20000

local function DayKey(t)
    return date("!%Y%m%d", t)
end

local function ShortId(m)
    return m and type(m.guid) == "string" and m.guid:match("([%w]+)$") or nil
end

local function Fresh(day)
    return day >= DayKey(ns.Now() - KEEP * 86400) and day <= DayKey(ns.Now() + 86400)
end

ns.Sync.Register(T.COLL, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        local day, by = id:match("^(%d%d%d%d%d%d%d%d)|(.+)$")
        if not day or by ~= author or not Fresh(day) then return false end
        return data == nil or (type(data) == "table" and type(data.s) == "number" and data.s >= 0 and data.s <= 1500
            and type(data.p) == "string" and #data.p <= MAX_BYTES and data.p:find("^[%w:,]*$") ~= nil)
    end,
})

local function Decode(p)
    local list = {}
    for id, minutes in p:gmatch("(%w+):(%d+),") do list[id] = tonumber(minutes) end
    return list
end

---------------------------------------------------------------------------
-- Observing
---------------------------------------------------------------------------

function T.IsObserver()
    local me = ns.PlayerName()
    if not me then return false end
    local need = ns.Sync.VersionNumber(MIN_VERSION)
    for name, p in pairs(ns.Sync.peers) do
        if name < me and ns.Roster.IsOnline(name) and ns.Sync.VersionNumber(p.ver) >= need then return false end
    end
    return true
end

-- What this character has counted today, in seconds; saved with the addon's
-- data, so a reload loses nothing: { day, s = observed, p = { [id] = seconds } }
local function State(day)
    local key, me = ns.GuildKey(), ns.PlayerName()
    if not key or not me then return nil end
    if type(GuildCrownSync) ~= "table" then GuildCrownSync = {} end
    if type(GuildCrownSync.playtime) ~= "table" then GuildCrownSync.playtime = {} end
    local all = GuildCrownSync.playtime
    key = key .. "|" .. me
    if type(all[key]) ~= "table" or (day and all[key].day ~= day) then
        all[key] = { day = day or DayKey(ns.Now()), s = 0, p = {} }
    end
    return all[key], me
end

-- Shares the numbers when they have changed.
function T.Save()
    local st, me = State(nil)
    if not st or not Fresh(st.day) or not ns.Roster.IsMember(me) then return end
    local id = st.day .. "|" .. me
    local old = ns.Sync.Get(T.COLL, id)
    -- The shared record may know more: the game crashed before saving ours.
    if old then
        st.s = math.max(st.s, old.s * 60)
        for pid, minutes in pairs(Decode(old.p)) do st.p[pid] = math.max(st.p[pid] or 0, minutes * 60) end
    end
    local parts = {}
    for pid, sec in pairs(st.p) do
        local minutes = math.floor(sec / 60 + 0.5)
        if minutes > 0 then parts[#parts + 1] = ("%s:%d,"):format(pid, minutes) end
    end
    if #parts == 0 then return end
    table.sort(parts)
    local d = { s = math.min(1440, math.floor(st.s / 60 + 0.5)), p = table.concat(parts) }
    if old and old.s == d.s and old.p == d.p then return end
    ns.Sync.Put(T.COLL, id, d)
end

local readyAt, lastTick, lastSave

function T.Tick()
    if not ns.Roster.loaded or not ns.GuildKey() then
        lastTick = nil
        return
    end
    local now = ns.Now()
    readyAt = readyAt or now + SETTLE
    local passed = lastTick and now - lastTick or 0
    lastTick = now
    if now < readyAt then return end
    if not lastSave then -- what the last session counted but did not share
        T.Save()
        lastSave = now
    end
    -- A long gap is a loading screen or a sleeping computer: who knows who was online.
    if passed > 0 and passed <= 3 * TICK and T.IsObserver() then
        local day = DayKey(now)
        local st = State(nil)
        if st and st.day ~= day then T.Save() end
        st = State(day)
        st.s = st.s + passed
        for _, m in ipairs(ns.Roster.list) do
            local pid = m.online and ShortId(m)
            if pid then st.p[pid] = (st.p[pid] or 0) + passed end
        end
    end
    if now - lastSave >= SAVE then
        lastSave = now
        T.Save()
    end
end

C_Timer.NewTicker(TICK, function() T.Tick() end)

-- Old days leave every copy by themselves (canWrite does not take them back).
local cleaned = false
ns.Listen("ROSTER", function()
    if cleaned or not ns.Roster.loaded then return end
    cleaned = true
    ns.Sync.Forget(T.COLL, function(id) return not Fresh(id:sub(1, 8)) end)
end)

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

local cache, cacheDay

ns.Listen("SYNC_CHANGED", function(coll) if coll == T.COLL then cache = nil end end)

-- { [id] = { today, week, month (minutes), days = days seen } }, and the minutes observed.
local function Totals()
    local today = DayKey(ns.Now())
    if cache and cacheDay == today then return cache end
    local weekFrom, monthFrom = DayKey(ns.Now() - 6 * 86400), DayKey(ns.Now() - (T.DAYS - 1) * 86400)
    local byDay, observed = {}, 0
    for id, d in ns.Sync.Each(T.COLL) do
        local day = id:sub(1, 8)
        if day >= monthFrom then
            observed = observed + d.s
            byDay[day] = byDay[day] or {}
            for pid, minutes in pairs(Decode(d.p)) do
                -- Two observers may overlap for a minute: never more than a day.
                byDay[day][pid] = math.min(1440, (byDay[day][pid] or 0) + minutes)
            end
        end
    end
    local list = {}
    for day, players in pairs(byDay) do
        for pid, minutes in pairs(players) do
            local r = list[pid] or { today = 0, week = 0, month = 0, days = 0 }
            list[pid] = r
            r.month, r.days = r.month + minutes, r.days + 1
            if day >= weekFrom then r.week = r.week + minutes end
            if day == today then r.today = r.today + minutes end
        end
    end
    cache, cacheDay = { list = list, observed = observed }, today
    return cache
end

-- { today, week, month, days } of a roster member, or nil while there is no data.
function T.Get(m)
    local pid = ShortId(m)
    return pid and Totals().list[pid] or nil
end

function T.Minutes(m)
    local r = T.Get(m)
    return r and r.month or 0
end

-- Hours somebody with the addon was watching during the last 30 days.
function T.ObservedHours()
    return math.floor(Totals().observed / 60 + 0.5)
end

-- "45 мин", "5,3 ч", "120 ч"
function T.Format(minutes)
    if minutes < 60 then return ("%d мин"):format(minutes) end
    if minutes < 6000 then return (("%.1f ч"):format(minutes / 60):gsub("%.", ",")) end
    return ("%d ч"):format(math.floor(minutes / 60 + 0.5))
end

function T.Text(m)
    local minutes = T.Minutes(m)
    return minutes > 0 and T.Format(minutes) or "|cff6a6255—|r"
end

---------------------------------------------------------------------------
-- The whole time played (/played)
---------------------------------------------------------------------------

T.PLAYED = "played"
local SHARE_EVERY = 3600
local LONGEST = 40 * 365 * 86400

ns.Sync.Register(T.PLAYED, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        if author ~= id or not ns.Roster.IsMember(author) then return false end
        local function Sec(v) return type(v) == "number" and v >= 0 and v <= LONGEST end
        return data == nil or (type(data) == "table" and Sec(data.t) and (data.l == nil or Sec(data.l))
            and type(data.at) == "number")
    end,
})

-- The chat prints the answer to every request: keep it quiet for ours only.
local muted
local function Unmute()
    for _, frame in ipairs(muted or {}) do frame:RegisterEvent("TIME_PLAYED_MSG") end
    muted = nil
end

function T.AskPlayed()
    if type(RequestTimePlayed) ~= "function" or muted then return end
    muted = {}
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local frame = _G["ChatFrame" .. i]
        if frame and frame.IsEventRegistered and frame:IsEventRegistered("TIME_PLAYED_MSG") then
            frame:UnregisterEvent("TIME_PLAYED_MSG")
            muted[#muted + 1] = frame
        end
    end
    C_Timer.After(10, Unmute) -- no answer: do not leave the chat deaf
    RequestTimePlayed()
end

ns.On("TIME_PLAYED_MSG", function(total, level)
    -- After every other listener of this event had its turn.
    if muted then C_Timer.After(0, Unmute) end
    local me = ns.PlayerName()
    if type(total) ~= "number" or not me or not ns.Roster.IsMember(me) then return end
    ns.Sync.Put(T.PLAYED, me, { t = math.floor(total), l = type(level) == "number" and math.floor(level) or nil, at = ns.Now() })
end)

local asked = false
ns.Listen("ROSTER", function()
    if asked or not ns.Roster.loaded then return end
    asked = true
    C_Timer.After(20, T.AskPlayed)
end)
C_Timer.NewTicker(SHARE_EVERY, function() if ns.Roster.loaded then T.AskPlayed() end end)

-- Seconds played in all, at this level, and when that was known; nil without data.
function T.Played(m)
    local d = ns.Sync.Get(T.PLAYED, m.name)
    if d then return d.t, d.l, d.at end
end

-- "10 д 4 ч", "5 ч", "45 мин"
function T.FormatLong(sec)
    local days, hours = math.floor(sec / 86400), math.floor(sec % 86400 / 3600)
    if days >= 100 or (days > 0 and hours == 0) then return ("%d д"):format(days) end
    if days > 0 then return ("%d д %d ч"):format(days, hours) end
    if hours > 0 then return ("%d ч"):format(hours) end
    return ("%d мин"):format(math.floor(sec / 60))
end

function T.PlayedText(m)
    local t = T.Played(m)
    return t and T.FormatLong(t) or "|cff6a6255—|r"
end

T.PLAYED_NOTE = "Всё время, наигранное персонажем (как /played). Игра сообщает его только самому игроку, "
    .. "поэтому оно известно у тех, у кого стоит GuildCrown 1.34 или новее."

T.NOTE = "Время считается, пока в игре есть хоть один игрок с GuildCrown 1.34 или новее."

-- For tooltips.
function T.Describe(m)
    local total, level = T.Played(m)
    local first = total and ("Наиграно всего: " .. T.FormatLong(total) .. (level and (", на этом уровне: " .. T.FormatLong(level)) or ""))
        or "Наиграно всего: неизвестно, у игрока нет GuildCrown 1.34"
    local r = T.Get(m)
    if not r then return first end
    return first .. "\n" .. ("По наблюдениям: сегодня %s, за 7 дней %s, за %d дней %s\nЗаходил дней: %d, в среднем %s в такой день"):format(
        T.Format(r.today), T.Format(r.week), T.DAYS, T.Format(r.month), r.days, T.Format(math.floor(r.month / r.days + 0.5)))
end
