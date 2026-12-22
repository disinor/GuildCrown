-- GuildCrown sync: shared records kept by every copy of the addon in the guild.
--
-- Data is split into collections (statics, polls, ...). A record is
--   { v = version, a = author, d = data }   or, once deleted,   { v, a, x = true }
-- and the newer version wins everywhere (ties go to the author name).
-- Each collection says who may write a record; every copy checks that against
-- the guild roster and the rank rights before it accepts a record.
--
-- Protocol (addon messages, prefix "GuildCrown1"):
--   HELLO {ver, dg}      guild  — I logged in; dg is a digest of my data
--   HI {ver}             whisper — reply to HELLO: I have the addon too
--   MANIFEST {m}         whisper — my record versions (sent by one peer whose
--                                  digest differs; the others back off)
--   BUSY {to}            guild  — I am syncing with `to`, the rest stay quiet
--   REQ {r}              whisper — send me these records
--   RECS {recs}          whisper — records
--   PUT {c, i, r}        guild  — one record changed
--   D {k, p}             whisper — a direct message for a module (Sync.SendTo)

local _, ns = ...
local Tr = ns.Tr

local PREFIX = "GuildCrown1"
local HELLO_INTERVAL = 20 * 60
local HI_COOLDOWN = 10 * 60
local TOMBSTONE_DAYS = 90
local RECS_PER_MESSAGE = 20

local AceComm = LibStub("AceComm-3.0")
local Serializer = LibStub("AceSerializer-3.0")

local Sync = {
    collections = {},
    peers = {},         -- [name] = { ver = "1.2.0", seen = time }
    lastSync = nil,     -- { with = name, at = time, got = n, sent = n }
}
ns.Sync = Sync

local comm = {}
AceComm:Embed(comm)

local lastIssued = 0
local pendingOffers = {}   -- [name] = true while waiting to send a manifest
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
-- opts.openRelay: anyone may forward these records (only the author check
-- applies) — for low-stakes data that should spread fast, like gear scores.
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

function Sync.NewId()
    return ("%s-%x-%04x"):format(ns.PlayerName() or "x", ns.Now(), math.random(0, 0xffff))
end

local function Send(message, distribution, target, priority)
    local ok, payload = pcall(Serializer.Serialize, Serializer, message)
    if not ok then return end
    if distribution == "GUILD" and not IsInGuild() then return end
    comm:SendCommMessage(PREFIX, payload, distribution, target, priority or "NORMAL")
end

local function Write(coll, id, rec)
    local records = CollectionStore(coll)
    records[id] = rec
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
    Send({ t = "PUT", c = coll, i = id, r = rec }, "GUILD")
    return true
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
    Send({ t = "PUT", c = coll, i = id, r = rec }, "GUILD")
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

local function ValidRecord(coll, id, rec)
    return Sync.collections[coll] and type(id) == "string" and #id <= 64
        and type(rec) == "table" and type(rec.v) == "number" and type(rec.a) == "string"
        and (rec.d == nil or type(rec.d) == "table") and (rec.x == nil or rec.x == true)
        and (rec.x or rec.d ~= nil)
end

-- Accepts a record from another copy when it is newer and its author was
-- allowed to write it. `sender` is who sent it: a record forwarded by someone
-- other than its author is taken only if the sender could have written it
-- too — a modified copy cannot slip in a record under an officer's name.
-- Returns true when stored.
local function Accept(coll, id, rec, sender)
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
    if not ns.Roster.IsMember(rec.a) then return false end
    local opts = Sync.collections[coll]
    if not opts.canWrite(rec.a, rec.d, old, id) then return false end
    if sender and sender ~= rec.a and not opts.openRelay and not opts.canWrite(sender, rec.d, old, id) then
        return false
    end
    Write(coll, id, rec)
    return true
end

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

local function Digest()
    local digest = {}
    for coll in pairs(Sync.collections) do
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

