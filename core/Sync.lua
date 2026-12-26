-- GuildCrown sync: shared records kept by every copy of the addon in the guild.
--
-- Data is split into collections (statics, polls, ...). A record is
--   { v = version, a = author, d = data }   or, once deleted,   { v, a, x = true }
-- and the newer version wins everywhere (ties go to the author name).
-- Each collection says who may write a record; every copy checks that against
-- the guild roster and the rank rights before it accepts a record.
--
-- Protocol (core/Wire.lua turns messages into addon messages). HELLO, HI and MANIFEST
-- also say what this copy can read: p = 2 the prefix for long transfers, z = 1
-- compressed messages; both are used only towards copies that said so. u = 1: takes
-- events and polls from anyone, older copies only from someone with the right.
--   HELLO {ver, dg}      guild  — I logged in; dg is a digest of my data;
--                                  skip = who promised a manifest and did not send it
--   HI {ver}             whisper — reply to HELLO: I have the addon too
--   BUSY {to, take}      guild  — take: I answer `to`, the rest stay quiet (sent before
--                                  the manifest, which takes long); without take: `to`
--                                  itself has got a manifest
--   MANIFEST {m}         whisper — my record versions, from the one who took it
--   REQ {r}              whisper — send me these records
--   RECS {recs}          whisper — records
--   PUT {c, i, r}        guild  — one record changed
--   D {k, p}             whisper — a direct message for a module (Sync.SendTo)
-- Private collections (canRead) never go to the guild: a PUT is whispered to the
-- readers online, HELLO has their digest apart (pdg), and a reader who sees another
-- digest answers with a MANIFEST of these collections only (priv = true).

local _, ns = ...
local Tr = ns.Tr

local Wire = ns.Wire
local PROTOCOL = 2
local HELLO_INTERVAL = 20 * 60
local HI_COOLDOWN = 10 * 60
local TOMBSTONE_DAYS = 90
local RECS_PER_MESSAGE = 10
local RECS_PER_PACKED = 60  -- many alike records compress better together

local Sync = {
    collections = {},
    peers = {},         -- [name] = { ver = "1.2.0", seen = time, p = protocol, z = reads compressed }
    lastSync = nil,     -- { with = name, at = time, got = n, sent = n }
}
ns.Sync = Sync

local lastIssued = 0
local pendingOffers = {}   -- [name] = { said = true once the guild was told } until the manifest goes
local servedAt = 0         -- when this copy last sent someone a manifest
local lastHiTo = {}
local syncPartner, syncPartnerAt
local deferred = {}        -- records that arrived before the roster loaded

---------------------------------------------------------------------------
-- Storage
---------------------------------------------------------------------------

local function GuildStore()
    local key = ns.GuildKey()
    if not key then return nil end
    GuildCrownSync = type(GuildCrownSync) == "table" and GuildCrownSync or {}
    GuildCrownSync.guilds = GuildCrownSync.guilds or {}
    local g = GuildCrownSync.guilds[key]
    if not g then
        g = { coll = {} }
        GuildCrownSync.guilds[key] = g
    end
    return g
end

local function CollectionStore(name)
    local g = GuildStore()
    if not g then return nil end
    g.coll[name] = g.coll[name] or {}
    return g.coll[name]
end

local function Newer(a, b)
    if not b then return true end
    if a.v ~= b.v then return a.v > b.v end
    return (a.a or "") > (b.a or "")
end

local function NextVersion(old)
    local v = math.max(ns.Now() * 1000, lastIssued + 1, (old and old.v or 0) + 1)
    lastIssued = v
    return v
end

local function PurgeTombstones()
    local g = GuildStore()
    if not g then return end
    local limit = (ns.Now() - TOMBSTONE_DAYS * 86400) * 1000
    for _, records in pairs(g.coll) do
        for id, rec in pairs(records) do
            if rec.x and rec.v < limit then records[id] = nil end
        end
    end
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

-- opts.canWrite(author, data, oldRecord, id) -> bool; data is nil for a delete.
-- opts.retry: a record refused for want of a right is tried again when the roster
-- or the rights change (see Refuse).
-- opts.openRelay: anyone may forward these records (only the author check
-- applies) — for low-stakes data that should spread fast, like gear scores.
-- opts.urgent(data, id) -> bool: what a newcomer needs first (coming events, open polls).
-- Such records go before all others, and their author's copy hands them over itself.
-- opts.attached(id) -> { [coll] = ids }: records that go along when the author's copy hands over
-- its urgent record `id` (the answers to an event, whose authors may be offline).
-- opts.canRead(name): a private collection, only these players' copies get it.
function Sync.Register(name, opts)
    Sync.collections[name] = opts
end

function Sync.Get(coll, id)
    local records = CollectionStore(coll)
    local rec = records and records[id]
    if rec and not rec.x then return rec.d, rec end
