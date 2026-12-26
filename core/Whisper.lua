-- GuildCrown auto-whisper: questions for guild members who have no GuildCrown.
--
-- The author of a poll, event or roll call whispers its questions themself while
-- they are online (W.SetOwn(false) switches that off). For authors who are away
-- there is a common sender: members with the "announce" right may switch on "send
-- auto-whispers from this character", and of those who are online with the addon
-- the first by rank, then name, sends — every copy picks the same one. Questions
-- go to players without the addon; they answer with one
-- digit, 0 means "never whisper me again".
--
-- Questions come from sources (W.AddSource): a source lists what it wants to
-- ask now and takes the answers. The first source is the statics roll call.
--
-- Shared records (sync collections):
--   wcfg  id = player:  { on = bool, own = false | nil }   written by the player
--   wlog  id = target:  per player who gets whispers, written by senders:
--         k    — key of the last question,  q — its short label,
--         n    — number of options,          at — when sent,  by — who sent it,
--         open — waiting for the answer,     a — text of the last answer,
--         out  — answered 0: never whisper again,
--         h    — [question key] = { answer digit or -1 while unanswered, time }
-- So a player gets one question at a time, never the same question twice,
-- and nothing at all once they opted out, whoever is the sender.

local _, ns = ...
local Tr = ns.Tr

local W = {}
ns.Whisper = W

W.CFG = "wcfg"
W.LOG = "wlog"
W.RIGHT = "announce"

local TICK = 3                  -- seconds between sender checks (one whisper per tick)
local GRACE = 30                -- a player must be online this long (their addon says hello first)
local GAP = 10 * 60             -- at least this long between two whispers to one player
local OPEN_TTL = 12 * 3600      -- an unanswered question stops blocking the next one
local HISTORY_MAX = 40
local HISTORY_DAYS = 30
local MAX_BYTES = 255
local OWN_VERSION = "1.43.0"   -- since this one authors send their own questions

W.sources = {}

---------------------------------------------------------------------------
-- Records and rights
---------------------------------------------------------------------------