local function SameDigest(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for coll in pairs(Sync.collections) do
        if (a[coll] or "0:5381") ~= (b[coll] or "0:5381") then return false end
    end
    return true
end

local function Manifest()
    local m = {}
    for coll in pairs(Sync.collections) do
        local entries = {}
        for id, rec in pairs(CollectionStore(coll) or {}) do
            entries[id] = { rec.v, rec.a }
        end
        m[coll] = entries
    end
    return m
end

local function SendRecords(target, list)
    for i = 1, #list, RECS_PER_MESSAGE do
        local chunk = {}
        for k = i, math.min(#list, i + RECS_PER_MESSAGE - 1) do chunk[#chunk + 1] = list[k] end
        Send({ t = "RECS", recs = chunk }, "WHISPER", target, "BULK")
    end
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

-- Did this copy hear the addon of `name` within the last two days?
function Sync.SeenLately(name)
    local at = SeenStore()[name]
    return type(at) == "number" and ns.Now() - at < SEEN_KEEP
end

local function SeePeer(name, ver)
    Sync.peers[name] = { ver = tostring(ver or "?"), seen = ns.Now() }
    SeenStore()[name] = ns.Now()
    ns.Fire("PEERS")
end

-- fresh: this copy has just loaded and knows nobody, so everyone must answer.
function Sync.SendHello(fresh)
    if not IsInGuild() or not GuildStore() then return end
    Send({ t = "HELLO", ver = ns.VERSION, dg = Digest(), new = fresh == true or nil }, "GUILD")
end

local handlers = {}

function handlers.HELLO(msg, sender)
    SeePeer(sender, msg.ver)
    local now = ns.Now()
    if msg.new or not lastHiTo[sender] or now - lastHiTo[sender] > HI_COOLDOWN then
        lastHiTo[sender] = now
        Send({ t = "HI", ver = ns.VERSION }, "WHISPER", sender)
    end
    if SameDigest(msg.dg, Digest()) or pendingOffers[sender] then return end
    -- Offer our data after a random pause; whoever answers first tells the
    -- guild (BUSY) and the others drop their offer.
    pendingOffers[sender] = true
    C_Timer.After(0.5 + math.random() * 3.5, function()
        if not pendingOffers[sender] then return end
        pendingOffers[sender] = nil
        Send({ t = "MANIFEST", ver = ns.VERSION, m = Manifest() }, "WHISPER", sender, "BULK")
    end)
end

function handlers.HI(msg, sender)
    SeePeer(sender, msg.ver)
end

function handlers.BUSY(msg)
    if type(msg.to) == "string" then pendingOffers[ns.ShortName(msg.to) or ""] = nil end
end

function handlers.MANIFEST(msg, sender)
    if type(msg.m) ~= "table" then return end
    SeePeer(sender, msg.ver)
    local now = ns.Now()
    if syncPartner and syncPartner ~= sender and now - syncPartnerAt < 30 then return end
    syncPartner, syncPartnerAt = sender, now
    Send({ t = "BUSY", to = ns.PlayerName() }, "GUILD")

    local want, push = {}, {}
    local wanted = 0
    for coll in pairs(Sync.collections) do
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
    if wanted > 0 then Send({ t = "REQ", r = want }, "WHISPER", sender) end
    if #push > 0 then SendRecords(sender, push) end
    Sync.lastSync = { with = sender, at = now, sent = #push, wanted = wanted }
    ns.Fire("PEERS")
end

function handlers.REQ(msg, sender)
    if type(msg.r) ~= "table" then return end
    local list = {}
    for coll, ids in pairs(msg.r) do
        local records = Sync.collections[coll] and CollectionStore(coll)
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
    local got = 0
    for _, item in ipairs(msg.recs) do
        if type(item) == "table" and Accept(item.c, item.i, item.r, sender) then got = got + 1 end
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

function handlers.D(msg, sender)
    local fn = type(msg.k) == "string" and direct[msg.k]
    if fn and ns.Roster.IsMember(sender) then fn(sender, msg.p) end
end

-- A PUT is a change made by the sender: it must be their own record.
function handlers.PUT(msg, sender)
    if type(msg.r) ~= "table" or msg.r.a ~= sender then return end
    Accept(msg.c, msg.i, msg.r, sender)
end

comm:RegisterComm(PREFIX, function(_, payload, distribution, sender)
    sender = ns.ShortName(sender)
    if not sender or ns.IsMe(sender) then return end
    if distribution ~= "GUILD" and distribution ~= "WHISPER" then return end
    -- Whispers are taken only from guild members.
    if distribution == "WHISPER" and ns.Roster.loaded and not ns.Roster.IsMember(sender) then return end
    local ok, msg = Serializer:Deserialize(payload)
    if not ok or type(msg) ~= "table" then return end
    local handler = handlers[msg.t]
    if handler then handler(msg, sender) end
end)

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local helloSent = false
ns.Listen("ROSTER", function()
    -- Forget peers that went offline.
    local changed = false
    for name in pairs(Sync.peers) do
        if not ns.Roster.IsOnline(name) or ns.IsMe(name) then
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

---------------------------------------------------------------------------
-- Test collection: any member writes, only the author changes their record.
-- Used by /gcrown synctest to check that copies exchange data.
---------------------------------------------------------------------------

Sync.Register("test", {
    canWrite = function(author, _, old)
        return ns.Roster.IsMember(author) and (old == nil or old.a == author)
    end,
})
