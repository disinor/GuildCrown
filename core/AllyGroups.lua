-- GuildCrown: posts of the board of groups (core/Groups.lua) shown to allied guilds.
--
-- The post says to whom, field `al` (as an event, core/AllyEvents.lua). The speaker of the
-- guild sends each ally the whole list of what is open to it now, whenever it changes:
--   G   {n = our guild, h = number of the message, l = { post, ... }}   whisper to the ally's speaker
--       post: as in the collection "lfg", with a = the author's name to whisper to, c = class
--   GK  {n, h, un}   got it; un: you are not known to us
-- The ally keeps them in the sync collection "xlfg", id = guild key .. "|" .. author.
-- The players then write to each other, as "lfg_want" and the others do inside a guild:
--   GW  {n = guild, r, g, c, l, s}   "Хочу", to the author; class, level, gear score
--   GN  {n}                          declined
--   GC  {n, d, g}                    "Позвать": the author's invitation is on its way

local _, ns = ...
local R, A, X, G = ns.Realm, ns.Allies, ns.AllyEvents, ns.Groups

local Y = {}
ns.AllyGroups = Y

Y.COLL = "xlfg"
local MAX = 10         -- posts shown to one guild
local GAP = 30         -- between two lists to one guild
local GUESTS_MAX = 20  -- requests of players of other guilds at once

local function Text(v, letters)
    return type(v) == "string" and #v <= letters * 4 and not v:find("[%c|]")
end

local function Valid(p)
    return G.Valid(p) and Text(p.x, 80) and Text(p.a, 60) and p.a ~= "" and Text(p.c, 10)
end

ns.Sync.Register(Y.COLL, {
    openRelay = true,
    urgent = function(p) return type(p.e) == "number" and p.e > ns.Now() end,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not id:find("^[^|]+|[^|]+$") or not ns.Roster.IsMember(author) then return false end
        return data == nil or Valid(data)
    end,
})

-- Post, name of the guild; nil when it is over or they are no ally now.
local function Get(id)
    local p = ns.Sync.Get(Y.COLL, id)
    local d = p and A.Get(id:match("^[^|]+"))
    if d and d.st == "ally" and ns.Now() <= p.e and not (p.m == "L" and (p.n or 1) >= G.Size(p)) then return p, d.n end
end

