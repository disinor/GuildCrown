-- GuildCrown: applications of players without a guild, sent to who speaks for a guild.
--
-- The player's side keeps them per character, GuildCrownDB.apps[guild key]:
--   { n = guild, f = form, st = "wait" | "sent" | "no" | "inv", t = created, at = last word of the guild }
-- They go when a speaker of the guild is heard (core/Realm.lua), and again every half an hour:
-- the answer tells what has become of it.
--   J  {n, c, l, s, r, h, x}   class, level, gear score, role, when they play, words
--   JX {n}                     taken back
--   JS {n, st}                 what the guild says: "new", "no", "inv"
--
-- The guild's side: sync collection "gapp", private: the right "recruit" only.
--   id = player: { a = name to whisper to, c, l, s, r, h, x, t, st = "new" | "no" | "inv", w, u = who decided and when }
-- The speaker may lack that right. Their copy then only carries: it keeps the application
-- (GuildCrownDB.carried, shown nowhere) until one with the right is in the game.
--   ap_new {n, d}     whisper to them: take it (d.st "back": the player has taken it back)
--   ap_st  {n, a, st, t}   whisper to the carrier: taken, and what to tell the player

local _, ns = ...
local Tr = ns.Tr
local R, A = ns.Realm, ns.Allies

local P = {}
ns.Applications = P

P.COLL, P.RIGHT = "gapp", "recruit"
P.MAX = 5                          -- applications of one player at once
P.WORDS_MAX, P.TIME_MAX = 100, 40  -- letters
P.ROLES = { "T", "H", "D" }
local REFUSED_DAYS = 7             -- no new application to a guild that refused
local KEEP_DAYS = 30
local GUILD_MAX = 100              -- applications a guild keeps waiting
local ASK_EVERY, TRY_GAP = 30 * 60, 60  -- without an answer: again after 1, 2, 3... minutes, up to ASK_EVERY
local ROLES, STATES = { T = true, H = true, D = true }, { new = true, no = true, inv = true }

local function Text(v, letters)
    return type(v) == "string" and #v <= letters * 4 and not v:find("[%c|]")
end

local function Reads(name)
    return ns.Roster.IsMember(name) and ns.Perms.Can(name, P.RIGHT)
end

ns.Sync.Register(P.COLL, {
    canRead = Reads,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not Reads(author) then return false end
        if data == nil then return true end
        return type(data) == "table" and Text(data.a, 60) and Text(data.c, 10) and type(data.l) == "number"
            and type(data.s) == "number" and ROLES[data.r] == true and Text(data.h, P.TIME_MAX) and Text(data.x, P.WORDS_MAX)
            and type(data.t) == "number" and STATES[data.st] == true and (data.w == nil or Text(data.w, 40))
    end,
})

---------------------------------------------------------------------------
-- The player's side
---------------------------------------------------------------------------

local function Mine()
    if type(GuildCrownDB) ~= "table" then return {} end
    GuildCrownDB.apps = type(GuildCrownDB.apps) == "table" and GuildCrownDB.apps or {}
    return GuildCrownDB.apps
end

-- st: wait, sent, no, inv; "back" = taken back, the guild has not said yet that it knows.
function P.Mine(key)
    local app = Mine()[key]
    return app and app.st ~= "back" and app or nil
end

local function Active(app)
    return app.st == "wait" or app.st == "sent"
end

-- [key] = name of the guild
function P.Waiting()
    local list = {}
    for key, app in pairs(Mine()) do if Active(app) then list[key] = app.n end end
    return list
end

function P.ActiveCount()
    local n = 0
    for _, app in pairs(Mine()) do if Active(app) then n = n + 1 end end
    return n
end

R.Want(function()
    if IsInGuild() then return false end
    for _, app in pairs(Mine()) do if Active(app) or app.st == "back" then return true end end
    return false
end)

local tried = {} -- [guild key] = { at, to, n = tries without an answer }
local function Send(key)
    local app, card = Mine()[key], R.Guild(key)
    if not app or not card or not (Active(app) or app.st == "back") or not R.IsNear(key) or IsInGuild() then return end
    local now = ns.Now()
    local last = tried[key]
    if last and now - last.at < (last.to == card.by and math.min(ASK_EVERY, TRY_GAP * last.n) or TRY_GAP) then return end
    if app.st == "sent" and now - (app.at or 0) < ASK_EVERY then return end
    local try = { at = now, to = card.by, n = last and last.n + 1 or 1 }
    if app.st == "back" then
        if R.Whisper(card.by, { t = "JX", n = app.n }) then tried[key] = try end
        return
    end
    local _, class = UnitClass("player")
    local msg = { t = "J", n = app.n, c = class, l = UnitLevel("player"), s = (ns.GS.UnitScore("player")),
        r = app.f.r, h = app.f.h, x = app.f.x }
    if R.Whisper(card.by, msg) then tried[key], app.asked = try, true end
