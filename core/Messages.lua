-- GuildCrown messages: write to a guild member who is offline; they read it
-- and can answer when they log in.
--
-- Addons cannot reach the internet, so a message waits in the shared
-- collection "msg" (kept by every copy of the addon in the guild) only until
-- it is delivered: the recipient's copy takes it into its own saved list and
-- deletes the shared record, so the other copies drop it too. After that the
-- conversation lives only with the two players (GuildCrownDB.msgs).
--
-- Shared record (id = Sync.NewId()):  { to, from, text, t, e }
--   written only by `from`; deleted by `to` (delivered), by `from` (recalled)
--   or by anyone once it is long expired. Never changed.
-- The sender learns of delivery when the deletion by `to` reaches them.
-- "Прочитано" is a direct message to the sender, if they are online then.

local _, ns = ...
local Tr = ns.Tr

local M = {}
ns.Messages = M

M.COLL = "msg"
M.MAX = 500                 -- letters in a message
M.TTL = 30 * 86400          -- undelivered messages wait this long
M.MAX_WAITING = 30          -- undelivered messages per sender
M.KEEP = 200                -- messages kept per conversation on this character
local CLEAN_AFTER = 3 * 86400 -- anyone removes a message expired this long ago

local function Same(a, b)
    return a ~= nil and b ~= nil and ns.ShortName(a) == ns.ShortName(b)
end

local function WaitingFrom(author)
    local n = 0
    for _, d in ns.Sync.Each(M.COLL) do
        if Same(d.from, author) then n = n + 1 end
    end
    return n
end

-- openRelay: the author is usually offline when the recipient logs in (perhaps
-- with a GuildCrown installed only now), so any member's copy hands the message
-- over, and hands the "delivered" mark back.
ns.Sync.Register(M.COLL, {
    openRelay = true,
    canWrite = function(author, data, old)
        if not ns.Roster.IsMember(author) then return false end
        local od = old and not old.x and old.d or nil
        if data == nil then
            if not od then return old == nil end
            return Same(od.to, author) or Same(od.from, author) or od.e + CLEAN_AFTER < ns.Now()
        end
        if old then return false end -- messages are never changed
        return Same(data.from, author) and type(data.to) == "string" and ns.Roster.IsMember(data.to)
            and not Same(data.to, author)
            and type(data.text) == "string" and data.text ~= "" and #data.text <= M.MAX * 2
            and type(data.t) == "number" and type(data.e) == "number" and data.e <= data.t + M.TTL + 60
            and WaitingFrom(author) < M.MAX_WAITING
    end,
})

---------------------------------------------------------------------------
-- Local store: GuildCrownDB.msgs[id] = { id, with, out, text, t, st, read }
--   out = true: written by me; st = "wait" | "done" | "read" | "lost"
--   out = false: written to me; read = true once opened
---------------------------------------------------------------------------

local function Store()
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.msgs = type(GuildCrownDB.msgs) == "table" and GuildCrownDB.msgs or {}
    return GuildCrownDB.msgs
end

local function Changed()
    ns.Fire("MESSAGES_CHANGED")
end