local function ValidLog(d)
    if type(d) ~= "table" then return false end
    if d.k ~= nil and (type(d.k) ~= "string" or #d.k > 80) then return false end
    if d.q ~= nil and (type(d.q) ~= "string" or #d.q > 200) then return false end
    if d.a ~= nil and (type(d.a) ~= "string" or #d.a > 60) then return false end
    if d.by ~= nil and (type(d.by) ~= "string" or #d.by > 64) then return false end
    if d.n ~= nil and (type(d.n) ~= "number" or d.n < 1 or d.n > 9) then return false end
    if d.at ~= nil and type(d.at) ~= "number" then return false end
    if d.open ~= nil and type(d.open) ~= "boolean" then return false end
    if d.out ~= nil and type(d.out) ~= "boolean" then return false end
    if d.h ~= nil then
        if type(d.h) ~= "table" then return false end
        local count = 0
        for key, v in pairs(d.h) do
            count = count + 1
            if type(key) ~= "string" or #key > 80 or type(v) ~= "table"
                or type(v[1]) ~= "number" or type(v[2]) ~= "number" then
                return false
            end
        end
        if count > HISTORY_MAX then return false end
    end
    return true
end

ns.Sync.Register(W.CFG, {
    canWrite = function(author, data, _, id)
        if author ~= id or not ns.Roster.IsMember(author) then return false end
        return data == nil or (type(data.on) == "boolean" and (data.own == nil or type(data.own) == "boolean"))
    end,
})

-- Without the "announce" right: only about the author's own questions.
local function AsksOwn(author, data, old)
    if type(data) ~= "table" or not ValidLog(data) then return false end
    if old and not old.x and old.d.by == author then return true end
    if W.AuthorOf(data.k) == author then return true end
    for key in pairs(data.h or {}) do
        if W.AuthorOf(key) == author then return true end
    end
    return false
end

ns.Sync.Register(W.LOG, {
    retry = true,
    canWrite = function(author, data, old, id)
        if type(id) ~= "string" or #id > 64 then return false end
        if not ns.Roster.IsMember(author) then return false end
        if not ns.Perms.Can(author, W.RIGHT) then return AsksOwn(author, data, old) end
        return data == nil or ValidLog(data)
    end,
})

function W.Log(name)
    return ns.Sync.Get(W.LOG, name)
end

local function CopyLog(d)
    local c = {}
    if d then
        for k, v in pairs(d) do c[k] = v end
    end
    c.h = {}
    for key, v in pairs(d and d.h or {}) do c.h[key] = { v[1], v[2] } end
    return c
end

-- Keeps the history short: drops old entries, then the oldest ones.
local function TrimHistory(h)
    local limit = ns.Now() - HISTORY_DAYS * 86400
    local keys = {}
    for key, v in pairs(h) do
        if v[2] < limit then h[key] = nil else keys[#keys + 1] = key end
    end
    table.sort(keys, function(a, b) return h[a][2] > h[b][2] end)
    for i = HISTORY_MAX + 1, #keys do h[keys[i]] = nil end
end

local function SaveLog(name, d)
    TrimHistory(d.h)
    return ns.Sync.Put(W.LOG, name, d)
end

---------------------------------------------------------------------------
-- Who sends
---------------------------------------------------------------------------

function W.HasRight(name)
    return ns.Perms.Can(name, W.RIGHT)
end

function W.IsEnabled(name)
    local d = ns.Sync.Get(W.CFG, name or ns.PlayerName() or "")
    return d ~= nil and d.on == true
end

function W.SetEnabled(on)
    local me = ns.PlayerName()
    if on and not W.HasRight(me) then
        return false, Tr["Нужно право «Объявления и автошёпот» (его выдаёт глава гильдии в «Правах GuildCrown»)."]
    end
    local data = { on = on and true or false }
    if not W.OwnOn(me) then data.own = false end
    return ns.Sync.Put(W.CFG, me, data)
end

-- Does the player send the questions of their own polls, events and roll calls?
function W.OwnOn(name)
    local d = ns.Sync.Get(W.CFG, name or ns.PlayerName() or "")
    return not (d and d.own == false)
end

function W.SetOwn(on)
    local data = { on = W.IsEnabled() }
    if not on then data.own = false end
    return ns.Sync.Put(W.CFG, ns.PlayerName(), data)
end

-- Members who switched auto-whispers on and may send them now, best first.
function W.Senders()
    local list = {}
    for name, d in ns.Sync.Each(W.CFG) do
        if d.on and W.HasRight(name) and (ns.IsMe(name)
            or (ns.Roster.IsOnline(name) and ns.Sync.HasAddon(name))) then
            list[#list + 1] = name
        end
    end
    table.sort(list, function(a, b)
        local ra, rb = ns.Roster.RankIndex(a) or 99, ns.Roster.RankIndex(b) or 99
        if ra ~= rb then return ra < rb end
        return a < b
    end)
    return list
end

function W.ActiveSender()
    return W.Senders()[1]
end

local function SendsOwn(name)
    if ns.IsMe(name) then return true end
    local peer = ns.Sync.peers[name]
    return peer ~= nil and ns.Sync.VersionNumber(peer.ver) >= ns.Sync.VersionNumber(OWN_VERSION)
end

-- Who whispers the questions of `by`, or nil. An older copy as the common sender
-- sends everything, so the author leaves it to them: nobody is asked twice.
function W.SenderFor(by)
    local common = W.ActiveSender()
    if common and not SendsOwn(common) then return common end
    if by and W.OwnOn(by) and SendsOwn(by) and (ns.IsMe(by) or ns.Roster.IsOnline(by)) then return by end
    return common
end

function W.IsActive()
    local s = W.ActiveSender()
    return s ~= nil and ns.IsMe(s)
end

---------------------------------------------------------------------------
-- Sources
---------------------------------------------------------------------------

-- src.Pending() -> list of { key, to, label, text, options = { "...", ... } }:
--   every question that should be answered now (answered ones left out);
--   by — whose question it is (may be missing); src.By(key) tells the same;
-- src.Fresh(key) -> bool, optional: have the answers been checked with the guild just
--   now? If not, it asks the guild, and the whisper waits;
-- src.Answer(key, to, index, list, again) -> ok, answerText  (index 1..#options). For a
--   question with several answers (item.multi, src.Multi(key)) list has all of them, and
--   again means that the player has answered already and sends one more.
function W.AddSource(kind, src)
    W.sources[kind] = src
end

local function SourceOf(key)
    local kind = type(key) == "string" and key:match("^([^|]+)|")
    return kind and W.sources[kind]
end

-- Whose question is `key`? Nil when unknown or deleted.
function W.AuthorOf(key)
    local src = SourceOf(key)
    return src and src.By and src.By(key) or nil
end

local function AllPending()
    local list = {}
    for _, src in pairs(W.sources) do
        local ok, items = pcall(src.Pending)
        if ok and type(items) == "table" then
            for _, item in ipairs(items) do list[#list + 1] = item end
        end
    end
    table.sort(list, function(a, b)
        if a.key ~= b.key then return a.key < b.key end
        return a.to < b.to
    end)
    return list
end

-- Is the question `key` still waiting for an answer from `name`?
local function StillPending(key, name, pending)
    for _, item in ipairs(pending) do
        if item.key == key and item.to == name then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Message text: at most two whispers of 255 bytes
---------------------------------------------------------------------------

-- Cuts to `limit` bytes without splitting a UTF-8 letter.
local function Cut(text, limit)
    if #text <= limit then return text end
    local cut = limit
    while cut > 0 and text:byte(cut + 1) and text:byte(cut + 1) >= 128 and text:byte(cut + 1) < 192 do
        cut = cut - 1
    end
    return text:sub(1, cut)
end

-- What a player gets in reply; Настройки > Автошёпот shows the same texts.
W.REPLIES = {
    saved = Tr["Спасибо! Записал: %s."],
    closed = Tr["Спасибо! Этот вопрос уже закрыт."],
    range = Tr["Ответьте одной цифрой от 1 до %d (0 — больше не писать)."],
    several = Tr["Ответьте только цифрами от 1 до %d, можно несколько: 1 3 (0 — больше не писать)."],
    out = Tr["Хорошо, больше не буду писать. Передумаете — напишите мне «+»."],
    back = Tr["Хорошо, снова буду присылать вопросы гильдии."],
}

function W.Compose(item)
    local head = ("[%s] %s"):format(ns.GuildName() or Tr["Гильдия"], item.text)
    local opts = {}
    for i, o in ipairs(item.options) do opts[#opts + 1] = i .. " - " .. o end -- a dash would take 3 bytes
    local tail = (item.multi and Tr["Ответьте цифрами, можно несколько: "] or Tr["Ответьте цифрой: "]) .. table.concat(opts, ", ") .. Tr[". 0 - больше не писать."]
    local one = head .. " " .. tail
    if #one <= MAX_BYTES then return { one } end
    return { Cut(head, MAX_BYTES), Cut(tail, MAX_BYTES) }
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

local sending, blocked = false, false
local sentTexts = {}     -- [text] = time: our own whispers, hidden from the chat
W.paused = nil           -- reason, once the game refused a whisper

local function SendWhisper(to, text)
    local m = ns.Roster.Get(to)
    local target = m and m.fullName or to
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    sentTexts[text] = ns.Now()
    sending, blocked = true, false
    local ok = pcall(send, text, "WHISPER", nil, target)
    sending = false
    return ok and not blocked
end

W.SendWhisper = SendWhisper -- also for announcements; returns false when refused

local function OnBlocked(addon)
    if sending and addon == "GuildCrown" then blocked = true end
end
ns.On("ADDON_ACTION_BLOCKED", OnBlocked)
ns.On("ADDON_ACTION_FORBIDDEN", OnBlocked)

local function Reply(to, text)
    SendWhisper(to, Cut(("[%s] %s"):format(ns.GuildName() or Tr["Гильдия"], text), MAX_BYTES))
end

-- When each member came online, as this copy saw it.
local onlineSince = {}
ns.Listen("ROSTER", function()
    local now = ns.Now()
    for _, m in ipairs(ns.Roster.list) do
        if m.online then
            onlineSince[m.name] = onlineSince[m.name] or now
        else
            onlineSince[m.name] = nil
        end
    end
end)

-- May `item` be whispered now? Returns true, or false and why not.
local function Ready(item, pending, now)
    local name = item.to
    if ns.IsMe(name) then return false end
    local m = ns.Roster.Get(name)
    if not m or not m.online then return false, Tr["не в сети"] end
    if ns.AddonUsers.Uses(name) then return false, Tr["есть аддон"] end
    if not onlineSince[name] or now - onlineSince[name] < GRACE then return false, Tr["только зашёл"] end
    local log = W.Log(name)
    if log then
        if log.out then return false, Tr["отказался"] end
        if log.h and log.h[item.key] then return false, Tr["уже спрошен"] end
        if log.at and now - log.at < GAP then return false, Tr["недавно писали"] end
        if log.open and log.at and now - log.at < OPEN_TTL and log.k
            and StillPending(log.k, name, pending) then
            return false, Tr["ждём ответа на другой вопрос"]
        end
    end
    return true
end

-- The last question this copy asked each player. The shared record holds only one:
-- when two senders wrote at the same moment, each still knows its own.
local asked = {} -- [name] = { k, q, n }

function W.Ask(item)
    local now = ns.Now()
    local d = CopyLog(W.Log(item.to))
    d.k, d.q, d.n, d.at, d.by = item.key, item.label, #item.options, now, ns.PlayerName()
    d.open, d.a = true, nil
    d.h[item.key] = { -1, now }
    local ok, err = SaveLog(item.to, d)
    if not ok then return false, err end
    asked[item.to] = { k = item.key, q = item.label, n = #item.options }
    for _, text in ipairs(W.Compose(item)) do
        if not SendWhisper(item.to, text) then
            W.paused = Tr["игра не дала отправить шёпот"]
            ns.Print(Tr["автошёпот остановлен: игра не дала отправить шёпот. Подробности: /gcrown blocked."])
            ns.Fire("WHISPER")
            return false
        end
    end
    ns.Print((Tr["автошёпот > %s: %s"]):format(item.to, item.label))
    ns.Fire("WHISPER")
    return true
end

-- Is it this copy that sends an item? Remembers the answer per author.
local function MySender()
    local memo = {}
    return function(item)
        local by = item.by or ""
        if memo[by] == nil then memo[by] = W.SenderFor(item.by) or false end
        return memo[by] and ns.IsMe(memo[by]) or false, memo[by] or nil
    end
end

-- Another copy may have an answer this one has missed.
local function Fresh(item)
    local src = SourceOf(item.key)
    return not (src and src.Fresh) or src.Fresh(item.key)
end

-- Sends the next question this copy has to send. One per call. Nothing goes until the
-- answers given while this copy was away have come.
function W.Tick()
    if W.paused or not ns.Roster.loaded or not ns.Sync.Settled() then return end
    local mine = MySender()
    local now = ns.Now()
    local pending = AllPending()
    for _, item in ipairs(pending) do
        if mine(item) and Ready(item, pending, now) and Fresh(item) then
            W.Ask(item)
            return
        end
    end
end

-- Questions waiting to be sent, with the reason each one waits (for the UI).
function W.Queue()
    local now = ns.Now()
    local pending = AllPending()
    local list = {}
    local mine = MySender()
    for _, item in ipairs(pending) do
        local ok, why = Ready(item, pending, now)
        if ok and not ns.Sync.Settled() then
            why = Tr["сверяем ответы с гильдией"]
        elseif ok then
            local me, sender = mine(item)
            if not me then why = sender and (Tr["отправит %s"]):format(sender) or Tr["некому отправить"] end
        end
        if ok or (why and why ~= Tr["уже спрошен"] and why ~= Tr["есть аддон"]) then
            list[#list + 1] = { item = item, why = why }
        end
    end
    return list
end

C_Timer.NewTicker(TICK, function() W.Tick() end)

---------------------------------------------------------------------------
-- Answers
---------------------------------------------------------------------------

-- Guild member who wrote the whisper: by GUID, else by name.
local function Resolve(sender, guid)
    if guid then
        for _, m in ipairs(ns.Roster.list) do
            if m.guid == guid then return m.name end
        end
    end
    local short = ns.ShortName(sender)
    if not short then return nil end
    if ns.Roster.Get(short) then return short end
    -- The chat may give only the first name of a "First Surname" character.
    local found
    for _, m in ipairs(ns.Roster.list) do
        if m.name:sub(1, #short + 1) == short .. " " then
            if found then return nil end
            found = m.name
        end
    end
    return found
end

-- The option in a reply: the digit alone, or a digit among other words ("1, sir").
-- Returns digit, plain (nothing but the digit), several (different options named).
-- Not taken for an option: numbers of two digits and more, time ("20:00"), item
-- links, "T2", digits above `n`. "0" stops the whispers, so among words it counts
-- only at the start.
local function ReadDigit(msg, n)
    local alone = tonumber(msg:match("^(%d)[%.!%)]?$") or "")
    if alone then return alone, true end
    local s = msg:gsub("|c.-|r", " "):gsub("|H.-|h.-|h", " "):gsub("{.-}", " "):gsub("%d+[:%.]%d+", " ")
    local found
    for at, num in s:gmatch("()(%d+)") do
        local digit = tonumber(num)
        local before = s:sub(math.max(1, at - 2), at - 1)
        local letter = before:find("%a$") or before:find("^[\208\209][\128-\191]$")
        if #num == 1 and not letter and digit <= n and (digit > 0 or at == 1) then
            if found and found ~= digit then return nil, false, true end
            found = digit
        end
    end
    return found, false
end

-- All the options in a reply to a question with several answers: "1 3", "1, 3", "13", "1 и 3".
-- Returns the list, plain (nothing but digits); nil when there is none, or when other words
-- stand between the digits ("не 1, а 2", "1 или 2"): what is meant is not clear then.
-- "i" small and capital, "da", as bytes: words of players, not ours to translate.
local JOINS = { ["\208\184"] = true, ["\208\152"] = true, ["\208\180\208\176"] = true, ["and"] = true }
local NOT = "^[%s,]*\208[\189\157]\208\181%s*%d" -- "ne 1, 2"
local function ReadDigits(msg, n)
    local list, have = {}, {}
    local function Add(digit)
        if digit >= 1 and digit <= n and not have[digit] then
            have[digit] = true
            list[#list + 1] = digit
        end
    end
    local plain = msg:find("^[%d%s,;%.%+/&]+$") ~= nil
    if plain then
        for digit in msg:gmatch("%d") do
            if tonumber(digit) < 1 or tonumber(digit) > n then return nil end
            Add(tonumber(digit))
        end
    else
        local s = msg:gsub("|c.-|r", " "):gsub("|H.-|h.-|h", " "):gsub("{.-}", " "):gsub("%d+[:%.]%d+", " ")
        local from
        for at, num in s:gmatch("()(%d+)") do
            local before = s:sub(math.max(1, at - 2), at - 1)
            if #num == 1 and not (before:find("%a$") or before:find("^[\208\209][\128-\191]$")) then
                if from and #list > 0 then
                    local between = s:sub(from, at - 1):gsub("[%s,;%.%+/&]+", " "):gsub("^ ", ""):gsub(" $", "")
                    if between ~= "" and not JOINS[between] then return nil end
                end
                Add(tonumber(num))
                from = at + 1
            end
        end
        if #list > 1 and s:find(NOT) then return nil end
    end
    table.sort(list)
    if #list > 0 then return list, plain end
end

-- After the answer the player may think again: digits alone still count for this long.
local AGAIN_FOR = 10 * 60
local function MayAnswerAgain(log, msg)
    local h = log.k and log.h and log.h[log.k]
    return h ~= nil and h[1] > 0 and ns.Now() - h[2] <= AGAIN_FOR and msg:find("^%d[%d%s,;%.%+/&!%)]*$") ~= nil
end

-- Handles a whisper; true when it was an answer to our question. The second value:
-- the whisper had other words too, so it must stay in the chat.
local function Process(text, sender, guid)
    if type(text) ~= "string" then return false end
    local name = Resolve(sender, guid)
    local log = name and W.Log(name)
    if not log then return false end
    local last = log.by ~= nil and ns.IsMe(log.by) -- else somebody asked them after us
    local q = last and log or asked[name]
    if not q then return false end
    local msg = text:gsub("^%s+", ""):gsub("%s+$", "")

    if log.out then
        if msg ~= "+" or not last then return false end
        local d = CopyLog(log)
        d.out, d.open = nil, nil
        if SaveLog(name, d) then
            Reply(name, W.REPLIES.back)
            ns.Print((Tr["%s снова разрешил автошёпот."]):format(name))
            ns.Fire("WHISPER")
        end
        return true
    end

    local again = last and not log.open
    if again and not MayAnswerAgain(log, msg) then return false end
    local src = SourceOf(q.k)
    local digit, plain, several = ReadDigit(msg, q.n or 9)
    local list
    if src and src.Multi and src.Multi(q.k) and digit ~= 0 then
        local all, only = ReadDigits(msg, q.n or 9)
        if all then list, digit, plain, several = all, all[1], only, nil end
    end
    if several then
        Reply(name, (src and src.Multi and src.Multi(q.k) and W.REPLIES.several or W.REPLIES.range):format(q.n or 9))
        return true, true
    end
    if not digit then return false end
    local d = CopyLog(log)
    if digit == 0 then
        asked[name] = nil
        d.out, d.open = true, nil
        if SaveLog(name, d) then
            Reply(name, W.REPLIES.out)
            ns.Print((Tr["%s отказался от автошёпота."]):format(name))
            ns.Fire("WHISPER")
        end
        return true, not plain
    end
    if digit > (q.n or 9) then
        Reply(name, W.REPLIES.range:format(q.n or 9))
        return true
    end
    asked[name] = nil
    local ok, answer
    if src then ok, answer = src.Answer(q.k, name, digit, list, again) end
    if last then d.open = nil end
    if ok then
        if last then d.a = answer and Cut(answer, 60) end -- longer would not be saved
        d.h[q.k] = { digit, ns.Now() }
        Reply(name, W.REPLIES.saved:format(answer or digit))
        ns.Print((Tr["%s ответил шёпотом: %s — %s."]):format(name, q.q or Tr["вопрос"], answer or digit))
    else
        Reply(name, W.REPLIES.closed)
    end
    SaveLog(name, d)
    ns.Fire("WHISPER")
    return true, not plain
end

-- The event and the chat filters both ask; the first one handles the line.
local handled = {} -- [lineID] = true / false
local worded = {}  -- [lineID] = true: an answer with other words, shown in the chat
local function Check(text, sender, lineID, guid)
    if lineID and handled[lineID] ~= nil then return handled[lineID], worded[lineID] end
    local ok, result, words = pcall(Process, text, sender, guid)
    result = ok and result or false
    if not ok then geterrorhandler()(result) end
    words = ok and words or nil
    if lineID then handled[lineID], worded[lineID] = result, words end
    return result, words
end

W.Check = Check
W.Resolve = Resolve

ns.On("CHAT_MSG_WHISPER", function(text, sender, _, _, _, _, _, _, _, _, lineID, guid)
    Check(text, sender, lineID, guid)
end)

local AddFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
if AddFilter then
    -- Answers we handled and our own questions are shown as one short line instead.
    AddFilter("CHAT_MSG_WHISPER", function(_, _, text, sender, _, _, _, _, _, _, _, _, lineID, guid)
        local answer, words = Check(text, sender, lineID, guid)
        return answer and not words
    end)
    AddFilter("CHAT_MSG_WHISPER_INFORM", function(_, _, text)
        local at = sentTexts[text]
        return at ~= nil and ns.Now() - at < 30
    end)
end

---------------------------------------------------------------------------
-- Journal for the UI
---------------------------------------------------------------------------

-- List of { name, d, gone } sorted by time, newest first, and totals. gone: the
-- question still has no reply, but there is nothing to wait for: the poll, event
-- or static was deleted or closed, or the player has answered in the addon.
function W.Journal()
    local list = {}
    local totals = { asked = 0, answered = 0, open = 0, out = 0 }
    local waiting = {}
    for _, item in ipairs(AllPending()) do waiting[item.key .. "\n" .. item.to] = true end
    for name, d in ns.Sync.Each(W.LOG) do
        local gone = d.open and not waiting[(d.k or "") .. "\n" .. name] or false
        list[#list + 1] = { name = name, d = d, gone = gone }
        for _, v in pairs(d.h or {}) do
            totals.asked = totals.asked + 1
            if v[1] > 0 then totals.answered = totals.answered + 1 end
        end
        if d.open and not gone then totals.open = totals.open + 1 end
        if d.out then totals.out = totals.out + 1 end
    end
    table.sort(list, function(a, b) return (a.d.at or 0) > (b.d.at or 0) end)
    return list, totals
end

-- An officer lifts the opt-out of `name` (the player asked in person).
function W.Allow(name)
    local log = W.Log(name)
    if not log then return false, Tr["Записи нет."] end
    local d = CopyLog(log)
    d.out, d.open = nil, nil
    return SaveLog(name, d)
end

-- How many members were whispered the question `key` and have not answered.
function W.Waiting(key)
    local n = 0
    for _, d in ns.Sync.Each(W.LOG) do
        if d.open and d.k == key then n = n + 1 end
    end
    return n
end

function W.Resume()
    W.paused = nil
    ns.Fire("WHISPER")
end

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == W.CFG or coll == W.LOG then ns.Fire("WHISPER") end
end)
ns.Listen("PEERS", function() ns.Fire("WHISPER") end)
