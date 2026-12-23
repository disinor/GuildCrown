-- GuildCrown wire: how a sync message becomes addon messages and back.
--   * compression by the game's own C_EncodingUtil, only for players whose copy said
--     it can read it (field z of HELLO, HI and MANIFEST);
--   * a prefix of its own for long transfers: the game limits bursts per prefix, and
--     parts of two long messages of different priority would mix under one prefix;
--   * messages the game refuses (it locks addon messages in boss fights) are held and
--     sent when it lets them; of two versions of one record only the newer one goes;
--   * counters for /gcrown traffic.

local _, ns = ...

local Wire = {
    PREFIX = "GuildCrown1",
    BULK_PREFIX = "GuildCrown1B",
    held = {},                          -- { msg, dist, target, opts, at, tries }
    traffic = { out = {}, got = {}, retried = 0 },
}
ns.Wire = Wire

local AceComm = LibStub("AceComm-3.0")
local Serializer = LibStub("AceSerializer-3.0")
local comm = {}
AceComm:Embed(comm)

local MARK = "Z1"          -- compressed; plain text of AceSerializer begins with "^1"
local COMPRESS_FROM = 200  -- shorter messages fit into one part anyway
local HOLD_FOR = 15 * 60
local HELD_MAX = 200
local TRIES = 3
local FLUSH_EVERY = 5

---------------------------------------------------------------------------
-- Compression
---------------------------------------------------------------------------

-- A zero byte cannot be sent: 0 -> 1 2, 1 -> 1 3.
local function Escape(text)
    return (text:gsub("[%z\1]", { ["\0"] = "\1\2", ["\1"] = "\1\3" }))
end

local function Unescape(text)
    return (text:gsub("\1([\2\3])", { ["\2"] = "\0", ["\3"] = "\1" }))
end

local function Deflate(text)
    local util = C_EncodingUtil
    local method = Enum.CompressionMethod and Enum.CompressionMethod.Deflate or 0
    local ok, packed = pcall(util.CompressString, text, method)
    return ok and type(packed) == "string" and MARK .. Escape(packed) or nil
end

