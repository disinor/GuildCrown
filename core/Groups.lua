-- GuildCrown groups: the guild's board for dungeon groups.
--
-- A post is a record of the "lfg" sync collection, id = its author (one post
-- per player), written only by the author:
--   m  — "L" gathering a group (leader) | "S" looking for a group
--   d  — place key (G.DUNGEONS, G.RAIDS, G.BATTLEGROUNDS), or ""
--        (then the note says where);  l — all of them, "dm,sfk", if several
--   r  — roles: "L" — the roles needed, "S" — the roles the player can play
--        (letters T, H, D)
--   x  — note,  lv — the author's level,  n — players in the group now ("L")
--   t  — posted, e — expires
--   al — the allied guilds who see it too (core/AllyGroups.lua)
-- A post is shown while it has not expired and its author is online. The
-- author's own copy removes it when the group is full, when the player joins
-- a group, after an hour, or at the next login.
--
-- Requests go straight to the post's author (direct messages):
--   lfg_want {r = role, g = bool} — "Хочу": I'd like to join as `r`;
--                          g — I am in another group now. Sent again without
--                          g once I leave it
--   lfg_no               — the leader declined
--   lfg_call {d, g}      — "Позвать": the leader invited me; g — the leader
--                          waits for me to leave my group first
-- Players without the addon answer a guild-chat line with "+" in a whisper.

local _, ns = ...
local Tr = ns.Tr

local G = {}
ns.Groups = G

G.COLL = "lfg"
G.TTL = 3600
G.ROLES = { "T", "H", "D" }
G.ROLE_NAMES = { T = Tr["Танк"], H = Tr["Лекарь"], D = Tr["Боец"] }
G.ROLE_LOWER = { T = Tr["танк"], H = Tr["лекарь"], D = Tr["боец"] } -- string.lower skips Cyrillic

-- Places, by kind. WoW Forever keeps the original dungeons and adds nine new
-- ones; its raids so far are the three below. Russian names as the game
-- client gives them (taken from NeedRoll / Questie translations). `size`: how
-- many players go in when it is not five.
G.DUNGEONS = {
    { key = "rfc", name = Tr["Огненная пропасть"], lo = 13, hi = 18 },
    { key = "thanes", name = Tr["Чертоги Танов"], lo = 13, hi = 18 },
    { key = "lordaeron", name = Tr["Руины Лордерона"], lo = 15, hi = 20 },
    { key = "wc", name = Tr["Пещеры Стенаний"], lo = 17, hi = 24 },
    { key = "dm", name = Tr["Мертвые копи"], lo = 17, hi = 26 },
    { key = "sfk", name = Tr["Крепость Темного Клыка"], lo = 22, hi = 30 },
    { key = "bfd", name = Tr["Непроглядная Пучина"], lo = 24, hi = 32 },
    { key = "stocks", name = Tr["Тюрьма Штормграда"], lo = 24, hi = 32 },
    { key = "excavation", name = Tr["Место раскопок: Болотина"], lo = 24, hi = 29 },
    { key = "dalaran", name = Tr["Город Даларан"], lo = 28, hi = 33 },
    { key = "gnomer", name = Tr["Гномреган"], lo = 29, hi = 38 },
    { key = "rfk", name = Tr["Лабиринты Иглошкурых"], lo = 29, hi = 38 },
    { key = "sm", name = Tr["Монастырь Алого ордена"], lo = 30, hi = 45 },
    { key = "drowned", name = Tr["Затонувший город"], lo = 35, hi = 40 },
    { key = "rfd", name = Tr["Курганы Иглошкурых"], lo = 37, hi = 46 },
    { key = "kroldok", name = Tr["Крепость Крол'док"], lo = 40, hi = 45 },
    { key = "ulda", name = Tr["Ульдаман"], lo = 41, hi = 51 },
    { key = "zf", name = Tr["Зул'Фаррак"], lo = 44, hi = 54 },
    { key = "mara", name = Tr["Мародон"], lo = 46, hi = 55 },
    { key = "alcaz", name = Tr["Тюрьма Алькац"], lo = 48, hi = 53 },
    { key = "st", name = Tr["Затонувший храм"], lo = 50, hi = 60 },
    { key = "brd", name = Tr["Глубины Черной горы"], lo = 52, hi = 60 },
    { key = "lbrs", name = Tr["Нижняя часть Пика Черной горы"], lo = 55, hi = 60 },
    { key = "blackmaw", name = Tr["Крепость Чернобрюхов"], lo = 55, hi = 60 },
    { key = "dme", name = Tr["Забытый Город"], lo = 56, hi = 60 },
    { key = "ubrs", name = Tr["Верхняя часть Пика Черной горы"], lo = 58, hi = 60, size = 10 },
    { key = "scholo", name = Tr["Некроситет"], lo = 58, hi = 60 },
    { key = "strat", name = Tr["Стратхольм"], lo = 58, hi = 60 },
    { key = "shaper", name = Tr["Терраса Творца"], lo = 58, hi = 60 },
}
G.RAIDS = {
    { key = "barrow", name = Tr["Курганные глубины"], lo = 60, hi = 60, size = 10 },
    { key = "hyjal", name = Tr["Вершина Хиджала"], lo = 60, hi = 60, size = 20 },
    { key = "ony", name = Tr["Логово Ониксии"], lo = 60, hi = 60, size = 40 },
}
-- Battlegrounds: `size` players go in together (more than five — a raid).
G.BATTLEGROUNDS = {
    { key = "wsg", name = Tr["Ущелье Песни Войны"], lo = 10, hi = 60, size = 10 },
    { key = "ab", name = Tr["Низина Арати"], lo = 20, hi = 60, size = 15 },
    { key = "dsi", name = Tr["Острова Черного Копья"], lo = 30, hi = 60, size = 15 },
    { key = "av", name = Tr["Альтеракская долина"], lo = 51, hi = 60, size = 40 },
}

