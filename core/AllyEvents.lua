-- GuildCrown: events and raids shown to allied guilds.
--
-- The event says to whom (core/Events.lua, field `al`): nil nobody, "all" every ally, or a
-- list of guild keys. The speaker of the guild (core/Allies.lua) sends each ally the whole
-- list of what is open to it, whenever it changes; the numbers of players alone at most
-- every five minutes. Allies see how many have signed up, not who, and sign up themselves: their
-- answers stay in their guild, whose speaker sends ours all of them for an event at once.
--   E  {n = our guild, h = number of this message, l = { item, ... }}   whisper to the ally's speaker
--      item { i = id, k = kind, a = start, x = title, z = note, lo, hi, gs, c = limits, b = who leads,
--             s = signed up, o = of them from the ally itself, w = size of the raid or 0 }
--   EK {n, h, un}   got it; un: you are not known to us, so it was not taken
--   S  {n, h, i = event, l = { { n, c, l, s, r }, ... }}   whisper back: name, class, level, gear score, answer
--   SK {n, h, i, un}   got it
-- Sync collections. The ally's side: "xev", id = guild key .. "|" .. event id: the item;
--   "xans", id = that id .. "|" .. player: { r, c, l, s, at }, the answer of a member.
-- Our side: "xin", id = event id .. "|" .. guild key: { g = guild, l = as in S }.

local _, ns = ...
local Tr = ns.Tr
local R, A, E = ns.Realm, ns.Allies, ns.Events

local X = {}
ns.AllyEvents = X

X.COLL, X.ANSWERS, X.GUESTS = "xev", "xans", "xin"
local GUESTS_MAX = 40        -- answers of one guild to one event
local KEEP = 7 * 86400       -- as the events themselves
local MAX = 10               -- events shown to one guild
local COUNT_GAP = 5 * 60     -- only the numbers have changed
local TRY_GAP, TRY_MAX = 60, 15 * 60
local AHEAD = 60 * 86400

local function Over(at)
    return ns.Now() > at + 3 * 3600 -- as E.IsPast
end

---------------------------------------------------------------------------
-- To whom: the field `al` of an event
---------------------------------------------------------------------------

