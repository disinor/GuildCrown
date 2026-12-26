-- GuildCrown: the guild's card for other guilds, its envoys and its allies.
--
-- Sync collections (inside the guild):
--   gcard  id "show": { on }              shown to other guilds at all; only the guild master
--          id "cfg": { x, r, l, s }       text, recruiting, lowest level, gear score; right "allies"
--   envoy  id = player: { by, ok }        named by the right "allies"; ok is the player's own
--          answer (strangers will write to them): true, false, nil — not answered yet
--   carry  id = player: { on }: this copy may carry messages for the guild (own setting)
--   ally   id = guild (R.Key): { n, st, m, q, e, h, x, note, o, by, t }. The right "allies" decides
--          (o: who did last); any member's copy may write down what has come from the other side
--          st  "man"  only a note of ours     "out"  we have offered an alliance
--              "in"   they have offered one   "ally" agreed    "end"  no more, they are to be told
--          m   added by hand: counts as an ally whatever the other side says
--          q   what the other side must still be told: "A" offer, "Y" yes, "N" no, "X" it is over
--          e, h  their envoys and other carriers: only these are believed.   x  the words of the offer
--
-- One copy speaks for the guild: the first envoy online by rank, then name; when there is
-- none, the first member who has not switched it off (a carrier: strangers do not see them).
-- It sits in the hidden channel (core/Realm.lua), sends the card and hands over what is in `q`
-- when the other guild's speaker is heard:
--   A  {k = q, n = our guild, e = envoys, h = carriers, x}   whisper; k "H": only the names
--   AK {k, n, no, un, h}     got it; no: there is no such alliance; un: you are not known to us,
--                            so it is not done (another speaker will tell it)

local _, ns = ...
local Tr = ns.Tr
local R = ns.Realm

local A = {}
ns.Allies = A

A.RIGHT = "allies"
A.CARD, A.ENVOY, A.COLL, A.CARRY = "gcard", "envoy", "ally", "carry"
A.NOTE_MAX, A.OFFER_MAX = 120, 80
local ENVOYS_MAX, OFFERS_MAX = R.ENVOYS_MAX, 30
local HELPERS_MAX = 15       -- carriers named to an ally
local UNKNOWN_GAP = 15 * 60  -- they do not know us: try again after this
local NAMES_GAP = 30 * 60    -- an ally is told of new carriers at most this often
local CARD_EVERY = 5 * 60
local CARD_GAP = 20          -- the card goes at most this often
local TELL_GAP = 60          -- between two tries to tell one guild
local STATES = { man = true, out = true, ["in"] = true, ally = true, ["end"] = true }
local TELLS = { A = true, Y = true, N = true, X = true }

local function Text(v, letters)
    return v == nil or (type(v) == "string" and #v <= letters * 4 and not v:find("[%c|]"))
end

local function Can(name)
    return ns.Perms.Can(name, A.RIGHT)
end

function A.ICan()
    return Can(ns.PlayerName())
end

local function IsMaster(name)
    return ns.Roster.RankIndex(name) == 0
end

---------------------------------------------------------------------------
-- Collections
---------------------------------------------------------------------------

ns.Sync.Register(A.CARD, {
    retry = true, openRelay = true,
    canWrite = function(author, data, _, id)
        if type(data) ~= "table" then return false end
        if id == "show" then return IsMaster(author) and type(data.on) == "boolean" end
        if id ~= "cfg" or not Can(author) then return false end
        return Text(data.x, R.TEXT_MAX) and type(data.r) == "boolean" and type(data.l) == "number" and type(data.s) == "number"
    end,
})

ns.Sync.Register(A.ENVOY, {
    retry = true, openRelay = true,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        if data == nil then return author == id or Can(author) end
        if type(data.by) ~= "string" or (data.ok ~= nil and type(data.ok) ~= "boolean") then return false end
        -- By who named them, not by the record before: a new copy has never seen that one.
        if author == id then return Can(data.by) end
        return Can(author) and data.ok == nil -- nobody agrees for another
    end,
})

local function IsEnvoy(name)
    local d = ns.Sync.Get(A.ENVOY, name)
    return d ~= nil and d.ok == true and ns.Roster.IsMember(name)
end
A.IsEnvoy = IsEnvoy

ns.Sync.Register(A.CARRY, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        return author == id and ns.Roster.IsMember(author) and (data == nil or (type(data) == "table" and type(data.on) == "boolean"))
    end,
})

