-- GuildCrown: when each member came online and went offline, the last few times.
--
-- Playtime notices the comings and goings ("MEMBER_SEEN"); one copy writes them
-- down for the guild: the first by name of those online, the member in question
-- left out (their own copy is gone by the time of the logout).
--
-- Sync collection "visits", id = name: { v = { { i = login, o = logout }, ... } },
-- newest first. 0: nobody was watching then; no "o": still in the game.

local _, ns = ...
local Tr = ns.Tr

local V = {}
ns.Visits = V

V.COLL = "visits"
V.KEEP = 4
local MIN_VERSION = "1.40.0" -- older copies do not write visits
local SAME = 180             -- the same login or logout noticed twice
local GAP = 5 * 60           -- nobody watched this long: comings and goings were missed

local function Time(v)
    return type(v) == "number" and v >= 0
end

ns.Sync.Register(V.COLL, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        if data == nil then return true end
        if type(data) ~= "table" or type(data.v) ~= "table" or #data.v < 1 or #data.v > V.KEEP then return false end
        for _, visit in ipairs(data.v) do
            if type(visit) ~= "table" or not Time(visit.i) or not (visit.o == nil or Time(visit.o)) then return false end
        end
        return true
    end,
})

---------------------------------------------------------------------------
-- Writing
---------------------------------------------------------------------------

-- Other copies online that write visits, `except` left out.
local function Writers(except)
    local list, need = {}, ns.Sync.VersionNumber(MIN_VERSION)
    for name, p in pairs(ns.Sync.peers) do
        if name ~= except and ns.Roster.IsOnline(name) and ns.Sync.VersionNumber(p.ver) >= need then
            list[#list + 1] = name
        end
    end
    return list
end

function V.IsWriter(about)
    local me = ns.PlayerName()
    if not me or me == about then return false end
    for _, name in ipairs(Writers(about)) do
        if name < me then return false end
    end
    return true
end

local function Copy(name)
    local d, list = ns.Sync.Get(V.COLL, name), {}
    for i, visit in ipairs(d and d.v or {}) do list[i] = { i = visit.i, o = visit.o } end
    return list
end

local function Put(name, list)
    while #list > V.KEEP do table.remove(list) end
    ns.Sync.Put(V.COLL, name, { v = list })
end

local function Came(name, at)
    local list = Copy(name)
    local top = list[1]
    if top and not top.o then
        if at - top.i < SAME then return end
        if top.i == 0 then table.remove(list, 1) else top.o = 0 end -- the logout was missed
    end
    table.insert(list, 1, { i = at })
    Put(name, list)
end

local function Left(name, at)
    local list = Copy(name)
    local top = list[1]
    if top and not top.o then
        top.o = at
    elseif top and at - top.o < SAME then
        return
    else
        table.insert(list, 1, { i = 0, o = at })
    end
    Put(name, list)
end

ns.Listen("MEMBER_SEEN", function(m, on)
    if not V.IsWriter(m.name) then return end
    if on then Came(m.name, ns.Now()) else Left(m.name, ns.Now()) end
end)

-- Own login: nobody else may have been there to see it.
local loginAt
ns.On("PLAYER_ENTERING_WORLD", function(isLogin)
    if isLogin == true then loginAt = ns.Now() end
end)

-- The last time this computer was watching, by guild.
local function Watched(at)
    local key = ns.GuildKey()
    if not key then return nil end
    if type(GuildCrownSync) ~= "table" then GuildCrownSync = {} end
    if type(GuildCrownSync.watched) ~= "table" then GuildCrownSync.watched = {} end
    local old = GuildCrownSync.watched[key]
    if at then GuildCrownSync.watched[key] = at end
    return old
end

-- Once after login, when the others have sent what they know.
function V.Start()
    local me, now = ns.PlayerName(), ns.Now()
    if not me or not ns.Roster.IsMember(me) then return end
    if loginAt then Came(me, loginAt) end
    local last = Watched(now)
    -- Alone after a break: who is online now may have come and gone meanwhile.
    if #Writers() == 0 and (not last or now - last > GAP) then
        for _, m in ipairs(ns.Roster.list) do
            local d = m.online and m.name ~= me and ns.Sync.Get(V.COLL, m.name)
            local top = d and d.v[1]
            if top and not top.o and now - top.i > GAP then
                local list = Copy(m.name)
                list[1].o = 0
                table.insert(list, 1, { i = 0 })
                Put(m.name, list)
            end
        end
    end
    V.started = true
end

local waiting = false
ns.Listen("ROSTER", function()
    if waiting or not ns.Roster.loaded then return end
    waiting = true
    C_Timer.After(50, V.Start)
end)
C_Timer.NewTicker(60, function() if V.started and ns.Roster.loaded then Watched(ns.Now()) end end)

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

local function List(m)
    local d = ns.Sync.Get(V.COLL, m.name)
    return d and d.v or {}
end

-- When an online member came, or nil when nobody saw it.
function V.Login(m)
    local top = m.online and List(m)[1]
    return top and not top.o and top.i > 0 and top.i or nil
end

-- When an offline member left, or nil. The game's own "last online" (in whole
-- hours) tells whether they have been here since, unseen.
function V.Logout(m)
    local top = not m.online and List(m)[1]
    if not top or not top.o or top.o == 0 then return nil end
    local away = (m.lastOnlineDays or 0) * 86400
    local slack = away >= 30 * 86400 and 3 * 86400 or 2 * 3600
    if ns.Now() - top.o > away + slack then return nil end
    return top.o
