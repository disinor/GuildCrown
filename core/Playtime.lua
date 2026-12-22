-- GuildCrown: how long each member has played.
--
-- 1. The whole time played, as /played shows it (collection "played", id = name:
--    { t = seconds, l = seconds at this level, at }). The game tells it only to
--    the character itself, so every copy asks for its own and shares it; members
--    without the addon have none.
-- 2. The recorded time, for everyone, counted by watching who comes and goes:
--
-- The game tells only who is online now, so somebody with the addon has to be
-- looking. Of the copies online one is the observer (the first by name, every
-- copy picks the same one): the chat lines about members coming online and going
-- offline give the exact moment, and once a minute the time passed is added to
-- everyone online. The roster is checked too: the lines can be switched off in
-- the game's settings. While nobody with the addon plays, nothing is counted.
--
-- Sync collection "ptime", id "YYYYMMDD|<observer>" (UTC day), written only by
-- that observer, so records never fight and the days are simply added up:
--   { s = minutes observed, p = "<id>:<minutes>,..." }
-- <id> is the last part of the character's GUID: three times shorter than a
-- name, and it survives a rename.
--
-- Sync collection "ptall", id "<observer>": everything that observer counted up
-- to the day u (included), so the whole recorded time outlives the days:
--   { u = "YYYYMMDD", f = first day, p = "<id>:<minutes>,..." }
-- A day older than KEEP days is dropped by every copy for itself once it is in
-- there; the whole time is "ptall" plus the days after u.

local _, ns = ...
local Tr = ns.Tr

local T = {}
ns.Playtime = T

T.COLL = "ptime"
T.ALL = "ptall"
T.DAYS = 30
local KEEP = 32
local KEEP_MOST = 400       -- days not summed up yet: their observer is away
local TICK = 60
local SETTLE = 60           -- after login other copies must answer first
local SAVE = 15 * 60        -- share the numbers this often
local MIN_VERSION = "1.34.0" -- older copies do not observe
local SUM_DELAY = 5 * 60    -- the other copies must send what they have first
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

-- Is a day's record still needed? Yes while it is fresh or not summed up.
local function Wanted(day, by)
    if Fresh(day) then return true end
    if day > DayKey(ns.Now()) or day < DayKey(ns.Now() - KEEP_MOST * 86400) then return false end
    local sum = ns.Sync.Get(T.ALL, by)
    return sum == nil or day > sum.u
end

ns.Sync.Register(T.ALL, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        if author ~= id or not ns.Roster.IsMember(author) then return false end
        local function Day(v) return type(v) == "string" and v:find("^%d%d%d%d%d%d%d%d$") ~= nil end
        return data == nil or (type(data) == "table" and Day(data.u) and Day(data.f)
            and data.u <= DayKey(ns.Now() + 86400) and type(data.p) == "string"
            and #data.p <= MAX_BYTES and data.p:find("^[%w:,]*$") ~= nil)
    end,
})

ns.Sync.Register(T.COLL, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        local day, by = id:match("^(%d%d%d%d%d%d%d%d)|(.+)$")
        if not day or by ~= author or not Wanted(day, by) then return false end
        return data == nil or (type(data) == "table" and type(data.s) == "number" and data.s >= 0 and data.s <= 1500
            and type(data.p) == "string" and #data.p <= MAX_BYTES and data.p:find("^[%w:,]*$") ~= nil)
    end,
})

local function Decode(p)
    local list = {}
    for id, minutes in p:gmatch("(%w+):(%d+),") do list[id] = tonumber(minutes) end
    return list
end

