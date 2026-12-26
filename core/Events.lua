-- GuildCrown events: raids, dungeons, PvP and gatherings with sign-up.
--
-- An event is a record of the "events" collection (id = Sync.NewId()):
--   title, kind ("raid" | "dungeon" | "pvp" | "other"), at — start time,
--   note, aud — audience (core/Audience.lua), by — author, t — created,
--   c — last asked again (E.AskAgain), nil if never
-- Sign-ups are records of "signup", id "<event>|<name>": { r = "Y" | "L" | "N", at }
-- written by the player, the event's author, or the auto-whisper sender.
-- Who leads the event is a record of "evlead", id = the event: { n = name }: the raid leader
-- of a raid (must be named, needs the "raids" right), the one in charge of any other event
-- (may be nobody). Apart from the event, because officers may change it too, and copies
-- older than 1.49.0 would refuse an event written by them. Once a raid record is linked
-- to the event (raid/Session.lua), its lead counts instead.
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
E.LEAD = "evlead"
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

-- The words of the sign-up list, the same on the "События" and "Рейды" pages.
function E.AnswerText(r)
    local c = E.ANSWER_COLORS[r] or { 0.64, 0.59, 0.50 }
    local function Byte(v) return math.floor(v * 255 + 0.5) end
    return ("|cff%02x%02x%02x%s|r"):format(Byte(c[1]), Byte(c[2]), Byte(c[3]), E.ANSWER_NAMES[r] or Tr["Нет ответа"])
end

function E.CountsText(n)
    return (Tr["Буду |cff59eb4d%d|r   Опоздаю |cffffcc2e%d|r   Не уверены |cff73bfff%d|r   Не смогу |cfff24030%d|r   Нет ответа %d"])
        :format(n.Y, n.L, n.M, n.N, n.none)
end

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

-- `al`: the allies who see the event (core/AllyEvents.lua): nil, "all" or guild keys.
function E.Valid(d)
    if type(d) ~= "table" or not Str(d.title, 60) or not E.KIND_NAMES[d.kind] then return false end
    if d.note ~= nil and not Str(d.note, 200, true) then return false end
    if d.c ~= nil and type(d.c) ~= "number" then return false end
    if not ns.AllyEvents.ValidChoice(d.al) then return false end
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
    attached = function(id)
        return { [E.SIGNUP] = E.SignupIds(id), [E.LEAD] = ns.Sync.Raw(E.LEAD, id) and { id } or {} }
    end,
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


-- urgent: whoever logs in later must see the answers together with the event, not
-- after everything else the guild has stored.
ns.Sync.Register(E.SIGNUP, {
    retry = true,
    openRelay = true,
    urgent = function(_, id)
        local d = ns.Sync.Get(E.COLL, id:match("^(.+)|[^|]+$") or "")
        return d ~= nil and d.at > ns.Now()
    end,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        local eid, name = id:match("^(.+)|([^|]+)$")
        if not eid then return false end
        if data ~= nil and (not E.ANSWER_NAMES[data.r] or type(data.at) ~= "number") then return false end
        -- "raids": whoever runs raids marks the players who answered in another way.
        if author == name or ns.Perms.Can(author, "announce") or ns.Perms.Can(author, "raids") then return true end
        local d = ns.Sync.Get(E.COLL, eid)
        return d ~= nil and d.by == author
    end,
})

