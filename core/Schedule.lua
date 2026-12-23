-- GuildCrown schedule: when a member usually plays, and on which days and at what
-- time they would like to raid.
--
-- Sync collection "sched", id = the player:
--   { a, b = plays from hour a to hour b,
--     r, s = raids from hour r to hour s, d = "135" (days a raid starts, 1 = Monday) }
-- without r, s, d the player does not raid. Hours and days are kept in UTC and shown
-- by the clock of whoever looks, so players of different time zones agree.
-- Everybody writes their own, ranks with the right "roles" write anyone's.

local _, ns = ...
local Tr = ns.Tr

local S = { COLL = "sched" }
ns.Schedule = S

S.DAYS = { Tr["Пн"], Tr["Вт"], Tr["Ср"], Tr["Чт"], Tr["Пт"], Tr["Сб"], Tr["Вс"] }

function S.CanSet(name, by)
    by = by or ns.PlayerName()
    return by ~= nil and ns.Roster.IsMember(name) and (by == name or ns.Perms.Can(by, "roles"))
end

local function Hour(v)
    return type(v) == "number" and v % 1 == 0 and v >= 0 and v <= 23
end

local function Valid(d)
    if type(d) ~= "table" or not Hour(d.a) or not Hour(d.b) then return false end
    if d.r == nil and d.s == nil and d.d == nil then return true end
    return Hour(d.r) and Hour(d.s) and type(d.d) == "string" and #d.d <= 7 and d.d:find("^[1-7]+$") ~= nil
end

ns.Sync.Register(S.COLL, {
    openRelay = true,
    retry = true,
    canWrite = function(author, data, _, id)
        return S.CanSet(id, author) and (data == nil or Valid(data))
    end,
})

-- Hours between UTC and this computer's clock.
local function Offset()
    local now = ns.Now()
    local here, utc = date("*t", now), date("!*t", now)
    utc.isdst = here.isdst
    return math.floor((time(here) - time(utc)) / 3600 + 0.5)
end

-- The hour `h` and the days starting at it, moved by `by` hours.
local function MoveDays(h, days, by)
    local shift, moved = math.floor((h + by) / 24), {}
    for day in pairs(days) do moved[(day - 1 + shift) % 7 + 1] = true end
    return moved
end

-- By this computer's clock: { a, b, r, s, days = { [1..7] = true } } (r = nil: does
-- not raid), who filled it in and when; nil when nobody did.
function S.Get(name)
    local d, rec = ns.Sync.Get(S.COLL, name)
    if not d then return nil end
    local by = Offset()
    local t = { a = (d.a + by) % 24, b = (d.b + by) % 24, days = {} }
    if d.r then
        for day in d.d:gmatch("%d") do t.days[tonumber(day)] = true end
        t.days = MoveDays(d.r, t.days, by)
        t.r, t.s = (d.r + by) % 24, (d.s + by) % 24
    end
    return t, rec.a, math.floor(rec.v / 1000)
end

-- `t` as S.Get gives it. Returns ok, err.
function S.Set(name, t)
    if not t.a or not t.b then return false, Tr["Укажите основное время игры."] end
    local by = -Offset()
    local d = { a = (t.a + by) % 24, b = (t.b + by) % 24 }
    if not t.noRaid then
        if not next(t.days) then return false, Tr["Отметьте дни, удобные для рейда."] end
        if not t.r or not t.s then return false, Tr["Укажите удобное время рейда."] end
        local days = MoveDays(t.r, t.days, by)
        d.r, d.s, d.d = (t.r + by) % 24, (t.s + by) % 24, ""
        for day = 1, 7 do if days[day] then d.d = d.d .. day end end
    end
    return ns.Sync.Put(S.COLL, name, d)
end

-- Is `hour` between `from` and `to`? 22-2 goes over midnight, 20-20 is all day.
local function Within(hour, from, to)
    local length = (to - from) % 24
    return (hour - from) % 24 < (length == 0 and 24 or length)
end

function S.Plays(t, hour)
    return Within(hour, t.a, t.b)
end

-- Can the player raid on `day` at `hour`? Either may be nil: any. The hours after
-- midnight belong to the raid of the evening before.
function S.Raids(t, day, hour)
    if not t.r then return false end
    if not hour then return day == nil or t.days[day] == true end
    if not Within(hour, t.r, t.s) then return false end
    if not day then return true end
    if hour < t.r then day = (day - 2) % 7 + 1 end
    return t.days[day] == true
end

function S.DaysText(t)
    local list = {}
    for day, text in ipairs(S.DAYS) do if t.days[day] then list[#list + 1] = text end end
    return #list == 7 and Tr["ежедневно"] or table.concat(list, " ")
end

function S.HoursText(from, to)
    if from == to then return Tr["круглые сутки"] end
    return ("%d:00-%d:00"):format(from, to)
end

-- "18-23, РТ: Пн Ср 20-23", or nil.
function S.Text(name)
    local t = S.Get(name)
    if not t then return nil end
    local play = t.a == t.b and Tr["круглые сутки"] or ("%d-%d"):format(t.a, t.b)
    if not t.r then return play .. Tr[", в рейды не ходит"] end
    return (Tr["%s, РТ: %s %s"]):format(play, S.DaysText(t), t.r == t.s and "" or ("%d-%d"):format(t.r, t.s))
end

---------------------------------------------------------------------------
-- Asking the player
---------------------------------------------------------------------------

local LATER = 20 * 3600

-- Should this copy ask its player now? Not when somebody has filled it in for them.
function S.ShouldAsk()
    local me = ns.PlayerName()
    if not ns.Roster.loaded or not me or not ns.Roster.IsMember(me) or ns.Sync.Get(S.COLL, me) then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    local db = GuildCrownDB
    return type(db) == "table" and not db.schedNever and ns.Now() - (db.schedLater or 0) >= LATER
end

function S.Later()
    GuildCrownDB.schedLater = ns.Now()
end

function S.Never()
    GuildCrownDB.schedNever = true
end
