-- GuildCrown: the chat of allied guilds ("Сообщения" > "Чат союзов"). The game has none, so the
-- lines go through the addon: only those who have it take part.
--
-- A line goes to one's own guild; the speaker of the guild (core/Allies.lua) hands it to the
-- speaker of every ally, and that one to their guild. An alliance is between two guilds: an
-- ally of our ally does not see our lines, nor we theirs.
--   guild:   xc    { i = id, t, x = text, c = class }           a line of the sender
--            xc_in { k = guild key, n = guild, l = { line } }   lines of an ally
--            xc_q  { s = since }      who has just come asks what was said
--            xc_h  { l = { line } }   the answer, to the one who has asked; lines with g, k
--   between: L     { n = our guild, l = { { i, t, a = author, c, x } } }   lines of our guild
--            LQ    { n, s }           what have yours said since? The answer is an L. Asked of every
--                                     new speaker and now and then: nothing has to be confirmed.
-- Kept: GuildCrownSync.achat[guild key] = { list = { { i, t, n = name, a = to whisper to, c, x,
--   g = guild, k = its key (nil: our own), new } } }

local _, ns = ...
local Tr = ns.Tr
local R, A, X, S = ns.Realm, ns.Allies, ns.AllyEvents, ns.Sync

local H = {}
ns.AllyChat = H

H.MAX = 200                  -- letters of a line, links by their name
local KEEP = 200
local DAYS = 2               -- how far back is asked for
local FLUSH = 4              -- lines are gathered for this long: one player may send others little
local ASK_EVERY = 10 * 60
local ANSWER_MAX, HISTORY_MAX = 30, 50
local QUEUE_MAX = 90         -- lines kept for an ally who cannot be told now, or answered at once
local AGAIN = 60 * 60        -- an ally is asked also for this long before the last line known
local ASKS_MAX = 3
local PER_MINUTE = 20        -- lines of one author
local LINKS_MAX = 3

local function Store()
    local key = ns.GuildKey()
    if not key then return nil end
    GuildCrownSync = type(GuildCrownSync) == "table" and GuildCrownSync or {}
    local all = GuildCrownSync.achat
    if type(all) ~= "table" then
        all = {}
        GuildCrownSync.achat = all
    end
    if type(all[key]) ~= "table" or type(all[key].list) ~= "table" then all[key] = { list = {} } end
    return all[key]
end

function H.List()
    local s = Store()
    return s and s.list or {}
end