ns.Sync.Register(E.LEAD, {
    retry = true,
    openRelay = true,
    urgent = function(_, id)
        local d = ns.Sync.Get(E.COLL, id)
        return d ~= nil and d.at > ns.Now()
    end,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        if data ~= nil and not Str(data.n, 60) then return false end
        if IsMaster(author) or ns.Perms.Can(author, "officer") then return true end
        local d = ns.Sync.Get(E.COLL, id)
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

-- May the players no longer answer? A raid that starts late stays open until it is begun,
-- for a day at most.
function E.IsClosed(id)
    local d = E.Get(id)
    if not d then return true end
    if not E.IsPast(d) then return false end
    local _, raid = ns.Raids.OfEvent(id)
    return not (raid and raid.st == "plan" and ns.Now() < d.at + 86400)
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
-- score) no longer fit them. After them the players of allied guilds who have signed up
-- (core/AllyEvents.lua): { name, r, guild, score, m = a stand-in for the roster's record }.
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
    if d.al then
        for _, item in ipairs(ns.AllyEvents.Guests(id, d)) do
            n[item.r] = n[item.r] + 1
            list[#list + 1] = item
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
-- Who leads the event
---------------------------------------------------------------------------

function E.LeadTitle(kind)
    return kind == "raid" and Tr["Рейд-лидер"] or Tr["Ответственный"]
end

function E.CanLead(kind, name)
    if not ns.Roster.IsMember(name) then return false end
    return kind ~= "raid" or ns.Perms.Can(name, "raids")
end

-- The name, or nil. Whoever left the guild leads nothing.
function E.LeadOf(id)
    local _, raid = ns.Raids.OfEvent(id)
    if raid then return raid.lead end
    local r = ns.Sync.Get(E.LEAD, id)
    return r and ns.Roster.IsMember(r.n) and r.n or nil
end

-- The author, the guild master and the officers; for a raid record also its lead.
function E.CanSetLead(id)
    local d = E.Get(id)
    if not d then return false end
    local _, raid = ns.Raids.OfEvent(id)
    if raid then return ns.Raids.CanSetLead(raid) end
    if E.IsPast(d) then return false end
    return E.CanManage(d) or ns.Perms.ICan("officer")
end

-- name = nil: nobody (not for a raid). Returns ok, err.
function E.SetLead(id, name)
    local d = E.Get(id)
    if not d then return false, Tr["Событие не найдено."] end
    if name == E.LeadOf(id) then return true end
    if not E.CanSetLead(id) then return false, Tr["Недостаточно прав."] end
    if not name then
        if d.kind == "raid" then return false, Tr["Выберите рейд-лидера."] end
        return ns.Sync.Delete(E.LEAD, id)
    end
    if not E.CanLead(d.kind, name) then return false, name .. Tr[" не может проводить рейды: нет права."] end
    local rid = ns.Raids.OfEvent(id)
    if rid then return ns.Raids.SetLead(rid, name) end
    return ns.Sync.Put(E.LEAD, id, { n = name })
end

---------------------------------------------------------------------------
-- Catching up on the answers of one event: the copy that shows it asks the guild,
-- and the copies that have other answers send theirs.
--   su_ask  {e = event, h = hash of the answers here}   guild
--   su_take {e, to, h}   guild: I send mine to `to`; whoever has the same stays quiet
---------------------------------------------------------------------------

local ASK_GAP = 3 * 60     -- one question about an event per this long
local TAKERS = 3           -- at most so many copies answer one question
local askedAt = {}         -- [event] = when this copy asked
local offers = {}          -- [event \n player] = { h = our hash, takers = n }

-- Ids of all answers to the event, sorted.
function E.SignupIds(id)
    local ids, prefix = {}, id .. "|"
    for sid in ns.Sync.Each(E.SIGNUP) do
        if sid:sub(1, #prefix) == prefix then ids[#ids + 1] = sid end
    end
    table.sort(ids)
    return ids
end

local function SignupHash(ids)
    local h = 5381
    for _, sid in ipairs(ids) do
        local rec = ns.Sync.Raw(E.SIGNUP, sid)
        local text = sid .. ":" .. rec.v .. ":" .. rec.a
        for i = 1, #text do h = (h * 33 + text:byte(i)) % 4294967296 end
    end
    return h
end

-- Called whenever a page shows the event.
function E.CatchUp(id)
    local d = E.Get(id)
    if not d or E.IsPast(d) or not ns.Roster.loaded then return end
    if askedAt[id] and ns.Now() - askedAt[id] < ASK_GAP then return end
    askedAt[id] = ns.Now()
    ns.Sync.SendGuild("su_ask", { e = id, h = SignupHash(E.SignupIds(id)) })
end

-- For the auto-whisper: has the guild been asked about the answers lately, with time for
-- them to come? Asks when it has not.
local FRESH_FOR, FRESH_WAIT = 10 * 60, 20
function E.AnswersFresh(id)
    local age = askedAt[id] and ns.Now() - askedAt[id]
    if not age or age >= FRESH_FOR then
        E.CatchUp(id)
        return false
    end
    return age >= FRESH_WAIT
end

ns.Sync.OnDirect("su_ask", function(sender, p)
    if type(p) ~= "table" or type(p.e) ~= "string" then return end
    local id, key = p.e, p.e .. "\n" .. sender
    local ids = E.SignupIds(id)
    if #ids == 0 or offers[key] or SignupHash(ids) == p.h then return end
    local offer = { h = SignupHash(ids), takers = 0 }
    offers[key] = offer
    C_Timer.After(0.3 + math.random() * 4, function()
        if offers[key] ~= offer then return end
        offers[key] = nil
        ns.Sync.SendGuild("su_take", { e = id, to = sender, h = offer.h })
        ns.Sync.PushTo(sender, E.SIGNUP, E.SignupIds(id))
    end)
end)

ns.Sync.OnDirect("su_take", function(_, p)
    if type(p) ~= "table" or type(p.e) ~= "string" or type(p.to) ~= "string" then return end
    local key = p.e .. "\n" .. p.to
    local offer = offers[key]
    if not offer then return end
    offer.takers = offer.takers + 1
    if offer.h == p.h or offer.takers >= TAKERS then offers[key] = nil end
end)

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

-- fields: title, kind, at, note, aud, lead, allies ("" for nobody; nil keeps the old). id = nil creates. Returns ok, err, id.
-- lead: a name, "" for nobody; nil keeps the old one, a new raid gets the player.
function E.Save(id, fields)
    local old = id and E.Get(id)
    if id and not old then return false, Tr["Событие не найдено."] end
    if not id and not E.CanCreate() then return false, Tr["Нет права «Создавать события»."] end
    local title = Trim(fields.title, 60)
    if title == "" then return false, Tr["Напишите название события."] end
    if not E.KIND_NAMES[fields.kind] then return false, Tr["Выберите вид события."] end
    if type(fields.at) ~= "number" then return false, Tr["Выберите день и время."] end
    if not old and fields.at < ns.Now() then return false, Tr["Это время уже прошло."] end
    local me, lead = ns.PlayerName(), fields.lead
    if lead == nil then
        lead = old and E.LeadOf(id) or not old and fields.kind == "raid" and me or ""
    end
    if fields.kind == "raid" and not (old and lead == E.LeadOf(id)) then
        if lead == "" then return false, Tr["Выберите рейд-лидера."] end
        if not E.CanLead("raid", lead) then return false, lead .. Tr[" не может проводить рейды: нет права."] end
    end
    local allies = fields.allies
    if allies == nil then allies = old and old.al or "" end
    local d = {
        al = allies ~= "" and allies or nil,
        title = title, kind = fields.kind, at = fields.at, note = Trim(fields.note, 200),
        aud = ns.Audience.Copy(fields.aud), by = old and old.by or ns.PlayerName(), t = old and old.t or ns.Now(),
        c = old and old.c or nil,
    }
    id = id or ns.Sync.NewId()
    local ok, err = ns.Sync.Put(E.COLL, id, d)
    if ok then ok, err = E.SetLead(id, lead ~= "" and lead or nil) end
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
    if E.IsClosed(id) then return Tr["событие уже прошло"] end
    if E.AnswerOf(id, name) then return nil end
    return ns.Audience.WhyNot(d.aud, name)
end

function E.Answer(id, name, r)
    local d = E.Get(id)
    if not d then return false, Tr["Событие не найдено."] end
    if E.IsClosed(id) then return false, Tr["Событие уже прошло."] end
    if not E.AnswerOf(id, name) and not ns.Audience.Includes(d.aud, name) then return false, Tr["Это событие не для этого игрока."] end
    return ns.Sync.Put(E.SIGNUP, id .. "|" .. name, { r = r, at = ns.Now() })
end

-- May this player write down the answers of others? Also after the event, while it is kept:
-- to put the record right.
function E.CanMark(id)
    local d = E.Get(id)
    if not d or ns.Now() > d.at + KEEP_DAYS * 86400 then return false end
    return E.CanManage(d) or ns.Perms.ICan("announce") or ns.Perms.ICan("raids")
end

-- Writes down the answer of `name` by hand, also when the limits of the event do not
-- fit them; r = nil takes the answer away. Returns ok, err.
function E.Mark(id, name, r)
    local d = E.Get(id)
    if not d then return false, Tr["Событие не найдено."] end
    if not E.CanMark(id) then return false, Tr["Недостаточно прав."] end
    if not ns.Roster.IsMember(name) then return false, Tr["Игрок не в гильдии."] end
    if not r then return ns.Sync.Delete(E.SIGNUP, id .. "|" .. name) end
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
    local items = ns.AllyEvents.Promised()
    for _, item in ipairs(E.List()) do
        if ns.Audience.Includes(item.d.aud, me) and E.AnswerOf(item.id, me) ~= "N" then items[#items + 1] = item end
    end
    for _, item in ipairs(items) do
        local d = item.d
        if d.at > now then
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
    Fresh = function(key)
        return E.AnswersFresh(key:match("^event|(.+)$"))
    end,
    Answer = function(key, name, index)
        local id = key:match("^event|(.+)$")
        local r = ({ "Y", "L", "N", "M" })[index]
        if not id or not r or not E.Answer(id, name, r) then return false end
        return true, E.ANSWER_NAMES[r]
    end,
})