local function Inflate(payload)
    local util = C_EncodingUtil
    local method = Enum.CompressionMethod and Enum.CompressionMethod.Deflate or 0
    local ok, text = pcall(util.DecompressString, Unescape(payload:sub(#MARK + 1)), method)
    return ok and type(text) == "string" and text or nil
end

-- Can this client compress? Tried once on a sample, not assumed.
local canCompress
function Wire.CanCompress()
    if canCompress == nil then
        canCompress = false
        if C_EncodingUtil and C_EncodingUtil.CompressString and C_EncodingUtil.DecompressString then
            local sample = ("GuildCrown \0\1\2\3 \208\159 sample "):rep(20)
            local packed = Deflate(sample)
            canCompress = packed ~= nil and not packed:find("%z") and Inflate(packed) == sample
        end
    end
    return canCompress
end

---------------------------------------------------------------------------
-- Counters
---------------------------------------------------------------------------

local function Parts(size)
    return size <= 255 and 1 or math.ceil(size / 254)
end

local function CountIn(side, kind, size, raw)
    kind = type(kind) == "string" and kind or "?"
    local row = side[kind]
    if not row then
        row = { n = 0, parts = 0, bytes = 0, raw = 0 }
        side[kind] = row
    end
    row.n, row.parts = row.n + 1, row.parts + Parts(size)
    row.bytes, row.raw = row.bytes + size, row.raw + raw
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

-- Does the game refuse addon messages now?
function Wire.Locked()
    local fn = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if type(fn) ~= "function" then return false end
    local ok, locked = pcall(fn)
    if not ok or (issecretvalue and issecretvalue(locked)) then return false end
    return locked == true
end

-- Messages with the same key replace each other while they wait.
local function KeyOf(item)
    local msg = item.msg
    if msg.t == "PUT" then return table.concat({ "PUT", msg.c, msg.i, item.target or "" }, "\n") end
    if msg.t == "HELLO" then return "HELLO" end
end

local function Hold(item)
    local key = KeyOf(item)
    if key then
        for i, other in ipairs(Wire.held) do
            if KeyOf(other) == key then
                if item.msg.t ~= "PUT" or item.msg.r.v >= other.msg.r.v then Wire.held[i] = item end
                return
            end
        end
    end
    if #Wire.held >= HELD_MAX then table.remove(Wire.held, 1) end
    Wire.held[#Wire.held + 1] = item
end

local function Transmit(item)
    if Wire.Locked() then return Hold(item) end
    local opts = item.opts
    local ok, plain = pcall(Serializer.Serialize, Serializer, item.msg)
    if not ok then return end
    local payload = plain
    if opts.compress and #plain > COMPRESS_FROM and Wire.CanCompress() then
        local packed = Deflate(plain)
        if packed and #packed < #plain then payload = packed end
    end
    CountIn(Wire.traffic.out, item.msg.t, #payload, #plain)
    local failed = false
    comm:SendCommMessage(opts.bulk and Wire.BULK_PREFIX or Wire.PREFIX, payload, item.dist, item.target,
        opts.bulk and "BULK" or opts.priority or "NORMAL", function(_, sent, total, didSend)
            if didSend == false then failed = true end
            if sent < total then return end
            -- One lost part spoils the whole message, so all of it goes again.
            if failed and item.tries < TRIES then
                item.tries = item.tries + 1
                Wire.traffic.retried = Wire.traffic.retried + 1
                return Hold(item)
            end
            if opts.onSent then opts.onSent() end
        end)
end

-- opts: priority; bulk = by the prefix for long transfers; compress = the target can
-- read it; onSent = called once the whole message has left.
function Wire.Send(msg, dist, target, opts)
    Transmit({ msg = msg, dist = dist, target = target, opts = opts or {}, at = ns.Now(), tries = 0 })
end

-- Sends what was held, once the game allows it. Wire.Gone(target) is set by Sync.
function Wire.Flush()
    if #Wire.held == 0 or Wire.Locked() then return end
    local queue = Wire.held
    Wire.held = {}
    for _, item in ipairs(queue) do
        local gone = item.dist == "WHISPER" and Wire.Gone and Wire.Gone(item.target)
        if ns.Now() - item.at < HOLD_FOR and not gone and (item.dist ~= "GUILD" or IsInGuild()) then
            Transmit(item)
        end
    end
end

C_Timer.NewTicker(FLUSH_EVERY, function() Wire.Flush() end)

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

-- fn(msg, distribution, sender, compressed)
function Wire.OnMessage(fn)
    local function Receive(_, payload, distribution, sender)
        local text, compressed = payload, payload:sub(1, #MARK) == MARK
        if compressed then
            text = Wire.CanCompress() and Inflate(payload)
            if not text then return end
        end
        local ok, msg = Serializer:Deserialize(text)
        if not ok or type(msg) ~= "table" then return end
        fn(msg, distribution, sender, compressed, #payload, #text)
    end
    comm:RegisterComm(Wire.PREFIX, Receive)
    comm:RegisterComm(Wire.BULK_PREFIX, Receive)
end

function Wire.CountReceived(msg, size, raw)
    CountIn(Wire.traffic.got, msg.t, size, raw)
end

-- When did any part of a message of this player come? A long one takes a while.
local heard = {}
function Wire.HeardAt(name)
    return heard[name] or 0
end

ns.On("CHAT_MSG_ADDON", function(prefix, _, _, sender)
    if issecretvalue and (issecretvalue(prefix) or issecretvalue(sender)) then return end
    if prefix ~= Wire.PREFIX and prefix ~= Wire.BULK_PREFIX then return end
    local name = ns.ShortName(sender)
    if name then heard[name] = ns.Now() end
end)