local function Encode(list)
    local parts = {}
    for id, minutes in pairs(list) do
        if minutes > 0 then parts[#parts + 1] = ("%s:%d,"):format(id, minutes) end
    end
    table.sort(parts)
    return table.concat(parts)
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
    local list = {}
    for pid, sec in pairs(st.p) do list[pid] = math.floor(sec / 60 + 0.5) end
    local d = { s = math.min(1440, math.floor(st.s / 60 + 0.5)), p = Encode(list) }
    if d.p == "" then return end
    if old and old.s == d.s and old.p == d.p then return end
    ns.Sync.Put(T.COLL, id, d)
end

-- Adds this character's finished days to its sum.
function T.SumUp()
    local me = ns.PlayerName()
    if not me or not ns.Roster.IsMember(me) then return end
    local today, sum = DayKey(ns.Now()), ns.Sync.Get(T.ALL, me)
    local upTo, first = sum and sum.u or "", sum and sum.f
    local list, last = Decode(sum and sum.p or ""), nil
    for id, d in ns.Sync.Each(T.COLL) do
        local day, by = id:sub(1, 8), id:sub(10)
        if by == me and day > upTo and day < today then
            for pid, minutes in pairs(Decode(d.p)) do list[pid] = (list[pid] or 0) + minutes end
            if not last or day > last then last = day end
            if not first or day < first then first = day end
        end
    end
    if not last then return end
    -- Those who left the guild are let go, or the record would grow forever.
    local here = {}
    for _, m in ipairs(ns.Roster.list) do
        local pid = ShortId(m)
        if pid then here[pid] = list[pid] end
    end
    ns.Sync.Put(T.ALL, me, { u = last, f = first, p = Encode(here) })
end

local readyAt, lastTick, lastSave, sumDay, lastLook
local mark = {}   -- [id] = the time of this online member is counted up to here
local said = {}   -- [id] = { on, at }: what the chat said, until the roster agrees

local function Online(m, pid, now)
    local s = said[pid]
    if s and (s.on == m.online or now - s.at > 3 * TICK) then
        said[pid] = nil
        s = nil
    end
    if s then return s.on end
    return m.online
end

-- Today's numbers; the day before is shared when a new one begins.
local function Today(now)
    local day = DayKey(now)
    local st = State(nil)
    if st and st.day ~= day then T.Save() end
    return State(day)
end

local function Watching(now)
    return lastTick and now - lastTick <= 3 * TICK and now >= readyAt and T.IsObserver()
end

-- A member came online or went offline, as the chat has just said.
function T.Seen(m, on)
    local pid = ShortId(m)
    if not pid then return end
    local now = ns.Now()
    if on then
        mark[pid] = mark[pid] or now
    else
        local from = mark[pid]
        mark[pid] = nil
        if from and now > from and now - from <= 3 * TICK and Watching(now) then
            local st = Today(now)
            if st then st.p[pid] = (st.p[pid] or 0) + now - from end
        end
    end
    said[pid] = { on = on, at = now }
    ns.Fire("MEMBER_SEEN", m, on)
end

-- "|Hplayer:%s|h[%s]|h has come online." -> a pattern
local function Pattern(text)
    if type(text) ~= "string" or not text:find("%%") then return nil end
    text = text:gsub("%%%d%$s", "%%s"):gsub("(%p)", "%%%1"):gsub("%%%%s", "(.+)")
    return "^" .. text .. "$"
end

ns.On("CHAT_MSG_SYSTEM", function(text)
    if (issecretvalue and issecretvalue(text)) or type(text) ~= "string" or not ns.Roster.loaded then return end
    for _, p in ipairs({ { ERR_FRIEND_ONLINE_SS, true }, { ERR_FRIEND_OFFLINE_S, false } }) do
        local pattern = Pattern(p[1])
        local a, b
        if pattern then a, b = text:match(pattern) end
        if a then
            -- Friends from other guilds get the same line: members only.
            local m = ns.Roster.Get(a) or ns.Roster.Get(b)
            if m then T.Seen(m, p[2]) end
            return
        end
    end
end)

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
    if sumDay ~= DayKey(now) and now >= readyAt + SUM_DELAY then
        T.Save() -- yesterday's last minutes
        T.SumUp()
        sumDay = DayKey(now)
    end
    -- A long gap is a loading screen or a sleeping computer: who knows who was online.
    local known = passed > 0 and passed <= 3 * TICK
    local st = known and T.IsObserver() and Today(now)
    if st then st.s = st.s + passed end
    -- Comings and goings that no chat line told about; the first look has
    -- nothing to compare with.
    local compare = lastLook and now - lastLook <= 3 * TICK
    lastLook = now
    for _, m in ipairs(ns.Roster.list) do
        local pid = ShortId(m)
        local on = pid and Online(m, pid, now)
        if pid and compare and on ~= (mark[pid] ~= nil) then ns.Fire("MEMBER_SEEN", m, on) end
        if on then
            -- From the login line, or since the last look when there was none.
            if st then st.p[pid] = (st.p[pid] or 0) + math.min(passed, now - (mark[pid] or 0)) end
            mark[pid] = now
        elseif pid then
            mark[pid] = nil
        end
    end
    if now - lastSave >= SAVE then
        lastSave = now
        T.Save()
    end
end

C_Timer.NewTicker(TICK, function() T.Tick() end)

-- Old days, once summed up, leave every copy (canWrite does not take them back).
local cleaned = false
ns.Listen("ROSTER", function()
    if cleaned or not ns.Roster.loaded then return end
    cleaned = true
    ns.Sync.Forget(T.COLL, function(id) return not Wanted(id:sub(1, 8), id:sub(10)) end)
end)

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

local cache, cacheDay

ns.Listen("SYNC_CHANGED", function(coll) if coll == T.COLL or coll == T.ALL then cache = nil end end)

-- { [id] = { today, week, month (minutes), days = days seen } }, the minutes
-- observed, the whole recorded time { [id] = minutes } and its first day.
local function Totals()
    local today = DayKey(ns.Now())
    if cache and cacheDay == today then return cache end
    local weekFrom, monthFrom = DayKey(ns.Now() - 6 * 86400), DayKey(ns.Now() - (T.DAYS - 1) * 86400)
    local byDay, observed, all, sums, first = {}, 0, {}, {}, nil
    local function Add(p)
        for pid, minutes in pairs(Decode(p)) do all[pid] = (all[pid] or 0) + minutes end
    end
    for by, d in ns.Sync.Each(T.ALL) do
        sums[by] = d.u
        Add(d.p)
        if not first or d.f < first then first = d.f end
    end
    for id, d in ns.Sync.Each(T.COLL) do
        local day = id:sub(1, 8)
        if day > (sums[id:sub(10)] or "") then Add(d.p) end
        if not first or day < first then first = day end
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
    cache, cacheDay = { list = list, observed = observed, all = all, first = first }, today
    return cache
end

-- { today, week, month, days } of a roster member, or nil while there is no data.
function T.Get(m)
    local pid = ShortId(m)
    return pid and Totals().list[pid] or nil
end

-- The whole recorded time in seconds, or nil.
function T.Recorded(m)
    local pid = ShortId(m)
    local minutes = pid and Totals().all[pid]
    return minutes and minutes * 60 or nil
end

-- "22.12.2026": the first day of the recorded time, or nil.
function T.Since()
    local y, m, d = (Totals().first or ""):match("^(%d%d%d%d)(%d%d)(%d%d)$")
    return y and ("%s.%s.%s"):format(d, m, y) or nil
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
    if minutes < 60 then return (Tr["%d мин"]):format(minutes) end
    if minutes < 6000 then
        local text = (Tr["%.1f ч"]):format(minutes / 60)
        return ns.LOCALE == "ru" and (text:gsub("%.", ",")) or text
    end
    return (Tr["%d ч"]):format(math.floor(minutes / 60 + 0.5))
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
    if days >= 100 or (days > 0 and hours == 0) then return (Tr["%d д"]):format(days) end
    if days > 0 then return (Tr["%d д %d ч"]):format(days, hours) end
    if hours > 0 then return (Tr["%d ч"]):format(hours) end
    return (Tr["%d мин"]):format(math.floor(sec / 60))
end

function T.PlayedText(m)
    local t = T.Played(m)
    return t and T.FormatLong(t) or "|cff6a6255—|r"
end

function T.RecordedText(m)
    local t = T.Recorded(m)
    return t and T.FormatLong(t) or "|cff6a6255—|r"
end

-- Which of the two the "Гильдия" page shows; the player's own choice.
function T.Mode()
    return type(GuildCrownDB) == "table" and GuildCrownDB.timeMode == "rec" and "rec" or "played"
end

function T.SetMode(mode)
    if type(GuildCrownDB) == "table" then GuildCrownDB.timeMode = mode end
end

function T.Shown(m)
    if T.Mode() == "rec" then return T.Recorded(m) end
    return (T.Played(m))
end

function T.ShownText(m)
    return T.Mode() == "rec" and T.RecordedText(m) or T.Mode() == "played" and T.PlayedText(m) or ""
end

T.PLAYED_NOTE = Tr["Всё время, наигранное персонажем (как /played). Игра сообщает его только самому игроку, "]
    .. Tr["поэтому оно известно у тех, у кого стоит GuildCrown 1.34 или новее."]

T.RECORDED_NOTE = Tr["Время в игре, записанное аддоном: от входа до выхода. Аддон самому игроку не нужен, но считать "]
    .. Tr["можно, только пока в игре есть хоть один человек с GuildCrown."]

T.NOTE = Tr["Записанное время считается, пока в игре есть хоть один игрок с GuildCrown 1.34 или новее."]

-- For tooltips.
function T.Describe(m)
    local total, level = T.Played(m)
    local first = total and (Tr["Наиграно всего: "] .. T.FormatLong(total) .. (level and (Tr[", на этом уровне: "] .. T.FormatLong(level)) or ""))
        or Tr["Наиграно всего: неизвестно, у игрока нет GuildCrown 1.34"]
    local r = T.Get(m)
    if not r then
        return T.Recorded(m) and (first .. Tr["\nЗаписано всего: "] .. T.RecordedText(m)) or first
    end
    first = first .. Tr["\nЗаписано всего: "] .. T.RecordedText(m) .. (T.Since() and (Tr[" (с "] .. T.Since() .. ")") or "")
    return first .. "\n" .. (Tr["Записано: сегодня %s, за 7 дней %s, за %d дней %s\nЗаходил дней: %d, в среднем %s в такой день"]):format(
        T.Format(r.today), T.Format(r.week), T.DAYS, T.Format(r.month), r.days, T.Format(math.floor(r.month / r.days + 0.5)))
end