end

local function SameDay(a, b)
    return date("%d.%m.%Y", a) == date("%d.%m.%Y", b)
end

-- "19:20" today, "21.12" before.
local function Short(t)
    return SameDay(t, ns.Now()) and date("%H:%M", t) or date("%d.%m", t)
end

-- "19:20" today, "21.12 19:20" before.
local function Full(t)
    return SameDay(t, ns.Now()) and date("%H:%M", t) or date("%d.%m %H:%M", t)
end

function V.Text(m)
    local login, logout = V.Login(m), V.Logout(m)
    if login then return Tr["|cff59eb4dс "] .. Short(login) .. "|r" end
    if logout then return Tr["до "] .. Short(logout) end
    return "|cff6a6255—|r"
end

-- For sorting: who is online first, then the latest.
function V.SortValue(m)
    if m.online then return 1e12 + (V.Login(m) or 0) end
    return V.Logout(m) or (ns.Now() - (m.lastOnlineDays or 0) * 86400)
end

-- The last visits in lines, for the card and the tooltip.
function V.Describe(m)
    local list, lines, first = List(m), {}, 1
    local login, logout = V.Login(m), V.Logout(m)
    if login then
        lines[1] = (Tr["Вошёл: %s, в игре %s"]):format(Full(login), ns.Playtime.FormatLong(math.max(0, ns.Now() - login)))
        first = 2
    elseif logout then
        local from = list[1].i
        lines[1] = Tr["Вышел: "] .. Full(logout) .. (from > 0 and (Tr[", был с "] .. Full(from)) or "")
        first = 2
    elseif m.online then
        lines[1] = Tr["Вошёл: неизвестно, никто с аддоном этого не видел"]
        if list[1] and not list[1].o then first = 2 end
    else
        lines[1] = Tr["Вышел: точное время не записано"]
    end
    for i = first, #list do
        local visit = list[i]
        local from, to = visit.i, visit.o or 0
        if from > 0 or to > 0 then
            local out = to > 0 and (from > 0 and SameDay(from, to) and date("%H:%M", to) or Full(to)) or "?"
            lines[#lines + 1] = Tr["|cffa39780Раньше: "] .. (from > 0 and Full(from) or "?") .. " — " .. out .. "|r"
        end
    end
    return table.concat(lines, "\n")
end
