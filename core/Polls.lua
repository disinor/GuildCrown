-- GuildCrown polls.
--
-- A poll is a record of the "polls" collection (id = Sync.NewId()):
--   q    — question,  o — options (2..6),  multi — several answers allowed,
--   priv — seen only by its audience, its author and the guild master; others do not
--          find it in the window (copies older than 1.46.0 show it to everyone),
--   anon — show only the numbers, not who answered what,
--   aud  — audience (core/Audience.lua),  by — author,  t — created,
--   e    — ends at,  closed — ended early by its author,
--   r    — asked again at: those who have not voted get the question once more
-- Votes are records of "votes", id "<poll>|<name>": { c = { option, ... }, at }
-- written by the player; by the auto-whisper sender for a player without the addon (who
-- answers with one digit); or by the poll's author or the guild master (P.VoteFor).
-- Create: the "polls" right. Close / delete: the author or the guild master.
-- "Anonymous" and `priv` only hide things in the window: every copy keeps the votes,
-- since each copy has to count them.

local _, ns = ...
local Tr = ns.Tr

local P = {}
ns.Polls = P

P.COLL = "polls"
P.VOTES = "votes"
P.MAX_OPTIONS = 6
P.DURATIONS = {
    { value = 3600, text = Tr["1 час"] },
    { value = 6 * 3600, text = Tr["6 часов"] },
    { value = 86400, text = Tr["1 день"] },
    { value = 3 * 86400, text = Tr["3 дня"] },
    { value = 7 * 86400, text = Tr["7 дней"] },
}
local KEEP_DAYS = 30

local function Str(v, max)
    return type(v) == "string" and v ~= "" and #v <= max * 2
end

function P.Valid(d)
    if type(d) ~= "table" or not Str(d.q, 150) or type(d.o) ~= "table" then return false end
    if #d.o < 2 or #d.o > P.MAX_OPTIONS then return false end
    for _, o in ipairs(d.o) do if not Str(o, 40) then return false end end
    if d.multi ~= nil and type(d.multi) ~= "boolean" then return false end
    if d.anon ~= nil and type(d.anon) ~= "boolean" then return false end
    if d.priv ~= nil and type(d.priv) ~= "boolean" then return false end
    if d.closed ~= nil and type(d.closed) ~= "boolean" then return false end
    if not ns.Audience.Valid(d.aud) or type(d.by) ~= "string" then return false end
    if d.r ~= nil and type(d.r) ~= "number" then return false end
    return type(d.t) == "number" and type(d.e) == "number"
end

local function IsMaster(name)
    return ns.Roster.RankIndex(name) == 0
end

ns.Sync.Register(P.COLL, {
    retry = true,
    canWrite = function(author, data, old)
        if not ns.Roster.IsMember(author) then return false end
        local od = old and not old.x and old.d or nil
        if data == nil then
            if not od then return ns.Perms.Can(author, "polls") end
            return od.by == author or IsMaster(author)
        end
        if not P.Valid(data) then return false end
        if not od then return data.by == author and ns.Perms.Can(author, "polls") end
        return data.by == od.by and (author == od.by or IsMaster(author))
    end,
})