function H.Last()
    local list = H.List()
    return list[#list]
end

function H.Unread()
    local n = 0
    for _, l in ipairs(H.List()) do if l.new then n = n + 1 end end
    return n
end

function H.MarkRead()
    for _, l in ipairs(H.List()) do l.new = nil end
end

-- Is there anybody to talk to?
function H.On()
    return #X.Guilds() > 0
end

---------------------------------------------------------------------------
-- The text: item links are kept, nothing else of the game's codes
---------------------------------------------------------------------------

local LINKS = { "|c%x%x%x%x%x%x%x%x|Hitem:[%d:%-]+|h%[[^%[%]|%c]+%]|h|r", "|cn[%w_]+:|Hitem:[%d:%-]+|h%[[^%[%]|%c]+%]|h|r" }

-- Returns the text and its length in letters, or nil when nothing is left or it is too long.
function H.Clean(text)
    if type(text) ~= "string" or #text > 2000 then return nil end
    local out, letters, links, at = {}, 0, 0, 1
    local function Plain(part, link)
        for _ in part:gmatch("[^\128-\191]") do letters = letters + 1 end
        out[#out + 1] = link or part
    end
    while at <= #text do
        local from, to
        for _, p in ipairs(LINKS) do
            local a, b = text:find(p, at)
            if a and (not from or a < from) then from, to = a, b end
        end
        Plain((text:sub(at, (from or #text + 1) - 1):gsub("[%c|]", " ")))
        if not from then break end
        local link = text:sub(from, to)
        links = links + 1
        Plain(link:match("%[.-%]"), links <= LINKS_MAX and link or nil)
        at = to + 1
    end
    text = table.concat(out):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" or letters > H.MAX then return nil, letters end
    return text, letters
end

---------------------------------------------------------------------------
-- Lines
---------------------------------------------------------------------------

local minute, counts = 0, {}
local function TooMany(author)
    local now = math.floor(ns.Now() / 60)
    if now ~= minute then minute, counts = now, {} end
    counts[author] = (counts[author] or 0) + 1
    return counts[author] > PER_MINUTE
end

local function Ignored(name)
    if not C_FriendList or not C_FriendList.IsIgnored then return false end
    local ok, yes = pcall(C_FriendList.IsIgnored, name)
    return ok and not (issecretvalue and issecretvalue(yes)) and yes == true
end

-- A line from a message, checked; nil when it is no good.
local function Line(raw, author, guild, key)
    if type(raw) ~= "table" or type(raw.i) ~= "string" or not raw.i:find("^%x+$") or #raw.i > 20 then return nil end
    if type(raw.t) ~= "number" then return nil end
    local now = ns.Now()
    local text, a = H.Clean(raw.x), R.Clean(author, 60)
    local name = a ~= "" and ns.ShortName(a)
    if not text or not name or raw.t < now - DAYS * 86400 then return nil end
    return { i = raw.i, t = math.min(math.floor(raw.t), now), n = name, a = a, c = R.Clean(raw.c, 12), x = text, g = guild, k = key }
end

-- Returns true when the line was not known yet.
local function Add(l)
    local s = Store()
    if not s then return false end
    local list = s.list
    for i = #list, 1, -1 do
        if list[i].i == l.i and list[i].k == l.k then return false end
    end
    l.new = not ns.IsMe(l.n) and not Ignored(l.n) or nil
    l.mute = Ignored(l.n) or nil
    local at = #list + 1
    while at > 1 and list[at - 1].t > l.t do at = at - 1 end
    table.insert(list, at, l)
    while #list > KEEP do table.remove(list, 1) end
    return true, at == #list
end

-- Lines that have come: into the list, and the page is told.
local before -- the time of the last line when the player came in
local function Remember()
    if before or not ns.GuildKey() then return end
    local l = H.Last()
    before = l and l.t or 0
end

local function Take(lines)
    Remember()
    local fresh, last = {}, true
    for _, l in ipairs(lines) do
        local new, atEnd = Add(l)
        if new then
            fresh[#fresh + 1] = l
            last = last and atEnd
        end
    end
    if #fresh == 1 and last then ns.Fire("ALLY_CHAT", fresh[1]) elseif #fresh > 0 then ns.Fire("ALLY_CHAT_BACK") end
    return fresh
end

local function Bare(l)
    return { i = l.i, t = l.t, a = l.a, c = l.c, x = l.x }
end

---------------------------------------------------------------------------
-- To the allies and from them
---------------------------------------------------------------------------

-- By ANSWER_MAX lines in a message; returns how many have gone.
local function SendLines(to, lines)
    local sent = 0
    while sent < #lines do
        local part = { unpack(lines, sent + 1, math.min(#lines, sent + ANSWER_MAX)) }
        if not R.Whisper(to, { t = "L", n = ns.GuildName(), l = part }) then break end
        sent = sent + #part
    end
    return sent
end

-- Lines of our guild for the allies, when this copy speaks for it: [guild] = lines. They stay
-- here while the game lets nothing out (a boss fight) or nobody of the ally is heard.
local waiting = {}
local function Flush()
    if not next(waiting) then return end
    local old = waiting
    waiting = {}
    if not A.IsSpeaker() then return end
    for _, g in ipairs(X.Guilds()) do
        local lines = old[g.key]
        if lines then
            local to = X.SpeakerOf(g.key)
            local rest = { unpack(lines, (to and SendLines(to, lines) or 0) + 1) }
            if #rest > 0 then waiting[g.key] = rest end
        end
    end
end
C_Timer.NewTicker(20, Flush)

local planned = false
local function Relay(l)
    if not A.IsSpeaker() then return end
    for _, g in ipairs(X.Guilds()) do
        local lines = waiting[g.key] or {}
        waiting[g.key] = lines
        lines[#lines + 1] = Bare(l)
        if #lines > QUEUE_MAX then table.remove(lines, 1) end
    end
    if planned then return end
    planned = true
    C_Timer.After(FLUSH, function()
        planned = false
        Flush()
    end)
end

-- The guild a message is from, when it is an ally and we know the sender.
local function AllyOf(msg, sender, distribution)
    if distribution ~= "WHISPER" or not ns.Roster.loaded then return nil end
    local key = R.Key(msg.n)
    local d = key and A.Get(key)
    if d and d.st == "ally" and A.Knows(d, sender) then return key, d.n end
end

R.On("L", function(msg, sender, distribution)
    local key, guild = AllyOf(msg, sender, distribution)
    if not key or type(msg.l) ~= "table" then return end
    local lines = {}
    for i = 1, math.min(ANSWER_MAX, #msg.l) do
        local raw = msg.l[i]
        local l = type(raw) == "table" and Line(raw, raw.a, guild, key)
        if l and not ns.Roster.IsMember(l.n) then lines[#lines + 1] = l end
    end
    local fresh = Take(lines)
    if #fresh == 0 then return end
    for i, l in ipairs(fresh) do fresh[i] = Bare(l) end
    S.SendGuild("xc_in", { k = key, n = guild, l = fresh })
end)

R.On("LQ", function(msg, sender, distribution)
    local key = AllyOf(msg, sender, distribution)
    if not key or type(msg.s) ~= "number" then return end
    local lines, list = {}, H.List()
    local since = math.max(msg.s, A.Get(key).s or 0) -- what was said before the alliance is not for them
    for i = #list, 1, -1 do
        local l = list[i]
        if l.t < since or #lines >= QUEUE_MAX then break end
        if not l.k then table.insert(lines, 1, Bare(l)) end
    end
    SendLines(sender, lines)
end)

local asked = {} -- [guild] = { to, at }
local function AskAllies()
    if not ns.Roster.loaded or not A.IsSpeaker() then return end
    for _, g in ipairs(X.Guilds()) do
        local to, last = X.SpeakerOf(g.key), asked[g.key]
        if to and not (last and last.to == to and ns.Now() - last.at < ASK_EVERY) then
            local since = ns.Now() - DAYS * 86400
            for _, l in ipairs(H.List()) do if l.k == g.key then since = math.max(since, l.t - AGAIN) end end
            if R.Whisper(to, { t = "LQ", n = ns.GuildName(), s = since }) then asked[g.key] = { to = to, at = ns.Now() } end
        end
    end
end
C_Timer.NewTicker(20, AskAllies)

---------------------------------------------------------------------------
-- Inside the guild
---------------------------------------------------------------------------

S.OnDirect("xc", function(sender, p)
    if type(p) ~= "table" or ns.IsMe(sender) or TooMany(sender) then return end
    local m = ns.Roster.Get(ns.ShortName(sender))
    local l = m and Line(p, m.fullName or m.name)
    if l and #Take({ l }) > 0 then Relay(l) end
end)

S.OnDirect("xc_in", function(sender, p)
    if type(p) ~= "table" or type(p.l) ~= "table" or ns.IsMe(sender) then return end
    local d = type(p.k) == "string" and A.Get(p.k)
    if not d or d.st ~= "ally" then return end
    local lines = {}
    for i = 1, math.min(ANSWER_MAX, #p.l) do
        local raw = p.l[i]
        local l = type(raw) == "table" and Line(raw, raw.a, d.n, p.k)
        if l and not ns.Roster.IsMember(l.n) then lines[#lines + 1] = l end
    end
    Take(lines)
end)

-- What was said while the player was away: asked once, answered by the first who speaks.
local askedAt
local asks, answered = 0, false
local function AskGuild()
    if answered or asks >= ASKS_MAX or askedAt and ns.Now() - askedAt < 120 then return end
    if not ns.Roster.loaded or not H.On() or ns.Wire.Locked() then return end
    Remember()
    askedAt, asks = ns.Now(), asks + 1
    S.SendGuild("xc_q", { s = math.max((before or 0) - 60, ns.Now() - DAYS * 86400) })
end
C_Timer.NewTicker(15, AskGuild)

S.OnDirect("xc_q", function(sender, p)
    if type(p) ~= "table" or type(p.s) ~= "number" or ns.IsMe(sender) or A.SpeakerBut(sender) ~= ns.PlayerName() then return end
    local lines, list = {}, H.List()
    for i = #list, 1, -1 do
        local l = list[i]
        if l.t < p.s or #lines >= HISTORY_MAX then break end
        local b = Bare(l)
        b.g, b.k = l.g, l.k
        table.insert(lines, 1, b)
    end
    if #lines > 0 then S.SendTo(sender, "xc_h", { l = lines }) end
end)

-- Believed only from the one who has to answer: anybody could write lines under another's name.
S.OnDirect("xc_h", function(sender, p)
    if type(p) ~= "table" or type(p.l) ~= "table" or not askedAt or answered or ns.Now() - askedAt > 120 then return end
    if A.SpeakerBut(ns.PlayerName()) ~= ns.ShortName(sender) then return end
    answered = true
    local lines = {}
    for i = 1, math.min(HISTORY_MAX, #p.l) do
        local raw = p.l[i]
        if type(raw) == "table" then
            local guild = type(raw.k) == "string" and R.Clean(raw.g, 40) or nil
            lines[#lines + 1] = Line(raw, raw.a, guild, guild and raw.k)
        end
    end
    Take(lines)
end)

-- Returns ok, err.
local lastSent = 0
function H.Send(text)
    local clean, letters = H.Clean((tostring(text or ""):gsub("[\r\n]", " ")))
    if not clean then
        if (letters or 0) > H.MAX or #tostring(text or "") > 2000 then
            return false, (Tr["Слишком длинно: не больше %d букв."]):format(H.MAX)
        end
        return false, Tr["Напишите текст сообщения."]
    end
    if not H.On() then return false, Tr["Союзных гильдий с GuildCrown сейчас нет."] end
    if ns.Wire.Locked() then return false, Tr["Сейчас игра не даёт аддонам отправлять сообщения. Попробуйте после боя."] end
    if GetTime() - lastSent < 1 then return false, Tr["Слишком быстро, подождите секунду."] end
    lastSent = GetTime()
    local me = ns.Roster.Get(ns.PlayerName())
    local _, class = UnitClass("player")
    local l = Line({ i = S.NewId(), t = ns.Now(), x = clean, c = class }, me and me.fullName or ns.PlayerName())
    if not l then return false, Tr["Напишите текст сообщения."] end
    S.SendGuild("xc", { i = l.i, t = l.t, x = l.x, c = l.c })
    Take({ l })
    Relay(l)
    return true
end