-- Conversations, newest first: { with, last = msg, unread = n, count = n }
function M.Conversations()
    local by = {}
    for _, m in pairs(Store()) do
        local key = ns.ShortName(m.with) or m.with
        local c = by[key]
        if not c then
            c = { with = m.with, unread = 0, count = 0 }
            by[key] = c
        end
        c.count = c.count + 1
        if not m.out and not m.read then c.unread = c.unread + 1 end
        if not c.last or m.t > c.last.t then c.last = m end
    end
    local list = {}
    for _, c in pairs(by) do list[#list + 1] = c end
    table.sort(list, function(a, b) return a.last.t > b.last.t end)
    return list
end

-- Messages with one player, oldest first.
function M.Thread(with)
    local list = {}
    for _, m in pairs(Store()) do
        if Same(m.with, with) then list[#list + 1] = m end
    end
    table.sort(list, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.id < b.id
    end)
    return list
end

function M.Unread()
    local n = 0
    for _, m in pairs(Store()) do
        if not m.out and not m.read then n = n + 1 end
    end
    return n
end

-- Keeps the newest M.KEEP messages of a conversation.
local function Trim(with)
    local list = M.Thread(with)
    local store = Store()
    for i = 1, #list - M.KEEP do store[list[i].id] = nil end
end

local function Clean(text)
    text = tostring(text or ""):gsub("|", "/"):gsub("\r", ""):gsub("\n\n\n+", "\n\n")
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    local count, cut = 0, #text
    for pos in text:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > M.MAX then
            cut = pos - 1
            break
        end
    end
    return text:sub(1, cut)
end

-- Whether a player (online or not) is known to have GuildCrown.
function M.HasAddon(name)
    if ns.Sync.HasAddon(name) then return true end
    local key = ns.ShortName(name)
    -- every copy of the addon shares its gear score; officers also the whisper setting
    if key and (ns.Sync.Raw("gs", key) or ns.Sync.Raw("wcfg", key)) then return true end
    local seen = GuildCrownSync and GuildCrownSync.addonSeen
    return seen ~= nil and key ~= nil and seen[key] ~= nil
end

-- Returns ok, err.
function M.Send(to, text)
    local member = ns.Roster.Get(to)
    if not member then return false, Tr["Такого игрока нет в гильдии."] end
    if ns.IsMe(member.name) then return false, Tr["Себе писать не нужно."] end
    text = Clean(text)
    if text == "" then return false, Tr["Напишите текст сообщения."] end
    if WaitingFrom(ns.PlayerName()) >= M.MAX_WAITING then
        return false, (Tr["Не доставлено уже %d ваших сообщений: подождите, пока игроки зайдут."]):format(M.MAX_WAITING)
    end
    local id, now = ns.Sync.NewId(), ns.Now()
    local ok, err = ns.Sync.Put(M.COLL, id, { to = member.name, from = ns.PlayerName(), text = text, t = now, e = now + M.TTL })
    if not ok then return false, err end
    Store()[id] = { id = id, with = member.name, out = true, text = text, t = now, st = "wait" }
    Trim(member.name)
    Changed()
    return true
end

-- Takes back a message that is not delivered yet.
function M.Recall(id)
    local m = Store()[id]
    if not m or not m.out or m.st ~= "wait" then return false, Tr["Сообщение уже доставлено."] end
    local ok, err = ns.Sync.Delete(M.COLL, id)
    if not ok then return false, err end
    Store()[id] = nil
    Changed()
    return true
end

-- Removes the conversation from this character (the other player keeps theirs).
function M.DeleteConversation(with)
    local store = Store()
    for _, m in ipairs(M.Thread(with)) do
        if m.out and m.st == "wait" then ns.Sync.Delete(M.COLL, m.id) end
        store[m.id] = nil
    end
    Changed()
end

-- Marks a conversation read; tells the senders who are online.
function M.MarkRead(with)
    local ids = {}
    for _, m in ipairs(M.Thread(with)) do
        if not m.out and not m.read then
            m.read = true
            ids[#ids + 1] = m.id
        end
    end
    if #ids == 0 then return end
    local member = ns.Roster.Get(with)
    if member and member.online and ns.Sync.HasAddon(member.name) then
        ns.Sync.SendTo(member.fullName or member.name, "msg_read", ids)
    end
    Changed()
end

ns.Sync.OnDirect("msg_read", function(sender, ids)
    if type(ids) ~= "table" then return end
    local store, any = Store(), false
    for _, id in ipairs(ids) do
        local m = type(id) == "string" and store[id]
        if m and m.out and Same(m.with, sender) and m.st ~= "read" then
            m.st = "read"
            any = true
        end
    end
    if any then Changed() end
end)

---------------------------------------------------------------------------
-- Delivery: take messages addressed to me, learn which of mine arrived.
---------------------------------------------------------------------------

local function Deliver()
    if not ns.Roster.loaded or not IsInGuild() then return end
    local store, now = Store(), ns.Now()
    local fresh, changed = {}, false
    local toDelete = {}
    for id, d in ns.Sync.Each(M.COLL) do
        if ns.IsMe(d.to) then
            if not store[id] then
                store[id] = { id = id, with = d.from, out = false, text = d.text, t = d.t }
                fresh[#fresh + 1] = store[id]
                Trim(d.from)
            end
            toDelete[#toDelete + 1] = id
        elseif ns.IsMe(d.from) then
            if d.e < now then toDelete[#toDelete + 1] = id end
        elseif d.e + CLEAN_AFTER < now then
            toDelete[#toDelete + 1] = id
        end
    end
    for _, id in ipairs(toDelete) do ns.Sync.Delete(M.COLL, id) end
    -- my messages: delivered when the recipient deleted the shared copy
    for id, m in pairs(store) do
        if m.out and m.st == "wait" then
            local rec = ns.Sync.Raw(M.COLL, id)
            if rec and rec.x then
                if Same(rec.a, m.with) then m.st = "done" else m.st = "lost" end
                changed = true
            elseif rec and rec.d and rec.d.e < now then
                m.st = "lost"
                changed = true
            elseif not rec and now - m.t > 600 then
                -- the shared copy is gone without a trace (e.g. after /gcrown reset)
                m.st = "lost"
                changed = true
            end
        end
    end
    if #fresh > 0 then
        table.sort(fresh, function(a, b) return a.t < b.t end)
        ns.Fire("MESSAGES_NEW", fresh)
    end
    if #fresh > 0 or changed or #toDelete > 0 then Changed() end
end
M.Deliver = Deliver

local pending = false
local function DeliverSoon()
    if pending then return end
    pending = true
    C_Timer.After(1, function()
        pending = false
        Deliver()
    end)
end

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == M.COLL then DeliverSoon() end
end)

-- A player with the addon appeared: hand them my waiting messages at once.
local pushed = {} -- [short name] = true while that peer stays online
local function PushWaiting()
    for key in pairs(pushed) do
        if not ns.Sync.peers[key] then pushed[key] = nil end
    end
    for name in pairs(ns.Sync.peers) do
        if not pushed[name] then
            pushed[name] = true
            local ids = {}
            for id, d in ns.Sync.Each(M.COLL) do
                if ns.IsMe(d.from) and Same(d.to, name) then ids[#ids + 1] = id end
            end
            if #ids > 0 then
                local m = ns.Roster.Get(name)
                ns.Sync.PushTo(m and m.fullName or name, M.COLL, ids)
            end
        end
    end
end
ns.Listen("PEERS", function() if ns.Roster.loaded then PushWaiting() end end)

-- Players seen with the addon, kept between sessions (for the "no addon" hint).
ns.Listen("PEERS", function()
    GuildCrownSync = type(GuildCrownSync) == "table" and GuildCrownSync or {}
    GuildCrownSync.addonSeen = GuildCrownSync.addonSeen or {}
    for name in pairs(ns.Sync.peers) do
        GuildCrownSync.addonSeen[ns.ShortName(name) or name] = ns.Now()
    end
end)

local loginDone = false
ns.Listen("ROSTER", function()
    if loginDone or not ns.Roster.loaded then return end
    loginDone = true
    C_Timer.After(12, Deliver)
    Changed() -- the unread counter
end)