local function Names(list, max)
    if list == nil then return true end
    if type(list) ~= "table" or #list > max then return false end
    for _, name in ipairs(list) do if type(name) ~= "string" or not Text(name, 40) then return false end end
    return true
end

ns.Sync.Register(A.COLL, {
    retry = true, openRelay = true,
    canWrite = function(author, data, old, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        if data == nil then return Can(author) or not (old and old.d and old.d.m) end
        if type(data) ~= "table" or type(data.n) ~= "string" or R.Key(data.n) ~= id or not Text(data.n, 40) then return false end
        if not STATES[data.st] or (data.q ~= nil and not TELLS[data.q]) or (data.m ~= nil and data.m ~= true) then return false end
        if (data.s ~= nil and type(data.s) ~= "number") or (data.f ~= nil and type(data.f) ~= "string") then return false end
        if not Text(data.x, A.OFFER_MAX) or not Text(data.note, A.NOTE_MAX) or type(data.t) ~= "number" then return false end
        if not Names(data.e, ENVOYS_MAX + 1) or not Names(data.h, HELPERS_MAX) then return false end
        -- Without the right only an offer of theirs, or the answer to what one with the right decided.
        return Can(author) or (data.st == "in" and not data.m) or (type(data.o) == "string" and Can(data.o))
    end,
})

local function Copy(d)
    local c = {}
    for k, v in pairs(d or {}) do c[k] = v end
    return c
end

---------------------------------------------------------------------------
-- Our card and envoys
---------------------------------------------------------------------------

function A.Card()
    return ns.Sync.Get(A.CARD, "cfg") or { x = "", r = true, l = 0, s = 0 }
end

function A.IsShown()
    local d = ns.Sync.Get(A.CARD, "show")
    return d ~= nil and d.on == true
end

function A.SaveCard(fields)
    if not A.ICan() then return false, Tr["Нет права «Союзы с гильдиями»."] end
    return ns.Sync.Put(A.CARD, "cfg", { x = R.Clean(fields.x, R.TEXT_MAX), r = fields.r and true or false,
        l = math.min(100, math.floor(tonumber(fields.l) or 0)), s = math.min(99999, math.floor(tonumber(fields.s) or 0)) })
end

-- { { name, m, ok } }: by rank, then name; without those who said no.
function A.Envoys()
    local list = {}
    for name, d in ns.Sync.Each(A.ENVOY) do
        local m = ns.Roster.Get(name)
        if m and d.ok ~= false then list[#list + 1] = { name = name, m = m, ok = d.ok } end
    end
    table.sort(list, function(a, b)
        if a.m.rankIndex ~= b.m.rankIndex then return a.m.rankIndex < b.m.rankIndex end
        return a.name < b.name
    end)
    return list
end

-- Only the guild master shows or hides the guild. The first time they become an envoy
-- themself: others need somebody to write to.
function A.SetShown(on)
    if not IsMaster(ns.PlayerName()) then return false, Tr["Показывать гильдию в каталоге или нет, решает глава гильдии."] end
    local ok, err = ns.Sync.Put(A.CARD, "show", { on = on and true or false })
    if ok and on and #A.Envoys() == 0 then ns.Sync.Put(A.ENVOY, ns.PlayerName(), { by = ns.PlayerName(), ok = true }) end
    return ok, err
end

-- The guild master is asked once; the switch stays on the page.
function A.ShouldAsk()
    return ns.Roster.loaded and IsMaster(ns.PlayerName()) and not ns.Sync.Get(A.CARD, "show")
        and type(GuildCrownDB) == "table" and not GuildCrownDB.cardAsked
end

function A.AddEnvoy(name)
    if not A.ICan() then return false, Tr["Нет права «Союзы с гильдиями»."] end
    if not ns.Roster.IsMember(name) then return false, Tr["Игрок не в гильдии."] end
    if #A.Envoys() >= ENVOYS_MAX then return false, (Tr["Послов может быть не больше %d."]):format(ENVOYS_MAX) end
    local d = ns.Sync.Get(A.ENVOY, name)
    if d and d.ok ~= false then return true end -- named already: the consent stays
    return ns.Sync.Put(A.ENVOY, name, { by = ns.PlayerName(), ok = ns.IsMe(name) and true or nil })
end

function A.RemoveEnvoy(name)
    return ns.Sync.Delete(A.ENVOY, name)
end

-- Has the player been named an envoy and not answered? Who named them, or nil.
function A.EnvoyQuestion()
    local d = ns.Sync.Get(A.ENVOY, ns.PlayerName() or "")
    return d and d.ok == nil and d.by or nil
end

local function Master()
    for _, m in ipairs(ns.Roster.list) do if m.rankIndex == 0 then return m.name end end
end

function A.AnswerEnvoy(yes)
    local me = ns.PlayerName()
    local d = ns.Sync.Get(A.ENVOY, me)
    if not d then return false end
    -- Who named them may have lost the right since: then under the guild master.
    local by = ns.Roster.IsMember(d.by) and Can(d.by) and d.by or Master() or d.by
    return ns.Sync.Put(A.ENVOY, me, { by = by, ok = yes and true or false })
end

function A.CarryOn()
    return type(GuildCrownDB) ~= "table" or not GuildCrownDB.noCarry
end

-- The guild learns of the player's choice; one record, written only when it changes.
-- Not Sync.Settled(): the records of a big guild take minutes, and none of them matter here.
-- Who has the addon is known within seconds after the greeting.
local KNOWN_AFTER = 60
local rosterAt
ns.Listen("ROSTER", function() if ns.Roster.loaded then rosterAt = rosterAt or ns.Now() end end)
local function KnowsOthers()
    return rosterAt ~= nil and ns.Now() - rosterAt >= KNOWN_AFTER
end

local function TellCarry()
    if not ns.Roster.loaded or not KnowsOthers() then return end
    local d = ns.Sync.Get(A.CARRY, ns.PlayerName())
    if not d or d.on ~= A.CarryOn() then ns.Sync.Put(A.CARRY, ns.PlayerName(), { on = A.CarryOn() }) end
end
C_Timer.NewTicker(30, TellCarry)

function A.SetCarry(on)
    GuildCrownDB.noCarry = not on or nil
    if ns.Roster.loaded then ns.Sync.Put(A.CARRY, ns.PlayerName(), { on = on and true or false }) end
end

-- Members who may carry, by rank, then name.
local function Carriers()
    local list = {}
    for name, d in ns.Sync.Each(A.CARRY) do
        local m = ns.Roster.Get(name)
        if m and d.on then list[#list + 1] = m end
    end
    table.sort(list, function(a, b)
        if a.rankIndex ~= b.rankIndex then return a.rankIndex < b.rankIndex end
        return a.name < b.name
    end)
    return list
end

-- Does the copy of `name` answer now, and is it new enough to know of alliances? Not
-- Sync.HasAddon: that stays true for one who has switched the addon off and plays on.
function A.Answers(name)
    return ns.Sync.Get(A.CARRY, name) ~= nil and ns.AddonUsers.State(name) == "online"
end

-- A copy that cannot get into the channel (too many channels, no name lets it in) says so,
-- and the turn goes to the next one for a while.
local CANNOT_FOR, CANNOT_AFTER = 15 * 60, 60
local cannot, stuckAt = {}, nil -- [name] = when they said so

local function Here(m)
    if cannot[m.name] and ns.Now() - cannot[m.name] < CANNOT_FOR then return false end
    return m.name == ns.PlayerName() or (m.online and ns.AddonUsers.State(m.name) == "online")
end

-- Those who can speak now, in turn: the envoys, then the others.
local function Speakers()
    local list, have = {}, {}
    if not A.IsShown() then return list end
    for _, e in ipairs(A.Envoys()) do
        if e.ok and Here(e.m) then
            have[e.name] = true
            list[#list + 1] = e.name
        end
    end
    -- A copy that has just loaded does not know the others yet and would take itself for the first.
    local me, ready = ns.PlayerName(), KnowsOthers()
    for _, m in ipairs(Carriers()) do
        if not have[m.name] and Here(m) and (m.name ~= me or ready) then list[#list + 1] = m.name end
    end
    return list
end

-- Who speaks for the guild now, or nil.
function A.Speaker()
    return Speakers()[1]
end

-- The same without `name`: who answers them.
function A.SpeakerBut(name)
    for _, other in ipairs(Speakers()) do
        if other ~= ns.ShortName(name) then return other end
    end
end

-- The other carriers to be named to an ally: those lately in the game first.
local function HelperNames()
    local list, names = Carriers(), {}
    local place = {}
    for i, m in ipairs(list) do place[m] = i end
    table.sort(list, function(a, b)
        local x, y = a.online and 0 or a.lastOnlineDays or 0, b.online and 0 or b.lastOnlineDays or 0
        x, y = math.floor(x), math.floor(y)
        if x ~= y then return x < y end
        return place[a] < place[b]
    end)
    for _, m in ipairs(list) do
        if #names >= HELPERS_MAX then break end
        if not IsEnvoy(m.name) then names[#names + 1] = m.name end
    end
    return names
end

function A.IsSpeaker()
    local name = A.Speaker()
    return name ~= nil and name == ns.PlayerName()
end
R.Want(function() return ns.Roster.loaded and A.IsSpeaker() end)

local function EnvoyNames()
    local names = {}
    for _, e in ipairs(A.Envoys()) do if e.ok then names[#names + 1] = e.name end end
    return names
end

function A.CardMessage()
    local d, master = A.Card(), ""
    for _, m in ipairs(ns.Roster.list) do if m.rankIndex == 0 then master = m.name end end
    local envoys = {}
    for _, e in ipairs(A.Envoys()) do
        if e.ok and #envoys < ENVOYS_MAX then envoys[#envoys + 1] = (e.m.online and "+" or "") .. e.name end
    end
    local speakers = Speakers()
    return { t = "C", b = { unpack(speakers, 2, 1 + R.NEXT_MAX) }, n = ns.GuildName(), c = ns.Roster.total, o = ns.Roster.online, m = master, e = envoys,
        x = d.x, r = d.r, l = d.l, s = d.s, v = ns.VERSION }
end

local lastCard, cardDue = 0, 0
local function CardSoon(delay)
    cardDue = math.min(cardDue, math.max(ns.Now() + (delay or 0), lastCard + CARD_GAP))
end

ns.Sync.OnDirect("rl_no", function(sender) cannot[sender] = ns.Now() end)

function A.Tick()
    if not ns.Roster.loaded or not ns.GuildName() or not A.IsSpeaker() then
        stuckAt = nil
        return
    end
    local now, state = ns.Now(), R.State()
    if state == "full" or state == "rest" then
        stuckAt = stuckAt or now
        if now - stuckAt >= CANNOT_AFTER then
            stuckAt, cannot[ns.PlayerName()] = nil, now
            ns.Sync.SendGuild("rl_no")
        end
        return
    end
    stuckAt = nil
    if now >= cardDue and R.Broadcast(A.CardMessage()) then
        A.Spoke()
        lastCard, cardDue = now, now + CARD_EVERY + math.random(0, 60)
    end
end
C_Timer.NewTicker(3, function() A.Tick() end)

-- Many envoys hear the question at once.
R.On("Q", function(_, _, distribution)
    if distribution == "CHANNEL" and A.IsSpeaker() then CardSoon(math.random(1, 6)) end
end)

-- Two copies may each take itself for the speaker when they do not know of each other: who
-- hears an earlier one on the channel greets them, and the turn becomes clear.
local greeted = {}
ns.Listen("OWN_CARD", function(name)
    if not ns.Roster.IsMember(name) or ns.AddonUsers.State(name) == "online" or not A.IsSpeaker() then return end
    if greeted[name] and ns.Now() - greeted[name] < 600 then return end
    greeted[name] = ns.Now()
    ns.Sync.SendHello()
end)

local wasShown, spoke
ns.Listen("SYNC_CHANGED", function(coll)
    if coll == A.CARD or coll == A.ENVOY then
        local shown = A.IsShown()
        if wasShown and not shown and spoke then R.Broadcast({ t = "X", n = ns.GuildName() }) end
        wasShown = shown
        CardSoon(3)
    end
    if coll == A.CARD or coll == A.ENVOY or coll == A.COLL then ns.Fire("ALLIES") end
end)
function A.Spoke() spoke = true end
ns.Listen("ROSTER", function() if wasShown == nil and ns.Roster.loaded then wasShown = A.IsShown() end end)

---------------------------------------------------------------------------
-- Allies
---------------------------------------------------------------------------

function A.Get(key)
    return key and ns.Sync.Get(A.COLL, key) or nil
end

local function Counts(d)
    return d ~= nil and (d.m == true or d.st == "ally")
end

function A.IsAlly(guild)
    return Counts(A.Get(R.Key(guild)))
end

-- Offers waiting for our answer.
function A.Incoming()
    local n = 0
    for _, d in ns.Sync.Each(A.COLL) do if d.st == "in" then n = n + 1 end end
    return n
end

-- All guilds: our own first, those heard of and written down. { key, name, card, d, ally, own }
function A.List()
    local list, seen = {}, {}
    local mine = ns.GuildName()
    if mine and ns.Roster.loaded then
        -- As the others see it, but from our own data.
        local card = R.Card(A.CardMessage())
        card.at = ns.Now()
        list[1] = { key = R.Key(mine), name = mine, card = card, own = true }
    end
    -- An alt of the account may have heard our guild from outside: that card is not for the list.
    if mine then seen[R.Key(mine)] = true end
    for _, g in ipairs(R.Guilds()) do if not seen[g.key] then
        seen[g.key] = true
        list[#list + 1] = { key = g.key, name = g.card.n, card = g.card, d = A.Get(g.key) }
    end end
    for key, d in ns.Sync.Each(A.COLL) do
        if not seen[key] and (d.st ~= "end" or d.m) then list[#list + 1] = { key = key, name = d.n, d = d } end
        seen[key] = true
    end
    -- An application to a guild not heard of any more must still be there to take back.
    if not mine then
        for key, name in pairs(ns.Applications.Waiting()) do
            if not seen[key] then list[#list + 1] = { key = key, name = name } end
        end
    end
    for _, g in ipairs(list) do g.ally = Counts(g.d) end
    local function Order(g) return g.own and 0 or g.d and g.d.st == "in" and 1 or g.ally and 2 or g.d and g.d.st == "out" and 3 or 4 end
    table.sort(list, function(a, b)
        local x, y = Order(a), Order(b)
        if x ~= y then return x < y end
        local p, q = a.card and a.card.o or -1, b.card and b.card.o or -1
        if p ~= q then return p > q end
        return a.key < b.key
    end)
    return list
end

local function Put(key, d, decided)
    if decided then d.o = ns.PlayerName() end
    d.by, d.t = ns.PlayerName(), ns.Now()
    return ns.Sync.Put(A.COLL, key, d)
end

-- Nothing is left between us but, maybe, our own note.
local function Clear(key, d)
    if not d.m then return ns.Sync.Delete(A.COLL, key) end
    return Put(key, { n = d.n, m = true, st = "man", note = d.note, o = d.o })
end

local function CardEnvoys(card)
    local names, have = { ns.ShortName(card.by) }, { [ns.ShortName(card.by)] = true }
    for _, e in ipairs(card.e) do
        if not have[e.n] and #names <= ENVOYS_MAX then
            have[e.n] = true
            names[#names + 1] = e.n
        end
    end
    return names
end

local function NeedEnvoy()
    if not A.ICan() then return Tr["Нет права «Союзы с гильдиями»."] end
    if not A.IsShown() then return Tr["Сначала глава гильдии должен включить показ гильдии в каталоге: без этого связи с другими гильдиями нет."] end
end

function A.AddManual(name, note)
    if not A.ICan() then return false, Tr["Нет права «Союзы с гильдиями»."] end
    name = R.Clean(name, 40)
    local key = R.Key(name)
    if name == "" then return false, Tr["Напишите название гильдии."] end
    if key == R.Key(ns.GuildName()) then return false, Tr["Это ваша гильдия."] end
    local d = Copy(A.Get(key))
    if d.st == "end" then d.st = nil end
    d.n, d.m, d.st, d.note = d.n or name, true, d.st or "man", R.Clean(note or d.note, A.NOTE_MAX)
    return Put(key, d, true)
end

function A.SetNote(key, note)
    local d = A.Get(key)
    if not d or not A.ICan() then return false, Tr["Нет права «Союзы с гильдиями»."] end
    d = Copy(d)
    d.note = R.Clean(note, A.NOTE_MAX)
    return Put(key, d, true)
end

function A.Offer(key, words)
    local why = NeedEnvoy()
    if why then return false, why end
    local card, d = R.Guild(key), Copy(A.Get(key))
    if not card then return false, Tr["Эта гильдия давно не выходила на связь."] end
    if d.st == "in" then return A.Accept(key) end
    if d.st == "ally" or d.st == "out" then return true end
    d.n, d.st, d.q, d.e, d.x = card.n, "out", "A", CardEnvoys(card), R.Clean(words, A.OFFER_MAX)
    d.h = nil
    return Put(key, d, true)
end

-- Whom to check by /who before the answer: the one who brought the offer, or, when another
-- speaks for them now, that one.
function A.Bringer(key)
    local d, card = A.Get(key), R.Guild(key)
    if not d or not d.e then return nil end
    return R.IsNear(key) and ns.ShortName(card.by) or d.e[1]
end

-- who: the player checked; nobody else is believed on the word of a stranger.
function A.Accept(key, who)
    local why, d = NeedEnvoy(), Copy(A.Get(key))
    if why then return false, why end
    if d.st ~= "in" then return false, Tr["Заявки уже нет."] end
    if who and d.e and who ~= d.e[1] then
        local card = R.Guild(key)
        d.e, d.h = card and ns.ShortName(card.by) == who and CardEnvoys(card) or { who }, nil
    end
    d.st, d.q, d.s, d.f = "ally", "Y", ns.Now(), nil
    return Put(key, d, true)
end

-- Refuses their offer, takes back ours, ends the alliance or drops our own note.
function A.Break(key)
    if not A.ICan() then return false, Tr["Нет права «Союзы с гильдиями»."] end
    local d = Copy(A.Get(key))
    if not d.st then return true end
    if d.st == "end" then -- refused before, and marked as an ally by hand: only the mark goes
        d.m = nil
        return Put(key, d, true)
    end
    if d.st == "man" then return ns.Sync.Delete(A.COLL, key) end
    if d.st == "out" and d.q == "A" then return Clear(key, d) end -- they know nothing yet
    if d.st == "ally" then d.m = nil end -- else an ally added by hand stays one
    d.q = d.st == "in" and "N" or "X"
    d.st = "end"
    return Put(key, d, true)
end

---------------------------------------------------------------------------
-- Between the envoys
---------------------------------------------------------------------------

local told = {} -- [guild] = { at, to } of the last try

local function Tell(key)
    local d, card = A.Get(key), R.Guild(key)
    if not d or not d.q or not card or not A.IsSpeaker() or not R.IsNear(key) then return end
    local last = told[key]
    if last and ns.Now() - last.at < (last.un and last.k == d.q and UNKNOWN_GAP or TELL_GAP) then return end
    if R.Whisper(card.by, { t = "A", k = d.q, n = ns.GuildName(), e = EnvoyNames(), h = HelperNames(), x = d.x }) then
        told[key] = { at = ns.Now(), to = card.by, k = d.q }
    end
end

-- An ally must know who else may speak for us, or would not believe them.
local named = {} -- [guild] = { at, names }
local function TellNames(key)
    local d, card = A.Get(key), R.Guild(key)
    if not d or d.st ~= "ally" or d.q or not card or not A.IsSpeaker() or not R.IsNear(key) then return end
    local names, last = HelperNames(), named[key]
    local text = table.concat(names, "|") .. "||" .. table.concat(EnvoyNames(), "|")
    if last and (last.names == text or ns.Now() - last.at < NAMES_GAP) then return end
    if R.Whisper(card.by, { t = "A", k = "H", n = ns.GuildName(), e = EnvoyNames(), h = names }) then
        named[key] = { at = ns.Now(), names = text }
    end
end

local function TellAll()
    if not A.IsSpeaker() then return end
    for key, d in ns.Sync.Each(A.COLL) do
        if d.q then Tell(key) elseif d.st == "ally" then TellNames(key) end
    end
end
C_Timer.NewTicker(20, TellAll)
A.TellAll = TellAll

-- Records of those who may not write them any more would not reach new copies: one with the
-- right writes them anew. A guild that never comes back is not told of the end for ever.
local END_DAYS = 30
local function TidyEnvoys()
    local me, master = ns.PlayerName(), Master()
    -- The guild has a new master, or the one who wrote the card has lost the right.
    local shown, show = ns.Sync.Get(A.CARD, "show")
    if shown and IsMaster(me) and not IsMaster(show.a) then ns.Sync.Put(A.CARD, "show", { on = shown.on }) end
    local d, cfg = ns.Sync.Get(A.CARD, "cfg")
    if d and A.ICan() and not (ns.Roster.IsMember(cfg.a) and Can(cfg.a)) then ns.Sync.Put(A.CARD, "cfg", Copy(d)) end
    -- An envoy whom somebody without the right now has named: under the guild master from now on.
    local mine = ns.Sync.Get(A.ENVOY, me)
    if mine and mine.ok and master and not (ns.Roster.IsMember(mine.by) and Can(mine.by)) then
        ns.Sync.Put(A.ENVOY, me, { by = master, ok = true })
    end
end

function A.Tidy()
    if not ns.Roster.loaded or not ns.Sync.Settled() then return end
    TidyEnvoys()
    if not A.ICan() then return end
    local mine, old = {}, {}
    for key, d in ns.Sync.Each(A.COLL) do
        if (d.st == "end" or d.st == "in") and ns.Now() - d.t > END_DAYS * 86400 then old[key] = d
        elseif not (d.by and ns.Roster.IsMember(d.by) and (Can(d.by) or (d.st == "in" and not d.m) or (d.o and Can(d.o)))) then mine[key] = d end
    end
    for key, d in pairs(old) do Clear(key, d) end
    for key, d in pairs(mine) do Put(key, Copy(d), true) end
end
C_Timer.NewTicker(120, function() A.Tidy() end)

local function Knows(d, sender)
    local short = ns.ShortName(sender)
    for _, name in ipairs(d.e or {}) do if name == short then return true end end
    for _, name in ipairs(d.h or {}) do if name == short then return true end end
    return false
end
A.Knows = Knows

-- Names from a message, `first` before them; without repeats.
local function Listed(list, max, first)
    local names, have = {}, {}
    if first then names[1], have[first] = first, true end
    for i = 1, math.min(max, type(list) == "table" and #list or 0) do
        local name = R.Clean(list[i], 40)
        if name ~= "" and not have[name] then
            have[name] = true
            names[#names + 1] = name
        end
    end
    return names
end

local function Same(a, b)
    a, b = { unpack(a or {}) }, { unpack(b or {}) }
    table.sort(a)
    table.sort(b)
    return table.concat(a, "|") == table.concat(b, "|")
end

-- Their envoys change: a card from one we believe names the others.
ns.Listen("CATALOG", function(key)
    local d, card = A.Get(key), R.Guild(key)
    if not d then return end
    if card and d.e and A.IsSpeaker() and Knows(d, card.by) then
        -- The speaker themself may be a carrier: they stay in h, not among the envoys.
        local names, have = {}, false
        for _, e in ipairs(card.e) do names[#names + 1] = e.n end
        for _, name in ipairs(names) do have = have or name == ns.ShortName(card.by) end
        for _, name in ipairs(d.h or {}) do have = have or name == ns.ShortName(card.by) end
        if not have then names[#names + 1] = ns.ShortName(card.by) end
        if not Same(names, d.e) then
            d = Copy(d)
            d.e = names
            Put(key, d)
        end
    end
    Tell(key)
    TellNames(key)
end)

local function Notice(text)
    if A.ICan() or IsEnvoy(ns.PlayerName()) then ns.Print(text) end
end

-- One player brings the offer of one guild: else a single stranger could fill the list with
-- names of guilds that do not exist.
local function Brings(sender, key)
    for other, d in ns.Sync.Each(A.COLL) do
        if other ~= key and d.f == sender and (d.st == "in" or d.st == "end") then return true end
    end
    return false
end

-- Returns false when the offer was not taken.
local function OfferFrom(key, name, msg, sender)
    local d = Copy(A.Get(key))
    if d.st == "ally" then
        if not Knows(d, sender) then return false end
        d.q = "Y" -- they have lost it: tell them once more
        return Put(key, d)
    end
    if (not d.st or d.st == "man") and (A.Incoming() >= OFFERS_MAX or Brings(ns.ShortName(sender), key)) then return false end
    -- Someone we do not know must not push out our own offer, or the end that is still to be told.
    if (d.st == "out" or d.st == "end") and not Knows(d, sender) then return false end
    if d.st == "out" then
        d.st, d.q, d.s = "ally", "Y", ns.Now() -- both have offered
    elseif d.st == "in" then
        return Knows(d, sender)
    else
        d.st, d.q, d.x, d.f = "in", nil, R.Clean(msg.x, A.OFFER_MAX), ns.ShortName(sender)
    end
    d.n, d.e, d.h = d.n or name, Listed(msg.e, ENVOYS_MAX, ns.ShortName(sender)), Listed(msg.h, HELPERS_MAX)
    return Put(key, d)
end

R.On("A", function(msg, sender, distribution)
    if distribution ~= "WHISPER" or not (TELLS[msg.k] or msg.k == "H") or not ns.Roster.loaded or not A.IsShown() then return end
    local name = R.Clean(msg.n, 40)
    local key = R.Key(name)
    if name == "" or key == R.Key(ns.GuildName()) then return end
    local d, no, un = A.Get(key), nil, nil
    if msg.k == "H" then
        if d and d.st == "ally" and Knows(d, sender) then
            local h = Listed(msg.h, HELPERS_MAX)
            if not Same(h, d.h) then
                d = Copy(d)
                d.h = h
                Put(key, d)
            end
        end
        return
    elseif msg.k == "A" then
        un = OfferFrom(key, name, msg, sender) == false or nil
    elseif d and Knows(d, sender) then
        if msg.k == "Y" then
            if d.st == "out" then
                d = Copy(d)
                d.st, d.q, d.x, d.h, d.s = "ally", nil, nil, Listed(msg.h, HELPERS_MAX), ns.Now()
                un = not Put(key, d) or nil
            elseif d.st ~= "ally" then
                no = true
            end
        elseif d.st == "out" or d.st == "ally" or d.st == "in" then
            un = not Clear(key, d) or nil -- "got it" only when it is written down
        end
    elseif d and d.st ~= "man" or not d and not ns.Sync.Raw(A.COLL, key) then
        -- Either we do not know the sender, or this copy has never seen the record: a member who
        -- was away must not answer for the guild. They ask again, somebody else may know.
        un = true
    elseif msg.k == "Y" then
        no = true
    end
    R.Whisper(sender, { t = "AK", k = msg.k, n = ns.GuildName(), no = no, un = un, h = HelperNames() })
end)

R.On("AK", function(msg, sender, distribution)
    local key = R.Key(msg.n)
    local d = distribution == "WHISPER" and A.Get(key)
    local try = told[key or ""]
    if not d or not try or try.to ~= sender or msg.k ~= d.q or msg.k ~= try.k then return end
    -- Who is not known to us may be anybody: they cannot say that it is done, nor name others.
    if msg.un or not Knows(d, sender) then
        try.un = true
        return
    end
    told[key] = nil
    if d.st == "end" or (msg.k == "Y" and msg.no) then return Clear(key, d) end
    d = Copy(d)
    d.q, d.h = nil, Listed(msg.h, HELPERS_MAX)
    Put(key, d)
end)

-- What the others have done is said once in the chat, to those it concerns.
local known = {}
local function News(id, first)
    local d = A.Get(id)
    local st, was = d and d.st, known[id]
    known[id] = st and { st = st, n = d.n, q = d.q } or nil
    if first or st == (was and was.st) then return end
    if st == "in" then
        Notice((Tr["гильдия «%s» предлагает союз: вкладка «Союзы»."]):format(d.n))
    elseif st == "ally" then
        if not was then return end -- old news, come with the first sync
        ns.Print((Tr["заключён союз с гильдией «%s»."]):format(d.n))
    elseif was and was.st == "ally" then
        ns.Print((Tr["союза с гильдией «%s» больше нет."]):format(was.n))
    elseif was and was.st == "out" and st ~= "end" and was.q ~= "A" then -- q: we took it back ourselves
        Notice((Tr["гильдия «%s» не приняла предложение союза."]):format(was.n))
    end
end
local loaded = false
ns.Listen("ROSTER", function()
    if loaded or not ns.Roster.loaded then return end
    loaded = true
    for id in ns.Sync.Each(A.COLL) do News(id, true) end
end)
ns.Listen("SYNC_CHANGED", function(coll, id)
    if coll ~= A.COLL or not loaded then return end
    News(id)
    TellAll()
end)

---------------------------------------------------------------------------
-- Tooltip: the guild's name of an allied player is green
---------------------------------------------------------------------------

local function Secret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

function A.PaintTooltip(tooltip)
    if tooltip ~= GameTooltip or not IsInGuild() then return end
    local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
    if not ok or Secret(unit) or type(unit) ~= "string" then return end
    local player = UnitIsPlayer(unit)
    if Secret(player) or not player then return end
    local guild = GetGuildInfo(unit)
    if Secret(guild) or type(guild) ~= "string" or not A.IsAlly(guild) then return end
    for i = 2, 4 do
        local line = _G["GameTooltipTextLeft" .. i]
        local text = line and line:GetText()
        if not Secret(text) and type(text) == "string" and text:find(guild, 1, true) then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            line:SetText("|cff40ff40" .. text .. Tr[" (союз)"] .. "|r")
            return true
        end
    end
end

local function Safe(tooltip) pcall(A.PaintTooltip, tooltip) end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, Safe)
else
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", Safe)
end