end

-- The stored record itself, a deleted one ({ v, a, x = true }) included.
function Sync.Raw(coll, id)
    local records = CollectionStore(coll)
    return records and records[id]
end

-- Drops records from this copy only, without telling the others: for data that
-- every copy lets go by its age (canWrite must refuse such records too).
function Sync.Forget(coll, isOld)
    local records = CollectionStore(coll) or {}
    for id in pairs(records) do
        if isOld(id) then records[id] = nil end
    end
end

-- Iterates live records: for id, data, rec in Sync.Each(coll)
function Sync.Each(coll)
    local records = CollectionStore(coll) or {}
    local id, rec
    return function()
        repeat
            id, rec = next(records, id)
        until id == nil or not rec.x
        if id ~= nil then return id, rec.d, rec end
    end
end

function Sync.Count(coll)
    local n = 0
    for _ in Sync.Each(coll) do n = n + 1 end
    return n
end

-- Short, without the author's name: with "|<player>" added it must fit into the 64
-- bytes that versions before 1.43.0 accept.
function Sync.NewId()
    return ("%x%05x"):format(ns.Now(), math.random(0, 0xfffff))
end

---------------------------------------------------------------------------
-- Players who left the game. An addon message to one makes the game print "no
-- player named ... is playing" for every 255 bytes of it, so sending stops at
-- the first sign, and the lines our own messages caused are hidden.
---------------------------------------------------------------------------

local gone = {}          -- [short name] = true until the player is heard again
local addonWhisper = {}  -- [short name] = when one of our addon messages went out
local chatWhisper = {}   -- [short name] = when a real whisper did
local HIDE_FOR = 15

function Sync.NoteAddonMessage(prefix, _, kind, target)
    if kind == "WHISPER" and type(prefix) == "string" and prefix:find("^GuildCrown") and type(target) == "string" then
        addonWhisper[ns.ShortName(target) or target] = ns.Now()
    end
end

function Sync.NoteChatMessage(_, kind, _, target)
    if kind == "WHISPER" and type(target) == "string" then
        chatWhisper[ns.ShortName(target) or target] = ns.Now()
    end
end

if hooksecurefunc and C_ChatInfo then
    if C_ChatInfo.SendAddonMessage then hooksecurefunc(C_ChatInfo, "SendAddonMessage", Sync.NoteAddonMessage) end
    if C_ChatInfo.SendChatMessage then hooksecurefunc(C_ChatInfo, "SendChatMessage", Sync.NoteChatMessage) end
end

-- The name in a system line made from the game's text `format`, or nil.
local function NameIn(text, format)
    if (issecretvalue and issecretvalue(text)) or type(text) ~= "string" then return nil end
    local pattern = ns.LinePattern(format)
    local name = pattern and text:match(pattern)
    return name and (ns.ShortName(name) or name)
end

ns.On("CHAT_MSG_SYSTEM", function(text)
    local name = NameIn(text, ERR_CHAT_PLAYER_NOT_FOUND_S) or NameIn(text, ERR_FRIEND_OFFLINE_S)
    if name then gone[name] = true end
end)

-- Hides the line when it answers our addon message, not a whisper of the player.
local function HideNotFound(_, _, text)
    local name = NameIn(text, ERR_CHAT_PLAYER_NOT_FOUND_S)
    if not name then return false end
    local now = ns.Now()
    return now - (addonWhisper[name] or 0) <= HIDE_FOR and now - (chatWhisper[name] or 0) > HIDE_FOR
end
local AddFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
if AddFilter then AddFilter("CHAT_MSG_SYSTEM", HideNotFound) end

-- Heard outside the guild's sync (core/Realm.lua): the player is in the game again.
function Sync.Heard(name)
    gone[ns.ShortName(name) or name] = nil
end

function Wire.Gone(target)
    return gone[ns.ShortName(target) or target]
end

local LONG = { MANIFEST = true, RECS = true }

-- onSent: called once the whole message has left.
local function Send(message, distribution, target, priority, onSent)
    if distribution == "WHISPER" and Wire.Gone(target) then return end
    if distribution == "GUILD" and not IsInGuild() then return end
    local peer = distribution == "WHISPER" and Sync.peers[ns.ShortName(target) or target]
    Wire.Send(message, distribution, target, {
        priority = priority, onSent = onSent,
        compress = peer and peer.z,
        bulk = peer and peer.p >= 2 and LONG[message.t],
    })
end

-- Whoever wrote any record has the addon: [name] = the version of their latest one.
local authors, authorsOf

local function NoteAuthor(rec)
    if type(rec.a) == "string" then authors[rec.a] = math.max(authors[rec.a] or 0, rec.v) end
end

