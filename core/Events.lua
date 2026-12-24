-- GuildCrown events: raids, dungeons, PvP and gatherings with sign-up.
--
-- An event is a record of the "events" collection (id = Sync.NewId()):
--   title, kind ("raid" | "dungeon" | "pvp" | "other"), at — start time,
--   note, aud — audience (core/Audience.lua), by — author, t — created,
--   c — last asked again (E.AskAgain), nil if never
-- Sign-ups are records of "signup", id "<event>|<name>": { r = "Y" | "L" | "N", at }
-- written by the player, the event's author, or the auto-whisper sender.
-- Create: the "events" right. Edit / delete: the author or the guild master.
--
-- Reminders an hour and 15 minutes before the start are shown by every copy
-- itself, so nobody has to be online to send them.

local _, ns = ...
local Tr = ns.Tr

local E = {}
ns.Events = E

E.COLL = "events"
E.SIGNUP = "signup"
E.KINDS = {
    { key = "raid", text = Tr["Рейд"] },
    { key = "dungeon", text = Tr["Подземелье"] },
    { key = "pvp", text = "PvP" },
    { key = "other", text = Tr["Сбор"] },
}
E.KIND_NAMES = {}
for _, k in ipairs(E.KINDS) do E.KIND_NAMES[k.key] = k.text end
-- "M" (not sure) is refused by copies older than 1.46.0: there the player is silent.
E.ANSWERS = { "Y", "L", "M", "N" } -- in the order of the buttons
E.ANSWER_NAMES = { Y = Tr["Буду"], L = Tr["Опоздаю"], M = Tr["Не уверен"], N = Tr["Не смогу"] }
E.ANSWER_COLORS = { Y = { 0.35, 0.92, 0.30 }, L = { 1, 0.80, 0.18 }, M = { 0.45, 0.75, 1 }, N = { 0.95, 0.25, 0.18 } }
E.REMINDERS = { 3600, 900 }
local KEEP_DAYS = 7
local ANNOUNCE_GAP = 5 * 60 -- at least this long between two repeated questions about an event
local ASK_DAYS = 7 -- whisper players without the addon about events this close

local WEEKDAYS = { Tr["Вс"], Tr["Пн"], Tr["Вт"], Tr["Ср"], Tr["Чт"], Tr["Пт"], Tr["Сб"] }

function E.WhenText(at)
    local t = date("*t", at)
    return ("%s %02d.%02d %02d:%02d"):format(WEEKDAYS[t.wday], t.day, t.month, t.hour, t.min)
end

local FULL_WEEKDAYS = { Tr["Воскресенье"], Tr["Понедельник"], Tr["Вторник"], Tr["Среда"], Tr["Четверг"], Tr["Пятница"], Tr["Суббота"] }
local MONTHS = { Tr["января"], Tr["февраля"], Tr["марта"], Tr["апреля"], Tr["мая"], Tr["июня"], Tr["июля"], Tr["августа"],
    Tr["сентября"], Tr["октября"], Tr["ноября"], Tr["декабря"] }

-- "Вторник, 22 декабря, 20:00": where there is room. Whispers keep the short
-- form, because a long title and the date must fit into 255 bytes.
function E.DateText(at)
    local t = date("*t", at)
    return ("%s, %d %s, %02d:%02d"):format(FULL_WEEKDAYS[t.wday], t.day, MONTHS[t.month], t.hour, t.min)
end

-- "через 2 ч 15 мин" / "идёт" / "прошло"
function E.LeftText(at)
    local left = at - ns.Now()
    if left <= 0 then return left > -3 * 3600 and Tr["уже началось"] or Tr["прошло"] end
    local d, h, m = math.floor(left / 86400), math.floor(left % 86400 / 3600), math.ceil(left % 3600 / 60)
    if m == 60 then h, m = h + 1, 0 end
    if d > 0 then return (Tr["через %d д %d ч"]):format(d, h) end
    if h > 0 then return (Tr["через %d ч %d мин"]):format(h, m) end
    return (Tr["через %d мин"]):format(m)