-- Allies the addon can tell: { { key, name } }. One added by hand has no link with us.
function X.Guilds()
    local list = {}
    for key, d in ns.Sync.Each(A.COLL) do
        if d.st == "ally" then list[#list + 1] = { key = key, name = d.n } end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function X.ValidChoice(al)
    if al == nil or al == "all" then return true end
    if type(al) ~= "table" or #al == 0 or #al > 30 then return false end
    for _, key in ipairs(al) do if type(key) ~= "string" or #key > 160 then return false end end
    return true
end

function X.Reaches(al, key)
    if type(al) ~= "table" then return al == "all" end
    for _, k in ipairs(al) do if k == key then return true end end
    return false
end

-- "вся гильдия" is said elsewhere; this is only about the allies, or nil.
function X.Text(al)
    if al == "all" then return Tr["все союзники"] end
    if type(al) ~= "table" then return nil end
    local names = {}
    for _, key in ipairs(al) do
        local d = A.Get(key)
        if d and d.st == "ally" then names[#names + 1] = "«" .. d.n .. "»" end
    end
    return #names > 0 and table.concat(names, ", ") or nil
end

-- One string for one choice, to compare two.
function X.Choice(al)
    if type(al) ~= "table" then return al or "" end
    local keys = { unpack(al) }
    table.sort(keys)
    return table.concat(keys, "|")
end

---------------------------------------------------------------------------
-- What came from the allies
---------------------------------------------------------------------------

local function Text(v, letters)
    return type(v) == "string" and #v <= letters * 4 and not v:find("[%c|]")
end

local function Number(v, max)
    return type(v) == "number" and v >= 0 and v <= max
end

local function Valid(d)
    return type(d) == "table" and E.KIND_NAMES[d.k] ~= nil and type(d.a) == "number" and Text(d.x, 60) and d.x ~= ""
        and Text(d.z, 200) and Text(d.b, 40) and Number(d.s, 1000) and Number(d.w, 100) and (d.o == nil or Number(d.o, 1000))
        and ns.Audience.Valid({ k = "all", lo = d.lo, hi = d.hi, gs = d.gs, c = d.c })
end

ns.Sync.Register(X.COLL, {
    retry = true, openRelay = true,
    urgent = function(d) return type(d.a) == "number" and d.a > ns.Now() end,
    -- Any member's copy may be the one the ally has told, as with offers (core/Allies.lua).
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not id:find("^[^|]+|.") or not ns.Roster.IsMember(author) then return false end
        return data == nil or Valid(data)
    end,
})

-- The event and the name of the guild it comes from; nil when it is over or they are no ally now.
function X.Get(id)
    local d = id and ns.Sync.Get(X.COLL, id)
    local g = d and A.Get(id:match("^[^|]+"))
    if g and g.st == "ally" and not Over(d.a) then return d, g.n end
end

-- { { id, d, guild } } by time. kind: only this one.
function X.List(kind)
    local list = {}
    for id in ns.Sync.Each(X.COLL) do
        local d, guild = X.Get(id)
        if d and (not kind or d.k == kind) then list[#list + 1] = { id = id, d = d, guild = guild } end
    end
    table.sort(list, function(a, b)
        if a.d.a ~= b.d.a then return a.d.a < b.d.a end
        return a.id < b.id
    end)
    return list
end

-- "записались: 12 из 20"
function X.CountText(d)
    if d.w > 0 then return (Tr["записались: %d из %d"]):format(d.s, d.w) end
    return (Tr["записались: %d"]):format(d.s)
end

---------------------------------------------------------------------------
-- Answers of our members to an event of an ally
---------------------------------------------------------------------------

local function ValidPerson(p)
    return type(p) == "table" and (p.t == nil or type(p.t) == "number") and E.ANSWER_NAMES[p.r] ~= nil and Text(p.c, 10) and Number(p.l, 100) and Number(p.s, 99999)
end

ns.Sync.Register(X.ANSWERS, {
    retry = true, openRelay = true,
    urgent = function(_, id) return X.Get(id:match("^(.+)|[^|]+$")) ~= nil end,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        local xid, name = id:match("^([^|]+|[^|]+)|([^|]+)$")
        if data == nil then return author == name or not X.Get(xid) end -- what is over may be cleared by any copy
        return author == name and ValidPerson(data) and type(data.at) == "number" and (data.a == nil or type(data.a) == "number")
    end,
})

function X.AnswerOf(id, name)
    local d = ns.Sync.Get(X.ANSWERS, id .. "|" .. name)
    return d and d.r
end

-- Why the player cannot sign up, or nil.
function X.WhyNot(id)
    local d, me = X.Get(id), ns.PlayerName()
    if not d then return Tr["событие уже прошло"] end
    if X.AnswerOf(id, me) then return nil end
    return ns.Audience.WhyNot({ k = "all", lo = d.lo, hi = d.hi, gs = d.gs, c = d.c }, me)
end

function X.Answer(id, r)
    local why = X.WhyNot(id)
    if why then return false, (Tr["Вы не подходите: %s."]):format(why) end
    if not E.ANSWER_NAMES[r] then return false end
    local _, class = UnitClass("player")
    return ns.Sync.Put(X.ANSWERS, id .. "|" .. ns.PlayerName(), { r = r, c = class or "", l = UnitLevel("player") or 0,
        s = R.Int(ns.GS.UnitScore("player"), 99999), at = ns.Now(), a = X.Get(id).a })
end

local ORDER = { Y = 1, L = 2, M = 3, N = 4 }
-- Our members who have answered: { { n, c, l, s, r } }, those who come first.
function X.Answers(id)
    local list, prefix = {}, id .. "|"
    for aid, d in ns.Sync.Each(X.ANSWERS) do
        local name = aid:sub(1, #prefix) == prefix and aid:sub(#prefix + 1)
        if name and ns.Roster.IsMember(name) then list[#list + 1] = { n = name, c = d.c, l = d.l, s = d.s, r = d.r, t = d.at } end
    end
    table.sort(list, function(a, b)
        if a.r ~= b.r then return ORDER[a.r] < ORDER[b.r] end
        return a.n < b.n
    end)
    return list
end

-- Events of allies the player goes to, for the reminders (core/Events.lua).
function X.Promised()
    local list = {}
    for _, it in ipairs(X.List()) do
        local r = X.AnswerOf(it.id, ns.PlayerName())
        if r and r ~= "N" then list[#list + 1] = { id = it.id, d = { kind = it.d.k, title = it.d.x, at = it.d.a } } end
    end
    return list
end

---------------------------------------------------------------------------
-- Players of the allies signed up to an event of ours
---------------------------------------------------------------------------

ns.Sync.Register(X.GUESTS, {
    retry = true, openRelay = true,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not id:find("^[^|]+|[^|]+$") or not ns.Roster.IsMember(author) then return false end
        if data == nil then return true end
        if type(data) ~= "table" or not Text(data.g, 40) or type(data.l) ~= "table" or #data.l > GUESTS_MAX then return false end
        for _, p in ipairs(data.l) do if not ValidPerson(p) or not Text(p.n, 40) or p.n == "" then return false end end
        return true
    end,
})

-- { { name, guild, r, m } }; m: as a member of the roster, for lists made for those.
-- key: only this guild.
function X.Guests(id, d, key)
    local list, prefix, seen = {}, id .. "|", {}
    for gid, rec in ns.Sync.Each(X.GUESTS) do
        local from = gid:sub(1, #prefix) == prefix and gid:sub(#prefix + 1)
        local ally = from and (not key or key == from) and X.Reaches(d.al, from) and A.Get(from)
        if ally and ally.st == "ally" then
            for _, p in ipairs(rec.l) do
                if not ns.Roster.IsMember(p.n) and not seen[p.n] then
                    seen[p.n] = true
                    list[#list + 1] = { name = p.n, guild = ally.n, r = p.r, score = p.s,
                        m = { name = p.n, fullName = p.n, level = p.l, classFile = p.c, online = true } }
                end
            end
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Telling the allies
---------------------------------------------------------------------------

local function Item(id, d, key)
    local _, raid = ns.Raids.OfEvent(id)
    if raid and (raid.st == "done" or raid.st == "cancel") then return nil end
    local n, theirs = E.Signups(id, d), 0
    for _, p in ipairs(X.Guests(id, d, key)) do if p.r == "Y" or p.r == "L" then theirs = theirs + 1 end end
    local map = d.kind == "raid" and ns.Data.Raid(raid and raid.m or ns.Raids.MapForName(d.title))
    return { i = id, k = d.kind, a = d.at, x = R.Clean(d.title, 60), z = R.Clean(d.note, 200),
        lo = d.aud.lo, hi = d.aud.hi, gs = d.aud.gs, c = d.aud.c, b = E.LeadOf(id) or d.by, s = n.Y + n.L, o = theirs, w = map and map.size or 0 }
end

local function Items(key)
    local list = {}
    for _, it in ipairs(E.List()) do
        if #list < MAX and not it.past and X.Reaches(it.d.al, key) then list[#list + 1] = Item(it.id, it.d, key) end
    end
    return list
end

-- The list as text: all of it, and without the numbers of players.
local FIELDS = { "i", "k", "a", "x", "z", "lo", "hi", "gs", "c", "b", "w" }
local function Print(list)
    local core, all = {}, {}
    for _, it in ipairs(list) do
        for _, f in ipairs(FIELDS) do core[#core + 1] = tostring(it[f]) end
        all[#all + 1] = it.s .. ":" .. it.o
    end
    core = table.concat(core, "\n")
    return core .. "\n\n" .. table.concat(all, ","), core
end

-- Is it time to tell? last: the try before. No answer yet: again, less and less often.
local function Due(last, core)
    if not last or last.core ~= core then return true end
    return not last.ok and ns.Now() - last.at >= math.min(TRY_MAX, TRY_GAP * last.tries)
end

local number = 0
-- Sends msg to the speaker of the guild; what to remember of the try, or nil.
local function Send(to, msg, core, last)
    number = number + 1
    msg.n, msg.h = ns.GuildName(), ns.Now() * 100 + number % 100
    if not R.Whisper(to, msg) then return nil end
    return { core = core, at = ns.Now(), to = to, h = msg.h, tries = last and not last.ok and last.core == core and last.tries + 1 or 1 }
end

-- Who speaks for the ally now, if we know them.
local function SpeakerOf(key)
    local d, card = A.Get(key), R.Guild(key)
    if d and d.st == "ally" and not d.q and card and R.IsNear(key) and A.Knows(d, card.by) then return card.by end
end

-- For the groups (core/AllyGroups.lua).
X.Due, X.Send, X.SpeakerOf = Due, Send, SpeakerOf

local told = {} -- [guild] = { all, core, at, to, h, ok, tries }

local function Tell(key)
    local to = SpeakerOf(key)
    if not to then return end
    local list, last = Items(key), told[key]
    local all, core = Print(list)
    local counts = last and last.ok and last.all ~= all and ns.Now() - last.at >= COUNT_GAP
    if not counts and not Due(last, core) then return end
    local try = Send(to, { t = "E", l = list }, core, last)
    if try then
        try.all = all
        told[key] = try
    end
end

local signed = {} -- [id of their event] = the last try to tell the answers of our members
local function TellSigned(id, d)
    local to = SpeakerOf(id:match("^[^|]+"))
    if not to then return end
    local list, last, coming, parts = X.Answers(id), signed[id], 0, {}
    for i = #list, GUESTS_MAX + 1, -1 do list[i] = nil end
    for i, p in ipairs(list) do
        if p.r == "Y" or p.r == "L" then coming = coming + 1 end
        parts[i] = table.concat({ p.n, p.r, p.c, p.l, p.s }, ",")
    end
    if #list == 0 and not last and (d.o or 0) == 0 then return end
    -- They have said "got it" and still count otherwise: it is lost there, once more.
    if last and last.ok and (d.o or 0) ~= coming and ns.Now() - last.at >= TRY_MAX then last = nil end
    local gone, prefix = {}, id .. "|"
    for aid in ns.Sync.Each(X.ANSWERS) do
        local name = aid:sub(1, #prefix) == prefix and aid:sub(#prefix + 1)
        if name and not ns.Roster.IsMember(name) and #gone < GUESTS_MAX then gone[#gone + 1] = name end
    end
    table.sort(gone)
    local core = table.concat(parts, ";") .. "/" .. table.concat(gone, ",")
    if not Due(last, core) then return end
    signed[id] = Send(to, { t = "S", i = id:match("|(.+)$"), l = list, g = gone }, core, last) or signed[id]
end

local function TellAll()
    -- A copy that has not got all events yet would take back those it does not know.
    if not ns.Roster.loaded or not A.IsSpeaker() or not ns.Sync.Settled() then return end
    for key in pairs(told) do
        local d = A.Get(key)
        if not d or d.st ~= "ally" then told[key] = nil end
    end
    for _, g in ipairs(X.Guilds()) do Tell(g.key) end
    for id in pairs(signed) do if not X.Get(id) then signed[id] = nil end end
    for _, it in ipairs(X.List()) do TellSigned(it.id, it.d) end
end
C_Timer.NewTicker(20, TellAll)

R.On("EK", function(msg, sender, distribution)
    local key = distribution == "WHISPER" and R.Key(msg.n)
    local last = key and told[key]
    if last and last.to == sender and last.h == msg.h and not msg.un then last.ok = true end
end)

R.On("SK", function(msg, sender, distribution)
    local key = distribution == "WHISPER" and type(msg.i) == "string" and R.Key(msg.n)
    local last = key and signed[key .. "|" .. msg.i]
    if last and last.to == sender and last.h == msg.h and not msg.un then last.ok = true end
end)

---------------------------------------------------------------------------
-- Hearing them
---------------------------------------------------------------------------

local function Limit(v, max)
    v = R.Int(v, max)
    return v > 0 and v or nil
end

local function CleanItem(it)
    if type(it) ~= "table" or type(it.i) ~= "string" or not it.i:find("^[^%c|]+$") or #it.i > 64 then return nil end
    if type(it.a) ~= "number" or Over(it.a) or it.a > ns.Now() + AHEAD then return nil end
    local d = { k = it.k, a = math.floor(it.a), x = R.Clean(it.x, 60), z = R.Clean(it.z, 200), b = R.Clean(it.b, 40),
        lo = Limit(it.lo, 100), hi = Limit(it.hi, 100), gs = Limit(it.gs, 99999),
        c = type(it.c) == "string" and #it.c <= 100 and it.c:find("^[A-Z,]+$") and it.c or nil,
        s = R.Int(it.s, 1000), o = R.Int(it.o, 1000), w = R.Int(it.w, 100) }
    return Valid(d) and d or nil
end

local function SameItem(a, b)
    for _, f in ipairs({ "k", "a", "x", "z", "b", "lo", "hi", "gs", "c", "s", "o", "w" }) do
        if a[f] ~= b[f] then return false end
    end
    return true
end

R.On("E", function(msg, sender, distribution)
    if distribution ~= "WHISPER" or type(msg.l) ~= "table" or not ns.Roster.loaded or not A.IsShown() then return end
    local key = R.Key(msg.n)
    local d = key and A.Get(key)
    if not d or d.st ~= "ally" or not A.Knows(d, sender) then
        R.Whisper(sender, { t = "EK", n = ns.GuildName(), h = msg.h, un = true })
        return
    end
    local open = {}
    for i = 1, math.min(MAX, #msg.l) do
        local it = CleanItem(msg.l[i])
        if it then open[key .. "|" .. msg.l[i].i] = it end
    end
    local gone = {}
    for id in ns.Sync.Each(X.COLL) do
        if id:match("^[^|]+") == key and not open[id] then gone[#gone + 1] = id end
    end
    for _, id in ipairs(gone) do ns.Sync.Delete(X.COLL, id) end
    for id, it in pairs(open) do
        local old = ns.Sync.Get(X.COLL, id)
        if not old or not SameItem(old, it) then ns.Sync.Put(X.COLL, id, it) end
    end
    R.Whisper(sender, { t = "EK", n = ns.GuildName(), h = msg.h })
end)

-- Answers of an ally's players to an event of ours.
R.On("S", function(msg, sender, distribution)
    if distribution ~= "WHISPER" or type(msg.l) ~= "table" or type(msg.i) ~= "string" or msg.i:find("[%c|]") or #msg.i > 64 then return end
    -- Not everything is here yet: no answer, they try again.
    if not ns.Roster.loaded or not A.IsShown() or not ns.Sync.Settled() then return end
    local key = R.Key(msg.n)
    local ally = key and A.Get(key)
    local reply = { t = "SK", n = ns.GuildName(), h = msg.h, i = msg.i }
    if not ally or ally.st ~= "ally" or not A.Knows(ally, sender) then
        reply.un = true
        return R.Whisper(sender, reply)
    end
    local d = E.Get(msg.i)
    if d and X.Reaches(d.al, key) and not E.IsClosed(msg.i) then
        local list, have = {}, {}
        for i = 1, math.min(GUESTS_MAX, #msg.l) do
            local p = msg.l[i]
            local name = type(p) == "table" and R.Clean(p.n, 40) or ""
            if name ~= "" and not have[name] and E.ANSWER_NAMES[p.r] then
                have[name] = true
                list[#list + 1] = { n = name, c = R.Clean(p.c, 10), l = R.Int(p.l, 100), s = R.Int(p.s, 99999), r = p.r,
                    t = type(p.t) == "number" and math.min(math.floor(p.t), ns.Now()) or nil }
            end
        end
        local id = msg.i .. "|" .. key
        local old = ns.Sync.Get(X.GUESTS, id)
        -- Who tells it may have been away and not know the latest answers: an older answer does not
        -- replace a newer one, and a player goes only when named as one who has left their guild.
        local left, place = {}, {}
        for i = 1, math.min(GUESTS_MAX, type(msg.g) == "table" and #msg.g or 0) do left[R.Clean(msg.g[i], 40)] = true end
        for i, p in ipairs(list) do place[p.n] = i end
        for _, p in ipairs(old and old.l or {}) do
            local i = place[p.n]
            if i then
                if (p.t or 0) > (list[i].t or p.t or 0) then list[i] = p end
            elseif not left[p.n] and #list < GUESTS_MAX then list[#list + 1] = p end
        end
        local same = #(old and old.l or {}) == #list
        for i, p in ipairs(same and list or {}) do
            for k, v in pairs(p) do same = same and old.l[i][k] == v end
        end
        if not same then ns.Sync.Put(X.GUESTS, id, { g = ally.n, l = list }) end
    end
    R.Whisper(sender, reply)
end)

-- What is over, or of a guild that is no ally any more.
function X.Tidy()
    if not ns.Roster.loaded or not A.IsSpeaker() or not ns.Sync.Settled() then return end
    local old = {}
    for id in ns.Sync.Each(X.COLL) do if not X.Get(id) then old[#old + 1] = id end end
    for _, id in ipairs(old) do ns.Sync.Delete(X.COLL, id) end
    local answers, guests = {}, {}
    -- An event may vanish for a while: a copy with old data has spoken for the ally, or there are
    -- too many of them. The answers wait until its time has passed.
    for id, d in ns.Sync.Each(X.ANSWERS) do
        if not X.Get(id:match("^(.+)|[^|]+$")) and Over(d.a or d.at) then answers[#answers + 1] = id end
    end
    for _, id in ipairs(answers) do ns.Sync.Delete(X.ANSWERS, id) end
    for id in ns.Sync.Each(X.GUESTS) do
        local d = E.Get(id:match("^[^|]+"))
        if not d or ns.Now() - d.at > KEEP then guests[#guests + 1] = id end
    end
    for _, id in ipairs(guests) do ns.Sync.Delete(X.GUESTS, id) end
end
C_Timer.NewTicker(120, function() X.Tidy() end)

-- A new one is said once in the chat; those that come with the first sync are not news.
local known = {}
ns.Listen("SYNC_CHANGED", function(coll, id)
    if coll ~= X.COLL or not id then return end
    local d, guild = X.Get(id)
    if not d or known[id] then return end
    known[id] = true
    if ns.Sync.Settled() then
        ns.Print((Tr["союзная гильдия «%s» зовёт: %s, %s. Записаться: вкладка «События»."]):format(guild, d.x, E.WhenText(d.a)))
    end
end)
ns.Listen("ROSTER", function()
    if known.ready or not ns.Roster.loaded then return end
    known.ready = true
    for id in ns.Sync.Each(X.COLL) do known[id] = true end
end)
