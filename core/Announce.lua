-- GuildCrown announcements: a line shown in large letters in the middle of
-- the screen, with a sound, to everyone in the audience who has the addon.
--
-- Records of the "ann" collection (id = Sync.NewId()):
--   text, aud — audience, by — author, t — sent, e — shown until
-- Players who log in before `e` see it then. Written only by its author,
-- who needs the "announce" right; deleted by the author or the guild master.
--   l  — how long it lives: "now" for those in the game at the moment (e is only
--        INSTANT ahead, which is what copies older than this field go by),
--        "keep" until deleted, newcomers get it too (e is years ahead),
--        nil — until e. Any copy hands announcements on: the author is not
--        always online when a newcomer comes.
--   o  — true: once for every player, now or at the next login, within ONCE; goes with
--        l = "keep", which is what copies older than this field go by. An account
--        that has seen it on one character does not get it on the others.
--   f  — nil: everyone | "with" / "without": only players with / without the
--        addon.  ch — "guild" | "pm" | nil: also written to guild chat / in
--        whispers.  pm — true: whispers besides guild chat (ch = "guild").
-- Players without the addon get only the chat line. A "without" record has
-- e = t, so no copy (older versions included) opens a window for it; it is
-- kept for the list of last announcements. Guild chat cannot be filtered: the
-- whole guild sees that line. Whispers go to members who are online, one at a
-- time, except those who told the auto-whisper never to write.
--   cat — category key (N.CATEGORIES), nil: a plain announcement
--   ng  — true: not for players who are in a party or raid. The game does not
--        tell who is grouped, so a copy in a group keeps its own window shut,
--        and before whispering the sender's copy asks the others (AskGroups).
--
-- Who got it, both with id "<announcement>|<name>":
--   "annread" { s, at }  written by the player's own copy:
--        "S" the window was shown, "R" read, "G" not shown, was in a group
--   "annpm"   { at, g }  written by the author's copy: whispered, or with
--        g = true not whispered, was in a group
-- Copies older than 1.45.0 do not report anything.

local _, ns = ...
local Tr = ns.Tr

local N = {}
ns.Announce = N

N.COLL = "ann"
N.READ = "annread"
N.PM = "annpm"
N.CATEGORIES = {
    { key = "", text = Tr["Объявление"] },
    { key = "raid", text = Tr["Сбор в рейд"] },
    { key = "group", text = Tr["Сбор в группу"] },
    { key = "pvp", text = Tr["Сбор на PvP"] },
    { key = "news", text = Tr["Новости гильдии"] },
}
local CATEGORY = {}
for _, c in ipairs(N.CATEGORIES) do CATEGORY[c.key] = c.text end
N.INSTANT = 120
-- A copy that was in the game when an instant announcement was sent shows it this
-- long: messages wait while the chat is locked during a boss fight.
local INSTANT_LATE = 1800
local FOREVER = 10 * 365 * 86400
local ONCE = 30 * 86400
N.LIVES = { "now", "once", 3600, 3 * 3600, 12 * 3600, 86400, 3 * 86400, 7 * 86400, "keep" }
N.MAX = 200
local KEEP_DAYS = 7
local startedAt = ns.Now()

local function IsMaster(name)
    return ns.Roster.RankIndex(name) == 0
end

