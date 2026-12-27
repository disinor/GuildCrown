-- GuildCrown statics: fixed raid groups of 10, 20 or 40 players.
--
-- A static is a record of the "statics" sync collection:
--   name, size (10/20/40), raid, schedule, note,
--   owner   — who created it (kept for good),
--   leader  — who runs it,
--   slots   — [1..size] = { n = name, r = role }; slot i is in group ceil(i / 5)
--   bench   — list of { n, r }, the reserve
--   need    — optional { T = tanks, H = healers } the static wants (for vacancies)
--   call    — optional { k = start time, w = "when", by = who }: an open roll call
-- Roles: "T" tank, "H" healer, "D" damage.
--
-- Roll-call answers are records of the "rsvp" collection, id "<static>|<name>":
--   { k = call key, r = "Y" (will come) | "L" (late) | "N" (can't) }
-- written by the player themself, by someone who may edit the static, or by
-- the auto-whisper sender (the "announce" right) for players without the addon.
--
--   lo, gs  — optional: lowest level and gear score to apply (see "Applications")
--
-- Applications to join are records of the "stapp" collection, id "<static>|<name>":
--   { r = role, m = comment, at = time }  written by the player, deleted by the
--   player (taken back) or by an editor of the static (accepted);
--   { ..., st = "N" }  written by an editor: declined, the player may apply again.
--
-- Rights:
--   create         — statics_manage
--   edit           — statics_any, the owner (with statics_manage), or the leader
--   change leader / delete — statics_any or the owner (with statics_manage)

local _, ns = ...
local Tr = ns.Tr

local St = {}
ns.Statics = St

St.COLL = "statics"
St.SIZES = { 10, 20, 40 }
St.BENCH_MAX = 10
St.ROLES = { "T", "H", "D" }
St.ROLE_NAMES = { T = Tr["Танк"], H = Tr["Лекарь"], D = Tr["Боец"] }
-- WoW Forever raids first (open now), then the original ones (to come back).
St.RAIDS = {
    Tr["Курганные глубины"], Tr["Вершина Хиджала"], Tr["Логово Ониксии"],
    Tr["Огненные Недра"], Tr["Логово Крыла Тьмы"], Tr["Зул'Гуруб"],
    Tr["Руины Ан'Киража"], Tr["Храм Ан'Киража"], Tr["Наксрамас"],
}

local LIMITS = { name = 40, raid = 40, schedule = 60, note = 200 }

---------------------------------------------------------------------------
-- Validation and rights
---------------------------------------------------------------------------

local function ValidSize(n)
    return n == 10 or n == 20 or n == 40
end

local function ValidName(n)
    return type(n) == "string" and n ~= "" and #n <= 64
end

local function ValidEntry(e)
    return type(e) == "table" and ValidName(e.n) and (e.r == "T" or e.r == "H" or e.r == "D")
end

-- Shape check for data that came over the network.
function St.Valid(d)
    if type(d) ~= "table" or not ValidSize(d.size) then return false end
    for key, limit in pairs(LIMITS) do
        local v = d[key]
        if v ~= nil and (type(v) ~= "string" or #v > limit * 2) then return false end
    end
    if type(d.name) ~= "string" or d.name == "" then return false end
    if not ValidName(d.owner) or (d.leader ~= nil and not ValidName(d.leader)) then return false end
    if type(d.slots) ~= "table" or type(d.bench) ~= "table" or #d.bench > St.BENCH_MAX then return false end
    local seen = {}
    for k, e in pairs(d.slots) do
        if type(k) ~= "number" or k < 1 or k > d.size or k % 1 ~= 0 or not ValidEntry(e) then return false end
        if seen[e.n] then return false end
        seen[e.n] = true
    end
    for _, e in ipairs(d.bench) do
        if not ValidEntry(e) or seen[e.n] then return false end
        seen[e.n] = true
    end
    if d.need ~= nil then
        if type(d.need) ~= "table" then return false end
        for _, r in ipairs({ "T", "H" }) do
            local n = d.need[r]
            if n ~= nil and (type(n) ~= "number" or n < 0 or n > d.size) then return false end
        end
    end
    for key, most in pairs({ lo = 100, gs = 99999 }) do
        local n = d[key]
        if n ~= nil and (type(n) ~= "number" or n % 1 ~= 0 or n < 1 or n > most) then return false end
    end
    if d.call ~= nil and (type(d.call) ~= "table" or type(d.call.k) ~= "number"
        or type(d.call.w) ~= "string" or #d.call.w > 120
        or (d.call.by ~= nil and not ValidName(d.call.by))) then
        return false
    end
    return true
end

local function Can(name, key)
    return ns.Perms.Can(name, key)
end

-- May `name` edit the composition of static `d`?
local function IsEditor(name, d)
    return Can(name, "statics_any") or (Can(name, "statics_manage") and d.owner == name)
        or (d.leader ~= nil and d.leader == name)
end

-- May `author` write `data` over `old` (a sync record or nil)? data nil = delete.
local function CanWrite(author, data, old)
    if not ns.Roster.IsMember(author) then return false end
    local any = Can(author, "statics_any")
    local manage = Can(author, "statics_manage")
    local od = old and not old.x and old.d or nil
    if data == nil then
        if not od then return any or manage end
        return any or (manage and od.owner == author)
    end
    if not St.Valid(data) then return false end
    if not od then
        -- New static (or one that was deleted here).
        return (any or manage) and (data.owner == author or any)
    end
    if data.owner ~= od.owner and not any then return false end
    if any or (manage and od.owner == author) then return true end
    -- The leader edits the roster, not who leads it.
    return od.leader == author and data.leader == od.leader
end

ns.Sync.Register(St.COLL, { canWrite = CanWrite, retry = true })

St.RSVP = "rsvp"
local ANSWERS = { Y = true, L = true, N = true }

-- Answers spread through anyone (openRelay): the author check still applies.
ns.Sync.Register(St.RSVP, {
    retry = true,
    openRelay = true,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        local sid, name = id:match("^(.+)|([^|]+)$")
        if not sid then return false end
        if data ~= nil and (type(data.k) ~= "number" or not ANSWERS[data.r]) then return false end
        if author == name or Can(author, "announce") then return true end
        local d = ns.Sync.Get(St.COLL, sid)
        return d ~= nil and IsEditor(author, d)
    end,
})

function St.CanCreate()
    return ns.Perms.ICan("statics_manage") or ns.Perms.ICan("statics_any")
end

function St.CanEdit(d)
    return d ~= nil and IsEditor(ns.PlayerName(), d)
end

function St.CanManage(d)
    if not d then return false end
    local me = ns.PlayerName()
    return ns.Perms.ICan("statics_any") or (ns.Perms.ICan("statics_manage") and d.owner == me)
end

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function St.Get(id)
    return ns.Sync.Get(St.COLL, id)
end

-- Sorted list of { id = , d = } — the player's statics first, then by name.
function St.List()
    local me = ns.PlayerName()
    local list = {}
    for id, d in ns.Sync.Each(St.COLL) do
        list[#list + 1] = { id = id, d = d, mine = St.Find(d, me) ~= nil or d.leader == me }
    end
    table.sort(list, function(a, b)
        if a.mine ~= b.mine then return a.mine end
        return a.d.name:lower() < b.d.name:lower()
    end)
    return list
end

-- Where `name` is in the static: "slot", index  |  "bench", index  |  nil
function St.Find(d, name)
    if not d or not name then return nil end
    for i, e in pairs(d.slots) do
        if e.n == name then return "slot", i end
    end
    for i, e in ipairs(d.bench) do
        if e.n == name then return "bench", i end
    end
end

function St.Filled(d)
    local n = 0
    for _ in pairs(d.slots) do n = n + 1 end
    return n
end

function St.RoleCounts(d)
    local c = { T = 0, H = 0, D = 0 }
    for _, e in pairs(d.slots) do c[e.r] = c[e.r] + 1 end
    return c
end

-- Online members of the static (slots and bench) other than the player.
function St.OnlineMembers(d)
    local list = {}
    local function Add(e)
        if not ns.IsMe(e.n) and ns.Roster.IsOnline(e.n) then list[#list + 1] = e.n end
    end
    for i = 1, d.size do if d.slots[i] then Add(d.slots[i]) end end
    for _, e in ipairs(d.bench) do Add(e) end
    return list
end

-- Default role by class: most players of these classes heal in a raid.
local HEALERS = { PRIEST = true }
function St.DefaultRole(name)
    local m = ns.Roster.Get(name)
    if m and HEALERS[m.classFile] then return "H" end
    return "D"
end

---------------------------------------------------------------------------
-- Writing. Each change copies the static, edits the copy and saves it.
---------------------------------------------------------------------------

local function Copy(d)
    local c = {}
    for k, v in pairs(d) do c[k] = v end
    c.slots, c.bench = {}, {}
    if d.need then c.need = { T = d.need.T, H = d.need.H } end
    if d.call then c.call = { k = d.call.k, w = d.call.w, by = d.call.by } end
    for i, e in pairs(d.slots) do c.slots[i] = { n = e.n, r = e.r } end
    for i, e in ipairs(d.bench) do c.bench[i] = { n = e.n, r = e.r } end
    return c
end

local function Trim(text, limit)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[\r\n|]", " ")
    -- Cut by characters, not bytes, so a Cyrillic letter is never split.
    local count, cut = 0, #text
    for pos in text:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > limit then
            cut = pos - 1
            break
        end
    end
    return text:sub(1, cut)
end

local function Save(id, d)
    return ns.Sync.Put(St.COLL, id, d)
end

-- The group we are in now as the roster of a static: everybody in the group of five he is in, who does
-- not fit there goes to a free place, then to the reserve. Only guild members: a static is the guild's.
-- size: nil = the smallest that takes them. Returns nil without a group, else
-- { size, slots, bench, count = taken, strangers = { names }, left = { names without a place } }.
function St.FromGroup(size)
    if not IsInGroup() then return nil end
    local out = { slots = {}, bench = {}, count = 0, strangers = {}, left = {} }
    local ours, last = {}, 0
    for _, m in ipairs(ns.Comp.Members()) do
        local member = ns.Roster.Get(m.name)
        if member then
            local role = m.role
            -- the class alone says little: the role known in the guild is better
            if m.roleFrom == Tr["класс"] then role = ns.Roles.Get(member) or role end
            ours[#ours + 1] = { n = member.name, r = role, g = m.group }
            last = math.max(last, m.group)
        else
            out.strangers[#out.strangers + 1] = m.name
        end
    end
    if not size then
        for _, n in ipairs(St.SIZES) do
            size = n
            if #ours <= n and last * 5 <= n then break end
        end
    end
    out.size = size
    local rest = {}
    local function Put(e, from, to)
        for i = from, to do
            if not out.slots[i] then
                out.slots[i] = { n = e.n, r = e.r }
                out.count = out.count + 1
                return true
            end
        end
    end
    for _, e in ipairs(ours) do
        if e.g * 5 > size or not Put(e, e.g * 5 - 4, e.g * 5) then rest[#rest + 1] = e end
    end
    for _, e in ipairs(rest) do
        if not Put(e, 1, size) then
            if #out.bench < St.BENCH_MAX then
                out.bench[#out.bench + 1] = { n = e.n, r = e.r }
                out.count = out.count + 1
            else
                out.left[#out.left + 1] = e.n
            end
        end
    end
    return out
end

-- The raid we are in, as a name for the static; nil outside.
function St.RaidHere()
    local _, kind, _, _, _, _, _, map = GetInstanceInfo()
    local raid = kind == "raid" and ns.Data.Raids[map]
    return raid and ns.Data.PlaceName(raid[1]) or nil
end

-- fields: name, size, raid, schedule, note, leader; slots, bench - see FromGroup. Returns ok, err, id.
function St.Create(fields)
    if not St.CanCreate() then return false, Tr["Недостаточно прав для создания статиков."] end
    local d = {
        name = Trim(fields.name, LIMITS.name),
        size = fields.size,
        raid = Trim(fields.raid, LIMITS.raid),
        schedule = Trim(fields.schedule, LIMITS.schedule),
        note = Trim(fields.note, LIMITS.note),
        owner = ns.PlayerName(),
        leader = fields.leader ~= "" and fields.leader or nil,
        need = fields.need,
        lo = fields.lo,
        gs = fields.gs,
        slots = fields.slots or {},
        bench = fields.bench or {},
    }
    if d.name == "" then return false, Tr["Укажите название статика."] end
    if not ValidSize(d.size) then return false, Tr["Размер статика: 10, 20 или 40."] end
    local id = ns.Sync.NewId()
    local ok, err = Save(id, d)
    return ok, err, id
end

-- Changes the settings. A smaller size moves the players of cut slots to the
-- bench; fails if the bench cannot take them.
function St.Update(id, fields)
    local old = St.Get(id)
    if not old then return false, Tr["Статик не найден."] end
    local d = Copy(old)
    d.name = Trim(fields.name, LIMITS.name)
    d.raid = Trim(fields.raid, LIMITS.raid)
    d.schedule = Trim(fields.schedule, LIMITS.schedule)
    d.note = Trim(fields.note, LIMITS.note)
    d.leader = fields.leader ~= "" and fields.leader or nil
    d.need = fields.need
    d.lo, d.gs = fields.lo, fields.gs
    if d.name == "" then return false, Tr["Укажите название статика."] end
    if not ValidSize(fields.size) then return false, Tr["Размер статика: 10, 20 или 40."] end
    if fields.size < d.size then
        for i = fields.size + 1, d.size do
            if d.slots[i] then
                if #d.bench >= St.BENCH_MAX then
                    return false, (Tr["Не хватает места в запасе для игроков из групп %d-%d."]):format(
                        fields.size / 5 + 1, d.size / 5)
                end
                d.bench[#d.bench + 1] = d.slots[i]
                d.slots[i] = nil
            end
        end
    end
    d.size = fields.size
    return Save(id, d)
end

function St.Delete(id)
    return ns.Sync.Delete(St.COLL, id)
end

local function Take(d, name)
    local where, i = St.Find(d, name)
    if where == "slot" then
        local e = d.slots[i]
        d.slots[i] = nil
        return e
    elseif where == "bench" then
        return table.remove(d.bench, i)
    end
end

-- Puts a guild member into slot `i` ("bench" for the reserve). A player who is
-- already in the static moves; whoever held the slot swaps places with them.
function St.Place(id, name, target)
    local old = St.Get(id)
    if not old then return false, Tr["Статик не найден."] end
    local d = Copy(old)
    local fromWhere, fromIndex = St.Find(d, name)
    local entry = Take(d, name) or { n = name, r = St.DefaultRole(name) }
    if target == "bench" then
        if #d.bench >= St.BENCH_MAX then return false, Tr["Запас заполнен: не больше 10 игроков."] end
        d.bench[#d.bench + 1] = entry
    else
        local held = d.slots[target]
        d.slots[target] = entry
        if held then
            if fromWhere == "slot" then
                d.slots[fromIndex] = held
            elseif fromWhere == "bench" then
                table.insert(d.bench, math.min(fromIndex, #d.bench + 1), held)
            elseif #d.bench < St.BENCH_MAX then
                d.bench[#d.bench + 1] = held
            else
                return false, Tr["Запас заполнен: некуда убрать игрока из этой ячейки."]
            end
        end
    end
    return Save(id, d)
end

-- Moves whoever is in slot `from` to slot `to` (swapping if `to` is taken).
function St.Move(id, from, to)
    local d = St.Get(id)
    local e = d and d.slots[from]
    if not e then return false, Tr["Ячейка пуста."] end
    return St.Place(id, e.n, to)
end

function St.Remove(id, name)
    local old = St.Get(id)
    if not old then return false, Tr["Статик не найден."] end
    local d = Copy(old)
    if not Take(d, name) then return false, Tr["Игрока нет в статике."] end
    return Save(id, d)
end

function St.SetRole(id, name, role)
    local old = St.Get(id)
    if not old then return false, Tr["Статик не найден."] end
    local d = Copy(old)
    local where, i = St.Find(d, name)
    if where == "slot" then d.slots[i].r = role
    elseif where == "bench" then d.bench[i].r = role
    else return false, Tr["Игрока нет в статике."] end
    return Save(id, d)
end

---------------------------------------------------------------------------
-- Raid invites: invites the online members; turns the party into a raid as
-- soon as someone joins, so more than four can come.
---------------------------------------------------------------------------

local pendingRaid = false

function St.InviteOnline(id)
    local d = St.Get(id)
    if not d then return false, Tr["Статик не найден."] end
    local names = St.OnlineMembers(d)
    if #names == 0 then return false, Tr["Никого из статика нет в сети."] end
    if IsInGroup() and not UnitIsGroupLeader("player") then
        return false, Tr["Приглашать может только лидер группы."]
    end
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    local sent = 0
    for _, name in ipairs(names) do
        if not UnitInParty(name) and not UnitInRaid(name) then
            if pcall(invite, name) then sent = sent + 1 end
        end
    end
    pendingRaid = sent > 4 or #names > 4
    if pendingRaid and IsInGroup() and not IsInRaid() then
        local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
        if convert then pcall(convert) end
    end
    return true, sent
end

ns.On("GROUP_ROSTER_UPDATE", function()
    if not pendingRaid or IsInRaid() then
        if IsInRaid() then pendingRaid = false end
        return
    end
    if IsInGroup() and UnitIsGroupLeader("player") then
        local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
        if convert then pcall(convert) end
    end
end)

---------------------------------------------------------------------------
-- Tell the player when they are added to a static or removed from one.
---------------------------------------------------------------------------

local known -- [id] = true for statics the player is in (nil until first scan)

local function ScanMine()
    local me = ns.PlayerName()
    local now = {}
    for id, d in ns.Sync.Each(St.COLL) do
        if St.Find(d, me) then now[id] = d.name end
    end
    if known then
        for id, name in pairs(now) do
            if not known[id] then ns.Print((Tr["вас добавили в статик «%s»."]):format(name)) end
        end
        for id, name in pairs(known) do
            if not now[id] then ns.Print((Tr["вас больше нет в статике «%s»."]):format(name)) end
        end
    end
    known = now
end

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == St.COLL and ns.Roster.loaded then ScanMine() end
end)
ns.Listen("ROSTER", function()
    if not known and ns.Roster.loaded then ScanMine() end
end)

---------------------------------------------------------------------------
-- Roll call: "Буду / Опоздаю / Не смогу"
---------------------------------------------------------------------------

St.CALL_DAYS = 7 -- an unanswered call is forgotten after a week
St.ANSWER_NAMES = { Y = Tr["Буду"], L = Tr["Опоздаю"], N = Tr["Не смогу"] }

function St.ActiveCall(d)
    local c = d and d.call
    if c and ns.Now() - c.k < St.CALL_DAYS * 86400 then return c end
end

function St.StartCall(id, when)
    local old = St.Get(id)
    if not old then return false, Tr["Статик не найден."] end
    local d = Copy(old)
    d.call = { k = ns.Now(), w = Trim(when, 60), by = ns.PlayerName() }
    return Save(id, d)
end

function St.EndCall(id)
    local old = St.Get(id)
    if not old then return false, Tr["Статик не найден."] end
    local d = Copy(old)
    d.call = nil
    return Save(id, d)
end

-- The answer of `name` to the open call: "Y" / "L" / "N" or nil.
function St.Answer(id, d, name)
    local c = St.ActiveCall(d)
    if not c then return nil end
    local a = ns.Sync.Get(St.RSVP, id .. "|" .. name)
    if a and a.k == c.k then return a.r end
end

function St.Respond(id, name, answer)
    local d = St.Get(id)
    local c = St.ActiveCall(d)
    if not c then return false, Tr["Сбор не объявлен."] end
    if not St.Find(d, name) then return false, Tr["Игрока нет в статике."] end
    return ns.Sync.Put(St.RSVP, id .. "|" .. name, { k = c.k, r = answer })
end

-- Counts over the slots (not the bench): Y, L, N, none.
function St.CallCounts(id, d)
    local n = { Y = 0, L = 0, N = 0, none = 0 }
    for _, e in pairs(d.slots) do
        local a = St.Answer(id, d, e.n)
        n[a or "none"] = n[a or "none"] + 1
    end
    return n
end

---------------------------------------------------------------------------
-- Vacancies: free slots by role, and a chat line for them.
---------------------------------------------------------------------------

function St.Vacancies(d)
    local c = St.RoleCounts(d)
    local free = d.size - St.Filled(d)
    local need = d.need or {}
    local t = math.max(0, (need.T or 0) - c.T)
    local h = math.max(0, (need.H or 0) - c.H)
    t = math.min(t, free)
    h = math.min(h, free - t)
    return { T = t, H = h, D = free - t - h, total = free }
end

local function Plural(n, one, few, many)
    if ns.LOCALE == "en" then return n == 1 and one or many end
    local m10, m100 = n % 10, n % 100
    if m10 == 1 and m100 ~= 11 then return one end
    if m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14) then return few end
    return many
end

function St.VacancyText(d)
    local v = St.Vacancies(d)
    if v.total == 0 then return nil end
    local parts = {}
    if v.T > 0 then parts[#parts + 1] = v.T .. " " .. Plural(v.T, Tr["танк"], Tr["танка"], Tr["танков"]) end
    if v.H > 0 then parts[#parts + 1] = v.H .. " " .. Plural(v.H, Tr["лекарь"], Tr["лекаря"], Tr["лекарей"]) end
    if v.D > 0 then parts[#parts + 1] = v.D .. " " .. Plural(v.D, Tr["боец"], Tr["бойца"], Tr["бойцов"]) end
    local where = {}
    if d.raid ~= "" then where[#where + 1] = ns.Data.PlaceName(d.raid) end
    if d.schedule ~= "" then where[#where + 1] = d.schedule end
    local text = (Tr["Статик «%s»%s ищет: %s. Пишите %s!"]):format(d.name,
        #where > 0 and (" (" .. table.concat(where, ", ") .. ")") or "",
        table.concat(parts, ", "), d.leader or ns.PlayerName() or Tr["мне"])
    return ns.FitChat(text)
end

---------------------------------------------------------------------------
-- Raid groups: move raid members into the groups they have in the static.
-- One move per GROUP_ROSTER_UPDATE, re-reading the raid each time.
---------------------------------------------------------------------------

local arranging -- { id, steps, deadline }

local function Step()
    if not arranging then return end
    local d = St.Get(arranging.id)
    if not d or not IsInRaid() or InCombatLockdown() or arranging.steps > 60 or ns.Now() > arranging.deadline then
        arranging = nil
        return
    end
    local want = {}
    for i, e in pairs(d.slots) do want[e.n] = math.ceil(i / 5) end
    local members, count = {}, {}
    for g = 1, 8 do count[g] = 0 end
    for i = 1, GetNumGroupMembers() do
        local name, _, group = GetRaidRosterInfo(i)
        if name then
            -- The raid roster has bare first names here: find the guild member.
            local m = ns.Roster.FindUnit("raid" .. i)
            name = m and m.name or ns.ShortName(name)
            members[#members + 1] = { i = i, n = name, g = group, w = want[name] }
            count[group] = count[group] + 1
        end
    end
    for _, m in ipairs(members) do
        if m.w and m.w ~= m.g then
            arranging.steps = arranging.steps + 1
            if count[m.w] < 5 then
                SetRaidSubgroup(m.i, m.w)
                return
            end
            for _, o in ipairs(members) do
                if o.g == m.w and o.w ~= m.w then
                    SwapRaidSubgroup(m.i, o.i)
                    return
                end
            end
        end
    end
    arranging = nil
    ns.Print((Tr["рейд расставлен по группам статика «%s»."]):format(d.name))
end

function St.ArrangeRaid(id)
    if not IsInRaid() then return false, Tr["Вы не в рейде."] end
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
        return false, Tr["Расставлять группы может лидер или помощник рейда."]
    end
    if InCombatLockdown() then return false, Tr["В бою группы менять нельзя."] end
    arranging = { id = id, steps = 0, deadline = ns.Now() + 20 }
    Step()
    return true
end

ns.On("GROUP_ROSTER_UPDATE", function()
    if arranging then C_Timer.After(0.2, Step) end
end)

---------------------------------------------------------------------------
-- Ask the player to answer an open call of their statics.
---------------------------------------------------------------------------

local prompted = {} -- [id .. call key] = true once shown this session

-- Open calls of the player's statics that they have not answered.
function St.UnansweredCalls()
    local me = ns.PlayerName()
    local list = {}
    for id, d in ns.Sync.Each(St.COLL) do
        local c = St.ActiveCall(d)
        if c and St.Find(d, me) and not St.Answer(id, d, me) then
            list[#list + 1] = { id = id, d = d, c = c }
        end
    end
    return list
end

function St.PendingCalls()
    local list = {}
    for _, item in ipairs(St.UnansweredCalls()) do
        if not prompted[item.id .. item.c.k] then list[#list + 1] = item end
    end
    return list
end

function St.MarkPrompted(id, c)
    prompted[id .. c.k] = true
end

---------------------------------------------------------------------------
-- Auto-whisper: members without the addon answer the roll call with a digit.
---------------------------------------------------------------------------

local WHISPER_ANSWERS = { "Y", "L", "N" }

function St.CallKey(id, c)
    return "call|" .. id .. "|" .. c.k
end

ns.Whisper.AddSource("call", {
    Pending = function()
        local list = {}
        for id, d in ns.Sync.Each(St.COLL) do
            local c = St.ActiveCall(d)
            if c then
                local where = {}
                if c.w ~= "" then where[#where + 1] = c.w end
                if d.raid ~= "" then where[#where + 1] = ns.Data.PlaceName(d.raid) end
                local text = (Tr["Сбор статика «%s»%s."]):format(d.name,
                    #where > 0 and (": " .. table.concat(where, ", ")) or "")
                local function Add(e)
                    if not St.Answer(id, d, e.n) then
                        list[#list + 1] = {
                            key = St.CallKey(id, c), to = e.n, by = c.by,
                            label = (Tr["Сбор «%s»"]):format(d.name), text = text,
                            options = { Tr["буду"], Tr["опоздаю"], Tr["не смогу"] },
                        }
                    end
                end
                for i = 1, d.size do if d.slots[i] then Add(d.slots[i]) end end
                for _, e in ipairs(d.bench) do Add(e) end
            end
        end
        return list
    end,
    By = function(key)
        local id, k = key:match("^call|(.+)|(%d+)$")
        local d = id and St.Get(id)
        return d and d.call and d.call.k == tonumber(k) and d.call.by or nil
    end,
    Answer = function(key, name, index)
        local id, k = key:match("^call|(.+)|(%d+)$")
        local d = id and St.Get(id)
        local c = St.ActiveCall(d)
        if not c or c.k ~= tonumber(k) then return false end
        local a = WHISPER_ANSWERS[index]
        if not a or not St.Respond(id, name, a) then return false end
        return true, St.ANSWER_NAMES[a]
    end,
})

---------------------------------------------------------------------------
-- Applications: a player asks to join, the leader or an editor decides
---------------------------------------------------------------------------

St.APPS = "stapp"
St.APP_TEXT = 100
local APP_DAYS = 30

local function AppFresh(at)
    return type(at) == "number" and at > ns.Now() - APP_DAYS * 86400
end

local function AppKey(id)
    if type(id) == "string" then return id:match("^(.+)|([^|]+)$") end
end

ns.Sync.Register(St.APPS, {
    retry = true,
    openRelay = true, -- the leader may come online after the player has left
    canWrite = function(author, data, _, id)
        local sid, name = AppKey(id)
        if not sid or not ns.Roster.IsMember(author) then return false end
        if data ~= nil and (not St.ROLE_NAMES[data.r] or type(data.m) ~= "string" or #data.m > St.APP_TEXT * 2
            or not AppFresh(data.at) or (data.st ~= nil and data.st ~= "N")) then return false end
        if author == name and (data == nil or data.st == nil) then return true end
        if data ~= nil and data.st ~= "N" then return false end
        local d = St.Get(sid)
        return d ~= nil and IsEditor(author, d)
    end,
})

-- Who must have what to apply, as an audience.
function St.Limits(d)
    return { k = "all", lo = d.lo, gs = d.gs }
end

-- The leader and the owner are told about applications; other editors only see them.
function St.IsMine(d)
    local me = ns.PlayerName()
    return d ~= nil and (d.leader == me or d.owner == me)
end

-- The application of `name`: its record and who wrote it (who declined), or nil.
function St.AppOf(id, name)
    local a, rec = ns.Sync.Get(St.APPS, id .. "|" .. name)
    if a and AppFresh(a.at) then return a, rec.a end
end

-- Waiting applications to the static, the first come first: { name, m, r, text, at }.
function St.Apps(id)
    local list = {}
    local d = St.Get(id)
    if not d then return list end
    for key, a in ns.Sync.Each(St.APPS) do
        local sid, name = AppKey(key)
        local m = ns.Roster.Get(name)
        if sid == id and m and not a.st and AppFresh(a.at) and not St.Find(d, name) then
            list[#list + 1] = { name = name, m = m, r = a.r, text = a.m, at = a.at }
        end
    end
    table.sort(list, function(a, b)
        if a.at ~= b.at then return a.at < b.at end
        return a.name < b.name
    end)
    return list
end

-- Applications waiting in the statics the player leads or owns.
function St.WaitingApps()
    local n = 0
    for id, d in ns.Sync.Each(St.COLL) do
        if St.IsMine(d) then n = n + #St.Apps(id) end
    end
    return n
end

function St.Apply(id, role, text)
    local d, me = St.Get(id), ns.PlayerName()
    if not d then return false, Tr["Статик не найден."] end
    if St.Find(d, me) then return false, Tr["Вы уже в этом статике."] end
    local why = ns.Audience.WhyNot(St.Limits(d), me)
    if why then return false, (Tr["Вы не подходите: %s."]):format(why) end
    if not St.ROLE_NAMES[role] then return false, Tr["Выберите роль."] end
    return ns.Sync.Put(St.APPS, id .. "|" .. me, { r = role, m = Trim(text, St.APP_TEXT), at = ns.Now() })
end

function St.Withdraw(id)
    return ns.Sync.Delete(St.APPS, id .. "|" .. ns.PlayerName())
end

-- Puts the player into the first free slot, else into the reserve.
-- Returns ok, err, "slot" or "bench".
function St.AcceptApp(id, name)
    local old, a = St.Get(id), St.AppOf(id, name)
    if not old then return false, Tr["Статик не найден."] end
    if not a or a.st then return false, Tr["Заявки уже нет."] end
    local where = St.Find(old, name)
    if not where then
        local d = Copy(old)
        for i = 1, d.size do
            if not d.slots[i] then
                d.slots[i], where = { n = name, r = a.r }, "slot"
                break
            end
        end
        if not where then
            if #d.bench >= St.BENCH_MAX then return false, Tr["Мест нет ни в составе, ни в запасе."] end
            d.bench[#d.bench + 1], where = { n = name, r = a.r }, "bench"
        end
        local ok, err = Save(id, d)
        if not ok then return false, err end
    end
    ns.Sync.Delete(St.APPS, id .. "|" .. name)
    return true, nil, where
end

function St.DeclineApp(id, name)
    local a = St.AppOf(id, name)
    if not a or a.st then return false, Tr["Заявки уже нет."] end
    return ns.Sync.Put(St.APPS, id .. "|" .. name, { r = a.r, m = a.m, at = ns.Now(), st = "N" })
end

local appsTold = {} -- [key .. time] = true: the leader has been told this session

local function TellApps()
    if not ns.Roster.loaded then return end
    local fresh, text = 0, nil
    for id, d in ns.Sync.Each(St.COLL) do
        if St.IsMine(d) then
            for _, a in ipairs(St.Apps(id)) do
                local key = id .. "|" .. a.name .. a.at
                if not appsTold[key] then
                    appsTold[key] = true
                    fresh = fresh + 1
                    text = (Tr["%s просится в статик «%s» (%s)."]):format(a.name, d.name, St.ROLE_NAMES[a.r])
                end
            end
        end
    end
    if fresh > 0 then
        ns.Print((fresh == 1 and text or (Tr["новых заявок в ваши статики: %d."]):format(fresh))
            .. Tr[" Ответить: страница «Статики», кнопка «Заявки»."])
    end
    -- The player's own applications: declined ones are told once, also after a relog.
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    local seen = GuildCrownDB.appSeen or {}
    GuildCrownDB.appSeen = seen
    for id, d in ns.Sync.Each(St.COLL) do
        local a = St.AppOf(id, ns.PlayerName())
        local key = id .. "|" .. ns.PlayerName()
        if a and a.st and seen[key] ~= a.at and not St.Find(d, ns.PlayerName()) then
            seen[key] = a.at
            ns.Print((Tr["ваша заявка в статик «%s» отклонена."]):format(d.name))
        end
    end
    for key, at in pairs(seen) do if not AppFresh(at) then seen[key] = nil end end
end

local appsSoon, appsCleaned = false, false
local function TellAppsSoon()
    if appsSoon then return end
    appsSoon = true
    C_Timer.After(1, function()
        appsSoon = false
        TellApps()
    end)
end
ns.Listen("SYNC_CHANGED", function(coll)
    if coll == St.APPS or coll == St.COLL then TellAppsSoon() end
end)
ns.Listen("ROSTER", function()
    if appsCleaned or not ns.Roster.loaded then return end
    appsCleaned = true
    ns.Sync.Forget(St.APPS, function(id)
        local a = ns.Sync.Get(St.APPS, id)
        return a ~= nil and not AppFresh(a.at)
    end)
    TellAppsSoon()
end)