-- When did the copy of `name` last write a record? Time or nil.
function Sync.WroteAt(name)
    local g = GuildStore()
    if not g then return nil end
    if authorsOf ~= g then
        authors, authorsOf = {}, g
        for _, records in pairs(g.coll) do
            for _, rec in pairs(records) do NoteAuthor(rec) end
        end
    end
    return authors[name] and math.floor(authors[name] / 1000)
end

local function CanRead(coll, name)
    local canRead = Sync.collections[coll].canRead
    return not canRead or canRead(name)
end

-- Tells the others about a record this copy has just written.
local function Publish(coll, id, rec)
    local msg = { t = "PUT", c = coll, i = id, r = rec }
    if not Sync.collections[coll].canRead then return Send(msg, "GUILD") end
    for name in pairs(Sync.peers) do
        if ns.Roster.IsOnline(name) and CanRead(coll, name) then Send(msg, "WHISPER", name) end
    end
end

local function Write(coll, id, rec)
    local records = CollectionStore(coll)
    records[id] = rec
    if authorsOf then NoteAuthor(rec) end
    ns.Fire("SYNC_CHANGED", coll, id)
end

-- Creates or replaces a record authored by the player. Returns true or false, reason.
function Sync.Put(coll, id, data)
    local opts = Sync.collections[coll]
    local records = CollectionStore(coll)
    if not opts or not records then return false, Tr["Нет гильдии."] end
    local me = ns.PlayerName()
    local old = records[id]
    if not opts.canWrite(me, data, old, id) then return false, Tr["Недостаточно прав."] end
    local rec = { v = NextVersion(old), a = me, d = data }
    Write(coll, id, rec)
    Publish(coll, id, rec)
    return true
end

-- Sends the player's own record to the guild once more, for copies that missed it.
function Sync.Resend(coll, id)
    local records = CollectionStore(coll)
    local rec = records and records[id]
    if rec and rec.a == ns.PlayerName() then Publish(coll, id, rec) end
end

function Sync.Delete(coll, id)
    local opts = Sync.collections[coll]
    local records = CollectionStore(coll)
    if not opts or not records or not records[id] then return false, Tr["Запись не найдена."] end
    local me = ns.PlayerName()
    local old = records[id]
    if not opts.canWrite(me, nil, old, id) then return false, Tr["Недостаточно прав."] end
    local rec = { v = NextVersion(old), a = me, x = true }
    Write(coll, id, rec)
    Publish(coll, id, rec)
    return true
end

function Sync.PeerCount()
    local n = 0
    for name in pairs(Sync.peers) do
        if ns.Roster.IsOnline(name) then n = n + 1 end
    end
    return n
end

function Sync.HasAddon(name)
    return Sync.peers[ns.ShortName(name) or ""] ~= nil or ns.IsMe(name)
end

---------------------------------------------------------------------------
-- Receiving records
---------------------------------------------------------------------------

-- An answer is "<question>|<player>", and Cyrillic takes two bytes a letter: the
-- old limit of 64 made other copies refuse answers of players with long names.
local ID_MAX = 160

local function ValidRecord(coll, id, rec)
    return Sync.collections[coll] and type(id) == "string" and #id <= ID_MAX
        and type(rec) == "table" and type(rec.v) == "number" and type(rec.a) == "string"
        and (rec.d == nil or type(rec.d) == "table") and (rec.x == nil or rec.x == true)
        and (rec.x or rec.d ~= nil)
end

-- A right given a moment ago reaches the copies at different times, so a good
-- record may come before the right of its author (or before the event it belongs
-- to). Such records are kept for a while and tried again.
local refused, refusedCount = {}, 0 -- [coll \n id] = { coll, id, rec, sender, at }
local REFUSED_KEEP, REFUSED_MAX = 30 * 60, 300
local retrySoon = false

local function Refuse(coll, id, rec, sender, at)
    if not Sync.collections[coll].retry then return end
    local key = coll .. "\n" .. id
    local old = refused[key]
    if old and not Newer(rec, old[3]) then return end
    if not old then
        if refusedCount >= REFUSED_MAX then return end
        refusedCount = refusedCount + 1
    end
    refused[key] = { coll, id, rec, sender, at or ns.Now() }
end