ns.Sync.Register(N.COLL, {
    retry = true,
    openRelay = true,
    canWrite = function(author, data, old)
        if not ns.Roster.IsMember(author) then return false end
        local od = old and not old.x and old.d or nil
        if data == nil then
            if not od then return ns.Perms.Can(author, "announce") end
            return od.by == author or IsMaster(author)
        end
        if od and od.by ~= author then return false end
        return type(data.text) == "string" and data.text ~= "" and #data.text <= N.MAX * 2
            and ns.Audience.Valid(data.aud) and data.by == author and ns.Perms.Can(author, "announce")
            and type(data.t) == "number" and type(data.e) == "number"
            and (data.cat == nil or (type(data.cat) == "string" and #data.cat <= 16))
            and (data.ng == nil or data.ng == true)
            and (data.o == nil or data.o == true)
            and (data.l == nil or data.l == "now" or data.l == "keep")
    end,
})

-- Marks are dropped a day after their announcement leaves the list.
local function Fresh(at)
    return type(at) == "number" and at > ns.Now() - (KEEP_DAYS + 1) * 86400
end

local MARKS = { S = true, R = true, G = true }

ns.Sync.Register(N.READ, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        return type(id) == "string" and id:match("^[^|]+|(.+)$") == author and ns.Roster.IsMember(author)
            and type(data) == "table" and MARKS[data.s] == true and Fresh(data.at)
    end,
})

ns.Sync.Register(N.PM, {
    openRelay = true,
    retry = true,
    canWrite = function(author, data, _, id)
        local ann = type(id) == "string" and id:match("^([^|]+)|.+$")
        if not ann or not ns.Roster.IsMember(author) or not ns.Perms.Can(author, "announce") then return false end
        local d = ns.Sync.Get(N.COLL, ann)
        if d and d.by ~= author then return false end
        return type(data) == "table" and Fresh(data.at) and (data.g == nil or data.g == true)
    end,
})

local function ForgetOld()
    for _, coll in ipairs({ N.READ, N.PM }) do
        ns.Sync.Forget(coll, function(id)
            local d = ns.Sync.Get(coll, id)
            return not d or not Fresh(d.at)
        end)
    end
end

function N.Get(id)
    return (ns.Sync.Get(N.COLL, id))
end

function N.CategoryText(d)
    return CATEGORY[d.cat or ""] or CATEGORY[""]
end

function N.CanSend()
    return ns.Perms.ICan("announce")
end

-- Who has read it is for its author and those with the "announce" right. Only the
-- page hides it: the marks themselves are in every copy, so they spread fast.
function N.CanSeeReceipts(d)
    return d ~= nil and (d.by == ns.PlayerName() or N.CanSend())
end

function N.CanDelete(d)
    local me = ns.PlayerName()
    return d ~= nil and (d.by == me or IsMaster(me))
end

-- Does a player who logs in now still get it?
function N.IsOn(d)
    return d.l ~= "now" and d.f ~= "without" and ns.Now() < d.e
end

-- Marks are kept for a week: an older announcement has lost the first ones.
function N.MarksGone(d)
    return not Fresh(d.t)
end

-- Announcements of the last week and those kept until deleted, newest first.
function N.List()
    local list = {}
    local limit = ns.Now() - KEEP_DAYS * 86400
    for id, d in ns.Sync.Each(N.COLL) do
        if d.t > limit or (d.l == "keep" and N.IsOn(d)) then list[#list + 1] = { id = id, d = d } end
    end
    table.sort(list, function(a, b) return a.d.t > b.d.t end)
    return list
end

local function Trim(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[\r\n|]", " ")
    local count, cut = 0, #text
    for pos in text:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > N.MAX then
            cut = pos - 1
            break
        end
    end
    return text:sub(1, cut)
end

---------------------------------------------------------------------------
-- Who is in a party or raid now
---------------------------------------------------------------------------

local ASK_EVERY, BUSY_FOR = 30, 75
local busy = {}       -- [name] = when a copy last told they are in a group
local lastAsk = 0
local answered = {}   -- [name] = when we last answered this player

-- Guild members in the player's own group, [name] = true.
local function OwnGroup()
    local names = {}
    if not IsInGroup() then return names end
    local raid = IsInRaid()
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        if UnitExists(unit) then
            local m = ns.Roster.FindUnit(unit)
            if m then names[m.name] = true end
        end
    end
    return names
end

-- Asks every copy in the guild; the answers come within a few seconds.
function N.AskGroups()
    local now = ns.Now()
    if now - lastAsk < ASK_EVERY then return end
    lastAsk = now
    ns.Sync.SendGuild("ann_grp")
end

ns.Sync.OnDirect("ann_grp", function(sender)
    local now = ns.Now()
    if not IsInGroup() or now - (answered[sender] or 0) < ASK_EVERY / 2 then return end
    answered[sender] = now
    C_Timer.After(math.random() * 2, function()
        -- Those with the addon answer themselves.
        local names = {}
        for name in pairs(OwnGroup()) do
            if not ns.IsMe(name) and not ns.AddonUsers.Uses(name) then names[#names + 1] = name end
        end
        if IsInGroup() then ns.Sync.SendTo(sender, "ann_in", { n = names }) end
    end)
end)

ns.Sync.OnDirect("ann_in", function(sender, payload)
    busy[sender] = ns.Now()
    local names = type(payload) == "table" and type(payload.n) == "table" and payload.n or {}
    for i = 1, math.min(#names, 40) do
        if type(names[i]) == "string" and ns.Roster.IsMember(names[i]) then busy[names[i]] = ns.Now() end
    end
    ns.Fire("ANNOUNCE_QUEUE")
end)

-- own: the result of OwnGroup, for asking about many players at once.
function N.InGroup(name, own)
    return ns.Now() - (busy[name] or 0) < BUSY_FOR or (own or OwnGroup())[name] == true
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

-- Who gets a whisper: names, how many were left out for opting out, and with
-- noGroup how many for being in a group.
function N.Recipients(aud, filter, noGroup)
    local list, out, grouped = {}, 0, 0
    local own = noGroup and OwnGroup()
    for _, m in ipairs(ns.Audience.Members(aud)) do
        if m.online and not ns.IsMe(m.name) then
            local has = ns.AddonUsers.Uses(m.name)
            if not filter or (filter == "with") == has then
                local log = ns.Whisper.Log(m.name)
                if log and log.out then out = out + 1
                elseif noGroup and N.InGroup(m.name, own) then grouped = grouped + 1
                else list[#list + 1] = m.name end
            end
        end
    end
    return list, out, grouped
end

local WHISPER_GAP = 2 -- seconds between whispers, so the game does not take them for spam
local queue, sentTo = {}, 0

function N.Waiting()
    return #queue
end

-- Sends the next whisper of the queue.
function N.Tick()
    local item = table.remove(queue, 1)
    if not item then return end
    if item.ng then N.AskGroups() end
    if item.ng and item.first and N.InGroup(item.to) then
        while queue[1] and queue[1].id == item.id and queue[1].to == item.to do table.remove(queue, 1) end
        ns.Sync.Put(N.PM, item.id .. "|" .. item.to, { at = ns.Now(), g = true })
        if #queue > 0 then return N.Tick() end
        item = {}
    end
    if item.to and ns.Roster.IsOnline(item.to) then
        if not ns.Whisper.SendWhisper(item.to, item.text) then
            queue = {}
            ns.Print((Tr["рассылка объявления остановлена: игра не дала отправить ЛС. Успели получить: %d."]):format(sentTo))
            sentTo = 0
            ns.Fire("ANNOUNCE_QUEUE")
            return
        end
        if item.last then
            sentTo = sentTo + 1
            ns.Sync.Put(N.PM, item.id .. "|" .. item.to, { at = ns.Now() })
        end
    end
    if #queue == 0 then
        ns.Print((Tr["объявление разослано в ЛС, игроков: %d."]):format(sentTo))
        sentTo = 0
    end
    ns.Fire("ANNOUNCE_QUEUE")
end
C_Timer.NewTicker(WHISPER_GAP, function() N.Tick() end)

-- channel: "guild" | "pm" | "both" | nil (only the window);  filter: "with" | "without" | nil.
-- opts: cat — category key, noGroup — not to players in a party or raid,
-- life — one of N.LIVES: "now" (default), "once", seconds or "keep".
-- Returns ok, err, id.
function N.Send(text, aud, channel, filter, opts)
    local cat = opts and opts.cat ~= "" and opts.cat or nil
    local ng = opts and opts.noGroup and true or nil
    if not N.CanSend() then return false, Tr["Нет права «Объявления и автошёпот»."] end
    text = Trim(text)
    if text == "" then return false, Tr["Напишите текст объявления."] end
    if filter == "without" and not channel then
        return false, Tr["У игроков без GuildCrown окна нет: выберите чат гильдии или ЛС."]
    end
    -- Grouped players stay in the queue: they are looked at again when their turn comes.
    local pm, guild = channel == "pm" or channel == "both", channel == "guild" or channel == "both"
    local names = pm and N.Recipients(aud, filter) or {}
    if channel == "pm" and filter == "without" and #N.Recipients(aud, filter, ng) == 0 then
        return false, Tr["Сейчас в сети нет подходящих игроков без GuildCrown."]
    end
    local now = ns.Now()
    local life = opts and opts.life or "now"
    if filter == "without" then life = "now" end -- no window at all
    local once = life == "once" or nil
    if once then life = "keep" end
    local lasts = once and ONCE or life == "keep" and FOREVER or life == "now" and N.INSTANT or math.min(tonumber(life) or 0, KEEP_DAYS * 86400)
    local id = ns.Sync.NewId()
    local ok, err = ns.Sync.Put(N.COLL, id,
        { text = text, aud = ns.Audience.Copy(aud), by = ns.PlayerName(), t = now,
            e = filter == "without" and now or now + lasts, l = type(life) == "string" and life or nil, o = once, f = filter, ch = guild and "guild" or channel, pm = pm and guild or nil, cat = cat, ng = ng })
    if not ok then return false, err end
    if pm then
        local said = cat and CATEGORY[cat] and (CATEGORY[cat] .. ": " .. text) or text
        local lines = ns.SplitChat(("[%s] %s"):format(ns.GuildName() or Tr["Гильдия"], said), 3)
        for _, name in ipairs(names) do
            for i, line in ipairs(lines) do
                queue[#queue + 1] = { id = id, to = name, text = line, first = i == 1, last = i == #lines, ng = ng }
            end
        end
        ns.Fire("ANNOUNCE_QUEUE")
    end
    if guild then
        for _, line in ipairs(ns.SplitChat(("[%s] %s"):format(CATEGORY[cat or ""] or CATEGORY[""], text), 3)) do
            if not ns.TrySendChat(line, "GUILD") then return true, Tr["Объявление отправлено, но в чат гильдии написать не вышло."], id end
        end
    end
    return true, nil, id
end

-- Whispers of it that are still waiting are dropped too.
function N.Delete(id)
    local ok, err = ns.Sync.Delete(N.COLL, id)
    if not ok then return false, err end
    for i = #queue, 1, -1 do
        if queue[i].id == id then table.remove(queue, i) end
    end
    ns.Fire("ANNOUNCE_QUEUE")
    return true
end

---------------------------------------------------------------------------
-- Who got it
---------------------------------------------------------------------------

-- Writes the player's own mark; "read" is final.
local function Mark(id, state)
    local d, me = N.Get(id), ns.PlayerName()
    if not d or d.by == me or not ns.Roster.IsMember(me) or not (Fresh(d.t) or d.l == "keep") then return end
    local key = id .. "|" .. me
    local old = ns.Sync.Get(N.READ, key)
    if old and (old.s == state or old.s == "R") then return end
    ns.Sync.Put(N.READ, key, { s = state, at = ns.Now() })
end

-- The player pressed "Понятно" or opened the announcement in the list.
function N.MarkRead(id)
    local d = N.Get(id)
    if d and d.f ~= "without" and ns.Audience.Includes(d.aud, ns.PlayerName()) then Mark(id, "R") end
end

-- What is known about one player: "R" read, "S" window shown, "W" whispered,
-- "G" skipped, was in a group, or nil; and when.
function N.StateOf(id, name)
    local own = ns.Sync.Get(N.READ, id .. "|" .. name)
    if own and own.s ~= "G" then return own.s, own.at end
    local pm = ns.Sync.Get(N.PM, id .. "|" .. name)
    if pm and not pm.g then return "W", pm.at end
    if own or pm then return "G", (own or pm).at end
end

local ORDER = { R = 1, S = 2, W = 3, G = 4 }

-- Everyone the announcement is for, its author aside: { name, m, st, at }, and
-- counts by state; counts.none — no mark, counts.total.
function N.Receipts(id, d)
    local list, n = {}, { R = 0, S = 0, W = 0, G = 0, none = 0, total = 0 }
    for _, m in ipairs(ns.Audience.Members(d.aud)) do
        if m.name ~= d.by then
            local st, at = N.StateOf(id, m.name)
            if st or not d.f or (d.f == "with") == ns.AddonUsers.Uses(m.name) then
                list[#list + 1] = { name = m.name, m = m, st = st, at = at }
                n[st or "none"] = n[st or "none"] + 1
                n.total = n.total + 1
            end
        end
    end
    table.sort(list, function(a, b)
        local x, y = ORDER[a.st] or 9, ORDER[b.st] or 9
        if x ~= y then return x < y end
        if not a.st and a.m.online ~= b.m.online then return a.m.online end
        return a.name < b.name
    end)
    return list, n
end

---------------------------------------------------------------------------
-- Showing
---------------------------------------------------------------------------

local function Seen()
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.annSeen = GuildCrownDB.annSeen or {}
    return GuildCrownDB.annSeen
end

-- "Once" announcements shown on any character of this account: [id] = until.
local function SeenByAccount()
    GuildCrownSync = type(GuildCrownSync) == "table" and GuildCrownSync or {}
    GuildCrownSync.annOnce = GuildCrownSync.annOnce or {}
    return GuildCrownSync.annOnce
end

-- Shows announcements the player has not seen yet (and that are still on).
function N.ShowNew()
    if not ns.Roster.loaded then return end
    local me, now = ns.PlayerName(), ns.Now()
    local seen, once = Seen(), SeenByAccount()
    local list = N.List()
    for i = #list, 1, -1 do
        local item = list[i]
        local d = item.d
        local on = now < d.e or (d.l == "now" and d.f ~= "without" and startedAt <= d.t and now < d.t + INSTANT_LATE)
        if not seen[item.id] and on and ns.Audience.Includes(d.aud, me) then
            seen[item.id] = d.e
            if d.ng and d.by ~= me and IsInGroup() then
                Mark(item.id, "G")
            elseif d.o and once[item.id] then
                Mark(item.id, "S") -- the same player, on another character
            else
                if d.o then once[item.id] = d.e end
                Mark(item.id, "S")
                ns.Fire("ANNOUNCE", d, item.id) -- the author too: so they see what the guild sees
            end
        end
    end
    for id, e in pairs(seen) do
        if type(e) ~= "number" or e < now - KEEP_DAYS * 86400 then seen[id] = nil end
    end
    for id, e in pairs(once) do
        if type(e) ~= "number" or e < now then once[id] = nil end
    end
end

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == N.COLL then C_Timer.After(0.5, N.ShowNew) end
end)

local loginChecked = false
ns.Listen("ROSTER", function()
    if loginChecked or not ns.Roster.loaded then return end
    loginChecked = true
    ForgetOld()
    C_Timer.After(15, N.ShowNew)
end)
