-- GuildCrown between guilds: a hidden chat channel and addon whispers, by a prefix of
-- their own, apart from the guild's sync (core/Sync.lua). Nothing here can be checked
-- against a roster: whatever comes is only what the sender says.
--
-- Channel "GuildCrownH" / "GuildCrownA" (by faction; then ...2, ...3 when a name is closed to
-- us). Only those who need it now are in it (R.Want): the one envoy who speaks for the guild,
-- whoever has the page open, a player whose application is on its way.
--   Q {}              who is there? Every speaking envoy sends the card.
--   C {n, c, o, m, e, b, x, r, l, s, v}   the card of a guild: name, members, online, guild master,
--                     envoys ("+Name" when online), who speaks next if this one leaves, text, recruiting, lowest level and gear
--                     score, version. Sent every few minutes too.
--   X {n}             the guild is not shown any more
-- Whispers: see core/Allies.lua (A, AK) and core/Applications.lua (J, JX, JS).
--
-- The guilds heard of are kept for some days (GuildCrownSync.catalog), for the whole account.

local _, ns = ...
local Tr = ns.Tr

local R = {}
ns.Realm = R

R.PREFIX = "GuildCrownR"
R.TEXT_MAX = 120             -- letters of the text on a card
R.ENVOYS_MAX = 5
R.NEXT_MAX = 3

local BASE, NAMES = "GuildCrown", 3
local JOIN_AFTER = 20        -- after a loading screen: the game's own channels take their numbers first
local JOIN_WAIT = 10         -- a join has worked by then
local LINGER = 120           -- stay this long after nobody needs the channel
local ECHO_WAIT, ECHO_MISSES = 20, 2 -- a banned player's messages vanish without a word
local REST = 10 * 60         -- no name works: try again after this
local HOME_AFTER = 30 * 60   -- on a spare name: look whether the first one works again, all the others may be there
local CHANNELS_MAX = 18      -- the game allows 20, some are left for the player
local ASK_GAP = 60
local KEEP = 3 * 86400       -- a guild not heard for this long is dropped
local FRESH = 12 * 60        -- its envoy was heard this lately: can be written to
local TAKEOVER = 12 * 60     -- a stranger may speak for a guild when its speakers were silent this long
local GUILDS_MAX = 300
local PER_MINUTE = 30        -- messages taken from one player

local Serializer = LibStub("AceSerializer-3.0")
local comm = {}
LibStub("AceComm-3.0"):Embed(comm)

local function Secret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

function R.Key(name)
    return type(name) == "string" and ns.Lower(name) or nil
end

---------------------------------------------------------------------------
-- The channel
---------------------------------------------------------------------------

local wants = {}
local place = 1              -- which of the names
local joinedAt, joiningAt, idleSince, restUntil
local readyAt                -- nil until the first loading screen is over
local sentAt, misses = nil, 0
local askWhenIn = false