-- The place picker shows one of these lists at a time; dungeons are split by
-- the player's own level (G.Near).
G.CATEGORIES = {
    { key = "near", kind = "dungeon" },
    { key = "far", text = Tr["Другие подземелья"], kind = "dungeon" },
    { key = "raid", text = Tr["Рейды"], kind = "raid" },
    { key = "bg", text = Tr["Поля боя"], kind = "bg" },
    { key = "other", text = Tr["Свой текст"] },
}
G.KIND_NAMES = { dungeon = Tr["Подземелья"], raid = Tr["Рейды"], bg = Tr["Поля боя"] }

G.BY_KEY = {}
local function AddPlaces(list, kind)
    for _, d in ipairs(list) do
        d.kind = kind
        G.BY_KEY[d.key] = d
    end
end
AddPlaces(G.DUNGEONS, "dungeon")
AddPlaces(G.RAIDS, "raid")
AddPlaces(G.BATTLEGROUNDS, "bg")

local MAX_LEVEL = 60
local SPREAD = 8 -- dungeons this many levels around the player's own

function G.MyLevel()
    return UnitLevel and UnitLevel("player") or MAX_LEVEL
end

-- The dungeon levels around `level`: 25 -> 17, 33.
function G.Near(level)
    return math.max(1, level - SPREAD), math.min(MAX_LEVEL, level + SPREAD)
end

-- The battleground bracket of `level`: 25 -> 20, 29; 60 -> 60, 60.
function G.Bracket(level)
    if level >= MAX_LEVEL then return MAX_LEVEL, MAX_LEVEL end
    local lo = math.floor(level / 10) * 10
    return lo, lo + 9
end

-- Does place `d` suit a player of `level`?
local function Suits(d, level)
    if d.kind == "bg" then return level >= d.lo and level <= d.hi end
    if d.kind == "raid" then return level >= d.lo end
    local lo, hi = G.Near(level)
    return d.hi >= lo and d.lo <= hi
end

function G.CategoryOf(d, level)
    if not d then return "other" end
    if d.kind ~= "dungeon" then return d.kind end
    return Suits(d, level) and "near" or "far"
end