-- Accepts a record from another copy when it is newer and its author was
-- allowed to write it. `sender` is who sent it: a record forwarded by someone
-- other than its author is taken only if the sender could have written it
-- too — a modified copy cannot slip in a record under an officer's name.
-- Returns true when stored.
local RetryLater
local function Accept(coll, id, rec, sender, refusedAt)
    if not ValidRecord(coll, id, rec) then return false end
    if rec.v > (ns.Now() + 600) * 1000 then return false end
    local records = CollectionStore(coll)
    if not records then return false end
    local old = records[id]
    if old and not Newer(rec, old) then return false end
    if not ns.Roster.loaded then
        deferred[#deferred + 1] = { coll, id, rec, sender }
        return false
    end
    local opts = Sync.collections[coll]
    if not CanRead(coll, ns.PlayerName()) then return false end
    if not ns.Roster.IsMember(rec.a) or not opts.canWrite(rec.a, rec.d, old, id) then
        Refuse(coll, id, rec, sender, refusedAt)
        return false
    end
    if sender and sender ~= rec.a and not opts.openRelay and not opts.canWrite(sender, rec.d, old, id) then
        return false
    end
    Write(coll, id, rec)
    if refusedCount > 0 then RetryLater() end
    return true
end

local function RetryRefused()
    if refusedCount == 0 or not ns.Roster.loaded then return end
    local queue = refused
    refused, refusedCount = {}, 0
    for _, item in pairs(queue) do
        if ns.Now() - item[5] < REFUSED_KEEP then Accept(item[1], item[2], item[3], item[4], item[5]) end
    end
end

function RetryLater()
    if retrySoon then return end
    retrySoon = true
    C_Timer.After(1, function()
        retrySoon = false
        RetryRefused()
    end)
end

ns.Listen("PERMS", RetryRefused)
ns.Listen("ROSTER", RetryRefused)

ns.Listen("ROSTER", function()
    if #deferred == 0 then return end
    local queue = deferred
    deferred = {}
    for _, item in ipairs(queue) do Accept(item[1], item[2], item[3], item[4]) end
end)

---------------------------------------------------------------------------
-- Digest and manifest
---------------------------------------------------------------------------

local function Hash(text, h)
    h = h or 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 4294967296 end
    return h
end

-- The collections of one kind: the ones for everybody, or the private ones that
-- this player and `other` (when given) may read.
local function Collections(private, other)
    local list = {}
    for coll, opts in pairs(Sync.collections) do
        if (opts.canRead ~= nil) == private and CanRead(coll, ns.PlayerName())
            and (not other or CanRead(coll, other)) then
            list[coll] = true
        end
    end
    return list
end

local function Digest(colls)
    local digest = {}
    for coll in pairs(colls) do
        local records = CollectionStore(coll) or {}
        local ids = {}
        for id in pairs(records) do ids[#ids + 1] = id end
        table.sort(ids)
        local h = 5381
        for _, id in ipairs(ids) do
            local rec = records[id]
            h = Hash(id .. ":" .. rec.v .. ":" .. rec.a, h)
        end
        digest[coll] = #ids .. ":" .. h
    end
    return digest
end

local function SameDigest(a, b, colls)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for coll in pairs(colls) do
        if (a[coll] or "0:5381") ~= (b[coll] or "0:5381") then return false end
    end
    return true
end

local function Manifest(colls)
    local m = {}
    for coll in pairs(colls) do
        local entries = {}
        for id, rec in pairs(CollectionStore(coll) or {}) do
            entries[id] = { rec.v, rec.a }
        end
        m[coll] = entries
    end
    return m
end

-- Records go out in portions, the next one when the last has left: what is not
-- handed to the game yet can still be dropped when the player logs out.
local outbox = {}           -- [target] = { { coll, id }..., pos = next one, step = n }
local STUCK = 120           -- go on after this long without word of a portion

-- The records are looked up only now, so a record changed meanwhile goes once, new.
local function TakePortion(box, target)
    local peer = Sync.peers[ns.ShortName(target) or target]
    local limit = peer and peer.z and Wire.CanCompress() and RECS_PER_PACKED or RECS_PER_MESSAGE
    local recs = {}
    while #recs < limit and box[box.pos] do
        local coll, id = box[box.pos][1], box[box.pos][2]
        box.pos = box.pos + 1
        local rec = Sync.Raw(coll, id)
        if rec then recs[#recs + 1] = { c = coll, i = id, r = rec } end
    end
    return recs
end

local function NextPortion(target)
    local box = outbox[target]
    if not box then return end
    local recs = not Wire.Gone(target) and TakePortion(box, target) or {}
    if #recs == 0 then
        outbox[target] = nil
        return
    end
    box.step = box.step + 1
    local step = box.step
    local function Go()
        if outbox[target] == box and box.step == step then NextPortion(target) end
    end
    C_Timer.After(STUCK, Go)
    Send({ t = "RECS", recs = recs }, "WHISPER", target, "BULK", Go)
end

local function IsUrgent(coll, id)
    local opts = Sync.collections[coll]
    local rec = opts and opts.urgent and Sync.Raw(coll, id)
    return rec and not rec.x and opts.urgent(rec.d, id) or false
end

local function SendRecords(target, list)
    local box = outbox[target]
    local idle = box == nil
    if idle then
        box = { pos = 1, step = 0 }
        outbox[target] = box
    end
    local first = box.pos
    for _, item in ipairs(list) do
        if IsUrgent(item.c, item.i) then
            table.insert(box, first, { item.c, item.i })
            first = first + 1
        else
            box[#box + 1] = { item.c, item.i }
        end
    end
    if idle then NextPortion(target) end
end

-- Sends stored records straight to one player, without waiting for the
-- digest exchange (which one peer does for the whole guild).
function Sync.PushTo(name, coll, ids)
    local records = CollectionStore(coll) or {}
    local list = {}
    for _, id in ipairs(ids) do
        if records[id] then list[#list + 1] = { c = coll, i = id, r = records[id] } end
    end
    if #list > 0 then SendRecords(name, list) end
end

-- The player's own urgent records straight to `name`: copies up to 1.46.0 take events
-- and polls from their author only, whoever else answers the greeting.
local function PushOwn(name)
    local list, added = {}, {}
    local function Add(coll, id)
        local key = coll .. "\n" .. id
        if added[key] then return end
        added[key] = true
        list[#list + 1] = { c = coll, i = id }
    end
    for coll, opts in pairs(Sync.collections) do
        if opts.urgent and not opts.canRead then
            for id, _, rec in Sync.Each(coll) do
                if rec.a == ns.PlayerName() and IsUrgent(coll, id) then
                    Add(coll, id)
                    if opts.attached then
                        for other, ids in pairs(opts.attached(id)) do
                            for _, i in ipairs(ids) do Add(other, i) end
                        end
                    end
                end
            end
        end
    end
    if #list > 0 then SendRecords(name, list) end
end

-- Do the urgent collections of a copy with digest `dg` differ from ours?
local function UrgentDiffers(dg)
    local colls = {}
    for coll, opts in pairs(Sync.collections) do
        if opts.urgent and not opts.canRead then colls[coll] = true end
    end
    return next(colls) ~= nil and not SameDigest(dg, Digest(colls), colls)
end

---------------------------------------------------------------------------
-- Protocol
---------------------------------------------------------------------------

local function VersionNumber(text)
    local a, b, c = tostring(text or ""):match("(%d+)%.?(%d*)%.?(%d*)")
    return (tonumber(a) or 0) * 1000000 + (tonumber(b) or 0) * 1000 + (tonumber(c) or 0)
end

Sync.VersionNumber = VersionNumber

-- Who had the addon lately, kept over a reload: after one this copy knows
-- nobody until they answer. [name] = time
local SEEN_KEEP = 2 * 86400
local function SeenStore()
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.peerSeen = type(GuildCrownDB.peerSeen) == "table" and GuildCrownDB.peerSeen or {}
    return GuildCrownDB.peerSeen
end

-- Did this copy hear the addon of `name` within the last two days? And when.
function Sync.SeenLately(name)
    local at = SeenStore()[name]
    return type(at) == "number" and ns.Now() - at < SEEN_KEEP, at
end

-- msg: what the player sent, with the fields p and z; nil when it has none.
local function SeePeer(name, ver, msg)
    local old = Sync.peers[name]
    Sync.peers[name] = { ver = tostring(ver or "?"), seen = ns.Now(),
        p = msg and (tonumber(msg.p) or 1) or old and old.p or 1,
        z = msg and msg.z == 1 or not msg and old and old.z or false }
    SeenStore()[name] = ns.Now()
    ns.Fire("PEERS")
end

-- What this copy can read, added to the messages that introduce it.
local function Introduce(msg)
    msg.ver, msg.p, msg.z, msg.u = ns.VERSION, PROTOCOL, Wire.CanCompress() and 1 or nil, 1
    return msg
end

local helloAt, firstHelloAt -- when this copy last greeted the guild, and first

-- fresh: this copy has just loaded and knows nobody, so everyone must answer.
-- skip: who took our last greeting and then fell silent.
function Sync.SendHello(fresh, skip)
    if not IsInGuild() or not GuildStore() then return end
    helloAt = ns.Now()
    firstHelloAt = firstHelloAt or helloAt
    local private = Collections(true)
    Send(Introduce({ t = "HELLO", dg = Digest(Collections(false)), pdg = next(private) and Digest(private) or nil,
        new = fresh == true or nil, skip = skip }), "GUILD")
end

local handlers = {}

-- Two copies may take the same player at once; both hear it within this time, and the
-- one whose name comes first stays.
local TAKE_SETTLE = 1
local TAKE_QUIET = 60      -- the one who took us is gone after this long without a word
local TAKE_RETRIES = 2
local taken                -- { by = who answers our greeting, at = when }, until the manifest comes
local takeRetries = 0

local function WatchTaken(mine)
    C_Timer.After(20, function()
        if taken ~= mine then return end
        if ns.Now() - math.max(mine.at, Wire.HeardAt(mine.by)) < TAKE_QUIET then return WatchTaken(mine) end
        taken = nil
        if takeRetries >= TAKE_RETRIES then return end
        takeRetries = takeRetries + 1
        Sync.SendHello(false, mine.by)
    end)
end

-- We asked `partner` for records: when none come, someone else is asked, not only the
-- next greeting 20 minutes later.
local ASK_QUIET, ASK_LIMIT = 60, 180
local asked               -- { of = name, at = when }, until the first records come
local askRetries = 0

-- Is this copy up to date after login? Until then it does not know what was answered
-- while it was away, and must not ask players about it (core/Whisper.lua).
local HELLO_SETTLE = 30    -- nobody has offered a manifest by then: there is nothing new
local SETTLE_MAX = 15 * 60 -- the exchange fails again and again: do not wait forever
local awaited, awaitedCount, awaitedOf, awaitedAt = {}, 0, nil, 0 -- [coll \n id] = coll: asked for, not here yet
local awaitedOfColl = {}   -- [coll] = { total, left }, for showing it

local function Await(sender, want)
    awaited, awaitedCount, awaitedOf, awaitedAt, awaitedOfColl = {}, 0, sender, ns.Now(), {}
    for coll, ids in pairs(want) do
        awaitedOfColl[coll] = { total = #ids, left = #ids }
        for _, id in ipairs(ids) do
            awaited[coll .. "\n" .. id] = coll
            awaitedCount = awaitedCount + 1
        end
    end
end

local function Arrived(coll, id)
    local key = tostring(coll) .. "\n" .. tostring(id)
    if awaited[key] then
        local n = awaitedOfColl[awaited[key]]
        n.left = n.left - 1
        awaited[key] = nil
        awaitedCount = awaitedCount - 1
    end
end

-- A record the other copy no longer has never comes: silence ends the wait.
local function Awaiting()
    return awaitedCount > 0 and ns.Now() - math.max(awaitedAt, Wire.HeardAt(awaitedOf)) < ASK_LIMIT
end

function Sync.Settled()
    if not firstHelloAt then return false end
    local now = ns.Now()
    if now - firstHelloAt >= SETTLE_MAX then return true end
    if now - helloAt < HELLO_SETTLE or taken or asked then return false end
    return not Awaiting()
end

-- What is being loaded now, for the window; nil when nothing is:
--   "search"          after login: looking for a copy that has something new
--   "list", name      that copy sends the list of its records
--   "records", name, { [coll] = { total, left } }, total, left
function Sync.Loading()
    if not IsInGuild() then return nil end
    if taken then return "list", taken.by end
    if Awaiting() then
        local total = 0
        for _, n in pairs(awaitedOfColl) do total = total + n.total end
        return "records", awaitedOf, awaitedOfColl, total, awaitedCount
    end
    if not firstHelloAt or ns.Now() - firstHelloAt < HELLO_SETTLE then return "search" end
end

local function WatchAsked(mine)
    C_Timer.After(20, function()
        if asked ~= mine then return end
        local now = ns.Now()
        if now - mine.at < ASK_LIMIT and now - math.max(mine.at, Wire.HeardAt(mine.of)) < ASK_QUIET then
            return WatchAsked(mine)
        end
        asked = nil
        if askRetries >= TAKE_RETRIES then return end
        askRetries = askRetries + 1
        syncPartner = nil
        Sync.SendHello(false, mine.of)
    end)
end

-- Private records differ: offers ours, apart from the guild-wide exchange.
local function OfferPrivate(sender, digest)
    if type(digest) ~= "table" then return end
    local private = Collections(true, sender)
    if SameDigest(digest, Digest(private), private) then return end
    C_Timer.After(1 + math.random() * 4, function()
        local now = Collections(true, sender)
        if next(now) then
            Send(Introduce({ t = "MANIFEST", priv = true, m = Manifest(now) }), "WHISPER", sender, "BULK")
        end
    end)
end

function handlers.HELLO(msg, sender)
    SeePeer(sender, msg.ver, msg)
    local now = ns.Now()
    if msg.new or not lastHiTo[sender] or now - lastHiTo[sender] > HI_COOLDOWN then
        lastHiTo[sender] = now
        Send(Introduce({ t = "HI" }), "WHISPER", sender)
    end
    OfferPrivate(sender, msg.pdg)
    if UrgentDiffers(msg.dg) then PushOwn(sender) end
    local public = Collections(false)
    if SameDigest(msg.dg, Digest(public), public) or pendingOffers[sender] then return end
    -- One copy answers: after a random pause it tells the guild so, and the others drop
    -- their offers. Only then the manifest goes, which takes long. A copy that is busy
    -- with someone, or that failed this player before, lets the others go first.
    local offer = {}
    pendingOffers[sender] = offer
    local delay = 0.3 + math.random() * 2.5
    if next(outbox) or now - servedAt < 30 then delay = delay + 3 end
    if msg.skip and ns.IsMe(msg.skip) then delay = delay + 5 end
    C_Timer.After(delay, function()
        if pendingOffers[sender] ~= offer then return end
        offer.said = true
        Send({ t = "BUSY", to = sender, take = true }, "GUILD", nil, "ALERT")
        C_Timer.After(TAKE_SETTLE, function()
            if pendingOffers[sender] ~= offer then return end
            pendingOffers[sender] = nil
            servedAt = ns.Now()
            Send(Introduce({ t = "MANIFEST", m = Manifest(Collections(false)) }), "WHISPER", sender, "BULK")
        end)
    end)
end

function handlers.HI(msg, sender)
    SeePeer(sender, msg.ver, msg)
    if not msg.u then PushOwn(sender) end
end

function handlers.BUSY(msg, sender)
    if type(msg.to) ~= "string" then return end
    local to = ns.ShortName(msg.to) or ""
    if ns.IsMe(to) then
        if msg.take and (not taken or sender < taken.by) then
            taken = { by = sender, at = ns.Now() }
            WatchTaken(taken)
        end
        return
    end
    local offer = pendingOffers[to]
    if offer and offer.said and msg.take and ns.PlayerName() < sender then return end
    pendingOffers[to] = nil
end

function handlers.MANIFEST(msg, sender)
    if type(msg.m) ~= "table" then return end
    SeePeer(sender, msg.ver, msg)
    local now = ns.Now()
    local private = msg.priv == true
    if not private then
        taken, takeRetries = nil, 0
        if syncPartner and syncPartner ~= sender and now - syncPartnerAt < 60 then return end
        syncPartner, syncPartnerAt = sender, now
        Send({ t = "BUSY", to = ns.PlayerName() }, "GUILD")
    end

    local want, push = {}, {}
    local wanted = 0
    for coll in pairs(Collections(private, sender)) do
        local remote = type(msg.m[coll]) == "table" and msg.m[coll] or {}
        local records = CollectionStore(coll) or {}
        local ids = {}
        for id, entry in pairs(remote) do
            if type(id) == "string" and type(entry) == "table" and type(entry[1]) == "number" then
                local theirs = { v = entry[1], a = tostring(entry[2]) }
                if Newer(theirs, records[id]) then
                    ids[#ids + 1] = id
                    wanted = wanted + 1
                end
            end
        end
        if #ids > 0 then want[coll] = ids end
        for id, rec in pairs(records) do
            local entry = remote[id]
            local theirs = type(entry) == "table" and type(entry[1]) == "number"
                and { v = entry[1], a = tostring(entry[2]) } or nil
            if not theirs or Newer(rec, theirs) then
                push[#push + 1] = { c = coll, i = id, r = rec }
            end
        end
    end
    if wanted > 0 then
        Send({ t = "REQ", r = want }, "WHISPER", sender)
        if not private then
            asked = { of = sender, at = now }
            Await(sender, want)
            WatchAsked(asked)
        end
    end
    if #push > 0 then SendRecords(sender, push) end
    if private then return end
    Sync.lastSync = { with = sender, at = now, sent = #push, wanted = wanted }
    ns.Fire("PEERS")
end

function handlers.REQ(msg, sender)
    if type(msg.r) ~= "table" then return end
    local list = {}
    for coll, ids in pairs(msg.r) do
        local records = Sync.collections[coll] and CanRead(coll, sender) and CollectionStore(coll)
        if records and type(ids) == "table" then
            for _, id in ipairs(ids) do
                if records[id] then list[#list + 1] = { c = coll, i = id, r = records[id] } end
            end
        end
    end
    SendRecords(sender, list)
end

function handlers.RECS(msg, sender)
    if type(msg.recs) ~= "table" then return end
    if asked and asked.of == sender then asked, askRetries = nil, 0 end
    local got = 0
    for _, item in ipairs(msg.recs) do
        if type(item) == "table" then
            Arrived(item.c, item.i)
            if Accept(item.c, item.i, item.r, sender) then got = got + 1 end
        end
    end
    if Sync.lastSync and Sync.lastSync.with == sender then
        Sync.lastSync.got = (Sync.lastSync.got or 0) + got
        ns.Fire("PEERS")
    end
end

-- Direct messages between two copies: Sync.SendTo(name, kind, payload) and
-- Sync.OnDirect(kind, fn(sender, payload)). Only guild members are heard.
local direct = {}

function Sync.OnDirect(kind, fn)
    direct[kind] = fn
end

function Sync.SendTo(name, kind, payload)
    Send({ t = "D", k = kind, p = payload }, "WHISPER", name, "ALERT")
end

-- The same to every copy online, also those this one has not heard of.
function Sync.SendGuild(kind, payload)
    Send({ t = "D", k = kind, p = payload }, "GUILD", nil, "ALERT")
end

function handlers.D(msg, sender)
    local fn = type(msg.k) == "string" and direct[msg.k]
    if fn and ns.Roster.IsMember(sender) then fn(sender, msg.p) end
end

-- A PUT is a change made by the sender: it must be their own record.
function handlers.PUT(msg, sender)
    if type(msg.r) ~= "table" or msg.r.a ~= sender then return end
    Accept(msg.c, msg.i, msg.r, sender)
end

-- Whispers are taken only from guild members. Whoever joined a moment ago is not in
-- the roster yet: their messages wait for it, or their request would be lost.
local strangers = {}       -- { at = when, sender = name, ... = the arguments of Receive }
local STRANGER_KEEP, STRANGER_MAX, STRANGER_ASK = 60, 30, 15
local strangerAskedAt = 0

local function HoldStranger(sender, ...)
    if #strangers >= STRANGER_MAX then table.remove(strangers, 1) end
    strangers[#strangers + 1] = { at = ns.Now(), sender = sender, ... }
    if ns.Now() - strangerAskedAt >= STRANGER_ASK then
        strangerAskedAt = ns.Now()
        ns.Roster.Request(true)
    end
end

local function Receive(msg, distribution, sender, compressed, size, raw)
    sender = ns.ShortName(sender)
    if not sender or ns.IsMe(sender) then return end
    if distribution ~= "GUILD" and distribution ~= "WHISPER" then return end
    if distribution == "WHISPER" and ns.Roster.loaded and not ns.Roster.IsMember(sender) then
        return HoldStranger(sender, msg, distribution, sender, compressed, size, raw)
    end
    Wire.CountReceived(msg, size, raw)
    gone[sender] = nil
    local handler = handlers[msg.t]
    if not handler then return end
    -- Any message proves that the addon is on, not only a greeting.
    local peer = Sync.peers[sender]
    if peer then
        peer.seen = ns.Now()
        if compressed then peer.z = true end
    elseif not msg.ver and ns.Roster.IsMember(sender) then
        local known = Sync.Get("addonu", sender)
        SeePeer(sender, known and known.ver)
    end
    handler(msg, sender)
end
Wire.OnMessage(Receive)

ns.Listen("ROSTER", function()
    if #strangers == 0 or not ns.Roster.loaded then return end
    local queue = strangers
    strangers = {}
    for _, item in ipairs(queue) do
        if ns.Roster.IsMember(item.sender) then
            Receive(unpack(item, 1, 6))
        elseif ns.Now() - item.at < STRANGER_KEEP then
            strangers[#strangers + 1] = item
        end
    end
end)

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local helloSent = false
-- A player who has just logged in greets before the roster shows them online:
-- forgotten then, they would count as "without the addon" until the next greeting.
local ROSTER_LATE = 90
ns.Listen("ROSTER", function()
    -- Forget peers that went offline.
    local changed = false
    for name, peer in pairs(Sync.peers) do
        if ns.IsMe(name) or not ns.Roster.IsOnline(name) and ns.Now() - peer.seen > ROSTER_LATE then
            Sync.peers[name] = nil
            changed = true
        end
    end
    if changed then ns.Fire("PEERS") end
    if not helloSent and ns.Roster.loaded then
        helloSent = true
        PurgeTombstones()
        local seen = SeenStore()
        for name, at in pairs(seen) do
            if type(at) ~= "number" or ns.Now() - at > SEEN_KEEP then seen[name] = nil end
        end
        C_Timer.After(5, function() Sync.SendHello(true) end)
    end
end)

ns.On("PLAYER_GUILD_UPDATE", function(unit)
    if (unit == nil or unit == "player") and not IsInGuild() then
        Sync.peers = {}
        helloSent = false
        ns.Fire("PEERS")
    end
end)

C_Timer.NewTicker(HELLO_INTERVAL, function() Sync.SendHello() end)

-- Given the right to read a private collection: ask for its records at once.
local couldRead = false
ns.Listen("PERMS", function()
    local can = next(Collections(true)) ~= nil
    if can and not couldRead and helloSent then
        C_Timer.After(5, function() Sync.SendHello() end)
    end
    couldRead = can
end)

---------------------------------------------------------------------------
-- Test collection: any member writes, only the author changes their record.
-- Used by /gcrown synctest to check that copies exchange data.
---------------------------------------------------------------------------

Sync.Register("test", {
    canWrite = function(author, _, old)
        return ns.Roster.IsMember(author) and (old == nil or old.a == author)
    end,
})
