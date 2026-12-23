-- GuildCrown: who in the guild has the addon, and the "how to get it" whisper.
--
-- Sync collections:
--   addonu    id = name: { ver, at }  — written by the player's own copy, so a
--             player is known to have the addon when offline too. (Any other record
--             written by them proves the same.)
--   addonlink id = "cfg": { url, text, auto, since } — where the addon is and how
--             to install it. auto: newcomers who joined after `since` get it by
--             themselves, sent by the auto-whisper sender. "announce" right.
--   linksent  id = name: { at } — already got the link. "announce" right.

local _, ns = ...
local Tr = ns.Tr

local A = {}
ns.AddonUsers = A

A.USERS = "addonu"
A.LINK = "addonlink"
A.SENT = "linksent"
A.RIGHT = "announce"
A.URL_MAX = 150            -- bytes; the link must fit into one whisper
A.TEXT_MAX = 200           -- letters
A.DEFAULT_TEXT = Tr["Как поставить: скачайте архив, папку GuildCrown из него положите в "]
    .. Tr["World of Warcraft/_forever_/Interface/AddOns и перезайдите в игру. Открыть: /gcrown"]

local GAP = 2              -- seconds between whispers
local GRACE = 60           -- a newcomer must be online this long (their addon says hello first)
local NEW_DAYS = 14        -- a newcomer first seen online later than this is not written to

---------------------------------------------------------------------------
-- Collections
---------------------------------------------------------------------------

ns.Sync.Register(A.USERS, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        if author ~= id or not ns.Roster.IsMember(author) then return false end
        return data == nil or (type(data) == "table" and type(data.ver) == "string" and #data.ver <= 20
            and type(data.at) == "number")
    end,
})

local function ValidUrl(url)
    return type(url) == "string" and #url <= A.URL_MAX and url:find("^[^%s|]+%.[^%s|]+$") ~= nil
end

ns.Sync.Register(A.LINK, {
    canWrite = function(author, data, _, id)
        if id ~= "cfg" or not ns.Roster.IsMember(author) or not ns.Perms.Can(author, A.RIGHT) then return false end
        return data == nil or (type(data) == "table" and (data.url == "" or ValidUrl(data.url))
            and type(data.text) == "string" and #data.text <= A.TEXT_MAX * 2
            and type(data.auto) == "boolean" and type(data.since) == "number")
    end,
})

ns.Sync.Register(A.SENT, {
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) or not ns.Perms.Can(author, A.RIGHT) then
            return false
        end
        return data == nil or (type(data) == "table" and type(data.at) == "number")
    end,
})

---------------------------------------------------------------------------
-- Who has the addon
---------------------------------------------------------------------------

-- Tells the guild about this copy: at login when the version is new, else once a day.
function A.Report()
    local me = ns.PlayerName()
    if not ns.Roster.IsMember(me) then return end
    local old = ns.Sync.Get(A.USERS, me)
    if old and old.ver == ns.VERSION and ns.Now() - old.at < 86400 then return end
    ns.Sync.Put(A.USERS, me, { ver = ns.VERSION, at = ns.Now() })
end

local reported = false
ns.Listen("ROSTER", function()
    if reported or not ns.Roster.loaded then return end
    reported = true
    C_Timer.After(40, A.Report)
end)

-- When each member was first noticed online: a copy needs a moment to load.
local onlineSince = {}
ns.Listen("ROSTER", function()
    for _, m in ipairs(ns.Roster.list) do
        onlineSince[m.name] = m.online and (onlineSince[m.name] or ns.Now()) or nil
    end
end)
local ANSWER = 3 * 60       -- after coming online the addon has answered by then
local QUIET = 45 * 60       -- a copy says hello every 20 minutes

-- "online" (the addon answers now), "silent" (had it, is in the game, but the
-- addon does not answer), "known" (had it on, offline or just came online) or
-- nil; then the version and when it was last seen, where known.
function A.State(name)
    if ns.IsMe(name) then return "online", ns.VERSION end
    local peer = ns.Sync.peers[name]
    local online = ns.Roster.IsOnline(name)
    if peer and online then
        if ns.Now() - (peer.seen or 0) <= QUIET then return "online", peer.ver end
        return "silent", peer.ver, peer.seen
    end
    local had = online and ns.Now() - (onlineSince[name] or ns.Now()) >= ANSWER and "silent" or "known"
    local d = ns.Sync.Get(A.USERS, name)
    if d then return had, d.ver, d.at end
    -- Their report has not come this far, but something else of theirs has.
    local at = ns.Sync.WroteAt(name)
    if at then return had, nil, at end
    local lately, seen = ns.Sync.SeenLately(name)
    if lately then return had, nil, seen end
end

-- Does `name` use the addon, for choosing between its window and a whisper?
-- Not only who answers now: a copy that has just loaded knows nobody yet. A
-- player who removed the addon counts as a user for two more days.
local USES_FOR = 2 * 86400
function A.Uses(name)
    if ns.Sync.HasAddon(name) or ns.Sync.SeenLately(name) then return true end
    local d = ns.Sync.Get(A.USERS, name)
    return d ~= nil and ns.Now() - d.at < USES_FOR
end

-- { total, online, users, usersOnline } over the whole guild.
function A.Counts()
    local n = { total = 0, online = 0, users = 0, usersOnline = 0 }
    for _, m in ipairs(ns.Roster.list) do
        local state = A.State(m.name)
        n.total = n.total + 1
        if m.online then n.online = n.online + 1 end
        if state then n.users = n.users + 1 end
        if state == "online" then n.usersOnline = n.usersOnline + 1 end
    end
    return n