end

local function Str(v, max, empty)
    return type(v) == "string" and (empty or v ~= "") and #v <= max * 2
end

function E.Valid(d)
    if type(d) ~= "table" or not Str(d.title, 60) or not E.KIND_NAMES[d.kind] then return false end
    if d.note ~= nil and not Str(d.note, 200, true) then return false end
    if d.c ~= nil and type(d.c) ~= "number" then return false end
    if not ns.Audience.Valid(d.aud) or type(d.by) ~= "string" then return false end
    return type(d.at) == "number" and type(d.t) == "number"
end

local function IsMaster(name)
    return ns.Roster.RankIndex(name) == 0
end

-- openRelay: a newcomer gets events from whoever answers the greeting, mostly a
-- member without the right; the author's own right is still checked.
ns.Sync.Register(E.COLL, {
    retry = true,
    openRelay = true,
    urgent = function(d) return type(d.at) == "number" and d.at > ns.Now() end,
    canWrite = function(author, data, old)
        if not ns.Roster.IsMember(author) then return false end
        local od = old and not old.x and old.d or nil
        if data == nil then
            if not od then return ns.Perms.Can(author, "events") end
            return od.by == author or IsMaster(author)
        end
        if not E.Valid(data) then return false end
        -- The guild master may have changed an event this copy has never seen.
        if not od then return IsMaster(author) or data.by == author and ns.Perms.Can(author, "events") end
        return data.by == od.by and (author == od.by or IsMaster(author))
    end,
})


ns.Sync.Register(E.SIGNUP, {
    retry = true,
    openRelay = true,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        local eid, name = id:match("^(.+)|([^|]+)$")
        if not eid then return false end
        if data ~= nil and (not E.ANSWER_NAMES[data.r] or type(data.at) ~= "number") then return false end
        if author == name or ns.Perms.Can(author, "announce") then return true end
        local d = ns.Sync.Get(E.COLL, eid)
        return d ~= nil and d.by == author
    end,
})

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function E.Get(id)
    return ns.Sync.Get(E.COLL, id)
end

function E.CanCreate()
    return ns.Perms.ICan("events")
end

function E.CanManage(d)
    local me = ns.PlayerName()
    return d ~= nil and (d.by == me or IsMaster(me))
end

function E.IsPast(d)
    return ns.Now() > d.at + 3 * 3600
end