-- fn() -> true while the channel is needed.
function R.Want(fn)
    wants[#wants + 1] = fn
end

local function Wanted()
    for _, fn in ipairs(wants) do if fn() then return true end end
    return false
end

function R.ChannelName(i)
    local faction = UnitFactionGroup("player")
    if faction ~= "Horde" and faction ~= "Alliance" then return nil end
    i = i or place
    return BASE .. faction:sub(1, 1) .. (i > 1 and i or "")
end

local function IsOurs(text)
    if Secret(text) or type(text) ~= "string" then return false end
    return text:find(BASE .. "[HA]%d?$") ~= nil
end

local function ChannelId()
    local name = R.ChannelName()
    if not name or not GetChannelName then return nil end
    local ok, id = pcall(GetChannelName, name)
    return ok and not Secret(id) and type(id) == "number" and id > 0 and id or nil
end

local function ChannelCount()
    local n = 0
    if GetChannelList then
        local list = { pcall(GetChannelList) }
        if list[1] then n = math.floor((#list - 1) / 3) end -- id, name, disabled
    end
    return n
end

local function LeaveChannel()
    local name = R.ChannelName()
    if name and LeaveChannelByName then pcall(LeaveChannelByName, name) end
    joinedAt, joiningAt, sentAt, misses = nil, nil, nil, 0
end

-- This name does not let us in or swallows our messages: the next one.
local function NextPlace()
    LeaveChannel()
    place = place + 1
    if place > NAMES then
        place = 1
        restUntil = ns.Now() + REST
    end
end

-- "in", "joining", "rest" (no name works), "full" (too many channels) or "out".
function R.State()
    if joinedAt then return "in" end
    if restUntil and ns.Now() < restUntil then return "rest" end
    if joiningAt then return "joining" end
    if Wanted() then return ChannelCount() >= CHANNELS_MAX and "full" or "joining" end
    return "out"
end

function R.Tick()
    local now = ns.Now()
    if not readyAt or now < readyAt then return end
    if Wanted() then
        idleSince = nil
    else
        idleSince = idleSince or now
        -- After /reload the channel may still be there, though nobody has asked for it.
        if (joinedAt or ChannelId()) and now - idleSince >= LINGER then
            LeaveChannel()
            place = 1
            ns.Fire("REALM")
        end
        return
    end
    if ChannelId() then
        if not joinedAt then
            joinedAt, joiningAt, sentAt, misses = now, nil, nil, 0
            ns.Fire("REALM")
            if askWhenIn then R.Ask() end
        elseif sentAt and now - sentAt > ECHO_WAIT then
            sentAt, misses = nil, misses + 1
            if misses >= ECHO_MISSES then NextPlace() end
        elseif place > 1 and now - joinedAt >= HOME_AFTER then
            LeaveChannel()
            place = 1
        end
        return
    end
    if joinedAt then joinedAt = nil end -- put out of it, or the player left it by hand
    if joiningAt then
        if now - joiningAt >= JOIN_WAIT then NextPlace() ns.Fire("REALM") end
        return
    end
    if restUntil and now < restUntil then return end
    restUntil = nil
    if (InCombatLockdown and InCombatLockdown()) or ns.Wire.Locked() or ChannelCount() >= CHANNELS_MAX then return end
    local join = JoinTemporaryChannel or JoinChannelByName
    local name = R.ChannelName()
    if not join or not name then return end
    joiningAt = now
    pcall(join, name)
end
C_Timer.NewTicker(3, function() R.Tick() end)

ns.On("PLAYER_ENTERING_WORLD", function()
    readyAt = ns.Now() + JOIN_AFTER
    sentAt = nil
end)

-- Somebody has set a password: no window about it, the next name is tried.
ns.On("CHANNEL_PASSWORD_REQUEST", function(name)
    if IsOurs(name) and StaticPopup_Hide then pcall(StaticPopup_Hide, "CHAT_CHANNEL_PASSWORD", name) end
end)

-- The player sees nothing of the channel.
local AddFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
if AddFilter then
    local function Hide(_, _, _, _, _, channel, _, _, _, _, base)
        return IsOurs(base) or IsOurs(channel)
    end
    for _, event in ipairs({ "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_CHANNEL_JOIN",
        "CHAT_MSG_CHANNEL_LEAVE", "CHAT_MSG_CHANNEL" }) do
        AddFilter(event, Hide)
    end
end

---------------------------------------------------------------------------
-- Sending and receiving
---------------------------------------------------------------------------

-- Returns true when handed over.
function R.Broadcast(msg)
    local id = joinedAt and ChannelId()
    if not id or ns.Wire.Locked() then return false end
    local ok, text = pcall(Serializer.Serialize, Serializer, msg)
    if not ok then return false end
    comm:SendCommMessage(R.PREFIX, text, "CHANNEL", id, "NORMAL")
    sentAt = sentAt or ns.Now()
    return true
end

function R.Whisper(to, msg)
    if type(to) ~= "string" or ns.Wire.Locked() or ns.Wire.Gone(to) then return false end
    local ok, text = pcall(Serializer.Serialize, Serializer, msg)
    if not ok then return false end
    comm:SendCommMessage(R.PREFIX, text, "WHISPER", to, "NORMAL")
    return true
end

-- There may be players with the same first name and another surname (ns.IsMe takes them for
-- the player while the surname is not known).
local function IsMe(sender)
    local full = ns.Roster.loaded and ns.Roster.selfName
    if full then return ns.ShortName(sender) == full end
    return ns.IsMe(sender)
end

local handlers = {}
-- fn(msg, sender, distribution); sender: the name to whisper to.
function R.On(kind, fn)
    handlers[kind] = fn
end

local taken = {} -- [sender] = { minute, n }
local function TooMany(sender)
    local minute = math.floor(ns.Now() / 60)
    local t = taken[sender]
    if not t or t[1] ~= minute then
        t = { minute, 0 }
        taken[sender] = t
    end
    t[2] = t[2] + 1
    return t[2] > PER_MINUTE
end

function R.Receive(text, distribution, sender)
    if Secret(text) or Secret(sender) or type(sender) ~= "string" then return end
    if distribution ~= "CHANNEL" and distribution ~= "WHISPER" then return end
    if IsMe(sender) then
        if distribution == "CHANNEL" then sentAt, misses = nil, 0 end
        return
    end
    if TooMany(sender) then return end
    ns.Sync.Heard(sender)
    local ok, msg = Serializer:Deserialize(text)
    if not ok or type(msg) ~= "table" then return end
    local fn = handlers[msg.t]
    if fn then fn(msg, sender, distribution) end
end
comm:RegisterComm(R.PREFIX, function(_, text, distribution, sender) R.Receive(text, distribution, sender) end)

---------------------------------------------------------------------------
-- The guilds heard of
---------------------------------------------------------------------------

local function Catalog()
    GuildCrownSync = type(GuildCrownSync) == "table" and GuildCrownSync or {}
    local all = GuildCrownSync.catalog
    if type(all) ~= "table" then
        all = {}
        GuildCrownSync.catalog = all
    end
    local world = (ns.RealmName() or "") .. "|" .. (UnitFactionGroup("player") or "")
    all[world] = type(all[world]) == "table" and all[world] or {}
    return all[world]
end

-- Text of another player for our window: no colours, links or line breaks.
function R.Clean(text, letters)
    if type(text) ~= "string" then return "" end
    text = text:sub(1, letters * 4):gsub("[%c|]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    local count = 0
    for pos in text:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > letters then return text:sub(1, pos - 1) end
    end
    return text
end

function R.Int(v, max)
    return type(v) == "number" and v >= 0 and v <= max and math.floor(v) or 0
end

local function Card(msg)
    local name = R.Clean(msg.n, 40)
    if name == "" then return nil end
    local card = {
        n = name, c = R.Int(msg.c, 5000), o = R.Int(msg.o, 5000), m = R.Clean(msg.m, 40), x = R.Clean(msg.x, R.TEXT_MAX),
        r = msg.r == true, l = R.Int(msg.l, 100), s = R.Int(msg.s, 99999), v = R.Clean(msg.v, 12), e = {}, b = {},
    }
    for i = 1, math.min(R.ENVOYS_MAX, type(msg.e) == "table" and #msg.e or 0) do
        local raw = R.Clean(msg.e[i], 41)
        local envoy = raw:gsub("^%+", "")
        if envoy ~= "" then card.e[#card.e + 1] = { n = envoy, on = raw:sub(1, 1) == "+" } end
    end
    for i = 1, math.min(R.NEXT_MAX, type(msg.b) == "table" and #msg.b or 0) do card.b[i] = R.Clean(msg.b[i], 40) end
    return card
end

R.Card = Card

-- Whoever takes over after a long silence may be anybody. Those who spoke for the guild before
-- them (p) can always take the card back.
local PAST_MAX = 12
local function Past(old, sender)
    if not old then return nil end
    local short = ns.ShortName(sender)
    if old.by == sender then return old.p end
    for _, name in ipairs(old.p or {}) do if name == short then return nil end end
    for _, e in ipairs(old.e or {}) do if e.n == short then return old.p end end
    for _, name in ipairs(old.b or {}) do if name == short then return old.p end end
    local names = { ns.ShortName(old.by) }
    for _, e in ipairs(old.e or {}) do names[#names + 1] = e.n end
    for _, name in ipairs(old.b or {}) do names[#names + 1] = name end
    for _, name in ipairs(old.p or {}) do names[#names + 1] = name end
    for i = #names, PAST_MAX + 1, -1 do names[i] = nil end
    return names
end

local function MayReplace(old, sender)
    if not old or old.by == sender or ns.Now() - old.at > TAKEOVER then return true end
    for _, e in ipairs(old.e or {}) do if e.n == ns.ShortName(sender) then return true end end
    for _, name in ipairs(old.b or {}) do if name == ns.ShortName(sender) then return true end end
    for _, name in ipairs(old.p or {}) do if name == ns.ShortName(sender) then return true end end
    return false
end

R.On("C", function(msg, sender, distribution)
    if distribution ~= "CHANNEL" then return end
    local card = Card(msg)
    local key = card and R.Key(card.n)
    if not key then return end
    if key == R.Key(ns.GuildName()) then return ns.Fire("OWN_CARD", ns.ShortName(sender)) end
    local cat = Catalog()
    if not MayReplace(cat[key], sender) then return end
    if not cat[key] then
        local n, oldest = 0, nil
        for k, c in pairs(cat) do
            n = n + 1
            if not oldest or c.at < cat[oldest].at then oldest = k end
        end
        if n >= GUILDS_MAX then cat[oldest] = nil end
    end
    -- One player speaks for one guild.
    for k, c in pairs(cat) do if c.by == sender and k ~= key then cat[k] = nil end end
    card.p = Past(cat[key], sender)
    card.by, card.at = sender, ns.Now()
    cat[key] = card
    ns.Fire("CATALOG", key)
end)

R.On("X", function(msg, sender)
    local cat, key = Catalog(), R.Key(msg.n)
    if key and cat[key] and cat[key].by == sender then
        cat[key] = nil
        ns.Fire("CATALOG", key)
    end
end)

function R.Guild(key)
    local c = key and Catalog()[key]
    if c and ns.Now() - c.at < KEEP then return c end
end

function R.Guilds()
    local list, now, cat = {}, ns.Now(), Catalog()
    for key, c in pairs(cat) do
        if now - c.at >= KEEP then cat[key] = nil else list[#list + 1] = { key = key, card = c } end
    end
    return list
end

-- Has its envoy been heard lately?
function R.IsNear(key)
    local c = R.Guild(key)
    return c ~= nil and ns.Now() - c.at < FRESH
end

-- Asks who is there; at once when in the channel, else after joining.
local lastAsk = 0
function R.Ask()
    if not joinedAt then
        askWhenIn = true
        return
    end
    askWhenIn = false
    if ns.Now() - lastAsk < ASK_GAP then return end
    if R.Broadcast({ t = "Q" }) then lastAsk = ns.Now() end
end

---------------------------------------------------------------------------
-- Is the player really in the guild? The game's /who tells; only from a click.
-- done(true | false | nil): yes, no, not in the game or no answer.
-- Returns false when the check before is not over yet: then nothing is asked.
---------------------------------------------------------------------------

local checking
function R.Verify(name, guild, done)
    if checking then return false end
    local mine = { name = ns.ShortName(name), guild = R.Key(guild), done = done }
    checking = mine
    local function Finish(result)
        if checking ~= mine then return end
        checking = nil
        local panel = LFGWhoListFrame
        if C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, panel ~= nil and panel:IsVisible() and true or false) end
        done(result)
    end
    mine.finish = Finish
    pcall(C_FriendList.SetWhoToUi, true)
    if not pcall(C_FriendList.SendWho, (WHO_TAG_NAME or "n-") .. '"' .. mine.name .. '"') then
        Finish(nil)
        return true
    end
    C_Timer.After(6, function() Finish(nil) end)
    return true
end

ns.On("WHO_LIST_UPDATE", function()
    local mine = checking
    if not mine then return end
    local n = C_FriendList.GetNumWhoResults()
    if Secret(n) or type(n) ~= "number" then return end
    if n == 0 then return mine.finish(nil) end -- not in the game
    for i = 1, n do
        local info = C_FriendList.GetWhoInfo(i)
        if type(info) == "table" and not Secret(info.fullName) and not Secret(info.fullGuildName)
            and ns.ShortName(info.fullName) == mine.name then
            return mine.finish(R.Key(info.fullGuildName) == mine.guild)
        end
    end
end)
