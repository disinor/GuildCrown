-- GuildCrown guild chat: the lines this copy has seen, for the "Сообщения" page. Kept for the
-- account, so that they are there after a /reload and for other characters of the guild:
--   GuildCrownSync.gchat[guild key] = { list = { { t = time, new = unread, n = name, x = text, d = from Discord,
--     g = n is a name in Discord, not a character, u = that name when n is a character
--     (only until k is known),
--     lost = the text is gone, k = number of the message in the history of the game } } }
-- { t, gap = true, full }: the player was out of the game; full: all said meanwhile is below it,
-- otherwise lines may be missing here. In some fights the game hides the chat from addons.

local _, ns = ...
local Tr = ns.Tr

local Ch = {}
ns.GuildChat = Ch

Ch.MAX_BYTES = 255        -- of one line, a rule of the game
local KEEP = 300
local GAP_AFTER = 5 * 60  -- a /reload is no gap
local FIRST_DAYS = 3      -- of the history, when nothing is kept yet

Ch.hidden = 0             -- lines the game has hidden from the addon in this session

local function Secret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

-- The text of a line from Discord is a code (|Kx1|k) that the game shows as the words; it is
-- good until /reload, and later may stand for other words. New codes: Ch.Restore.
local checked = {}
local function IsCode(v) return type(v) == "string" and v:find("|K", 1, true) ~= nil end
local function DropCodes(list)
    for _, l in ipairs(list) do
        if IsCode(l.x) then l.x, l.lost = nil, true end
        if IsCode(l.n) then l.n = "Discord" end
        if IsCode(l.u) then l.u = nil end
    end
end

local loginAt
ns.On("PLAYER_LOGIN", function() loginAt = ns.Now() end)