-- Places of a picker category for a player of `level`, in order. Battlegrounds
-- the player cannot enter yet are left out.
function G.Places(cat, level)
    local list = {}
    for _, group in ipairs({ G.DUNGEONS, G.RAIDS, G.BATTLEGROUNDS }) do
        for _, d in ipairs(group) do
            if G.CategoryOf(d, level) == cat and (cat ~= "bg" or Suits(d, level)) then list[#list + 1] = d end
        end
    end
    return list
end

-- The levels of a place as a player of `level` sees them: lo, hi.
function G.PlaceLevels(d, level)
    if d.kind ~= "bg" or not level or level < d.lo then return d.lo, d.hi end
    local lo, hi = G.Bracket(level)
    return math.max(lo, d.lo), math.min(hi, d.hi)
end

-- The places of post `p`, a list. `d` holds the first one, for older versions
-- of the addon, and `l` all of them ("dm,sfk") when there are several.
function G.PlacesOf(p)
    local list = {}
    for key in (p.l or p.d or ""):gmatch("[^,]+") do
        if G.BY_KEY[key] then list[#list + 1] = G.BY_KEY[key] end
    end
    return list
end

-- How many players the group of post `p` needs in all (the largest place).
function G.Size(p)
    local size = 5
    for _, d in ipairs(p and G.PlacesOf(p) or {}) do size = math.max(size, d.size or 5) end
    return size
end

local NOTE_MAX = 80

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------

local function ValidRoles(r)
    return type(r) == "string" and #r <= 3 and not r:find("[^THD]")
end

function G.Valid(p)
    if type(p) ~= "table" or (p.m ~= "L" and p.m ~= "S") then return false end
    if type(p.d) ~= "string" or (p.d ~= "" and not G.BY_KEY[p.d]) then return false end
    if p.l ~= nil and (type(p.l) ~= "string" or #p.l > 300 or p.l:find("[^%w,]")) then return false end
    if not ValidRoles(p.r) then return false end
    if p.x ~= nil and (type(p.x) ~= "string" or #p.x > NOTE_MAX * 2) then return false end
    for _, k in ipairs({ "lv", "n", "t", "e" }) do
        if p[k] ~= nil and type(p[k]) ~= "number" then return false end
    end
    return type(p.t) == "number" and type(p.e) == "number" and ns.AllyEvents.ValidChoice(p.al)
end

-- openRelay, urgent: whoever logs in later gets the board from anyone (core/Events.lua).
ns.Sync.Register(G.COLL, {
    openRelay = true,
    urgent = function(d) return type(d.e) == "number" and d.e > ns.Now() end,
    canWrite = function(author, data, _, id)
        if author ~= id or not ns.Roster.IsMember(author) then return false end
        return data == nil or G.Valid(data)
    end,
})

function G.Mine()
    return ns.Sync.Get(G.COLL, ns.PlayerName() or "")
end

function G.IsLive(name, p)
    if not p or ns.Now() > p.e then return false end
    if p.m == "L" and (p.n or 1) >= G.Size(p) then return false end
    return ns.IsMe(name) or ns.Roster.IsOnline(name)
end

local function PlaceText(d, level)
    local lo, hi = G.PlaceLevels(d, level)
    if lo == hi then return ("%s (%d)"):format(d.name, lo) end
    return ("%s (%d-%d)"):format(d.name, lo, hi)
end

-- Where post `p` goes; one place with its levels, several by name. `max`: name
-- at most so many of them and count the rest.
function G.DungeonText(p, max)
    local places = G.PlacesOf(p)
    if #places == 0 then return Tr["Другое"] end
    if #places == 1 then return PlaceText(places[1], p.lv) end
    local names = {}
    for i = 1, math.min(#places, max or #places) do names[i] = places[i].name end
    local text = table.concat(names, ", ")
    if #names < #places then text = text .. (Tr[" и ещё %d"]):format(#places - #names) end
    return text
end

function G.RolesText(roles)
    local parts = {}
    for _, r in ipairs(G.ROLES) do
        if roles:find(r, 1, true) then parts[#parts + 1] = G.ROLE_LOWER[r] end
    end
    return table.concat(parts, ", ")
end

-- Does any place of post `p` suit a player of `level`? A battleground: is the
-- player in the same bracket as the author?
function G.FitsLevel(p, level)
    local places = G.PlacesOf(p)
    if #places == 0 or not level then return true end
    for _, d in ipairs(places) do
        if Suits(d, level) and (d.kind ~= "bg" or not p.lv or G.Bracket(p.lv) == G.Bracket(level)) then return true end
    end
    return false
end

-- Live posts, newest first: { { name, p, guild }, ... }; guild: of an ally, nil for ours.
-- filter: { mode = "L"/"S"/nil, kind = "dungeon"/"raid"/"bg"/nil, level = n/nil }
function G.List(filter)
    filter = filter or {}
    local list, all = {}, ns.AllyGroups.List()
    for name, p in ns.Sync.Each(G.COLL) do
        if G.IsLive(name, p) then all[#all + 1] = { name = name, p = p } end
    end
    for _, item in ipairs(all) do
        local p = item.p
        local d = G.BY_KEY[p.d]
        local kind = d and d.kind
        if (not filter.mode or p.m == filter.mode)
            and (not filter.kind or kind == filter.kind)
            and (not filter.level or G.FitsLevel(p, filter.level)) then
            list[#list + 1] = item
        end
    end
    table.sort(list, function(a, b)
        local am, bm = ns.IsMe(a.name), ns.IsMe(b.name)
        if am ~= bm then return am end
        return a.p.t > b.p.t
    end)
    return list
end

local function Trim(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[\r\n|]", " ")
    local count, cut = 0, #text
    for pos in text:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > NOTE_MAX then
            cut = pos - 1
            break
        end
    end
    return text:sub(1, cut)
end

local function GroupSize()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    return math.max(1, n)
end

-- fields: m, d — a place key or several ("dm,sfk"), r, x, al. Returns ok, err.
function G.Post(fields)
    if fields.m ~= "L" and fields.m ~= "S" then return false, Tr["Выберите: собираю или ищу группу."] end
    if fields.r == "" then
        return false, fields.m == "L" and Tr["Отметьте, кто нужен в группу."] or Tr["Отметьте, кем вы можете играть."]
    end
    local x = Trim(fields.x)
    if fields.d == "" and x == "" then return false, Tr["Выберите, куда идёте, или напишите это в заметке."] end
    if fields.m == "S" and IsInGroup() then return false, Tr["Вы уже в группе."] end
    if fields.m == "L" and IsInGroup() and not UnitIsGroupLeader("player") then
        return false, Tr["Собирать группу может её лидер."]
    end
    local now = ns.Now()
    local d = fields.d or ""
    local p = {
        m = fields.m, d = d:match("^[^,]*"), l = d:find(",", 1, true) and d or nil, r = fields.r, x = x,
        lv = UnitLevel and UnitLevel("player") or nil,
        n = fields.m == "L" and GroupSize() or nil,
        t = now, e = now + G.TTL, al = fields.al,
    }
    if p.m == "L" and p.n >= G.Size(p) then return false, Tr["Группа уже собрана."] end
    return ns.Sync.Put(G.COLL, ns.PlayerName(), p)
end

function G.Remove(reason)
    local me = ns.PlayerName()
    if not ns.Sync.Get(G.COLL, me or "") then return true end
    local ok, err = ns.Sync.Delete(G.COLL, me)
    if ok then
        G.requests = {}
        if reason then ns.Print(Tr["объявление о группе снято: "] .. reason .. ".") end
        ns.Fire("LFG")
    end
    return ok, err
end

function G.Extend()
    local p = G.Mine()
    if not p then return false, Tr["Объявления нет."] end
    local c = {}
    for k, v in pairs(p) do c[k] = v end
    c.e = ns.Now() + G.TTL
    return ns.Sync.Put(G.COLL, ns.PlayerName(), c)
end

---------------------------------------------------------------------------
-- Keeping the player's own post true
---------------------------------------------------------------------------

local function CheckMine()
    local p = G.Mine()
    if not p then return end
    if ns.Now() > p.e then return G.Remove(Tr["прошёл час"]) end
    if p.m == "S" then
        if IsInGroup() then G.Remove(Tr["вы в группе"]) end
        return
    end
    if IsInGroup() and not UnitIsGroupLeader("player") then return G.Remove(Tr["вы больше не лидер группы"]) end
    local n = GroupSize()
    if n >= G.Size(p) then return G.Remove(Tr["группа собрана"]) end
    G.MakeRoom()
    if n ~= p.n then
        local c = {}
        for k, v in pairs(p) do c[k] = v end
        c.n = n
        ns.Sync.Put(G.COLL, ns.PlayerName(), c)
    end
end

ns.On("GROUP_ROSTER_UPDATE", function() C_Timer.After(0.5, CheckMine) end)
C_Timer.NewTicker(30, CheckMine)

-- A post left from the last session is stale.
local loginChecked = false
ns.Listen("ROSTER", function()
    if loginChecked or not ns.Roster.loaded then return end
    loginChecked = true
    if G.Mine() then G.Remove() end
end)

---------------------------------------------------------------------------
-- Requests
---------------------------------------------------------------------------

G.requests = {}   -- to the player's "L" post: [name] = { r = role, at = time, whisper = bool, g = in another group }
                  -- of a player of an ally also guild, to = name to whisper to, m = level and class, score
G.sent = {}       -- requests the player sent: [leader] = time
local sentInGroup = {} -- those sent while in another group: [leader] = { r = role }

G.GUEST_WAITS = 20 * 60 -- whether a player of an ally is still in the game is not known

-- The live post of a player, ours or of an ally: p, and their guild when it is an ally.
local function Find(name)
    local p = ns.Sync.Get(G.COLL, name)
    if G.IsLive(name, p) then return p end
    if not ns.Roster.IsMember(name) then return ns.AllyGroups.Find(name) end
end
G.Find = Find

-- The game may give a unit's first name alone, as ns.Roster.FindUnit knows.
local function IsUnit(unit, name)
    local full = GetUnitName and GetUnitName(unit, true) or UnitName(unit)
    if (issecretvalue and issecretvalue(full)) or type(full) ~= "string" then return false end
    local short = ns.ShortName(full)
    return short ~= nil and (short == name or name:sub(1, #short + 1) == short .. " ")
end

-- Is `name` in the player's own party or raid?
local function InMyGroup(name)
    if not IsInGroup() then return false end
    if UnitInParty(name) or UnitInRaid(name) then return true end
    local raid = IsInRaid()
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        if UnitExists(unit) then
            local m = ns.Roster.FindUnit(unit)
            if m and m.name == name or not m and not ns.Roster.IsMember(name) and IsUnit(unit, name) then return true end
        end
    end
    return false
end

local NOT_NOW = Tr["Сейчас сообщение отправить не удалось. Попробуйте позже."]

function G.Want(leader, role)
    local p, guild = Find(leader)
    if not p or p.m ~= "L" then return false, Tr["Объявление уже снято."] end
    if InMyGroup(leader) then return false, Tr["Вы уже в этой группе."] end
    local grouped = IsInGroup() and true or nil
    if guild then
        if not ns.AllyGroups.Want(p.a, role, grouped) then return false, NOT_NOW end
    else
        ns.Sync.SendTo(leader, "lfg_want", { r = role, g = grouped })
    end
    G.sent[leader] = ns.Now()
    sentInGroup[leader] = grouped and { r = role } or nil
    ns.Fire("LFG")
    return true
end

-- The player left their group: leaders asked meanwhile may invite them now.
local function CheckSent()
    if IsInGroup() then
        for leader in pairs(sentInGroup) do
            if InMyGroup(leader) then sentInGroup[leader] = nil end
        end
        return
    end
    for leader, req in pairs(sentInGroup) do
        sentInGroup[leader] = nil
        local p, guild = Find(leader)
        if p and p.m == "L" then
            if guild then ns.AllyGroups.Want(p.a, req.r) else ns.Sync.SendTo(leader, "lfg_want", { r = req.r }) end
        end
    end
end
ns.On("GROUP_ROSTER_UPDATE", function() C_Timer.After(0.5, CheckSent) end)

-- A battleground group of more than five: turn a full party into a raid.
function G.MakeRoom()
    local p = G.Mine()
    if not p or p.m ~= "L" or G.Size(p) <= 5 then return end
    if IsInGroup() and not IsInRaid() and UnitIsGroupLeader("player") and GroupSize() >= 5 then
        local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
        if convert then pcall(convert) end
    end
end

-- to: the name of a player of an ally.
local function Invite(name, to)
    G.MakeRoom()
    local m = ns.Roster.Get(name)
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not invite or not pcall(invite, m and m.fullName or to or name) then
        return false, Tr["Игра отклонила приглашение."]
    end
    return true
end

-- "Позвать": invite a player who looks for a group.
function G.Call(name)
    local p, guild = Find(name)
    if not p then return false, Tr["Объявление уже снято."] end
    if IsInGroup() and not UnitIsGroupLeader("player") then return false, Tr["Приглашать может лидер группы."] end
    local ok, err = Invite(name, guild and p.a)
    if not ok then return false, err end
    local mine = G.Mine()
    local where = mine and mine.d or ""
    if guild then ns.AllyGroups.Call(p.a, where) else ns.Sync.SendTo(name, "lfg_call", { d = where }) end
    return true
end

-- Returns ok, err, waiting: waiting — the player is in another group and was
-- asked to leave it; the request stays until they can be invited.
function G.Accept(name)
    local req = G.requests[name]
    if req and req.g then
        local mine = G.Mine()
        local where = mine and mine.d or ""
        if req.guild then
            if not ns.AllyGroups.Call(req.to, where, true) then return false, NOT_NOW end
        else
            ns.Sync.SendTo(name, "lfg_call", { d = where, g = true })
        end
        return true, nil, true
    end
    local ok, err = Invite(name, req and req.to)
    if ok then
        G.requests[name] = nil
        ns.Fire("LFG")
    end
    return ok, err
end

function G.Decline(name)
    local req = G.requests[name]
    G.requests[name] = nil
    if req and req.guild then ns.AllyGroups.Decline(req.to)
    elseif req and not req.whisper then ns.Sync.SendTo(name, "lfg_no", {}) end
    ns.Fire("LFG")
    return true
end

-- Requests, oldest first: { { name, r, at, whisper }, ... }
function G.RequestList()
    local list = {}
    for name, req in pairs(G.requests) do
        local here = ns.Roster.IsOnline(name) or req.guild and ns.Now() - req.at < G.GUEST_WAITS
        if here and not InMyGroup(name) then
            list[#list + 1] = { name = name, r = req.r, at = req.at, whisper = req.whisper, g = req.g,
                guild = req.guild, m = req.m, score = req.score }
        end
    end
    table.sort(list, function(a, b) return a.at < b.at end)
    return list
end

-- guest: of an ally, { guild, to, m, score }.
local function AddRequest(name, role, whisper, grouped, guest)
    local p = G.Mine()
    if not p or p.m ~= "L" then return false end
    if InMyGroup(name) then return false end
    local old = G.requests[name]
    local fresh = old == nil
    G.requests[name] = { r = role, at = ns.Now(), whisper = whisper, g = grouped or nil }
    for k, v in pairs(guest or {}) do G.requests[name][k] = v end
    if old and old.g and not grouped then
        ns.Print((Tr["%s теперь без группы — можно пригласить: /gcrown > «Группы»."]):format(name))
        PlaySound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960)
    end
    if fresh then
        local m = guest and guest.m or ns.Roster.Get(name)
        ns.Print((Tr["%s%s хочет в группу%s%s. Пригласить: /gcrown > «Группы»."]):format(name,
            (m and (" (" .. m.level .. ")") or "") .. (guest and " «" .. guest.guild .. "»" or ""), role and (" — " .. G.ROLE_LOWER[role]) or "",
            grouped and Tr[" (сейчас в другой группе)"] or ""))
        PlaySound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960)
    end
    ns.Fire("LFG")
    ns.Fire("LFG_REQUEST", name)
    return true
end

G.AddRequest = AddRequest

ns.Sync.OnDirect("lfg_want", function(sender, payload)
    local role = type(payload) == "table" and payload.r
    if role ~= "T" and role ~= "H" and role ~= "D" then role = nil end
    AddRequest(sender, role, false, type(payload) == "table" and payload.g == true)
end)

function G.Refused(sender)
    if G.sent[sender] then
        G.sent[sender] = nil
        sentInGroup[sender] = nil
        ns.Print((Tr["%s не берёт вас в группу в этот раз."]):format(sender))
        ns.Fire("LFG")
    end
end
ns.Sync.OnDirect("lfg_no", G.Refused)

function G.Called(sender, payload)
    local d = type(payload) == "table" and G.BY_KEY[payload.d or ""]
    local where = d and (": " .. d.name) or ""
    if type(payload) == "table" and payload.g and IsInGroup() then
        ns.Print((Tr["%s готов взять вас в группу%s. Выйдите из своей группы — лидер узнает и пригласит."]):format(sender, where))
        PlaySound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960)
        return
    end
    ns.Print((Tr["%s зовёт вас в группу%s — примите приглашение."]):format(sender, where))
end
ns.Sync.OnDirect("lfg_call", G.Called)

-- Guild chat line for players without the addon. To "gathering" they answer "+"
-- in a whisper; who looks for a group is whispered or invited.
-- The player's post in words, without the "[Группа]" mark. fits(text): is it short
-- enough? Names as many places as fit.
local function PostText(p, fits)
    local places = G.PlacesOf(p)
    local text
    for max = math.max(1, #places), 1, -1 do
        local where = #places > 0 and G.DungeonText(p, max) or ""
        if p.x ~= "" then where = where ~= "" and (where .. ", " .. p.x) or p.x end
        if p.m == "L" then
            text = (Tr["Собираю: %s. Нужны: %s (%d/%d). Хотите — напишите мне «+» в шёпот."])
                :format(where, G.RolesText(p.r), p.n or 1, G.Size(p))
        else
            text = (Tr["Ищу группу: %s. Мой уровень %d, могу: %s. Зовите или пишите в ЛС."])
                :format(where, p.lv or G.MyLevel(), G.RolesText(p.r))
        end
        if fits(text) then return text end
    end
    return text
end

-- One line for guild chat.
function G.ChatText()
    local p = G.Mine()
    if not p then return nil end
    local mark = Tr["[Группа] "]
    return ns.FitChat(mark .. PostText(p, function(text)
        return ns.FitChat(mark .. text) == mark .. text
    end))
end

-- What the announcement form is filled with for the player's post:
-- { text, cat, aud, noGroup }, or nil without a post.
function G.AnnounceDraft()
    local p = G.Mine()
    if not p then return nil end
    local text = PostText(p, function(t)
        return select(2, t:gsub("[^\128-\191]", "")) <= ns.Announce.MAX
    end)
    local places = G.PlacesOf(p)
    local kind = places[1] and places[1].kind
    local aud = { k = "all" }
    -- Gathering: from the lowest level that suits any of the places, and nobody who
    -- has a group already. Looking for a group: leaders of any level, also grouped.
    if p.m == "L" then
        for _, d in ipairs(places) do
            local lo = G.PlaceLevels(d, p.lv)
            aud.lo = math.min(aud.lo or lo, lo)
        end
    end
    return { text = text, cat = kind == "raid" and "raid" or kind == "bg" and "pvp" or "group",
        aud = aud, noGroup = p.m == "L" }
end

function G.AnnounceToGuild()
    local text = G.ChatText()
    if not text then return false, Tr["Сначала разместите объявление."] end
    if not ns.TrySendChat(text, "GUILD") then return false, Tr["Игра не дала написать в чат гильдии."] end
    return true
end

ns.On("CHAT_MSG_WHISPER", function(text, sender, _, _, _, _, _, _, _, _, lineID, guid)
    if (issecretvalue and issecretvalue(text)) or type(text) ~= "string" or not text:match("^%s*%+%s*$") then return end
    local p = G.Mine()
    if not p or p.m ~= "L" then return end
    if ns.Whisper.Check(text, sender, lineID, guid) then return end -- the auto-whisper took it
    local name = ns.Whisper.Resolve(sender, guid)
    if name and not ns.IsMe(name) then AddRequest(name, nil, true) end
end)

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == G.COLL then ns.Fire("LFG") end
end)
ns.Listen("ROSTER", function() ns.Fire("LFG") end)