end

-- Why the player cannot apply, or nil.
function P.WhyNot(key)
    local card, app = R.Guild(key), P.Mine(key)
    if IsInGuild() then return Tr["Вы уже в гильдии."] end
    if not card then return Tr["Эта гильдия давно не выходила на связь."] end
    if app and Active(app) then return Tr["Заявка уже подана."] end
    if app and app.st == "no" and ns.Now() - (app.at or 0) < REFUSED_DAYS * 86400 then
        return (Tr["Гильдия отказала. Новую заявку можно подать через %d д."]):format(
            math.ceil((app.at + REFUSED_DAYS * 86400 - ns.Now()) / 86400))
    end
    if not card.r then return Tr["Гильдия сейчас не набирает игроков."] end
    if (UnitLevel("player") or 0) < card.l then return (Tr["Гильдия берёт с %d уровня."]):format(card.l) end
    if P.ActiveCount() >= P.MAX then return (Tr["Можно ждать ответа не больше чем от %d гильдий. Отзовите одну из заявок."]):format(P.MAX) end
end

-- form: r = role, h = when they play, x = words. Returns ok, err.
function P.Apply(key, form)
    local why = P.WhyNot(key)
    if why then return false, why end
    if not ROLES[form.r] then return false, Tr["Выберите роль."] end
    Mine()[key] = { n = R.Guild(key).n, st = "wait", t = ns.Now(),
        f = { r = form.r, h = R.Clean(form.h, P.TIME_MAX), x = R.Clean(form.x, P.WORDS_MAX) } }
    tried[key] = nil
    Send(key)
    ns.Fire("APPLICATIONS")
    return true
end

function P.Withdraw(key)
    local app = Mine()[key]
    -- Asked even once, they may have it, also when their answer was lost.
    if app and (app.st == "sent" or app.st == "wait" and (tried[key] or app.asked)) then
        Mine()[key], tried[key] = { n = app.n, st = "back", t = ns.Now() }, nil
        Send(key)
    else
        Mine()[key] = nil
    end
    ns.Fire("APPLICATIONS")
end