-- The time this copy was not in the game; what was said then is looked for in the history.
local absent = {}
local function Begin(key, list)
    local last, now = list[#list], loginAt or ns.Now()
    -- Nobody has written since the player came in before: the same absence goes on.
    if last and last.gap then
        last.t, last.full, last.tries = now, nil, nil
        last = list[#list - 1]
        absent[key] = { from = last and last.t or now - FIRST_DAYS * 86400, to = now }
        return
    end
    absent[key] = { from = last and last.t or now - FIRST_DAYS * 86400, to = now }
    if last and now - last.t > GAP_AFTER then list[#list + 1] = { t = now, gap = true } end
end

local function Store()
    local key = ns.GuildKey()
    if not key then return nil end
    GuildCrownSync = type(GuildCrownSync) == "table" and GuildCrownSync or {}
    GuildCrownSync.gchat = type(GuildCrownSync.gchat) == "table" and GuildCrownSync.gchat or {}
    local s = GuildCrownSync.gchat[key]
    if type(s) ~= "table" or type(s.list) ~= "table" then
        s = { list = {} }
        GuildCrownSync.gchat[key] = s
    end
    if not checked[key] then
        checked[key] = true
        DropCodes(s.list)
        Begin(key, s.list)
    end
    return s
end

-- Oldest first.
function Ch.List()
    local s = Store()
    return s and s.list or {}
end

function Ch.Last()
    local list = Ch.List()
    return list[#list]
end

function Ch.Unread()
    local s, n = Store(), 0
    if not s then return 0 end
    for _, l in ipairs(s.list) do
        if l.new then n = n + 1 end
    end
    return n
end

function Ch.MarkRead()
    local s = Store()
    if not s then return end
    for i = #s.list, 1, -1 do s.list[i].new = nil end
end

-- A field of the game's DiscordChatInfo; nil when it is hidden or empty.
local function Field(info, key)
    if Secret(info) or type(info) ~= "table" then return nil end
    local v = info[key]
    if Secret(v) or v == "" or v == false then return nil end
    return v
end

-- Who wrote from Discord: the character linked with that account, or the name in Discord.
-- Returns name, whether it is the name in Discord.
local function Account(info, sender)
    local global = Field(info, "globalName")
    -- Mostly a code as the text; what the game gives as the sender is a real name.
    return (not global or IsCode(global)) and sender or global
end

local function DiscordName(info, sender)
    local character, global = Field(info, "lastOnlineName"), Account(info, sender)
    local kind = Enum and Enum.DiscordDisplayNameType and Enum.DiscordDisplayNameType.GlobalName or 2
    if character and not (global and Field(info, "type") == kind) then
        return ns.Whisper.Resolve(character, Field(info, "lastOnlineGUID")) or ns.ShortName(character) or character
    end
    return global, true
end

-- "[picture]", "[poll]" and so on: such a line may have no text of its own.
local function DiscordText(info, text)
    if ChatFrameUtil and ChatFrameUtil.FormatDiscordMessage then
        local ok, full = pcall(ChatFrameUtil.FormatDiscordMessage, info, text)
        if ok and not Secret(full) and type(full) == "string" then return full end
    end
    return text
end

local lastLine
local function Take(event, text, sender, _, _, _, flags, _, _, _, _, lineID, guid, _, _, _, _, _, info)
    local s = Store()
    if not s then return end
    if Secret(text) or Secret(sender) then
        Ch.hidden = Ch.hidden + 1
        ns.Fire("GUILD_CHAT")
        return
    end
    if type(text) ~= "string" or type(sender) ~= "string" then return end
    -- Lines from Discord come as usual guild lines with a mark; the event of their own is
    -- for a channel shown apart from the guild chat.
    local discord = event == "CHAT_MSG_GUILD_DISCORD" or not Secret(flags) and flags == "DISCORD"
        or Field(info, "fromDiscord") ~= nil
    if discord then text = DiscordText(info, text) end
    if text == "" then return end
    if Secret(guid) then guid = nil end
    if not Secret(lineID) and type(lineID) == "number" and lineID > 0 then
        if lineID == lastLine then return end
        lastLine = lineID
    end
    local now, list = ns.Now(), s.list
    local name, global, account
    if discord then
        name, global = DiscordName(info, sender)
        account = not global and Account(info, sender) or nil
    else name = ns.Whisper.Resolve(sender, guid) or ns.ShortName(sender) or sender end
    local line = { t = now, n = name, x = text, d = discord or nil, g = global, u = account,
        new = (global or not ns.IsMe(name)) and true or nil }
    list[#list + 1] = line
    while #list > KEEP do table.remove(list, 1) end
    ns.Fire("GUILD_CHAT", line)
end

ns.On("CHAT_MSG_GUILD", function(...) Take("CHAT_MSG_GUILD", ...) end)

-- A client without the link with Discord does not know the event.
local frame = CreateFrame("Frame")
if pcall(frame.RegisterEvent, frame, "CHAT_MSG_GUILD_DISCORD") then
    frame:SetScript("OnEvent", function(_, event, ...) Take(event, ...) end)
end

---------------------------------------------------------------------------
-- The history of the guild chat that the game keeps on the server: what was said while the
-- player was away, and the text of lines after a /reload. It gives the text as codes only
-- (|Kx1|k), so such lines are looked up again in every session. What happened is kept in
-- `restore` of the guild's store, to look for faults.
---------------------------------------------------------------------------

local NEAR = 10          -- seconds between a line and its message in the history
local PER_ASK, ASKS_MAX = 100, 5
local RESTORE_GAP = 60
local TRIES = 3           -- sessions in which a line is looked for; what is not found then is given up
local GUILD_STREAM = 1
local STREAMS = { [GUILD_STREAM] = true, [3] = true } -- Enum.ClubStreamType: Guild, Discord
local run, runAt, counted

local function Ask(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not Secret(v) then return v end
end

-- What is looked for: the times { from, to, gap = line }, and the earliest time needed.
local function Wanted()
    local list, windows, first = Ch.List(), {}, nil
    local function Need(t) if not first or t < first then first = t end end
    for i, l in ipairs(list) do
        local hope = (l.tries or 0) < TRIES
        if l.lost and hope then Need(l.t - NEAR) end
        if l.gap and not l.full and hope and list[i - 1] then
            windows[#windows + 1] = { from = list[i - 1].t, to = l.t, gap = l }
            Need(list[i - 1].t)
        end
    end
    local a = absent[ns.GuildKey() or ""]
    if a and not a.done then
        windows[#windows + 1] = a
        Need(a.from)
    end
    return windows, first
end

-- A message of the history as a line, or nil.
local function Read(message)
    if Secret(message) or type(message) ~= "table" or Secret(message.destroyed) or message.destroyed then return end
    local author, id, text = message.author, message.messageId, message.content
    if Secret(author) or type(author) ~= "table" or Secret(id) or type(id) ~= "table" or Secret(id.epoch) then return end
    if Secret(text) or type(text) ~= "string" then return end
    local at = (tonumber(id.epoch) or 0) / 1e6
    local l = { t = math.floor(at), k = ("%.0f:%s"):format(at * 1e6, tostring(id.position)) }
    local info = author.discordInfo
    if Field(info, "fromDiscord") then
        local called = Field(author, "name")
        l.d, l.n, l.g = true, DiscordName(info, called)
        l.u = not l.g and Account(info, called) or nil
        text = DiscordText(info, text)
    else
        local name, guid = Field(author, "name"), Field(author, "guid")
        -- The name may be a code too, then only the GUID tells who it is.
        if type(name) ~= "string" or name:find("|K", 1, true) then name = nil end
        l.n = ns.Whisper.Resolve(name, guid) or ns.ShortName(name)
    end
    if not l.n or text == "" then return end
    l.x = text
    return l
end

-- Is it the message of this line? Returns how far apart they are, or nil.
local function Match(l, found)
    if l.k or l.gap or (l.d or false) ~= (found.d or false) then return nil end
    local account = found.u or found.g and found.n
    if l.n ~= found.n and not (account and (l.u == account or l.n == account)) then return nil end
    local d = math.abs(l.t - found.t)
    return d <= NEAR and d or nil
end

local function Join(l, found)
    l.k, l.u = found.k, nil
    if l.g and l.n == "Discord" then l.n = found.n end
    if l.lost then
        l.x, l.lost, l.tries = found.x, nil, nil
        run.back = run.back + 1
    end
end

-- The messages to their lines: the closest pairs first, so that a message just before the
-- player came in does not take the line of the next one. The rest are the missed ones.
local function Place(all, windows)
    local list, known, couples, taken = Ch.List(), {}, {}, {}
    for _, l in ipairs(list) do if l.k then known[l.k] = l end end
    for i, found in ipairs(all) do
        if known[found.k] then
            Join(known[found.k], found)
            taken[found] = true
        else
            for at, l in ipairs(list) do
                local d = Match(l, found)
                if d then couples[#couples + 1] = { l = l, found = found, d = d, at = at, i = i } end
            end
        end
    end
    table.sort(couples, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        if a.at ~= b.at then return a.at < b.at end
        return a.i < b.i
    end)
    for _, p in ipairs(couples) do
        if not p.l.k and not taken[p.found] then
            Join(p.l, p.found)
            taken[p.found] = true
        end
    end
    for _, found in ipairs(all) do
        for _, w in ipairs(not taken[found] and windows or {}) do
            if found.t >= w.from and found.t <= w.to then
                found.u = nil
                list[#list + 1] = found
                run.missed = run.missed + 1
                break
            end
        end
    end
end

-- By time; lines of one second stay in their order, or stand as in the history when all are from it.
local function Sort(list)
    local at = {}
    for i, l in ipairs(list) do at[l] = i end
    table.sort(list, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return at[a] < at[b]
    end)
    local from = 1
    while from <= #list do
        local to, all = from, list[from].k ~= nil
        while list[to + 1] and list[to + 1].t == list[from].t do
            to = to + 1
            all = all and list[to].k ~= nil
        end
        if all and to > from then
            local part = { unpack(list, from, to) }
            table.sort(part, function(a, b)
                if #a.k ~= #b.k then return #a.k < #b.k end
                return a.k < b.k
            end)
            for i, l in ipairs(part) do list[from + i - 1] = l end
        end
        from = to + 1
    end
end

-- Everything since `oldest` is known now: the marks of an absence move before it.
local function Cover(windows, oldest, beginning)
    local list = Ch.List()
    for _, w in ipairs(windows) do
        local full = beginning or oldest <= w.from
        if full then w.done = true end
        if w.gap and oldest < w.to then
            local any
            for _, l in ipairs(list) do
                if not l.gap and l.k and l.t > w.from and l.t <= w.to then any = true end
            end
            w.gap.t = full and w.from or oldest
            w.gap.full = full or nil
            if full and not any then w.gap.drop = true end
        end
    end
    for i = #list, 1, -1 do if list[i].drop then table.remove(list, i) end end
end

-- Reads what the game has downloaded, asks for older messages while something is wanted.
local ReadStream
local function ReadAll(club, stream)
    local st = run and run.streams[tostring(stream)]
    -- During a boss fight and the like the game hides everything about messages.
    if not st or ns.Wire.Locked() then return end
    local windows, first = Wanted()
    -- What the guild's own history has covered may still have lines of Discord apart from it.
    if st.type ~= GUILD_STREAM then windows, first = run.windows, run.first end
    if not first then return end
    local before = run.back + run.missed
    local ranges = Ask(C_Club.GetMessageRanges, club, stream)
    local range = type(ranges) == "table" and ranges[#ranges]
    local oldest
    local all = {}
    if range and range.newestMessageId.epoch >= range.oldestMessageId.epoch then
        local from = range.newestMessageId
        for _ = 1, ASKS_MAX + 1 do
            local got = Ask(C_Club.GetMessagesBefore, club, stream, from, PER_ASK)
            if type(got) ~= "table" or #got == 0 then break end
            for _, message in ipairs(got) do
                local l = Read(message)
                if l and not run.used[l.k] then
                    run.used[l.k] = true
                    run.found = run.found + 1
                    all[#all + 1] = l
                end
            end
            local head = not Secret(got[1]) and got[1].messageId
            if not head or head.epoch >= from.epoch then
                oldest = oldest or head
                break
            end
            oldest, from = head, head
        end
        oldest = oldest or range.oldestMessageId
        Place(all, windows)
    end
    local beginning = oldest and Ask(C_Club.IsBeginningOfStream, club, stream, oldest)
    local list = Ch.List()
    if st.type == GUILD_STREAM and oldest then Cover(windows, math.floor(oldest.epoch / 1e6), beginning) end
    Sort(list)
    while #list > KEEP do table.remove(list, 1) end
    if run.back + run.missed > before or oldest then ns.Fire("GUILD_CHAT_BACK") end
    local still = first
    if st.type == GUILD_STREAM then still = select(2, Wanted()) end
    if not still or beginning or st.asks >= ASKS_MAX or oldest and oldest.epoch / 1e6 < first then return end
    st.asks = st.asks + 1
    -- true: already here, no event will come
    if Ask(C_Club.RequestMoreMessagesBefore, club, stream, oldest, PER_ASK) then
        C_Timer.After(0.5, function() ReadStream(club, stream) end)
    end
end

-- The game may hide any part of a message: the page must open all the same.
function ReadStream(club, stream)
    local ok, err = pcall(ReadAll, club, stream)
    if not ok and run then run.err = tostring(err):sub(1, 200) end
end

function Ch.Restore()
    if not (C_Club and C_Club.GetMessagesBefore and C_Club.GetMessageRanges) then return end
    local windows, first = Wanted()
    if not first or ns.Wire.Locked() or runAt and ns.Now() - runAt < RESTORE_GAP then return end
    local club = Ask(C_Club.GetGuildClubId)
    local streams = club and Ask(C_Club.GetStreams, club)
    if type(streams) ~= "table" then return end
    runAt = ns.Now()
    run = { windows = windows, first = first, streams = {}, used = {}, found = 0, back = 0, missed = 0 }
    local mine, report = run, { at = runAt, first = first, streams = 0, asks = 0 }
    for _, s in ipairs(streams) do
        if not Secret(s.streamType) and STREAMS[s.streamType] then
            local stream = s.streamId
            run.streams[tostring(stream)] = { asks = 0, type = s.streamType }
            report.streams = report.streams + 1
            -- The game downloads messages only of a stream that is in use.
            if not Ask(C_Club.IsSubscribedToStream, club, stream) then report.focus = Ask(C_Club.FocusStream, club, stream) end
            ReadStream(club, stream)
        end
    end
    C_Timer.After(20, function()
        local s = Store()
        report.found, report.back, report.missed, report.err = mine.found, mine.back, mine.missed, mine.err
        for _, st in pairs(mine.streams) do report.asks = report.asks + st.asks end
        if not s then return end
        s.restore = report
        -- Counted once in a session, and only when the server has given the history at all.
        if counted or mine.found == 0 then return end
        counted = true
        for _, l in ipairs(s.list) do
            if l.lost or l.gap and not l.full then l.tries = (l.tries or 0) + 1 end
        end
    end)
end

local history = CreateFrame("Frame")
for _, event in ipairs({ "CLUB_MESSAGE_HISTORY_RECEIVED", "CLUB_STREAM_SUBSCRIBED" }) do
    pcall(history.RegisterEvent, history, event)
end
history:SetScript("OnEvent", function(_, _, club, stream)
    if run and run.streams[tostring(stream)] then ReadStream(club, stream) end
end)

-- From a click or a key only. Returns ok, err.
function Ch.Send(text)
    text = tostring(text or ""):gsub("[\r\n]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return false, Tr["Напишите текст сообщения."] end
    if #text > Ch.MAX_BYTES then return false, Tr["Слишком длинно для чата игры: сократите или разделите на два сообщения."] end
    if C_GuildInfo and C_GuildInfo.CanSpeakInGuildChat then
        local ok, can = pcall(C_GuildInfo.CanSpeakInGuildChat)
        if ok and can == false then return false, Tr["У вашего ранга нет права писать в чат гильдии."] end
    end
    if not ns.TrySendChat(text, "GUILD") then return false, Tr["Игра не дала написать в чат гильдии."] end
    return true
end