local function ValidChoice(c, d)
    if type(c) ~= "table" or #c < 1 or #c > P.MAX_OPTIONS then return false end
    local seen = {}
    for _, i in ipairs(c) do
        if type(i) ~= "number" or i % 1 ~= 0 or i < 1 or i > (d and #d.o or P.MAX_OPTIONS) or seen[i] then
            return false
        end
        seen[i] = true
    end
    return not d or d.multi or #c == 1
end

ns.Sync.Register(P.VOTES, {
    retry = true,
    openRelay = true,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        local pid, name = id:match("^(.+)|([^|]+)$")
        if not pid then return false end
        local d = ns.Sync.Get(P.COLL, pid)
        if author ~= name and not ns.Perms.Can(author, "announce") and not (d and d.by == author) then return false end
        if data == nil then return true end
        if d and not ns.Audience.Includes(d.aud, name) then return false end
        return type(data.at) == "number" and ValidChoice(data.c, d)
    end,
})

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function P.Get(id)
    return ns.Sync.Get(P.COLL, id)
end

function P.IsOpen(d)
    return d ~= nil and not d.closed and ns.Now() < d.e
end

function P.CanCreate()
    return ns.Perms.ICan("polls")
end

function P.CanManage(d)
    local me = ns.PlayerName()
    return d ~= nil and (d.by == me or IsMaster(me))
end

-- May the player look at the poll?
function P.CanSee(d)
    return d ~= nil and (not d.priv or P.CanManage(d) or ns.Audience.Includes(d.aud, ns.PlayerName()))
end

-- The polls the player may see: open ones first (ending soonest first), then ended
-- ones, newest first.
function P.List()
    local list = {}
    local limit = ns.Now() - KEEP_DAYS * 86400
    for id, d in ns.Sync.Each(P.COLL) do
        if d.e > limit and P.CanSee(d) then list[#list + 1] = { id = id, d = d, open = P.IsOpen(d) } end
    end
    table.sort(list, function(a, b)
        if a.open ~= b.open then return a.open end
        if a.open then return a.d.e < b.d.e end
        return a.d.t > b.d.t
    end)
    return list
end

function P.VoteOf(id, name)
    local v = ns.Sync.Get(P.VOTES, id .. "|" .. name)
    return v and v.c
end

-- counts[i], voters = { { name, c } }, total voters, audience size.
function P.Results(id, d)
    local counts = {}
    for i = 1, #d.o do counts[i] = 0 end
    local voters = {}
    local prefix = id .. "|"
    for vid, v in ns.Sync.Each(P.VOTES) do
        if vid:sub(1, #prefix) == prefix and type(v.c) == "table" then
            local name = vid:sub(#prefix + 1)
            voters[#voters + 1] = { name = name, c = v.c }
            for _, i in ipairs(v.c) do
                if counts[i] then counts[i] = counts[i] + 1 end
            end
        end
    end
    table.sort(voters, function(a, b) return a.name < b.name end)
    return counts, voters, #voters, #ns.Audience.Members(d.aud)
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

-- fields: q, o (list of strings, blanks skipped), multi, anon, priv, aud, dur. Returns ok, err, id.
function P.Create(fields)
    if not P.CanCreate() then return false, Tr["Нет права «Создавать опросы»."] end
    local q = Trim(fields.q, 150)
    if q == "" then return false, Tr["Напишите вопрос."] end
    local o = {}
    for _, text in ipairs(fields.o or {}) do
        text = Trim(text, 40)
        if text ~= "" then o[#o + 1] = text end
    end
    if #o < 2 then return false, Tr["Нужно хотя бы два варианта ответа."] end
    local now = ns.Now()
    local d = {
        q = q, o = o, multi = fields.multi and true or nil, anon = fields.anon and true or nil,
        priv = fields.priv and true or nil,
        aud = ns.Audience.Copy(fields.aud), by = ns.PlayerName(), t = now, e = now + (fields.dur or 86400),
    }
    local id = ns.Sync.NewId()
    local ok, err = ns.Sync.Put(P.COLL, id, d)
    return ok, err, id
end

function P.Close(id)
    local old = P.Get(id)
    if not old then return false, Tr["Опрос не найден."] end
    local d = {}
    for k, v in pairs(old) do d[k] = v end
    d.closed = true
    return ns.Sync.Put(P.COLL, id, d)
end

-- Who has not voted: { popup = online with the addon, whisper = online without it,
-- offline, out = told the auto-whisper not to write } — numbers, and the members.
function P.Silent(id, d)
    local n = { popup = 0, whisper = 0, offline = 0, out = 0 }
    local list = {}
    for _, m in ipairs(ns.Audience.Members(d.aud)) do
        if not P.VoteOf(id, m.name) then
            list[#list + 1] = m
            local log = ns.Whisper.Log(m.name)
            if not m.online then n.offline = n.offline + 1
            elseif ns.AddonUsers.Uses(m.name) then n.popup = n.popup + 1
            elseif log and log.out then n.out = n.out + 1
            else n.whisper = n.whisper + 1 end
        end
    end
    return n, list
end

local REPEAT_GAP = 600

-- Asks everyone who has not voted once more; an ended poll opens for another day.
function P.Repeat(id)
    local old = P.Get(id)
    if not old then return false, Tr["Опрос не найден."] end
    if not P.CanManage(old) then return false, Tr["Повторить опрос может его автор или глава гильдии."] end
    local now = ns.Now()
    if now - (old.r or old.t) < REPEAT_GAP then
        return false, Tr["Спрашивать можно не чаще раза в 10 минут."]
    end
    local d = {}
    for k, v in pairs(old) do d[k] = v end
    d.r = now
    if not P.IsOpen(old) then d.closed, d.e = nil, now + 86400 end
    return ns.Sync.Put(P.COLL, id, d)
end

function P.Delete(id)
    return ns.Sync.Delete(P.COLL, id)
end

function P.Vote(id, name, choices)
    local d = P.Get(id)
    if not P.IsOpen(d) then return false, Tr["Опрос уже завершён."] end
    if not ns.Audience.Includes(d.aud, name) then return false, Tr["Этот опрос не для вас."] end
    if not ValidChoice(choices, d) then return false, Tr["Выберите вариант ответа."] end
    return ns.Sync.Put(P.VOTES, id .. "|" .. name, { c = choices, at = ns.Now() })
end

-- The author or the guild master answers for `name`, also when the poll has ended.
-- No choices: the answer is taken away.
function P.VoteFor(id, name, choices)
    local d = P.Get(id)
    if not d then return false, Tr["Опрос не найден."] end
    if not P.CanManage(d) then return false, Tr["Ответить за игрока может автор опроса или глава гильдии."] end
    if #choices == 0 then return ns.Sync.Delete(P.VOTES, id .. "|" .. name) end
    if not ns.Audience.Includes(d.aud, name) then return false, Tr["Этот опрос не для этого игрока."] end
    if not ValidChoice(choices, d) then return false, Tr["Выберите вариант ответа."] end
    return ns.Sync.Put(P.VOTES, id .. "|" .. name, { c = choices, at = ns.Now() })
end

---------------------------------------------------------------------------
-- Asking: a pop-up for players with the addon, a whisper for the rest
---------------------------------------------------------------------------

local prompted = {} -- [id] = the round (d.r) the player was asked in

-- Open polls for the player that they have not answered.
function P.Unanswered()
    local me = ns.PlayerName()
    local list = {}
    for _, item in ipairs(P.List()) do
        if item.open and ns.Audience.Includes(item.d.aud, me) and not P.VoteOf(item.id, me) then
            list[#list + 1] = item
        end
    end
    return list
end

-- Those of them not seen this session since the last time the poll was asked.
function P.Pending()
    local list = {}
    for _, item in ipairs(P.Unanswered()) do
        if prompted[item.id] ~= (item.d.r or 0) then list[#list + 1] = item end
    end
    return list
end

function P.MarkPrompted(id)
    local d = P.Get(id)
    prompted[id] = d and d.r or 0
end

local function Short(text, n)
    local count = 0
    for pos in text:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > n then return text:sub(1, pos - 1) .. "..." end
    end
    return text
end

ns.Whisper.AddSource("poll", {
    Pending = function()
        local list = {}
        for id, d in ns.Sync.Each(P.COLL) do
            if P.IsOpen(d) then
                for _, m in ipairs(ns.Audience.Members(d.aud)) do
                    if not P.VoteOf(id, m.name) then
                        list[#list + 1] = {
                            -- a new key per round, or the journal says "already asked"
                            key = "poll|" .. id .. (d.r and ("|%x"):format(d.r) or ""), to = m.name, by = d.by,
                            label = Tr["Опрос: "] .. Short(d.q, 30),
                            text = Tr["Опрос: "] .. d.q, options = d.o,
                        }
                    end
                end
            end
        end
        return list
    end,
    By = function(key)
        local d = P.Get(key:match("^poll|([^|]+)") or "")
        return d and d.by
    end,
    Answer = function(key, name, index)
        local id = key:match("^poll|([^|]+)")
        local d = id and P.Get(id)
        if not d or not d.o[index] then return false end
        if not P.Vote(id, name, { index }) then return false end
        return true, d.o[index]
    end,
})