-- { { name, p, guild } }
function Y.List()
    local list = {}
    for id in ns.Sync.Each(Y.COLL) do
        local p, guild = Get(id)
        local name = id:match("|(.+)$")
        if p and not ns.Roster.IsMember(name) then list[#list + 1] = { name = name, p = p, guild = guild } end
    end
    return list
end

-- The post of a player of an ally, and their guild.
function Y.Find(name)
    for _, it in ipairs(Y.List()) do
        if it.name == name then return it.p, it.guild end
    end
end

---------------------------------------------------------------------------
-- The lists
---------------------------------------------------------------------------

local function Items(key)
    local list = {}
    for name, p in ns.Sync.Each(G.COLL) do
        local m = ns.Roster.Get(name)
        if m and X.Reaches(p.al, key) and G.IsLive(name, p) then
            list[#list + 1] = { a = m.fullName or name, c = m.classFile or "", m = p.m, d = p.d, l = p.l, r = p.r, x = R.Clean(p.x, 80),
                lv = p.lv, n = p.n, t = p.t, e = p.e }
        end
    end
    table.sort(list, function(a, b)
        if a.t ~= b.t then return a.t > b.t end
        return a.a < b.a
    end)
    for i = #list, MAX + 1, -1 do list[i] = nil end
    return list
end

local FIELDS = { "a", "c", "m", "d", "l", "r", "x", "lv", "n", "t", "e" }
local function Print(list)
    local parts = {}
    for _, p in ipairs(list) do
        for _, f in ipairs(FIELDS) do parts[#parts + 1] = tostring(p[f]) end
    end
    return table.concat(parts, "\n")
end

local told = {} -- [guild] = the last try
local function TellAll()
    if not ns.Roster.loaded or not A.IsSpeaker() or not ns.Sync.Settled() then return end
    for key in pairs(told) do
        local d = A.Get(key)
        if not d or d.st ~= "ally" then told[key] = nil end
    end
    for _, g in ipairs(X.Guilds()) do
        local to, last = X.SpeakerOf(g.key), told[g.key]
        if to and not (last and ns.Now() - last.at < GAP) then
            local list = Items(g.key)
            local core = Print(list)
            if X.Due(last, core) then told[g.key] = X.Send(to, { t = "G", l = list }, core, last) or last end
        end
    end
end
C_Timer.NewTicker(15, TellAll)

R.On("GK", function(msg, sender, distribution)
    local key = distribution == "WHISPER" and R.Key(msg.n)
    local last = key and told[key]
    if last and last.to == sender and last.h == msg.h and not msg.un then last.ok = true end
end)

local function Whole(v, max)
    v = R.Int(v, max)
    return v > 0 and v or nil
end

local function CleanPost(p)
    if type(p) ~= "table" or type(p.t) ~= "number" or type(p.e) ~= "number" then return nil end
    local now = ns.Now()
    local c = { a = R.Clean(p.a, 60), c = R.Clean(p.c, 10), m = p.m, d = p.d, l = p.l, r = p.r, x = R.Clean(p.x, 80),
        lv = Whole(p.lv, 100), n = Whole(p.n, 40), t = math.min(math.floor(p.t), now), e = math.min(math.floor(p.e), now + G.TTL) }
    return c.e > now and Valid(c) and c or nil
end

R.On("G", function(msg, sender, distribution)
    if distribution ~= "WHISPER" or type(msg.l) ~= "table" or not ns.Roster.loaded or not A.IsShown() then return end
    local key = R.Key(msg.n)
    local d = key and A.Get(key)
    local reply = { t = "GK", n = ns.GuildName(), h = msg.h }
    if not d or d.st ~= "ally" or not A.Knows(d, sender) then
        reply.un = true
        return R.Whisper(sender, reply)
    end
    local open, gone = {}, {}
    for i = 1, math.min(MAX, #msg.l) do
        local p = CleanPost(msg.l[i])
        local name = p and ns.ShortName(p.a)
        if name then open[key .. "|" .. name] = p end
    end
    for id in ns.Sync.Each(Y.COLL) do
        if id:match("^[^|]+") == key and not open[id] then gone[#gone + 1] = id end
    end
    for _, id in ipairs(gone) do ns.Sync.Delete(Y.COLL, id) end
    for id, p in pairs(open) do
        local old = ns.Sync.Get(Y.COLL, id)
        if not old or Print({ old }) ~= Print({ p }) then ns.Sync.Put(Y.COLL, id, p) end
    end
    R.Whisper(sender, reply)
end)

local function Tidy()
    if not ns.Roster.loaded or not A.IsSpeaker() or not ns.Sync.Settled() then return end
    local old = {}
    for id in ns.Sync.Each(Y.COLL) do if not Get(id) then old[#old + 1] = id end end
    for _, id in ipairs(old) do ns.Sync.Delete(Y.COLL, id) end
end
C_Timer.NewTicker(120, Tidy)

---------------------------------------------------------------------------
-- From player to player
---------------------------------------------------------------------------

-- to: the name to whisper to. Returns false when the game does not let us now.
function Y.Want(to, role, grouped)
    local _, class = UnitClass("player")
    return R.Whisper(to, { t = "GW", n = ns.GuildName(), r = role, g = grouped, c = class, l = UnitLevel("player"),
        s = (ns.GS.UnitScore("player")) })
end

function Y.Decline(to)
    return R.Whisper(to, { t = "GN", n = ns.GuildName() })
end

function Y.Call(to, place, grouped)
    return R.Whisper(to, { t = "GC", n = ns.GuildName(), d = place, g = grouped })
end

-- The guild a message to the author of post p says it is from, if the post is open to it.
local function AllyOf(msg, p)
    local key = R.Key(msg.n)
    local d = key and p and X.Reaches(p.al, key) and A.Get(key)
    return d and d.st == "ally" and d.n or nil
end

R.On("GW", function(msg, sender, distribution)
    if distribution ~= "WHISPER" or not ns.Roster.loaded then return end
    local guild, name = AllyOf(msg, G.Mine()), ns.ShortName(sender)
    if not guild or not name or ns.Roster.IsMember(name) then return end
    local n = 0
    for other, req in pairs(G.requests) do
        if req.guild and ns.Now() - req.at >= G.GUEST_WAITS then G.requests[other] = nil -- not shown any more
        elseif req.guild and other ~= name then n = n + 1 end
    end
    if n >= GUESTS_MAX then return end
    local role = (msg.r == "T" or msg.r == "H" or msg.r == "D") and msg.r or nil
    G.AddRequest(name, role, false, msg.g == true, { guild = guild, to = sender, score = R.Int(msg.s, 99999),
        m = { name = name, fullName = sender, level = R.Int(msg.l, 100), classFile = R.Clean(msg.c, 10), online = true } })
end)

R.On("GN", function(_, sender, distribution)
    if distribution == "WHISPER" then G.Refused(ns.ShortName(sender)) end
end)

-- Believed from one the player has asked, or, when looking for a group, from an ally.
R.On("GC", function(msg, sender, distribution)
    if distribution ~= "WHISPER" then return end
    local name, mine = ns.ShortName(sender), G.Mine()
    if G.sent[name] or (mine and mine.m == "S" and AllyOf(msg, mine)) then G.Called(name, msg) end
end)

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == Y.COLL or coll == A.COLL then ns.Fire("LFG") end
end)