-- Coming events by start time, then past ones (last week), newest first.
function E.List()
    local list = {}
    local limit = ns.Now() - KEEP_DAYS * 86400
    for id, d in ns.Sync.Each(E.COLL) do
        if d.at > limit then list[#list + 1] = { id = id, d = d, past = E.IsPast(d) } end
    end
    table.sort(list, function(a, b)
        if a.past ~= b.past then return not a.past end
        if a.past then return a.d.at > b.d.at end
        return a.d.at < b.d.at
    end)
    return list
end

function E.AnswerOf(id, name)
    local s = ns.Sync.Get(E.SIGNUP, id .. "|" .. name)
    return s and s.r
end

-- counts { Y, L, M, N, none }, and the members of the audience with their answers.
-- Whoever has answered stays in the list, also when the limits (level, gear
-- score) no longer fit them.
function E.Signups(id, d)
    local n = { Y = 0, L = 0, M = 0, N = 0, none = 0 }
    local list = {}
    for _, m in ipairs(ns.Roster.list) do
        local a = E.AnswerOf(id, m.name)
        if a or ns.Audience.Includes(d.aud, m.name) then
            n[a or "none"] = n[a or "none"] + 1
            list[#list + 1] = { name = m.name, m = m, r = a }
        end
    end
    local order = { Y = 1, L = 2, M = 3, N = 4 }
    table.sort(list, function(a, b)
        local oa, ob = order[a.r or ""] or 5, order[b.r or ""] or 5
        if oa ~= ob then return oa < ob end
        return a.name < b.name
    end)
    return n, list
end

---------------------------------------------------------------------------
-- Writing
---------------------------------------------------------------------------

local function Trim(text, limit)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[\r\n|]", " ")
    local count, cut = 0, #text
    for pos in text:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > limit then
            cut = pos - 1
            break
        end
    end
    return text:sub(1, cut)
end

-- fields: title, kind, at, note, aud. id = nil creates. Returns ok, err, id.
function E.Save(id, fields)
    local old = id and E.Get(id)
    if id and not old then return false, Tr["Событие не найдено."] end
    if not id and not E.CanCreate() then return false, Tr["Нет права «Создавать события»."] end
    local title = Trim(fields.title, 60)
    if title == "" then return false, Tr["Напишите название события."] end
    if not E.KIND_NAMES[fields.kind] then return false, Tr["Выберите вид события."] end
    if type(fields.at) ~= "number" then return false, Tr["Выберите день и время."] end
    if not old and fields.at < ns.Now() then return false, Tr["Это время уже прошло."] end
    local d = {
        title = title, kind = fields.kind, at = fields.at, note = Trim(fields.note, 200),
        aud = ns.Audience.Copy(fields.aud), by = old and old.by or ns.PlayerName(), t = old and old.t or ns.Now(),
        c = old and old.c or nil,
    }
    id = id or ns.Sync.NewId()
    local ok, err = ns.Sync.Put(E.COLL, id, d)
    return ok, err, id
end

function E.Delete(id)
    return ns.Sync.Delete(E.COLL, id)
end

-- Why the player cannot sign up; nil when they can. Whoever has answered may
-- change the answer even if the limits no longer fit.
function E.WhyNot(id, name)
    local d = E.Get(id)
    if not d then return Tr["событие удалено"] end
    if E.IsPast(d) then return Tr["событие уже прошло"] end
    if E.AnswerOf(id, name) then return nil end
    return ns.Audience.WhyNot(d.aud, name)
end

function E.Answer(id, name, r)
    local d = E.Get(id)
    if not d then return false, Tr["Событие не найдено."] end
    if E.IsPast(d) then return false, Tr["Событие уже прошло."] end
    if not E.AnswerOf(id, name) and not ns.Audience.Includes(d.aud, name) then return false, Tr["Это событие не для этого игрока."] end
    return ns.Sync.Put(E.SIGNUP, id .. "|" .. name, { r = r, at = ns.Now() })
end

---------------------------------------------------------------------------
-- Asking and reminding
---------------------------------------------------------------------------

local prompted = {} -- [id] = the event's `c` when the question was shown (0: none)

-- No answer yet, or "not sure" given before the event was announced again.
local function Unsettled(id, d, name)
    local s = ns.Sync.Get(E.SIGNUP, id .. "|" .. name)
    return not s or (s.r == "M" and s.at < (d.c or 0))
end

-- Coming events for the player that they have not answered.
function E.Unanswered()
    local me = ns.PlayerName()
    local list = {}
    for _, item in ipairs(E.List()) do
        if item.d.at > ns.Now() and ns.Audience.Includes(item.d.aud, me) and Unsettled(item.id, item.d, me) then
            list[#list + 1] = item
        end
    end
    return list
end

-- Those of them not shown this session (or asked about again since).
function E.Pending()
    local list = {}
    for _, item in ipairs(E.Unanswered()) do
        if (item.d.c or 0) > (prompted[item.id] or -1) then list[#list + 1] = item end
    end
    return list
end

function E.MarkPrompted(id)
    local d = E.Get(id)
    prompted[id] = d and d.c or 0
end

-- The text put into the announcement form for the event.
function E.AnnounceText(id)
    local d = E.Get(id)
    if not d then return "" end
    local n = E.Signups(id, d)
    local coming = n.Y + n.L
    local text = (Tr["%s «%s»: %s (%s), %s"]):format(E.KIND_NAMES[d.kind], d.title,
        E.WhenText(d.at), E.LeftText(d.at), ns.Audience.Text(d.aud))
    if text:sub(-1) ~= "." then text = text .. "." end
    if coming > 0 then text = text .. (Tr[" Записались: %d."]):format(coming) end
    text = (text .. Tr[" Запись в GuildCrown или мне в ЛС."]):gsub("|", " ")
    return text
end

-- Opens the question window once more for players with the addon who have not
-- answered; at most once in ANNOUNCE_GAP. Returns ok, err.
function E.AskAgain(id)
    local old = E.Get(id)
    if not old then return false, Tr["Событие не найдено."] end
    if not E.CanManage(old) then return false, Tr["Объявить может автор события или глава гильдии."] end
    if old.at <= ns.Now() then return false, Tr["Событие уже началось."] end
    local wait = (old.c or 0) + ANNOUNCE_GAP - ns.Now()
    if wait > 0 then
        ns.Sync.Resend(E.COLL, id) -- no second question, but whoever missed the event gets it
        return false, (Tr["Недавно спрашивали, подождите %d мин."]):format(math.ceil(wait / 60))
    end
    local d = {}
    for k, v in pairs(old) do d[k] = v end
    d.c = ns.Now()
    return ns.Sync.Put(E.COLL, id, d)
end

local function Reminded()
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.reminded = GuildCrownDB.reminded or {}
    return GuildCrownDB.reminded
end

-- Shows reminders that are due: an hour and 15 minutes before the start.
function E.CheckReminders()
    if not ns.Roster.loaded then return end
    local me, now = ns.PlayerName(), ns.Now()
    local done = Reminded()
    for _, item in ipairs(E.List()) do
        local d = item.d
        if d.at > now and ns.Audience.Includes(d.aud, me) and E.AnswerOf(item.id, me) ~= "N" then
            for i, before in ipairs(E.REMINDERS) do
                local key = item.id .. "@" .. before
                local nextBefore = E.REMINDERS[i + 1] or 0
                if not done[key] and now >= d.at - before and now < d.at - nextBefore then
                    done[key] = d.at
                    ns.Fire("EVENT_REMINDER", item.id, d, before)
                end
            end
        end
    end
    -- Forget reminders of events long gone.
    for key, at in pairs(done) do
        if type(at) ~= "number" or at < now - KEEP_DAYS * 86400 then done[key] = nil end
    end
end

C_Timer.NewTicker(20, function() E.CheckReminders() end)

ns.Whisper.AddSource("event", {
    Pending = function()
        local list = {}
        local now = ns.Now()
        for id, d in ns.Sync.Each(E.COLL) do
            if d.at > now and d.at - now < ASK_DAYS * 86400 then
                local need = ns.Audience.NeedText(d.aud)
                need = need and (" (" .. need .. ")") or "" -- short: a second whisper is needed past 255 bytes
                for _, m in ipairs(ns.Audience.Members(d.aud)) do
                    if not E.AnswerOf(id, m.name) then
                        list[#list + 1] = {
                            key = "event|" .. id, to = m.name, by = d.by,
                            label = ("%s «%s»"):format(E.KIND_NAMES[d.kind], d.title),
                            text = ("%s «%s»: %s%s."):format(E.KIND_NAMES[d.kind], d.title, E.WhenText(d.at), need),
                            -- "not sure" is last: digits of questions already sent keep their meaning
                            options = { Tr["буду"], Tr["опоздаю"], Tr["не смогу"], Tr["не уверен"] },
                        }
                    end
                end
            end
        end
        return list
    end,
    By = function(key)
        local d = E.Get(key:match("^event|(.+)$") or "")
        return d and d.by
    end,
    Answer = function(key, name, index)
        local id = key:match("^event|(.+)$")
        local r = ({ "Y", "L", "N", "M" })[index]
        if not id or not r or not E.Answer(id, name, r) then return false end
        return true, E.ANSWER_NAMES[r]
    end,
})