ns.Listen("CATALOG", function(key) Send(key) end)
C_Timer.NewTicker(60, function()
    local old = {}
    for key, app in pairs(Mine()) do
        if (Active(app) or app.st == "back") and ns.Now() - math.max(app.t or 0, app.at or 0) > KEEP_DAYS * 86400 then old[#old + 1] = key
        else Send(key) end
    end
    for _, key in ipairs(old) do -- nobody has answered for a month: the guild does not keep it longer either
        Mine()[key] = nil
        ns.Fire("APPLICATIONS")
    end
end)

-- The envoy written to, or another one of the same guild: they take turns.
local function Speaks(key, sender)
    if tried[key] and tried[key].to == sender then return true end
    local card = R.Guild(key)
    if not card then return false end
    if card.by == sender then return true end
    for _, e in ipairs(card.e) do if e.n == ns.ShortName(sender) then return true end end
    return false
end

R.On("JS", function(msg, sender, distribution)
    local key = R.Key(msg.n)
    local app = distribution == "WHISPER" and key and Mine()[key]
    if not app or not Speaks(key, sender) then return end
    if app.st == "back" then
        if msg.st == "back" then Mine()[key], tried[key] = nil, nil end
        return
    end
    if not Active(app) or not STATES[msg.st] then return end
    tried[key] = nil
    local was = app.st
    app.st, app.at = msg.st == "new" and "sent" or msg.st, ns.Now()
    if app.st == "no" then ns.Print((Tr["гильдия «%s» отклонила вашу заявку."]):format(app.n))
    elseif app.st == "inv" then ns.Print((Tr["гильдия «%s» приняла вашу заявку. Если приглашения не видно, напишите послу."]):format(app.n))
    elseif was == "wait" then ns.Print((Tr["гильдия «%s» получила вашу заявку."]):format(app.n)) end
    ns.Fire("APPLICATIONS")
end)

ns.On("PLAYER_GUILD_UPDATE", function(unit)
    if (unit == nil or unit == "player") and IsInGuild() and next(Mine()) then
        -- The others need not wait for this player any more.
        for key, app in pairs(Mine()) do
            local card = R.Guild(key)
            if card and (app.st == "sent" or app.st == "back") and key ~= R.Key(ns.GuildName()) then
                R.Whisper(card.by, { t = "JX", n = app.n })
            end
        end
        GuildCrownDB.apps = nil
        ns.Fire("APPLICATIONS")
    end
end)

---------------------------------------------------------------------------
-- The guild's side
---------------------------------------------------------------------------

function P.CanSee()
    return ns.Perms.ICan(P.RIGHT)
end

-- { { name, d } }: those waiting first, the newest first.
function P.List()
    local list = {}
    for name, d in ns.Sync.Each(P.COLL) do
        if not ns.Roster.IsMember(name) then list[#list + 1] = { name = name, d = d } end
    end
    table.sort(list, function(a, b)
        if (a.d.st == "new") ~= (b.d.st == "new") then return a.d.st == "new" end
        if a.d.t ~= b.d.t then return a.d.t > b.d.t end
        return a.name < b.name
    end)
    return list
end

function P.NewCount()
    if not P.CanSee() then return 0 end
    local n = 0
    for _, item in ipairs(P.List()) do if item.d.st == "new" then n = n + 1 end end
    return n
end

-- Tells the player at once if in the game (else their copy asks): only the speaker is believed.
local function TellPlayer(a, st)
    local speaker = A.Speaker()
    if speaker == ns.PlayerName() then
        R.Whisper(a, { t = "JS", n = ns.GuildName(), st = st })
    elseif speaker then
        ns.Sync.SendTo(speaker, "ap_st", { a = a, st = st })
    end
end

local function Decide(name, st)
    local old = ns.Sync.Get(P.COLL, name)
    if not old then return false, Tr["Заявки уже нет."] end
    if not P.CanSee() then return false, Tr["Недостаточно прав."] end
    local d = {}
    for k, v in pairs(old) do d[k] = v end
    d.st, d.w, d.u = st, ns.PlayerName(), ns.Now()
    local ok, err = ns.Sync.Put(P.COLL, name, d)
    if ok then TellPlayer(d.a, st) end
    return ok, err
end

-- From a click only: the game lets addons invite just so.
function P.Invite(name)
    local d = ns.Sync.Get(P.COLL, name)
    if not d then return false, Tr["Заявки уже нет."] end
    if CanGuildInvite and not CanGuildInvite() then return false, Tr["У вашего ранга нет права приглашать в гильдию."] end
    local invite = C_GuildInfo and C_GuildInfo.Invite or GuildInvite
    if not invite or not pcall(invite, d.a) then return false, Tr["Игра не дала пригласить игрока."] end
    return Decide(name, "inv")
end

function P.Decline(name)
    return Decide(name, "no")
end

local function SpeakFor(guild)
    return ns.Roster.loaded and A.IsShown() and R.Key(guild) == R.Key(ns.GuildName())
end

function P.NewTotal()
    local n = 0
    for _, d in ns.Sync.Each(P.COLL) do if d.st == "new" then n = n + 1 end end
    return n
end

-- An application has come to a copy with the right; returns what to tell the player, or nil.
local function Take(name, d)
    if ns.Roster.IsMember(name) then return nil end
    local old, raw = ns.Sync.Get(P.COLL, name), ns.Sync.Raw(P.COLL, name)
    if d.st == "back" then
        if old and old.st == "new" and old.t <= d.t then ns.Sync.Delete(P.COLL, name) end
        return "back"
    end
    -- A carrier may bring what it has kept for days: what was decided since is not undone.
    if raw and raw.x and raw.v / 1000 >= d.t then return "back" end
    local st = old and old.st
    -- Refused a week before, or invited a day before and still without a guild: it is a new one.
    if st == "no" and d.t - (old.u or old.t) > REFUSED_DAYS * 86400 or st == "inv" and d.t - (old.u or old.t) > 86400 then st = nil end
    if st == "new" and d.t > old.t and (d.r ~= old.r or d.h ~= old.h or d.x ~= old.x) then
        d.st = "new" -- taken back and written anew
        ns.Sync.Put(P.COLL, name, d)
    end
    if st then return st end
    if not A.Card().r or P.NewTotal() >= GUILD_MAX then return nil end
    d.st = "new"
    return ns.Sync.Put(P.COLL, name, d) and "new" or nil
end

-- What this copy carries for those with the right.
local function Carried()
    if type(GuildCrownDB) ~= "table" then return {} end
    GuildCrownDB.carried = type(GuildCrownDB.carried) == "table" and GuildCrownDB.carried or {}
    return GuildCrownDB.carried
end

-- Another player online with the addon and the right, or nil.
local function Reader()
    for _, m in ipairs(ns.Roster.list) do
        if m.online and m.name ~= ns.PlayerName() and A.Answers(m.name) and Reads(m.name) then return m.name end
    end
end

local handed = {} -- [name] = when handed over last
local function HandOver(name)
    local d = Carried()[name]
    if not d then return end
    if d.g ~= ns.GuildName() or ns.Now() - d.t > KEEP_DAYS * 86400 or ns.Roster.IsMember(name) then
        Carried()[name] = nil
        return
    end
    if Reads(ns.PlayerName()) then -- the right has been given to this player meanwhile
        Carried()[name] = nil
        Take(name, d)
        return
    end
    local to = Reader()
    if not to or (handed[name] and ns.Now() - handed[name] < TRY_GAP) then return end
    handed[name] = ns.Now()
    ns.Sync.SendTo(to, "ap_new", { n = name, d = d })
end
C_Timer.NewTicker(30, function()
    if not ns.Roster.loaded or type(GuildCrownDB) ~= "table" or not GuildCrownDB.carried then return end
    local names = {}
    for name in pairs(Carried()) do names[#names + 1] = name end
    for _, name in ipairs(names) do HandOver(name) end
end)

local function CleanForm(d, sender, t)
    return { a = sender, c = R.Clean(d.c, 10), l = R.Int(d.l, 100), s = R.Int(d.s, 99999), r = ROLES[d.r] and d.r or "D",
        h = R.Clean(d.h, P.TIME_MAX), x = R.Clean(d.x, P.WORDS_MAX), t = t }
end

local function Carry(name, d)
    local all, n = Carried(), 0
    for _ in pairs(all) do n = n + 1 end
    if not all[name] and n >= GUILD_MAX then return false end
    d.g, handed[name] = ns.GuildName(), nil
    all[name] = d
    HandOver(name)
    return true
end

R.On("J", function(msg, sender, distribution)
    if distribution ~= "WHISPER" or not SpeakFor(msg.n) then return end
    local name = ns.ShortName(sender)
    if not name or ns.Roster.IsMember(name) then return end
    local d, st = CleanForm(msg, sender, ns.Now()), nil
    if Reads(ns.PlayerName()) then
        st = Take(name, d)
    elseif A.Card().r and Carry(name, d) then
        st = "new" -- has come to the guild; what is decided follows by ap_st
    end
    if STATES[st] then R.Whisper(sender, { t = "JS", n = ns.GuildName(), st = st }) end
end)

R.On("JX", function(msg, sender, distribution)
    if distribution ~= "WHISPER" or not SpeakFor(msg.n) then return end
    local name = ns.ShortName(sender)
    if not name then return end
    local d = CleanForm({}, sender, ns.Now())
    d.st = "back"
    local known
    if Reads(ns.PlayerName()) then known = Take(name, d) else known = Carry(name, d) end
    if known then R.Whisper(sender, { t = "JS", n = ns.GuildName(), st = "back" }) end
end)

ns.Sync.OnDirect("ap_new", function(sender, p)
    if type(p) ~= "table" or type(p.n) ~= "string" or type(p.d) ~= "table" or type(p.d.a) ~= "string" or type(p.d.t) ~= "number" then return end
    if not ns.Roster.IsMember(sender) or not Reads(ns.PlayerName()) or ns.ShortName(p.d.a) ~= p.n then return end
    local d = CleanForm(p.d, R.Clean(p.d.a, 60), math.min(p.d.t, ns.Now()))
    d.st = p.d.st == "back" and "back" or nil
    ns.Sync.SendTo(sender, "ap_st", { n = p.n, a = d.a, st = Take(p.n, d), t = p.d.t })
end)

ns.Sync.OnDirect("ap_st", function(sender, p)
    if type(p) ~= "table" or type(p.a) ~= "string" or not Reads(sender) then return end
    local d = p.n and Carried()[p.n]
    if d and d.t == p.t then Carried()[p.n] = nil end
    if (p.st == "no" or p.st == "inv") and A.IsSpeaker() then R.Whisper(p.a, { t = "JS", n = ns.GuildName(), st = p.st }) end
end)

-- Who has joined, and what is old, goes; the first copy with the right does it for all.
local function Tidy()
    if not ns.Roster.loaded or not Reads(ns.PlayerName()) then return end
    local other = Reader()
    if other and other < ns.PlayerName() then return end
    local old = {}
    for name, d in ns.Sync.Each(P.COLL) do
        if ns.Roster.IsMember(name) or ns.Now() - d.t > KEEP_DAYS * 86400 then old[#old + 1] = name end
    end
    for _, name in ipairs(old) do ns.Sync.Delete(P.COLL, name) end
end
C_Timer.NewTicker(120, Tidy)
P.Tidy = Tidy

ns.Listen("SYNC_CHANGED", function(coll) if coll == P.COLL then ns.Fire("APPLICATIONS") end end)