end

---------------------------------------------------------------------------
-- The link
---------------------------------------------------------------------------

function A.Config()
    return ns.Sync.Get(A.LINK, "cfg") or { url = "", text = A.DEFAULT_TEXT, auto = false, since = 0 }
end

function A.CanSend()
    return ns.Perms.ICan(A.RIGHT)
end

local function Letters(text)
    return select(2, text:gsub("[^\128-\191]", ""))
end

function A.SaveConfig(url, text, auto)
    if not A.CanSend() then return false, Tr["Нет права «Объявления и автошёпот»."] end
    url = tostring(url or ""):gsub("%s+", "")
    text = tostring(text or ""):gsub("[\r\n|]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if url ~= "" and not ValidUrl(url) then
        return false, (Tr["Это не похоже на ссылку (или она длиннее %d символов)."]):format(A.URL_MAX)
    end
    if auto and url == "" then return false, Tr["Сначала вставьте ссылку."] end
    if Letters(text) > A.TEXT_MAX then return false, (Tr["Пояснение длиннее %d букв."]):format(A.TEXT_MAX) end
    local old = A.Config()
    local since = old.auto and old.since or ns.Now()
    return ns.Sync.Put(A.LINK, "cfg", { url = url, text = text, auto = auto and true or false, since = since })
end

-- The whispers: the link in the first one, whole; then how to install.
function A.Compose(cfg)
    local head = (Tr["[%s] Наш аддон GuildCrown: %s"]):format(ns.GuildName() or Tr["Гильдия"], cfg.url)
    if #head > 255 then head = "GuildCrown: " .. cfg.url end
    local lines = { head }
    for _, line in ipairs(ns.SplitChat(cfg.text, 3)) do lines[#lines + 1] = line end
    return lines
end

-- May `name` get the link? Returns true, or false and why not. `again`: also
-- when they already got it.
function A.CanGet(name, again)
    if ns.IsMe(name) or A.State(name) then return false, Tr["аддон уже есть"] end
    if not ns.Roster.IsOnline(name) then return false, Tr["не в сети"] end
    local log = ns.Whisper.Log(name)
    if log and log.out then return false, Tr["просил не писать"] end
    if not again and ns.Sync.Get(A.SENT, name) then return false, Tr["уже отправляли"] end
    return true
end

function A.Targets()
    local list = {}
    for _, m in ipairs(ns.Roster.list) do
        if A.CanGet(m.name) then list[#list + 1] = m.name end
    end
    return list
end

local queue, queued, sent = {}, {}, 0

function A.Waiting()
    return #queue
end

-- Queues the link for `names`. Returns ok, err, how many.
function A.Send(names, again)
    if not A.CanSend() then return false, Tr["Нет права «Объявления и автошёпот»."] end
    if A.Config().url == "" then return false, Tr["Сначала вставьте ссылку и сохраните."] end
    local n = 0
    for _, name in ipairs(names) do
        if not queued[name] and A.CanGet(name, again) then
            queued[name] = true
            queue[#queue + 1] = name
            n = n + 1
        end
    end
    ns.Fire("ADDON_USERS")
    if n == 0 then return false, Tr["Сейчас некому отправлять."] end
    return true, nil, n
end

local lines, to = {}, nil -- the player being written to now

local function SendNext()
    if #lines == 0 then
        to = table.remove(queue, 1)
        if not to then return end
        queued[to] = nil
        local cfg = A.Config()
        -- things may have changed while they waited: went offline, installed it
        if cfg.url == "" or not A.CanGet(to, true) or not ns.Sync.Put(A.SENT, to, { at = ns.Now() }) then return end
        lines = A.Compose(cfg)
        sent = sent + 1
    end
    if not ns.Whisper.SendWhisper(to, table.remove(lines, 1)) then
        ns.Sync.Delete(A.SENT, to)
        lines, queue, queued, sent = {}, {}, {}, 0
        ns.Whisper.paused = Tr["игра не дала отправить шёпот"]
        ns.Print(Tr["рассылка ссылки на аддон остановлена: игра не дала отправить ЛС."])
        ns.Fire("WHISPER")
    end
end

-- Newcomers: joined after the option was switched on, online for a while, no addon.
local seenSince = {}
function A.CheckNewcomers()
    local cfg = A.Config()
    if not cfg.auto or cfg.url == "" or ns.Whisper.paused or not ns.Whisper.IsActive() then return end
    local now = ns.Now()
    for _, j in ipairs((ns.Stats.Changes(NEW_DAYS))) do
        if j.t >= cfg.since then
            if not A.CanGet(j.name) then
                seenSince[j.name] = nil
            else
                seenSince[j.name] = seenSince[j.name] or now
                if now - seenSince[j.name] >= GRACE then A.Send({ j.name }) end
            end
        end
    end
end

function A.Tick()
    if #lines == 0 and #queue == 0 then
        if sent > 0 then
            ns.Print((Tr["ссылка на аддон отправлена в ЛС, игроков: %d."]):format(sent))
            sent = 0
            ns.Fire("ADDON_USERS")
        end
        return
    end
    SendNext()
    ns.Fire("ADDON_USERS")
end

C_Timer.NewTicker(GAP, function() A.Tick() end)
C_Timer.NewTicker(15, function() A.CheckNewcomers() end)

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == A.USERS or coll == A.LINK or coll == A.SENT then ns.Fire("ADDON_USERS") end
end)
ns.Listen("PEERS", function() ns.Fire("ADDON_USERS") end)
