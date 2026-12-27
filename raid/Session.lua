-- GuildCrown raid sessions: one record per raid night in the "rsess" collection.
--
-- Record (id = Sync.NewId()):
--   n      name                       m   mapID (data/Raids.lua) or 0
--   z      raid name as text          s   static id or nil
--   lead   who runs it (owner)        by  who created it        t  created
--   ps, pe planned start / end        note
--   st     "plan" | "live" | "pause" | "done" | "cancel"
--   t0     first start                t1  end
--   pz     pauses: "a-b,c-d" (seconds from t0; an open pause is "a-")
--   p      [name] = "a-b,c-d,e-"      presence in the raid group while online,
--                                     seconds from t0; "e-" = still in the raid
--   bench  { name, ... }              the reserve
--   ex     { name, ... }              absent for a reason the lead accepted
--   k      { { encounterID, seconds from t0, 1 = kill | 0 = wipe, boss name } }
--   ev     event id (core/Events.lua) the players signed up to, or nil
--   pl     the plan as it was at the start and the end: [name] = "S" (in the
--          static) | "Y" | "L" | "N" (answers to the event or the static call)
--
-- Only the lead writes the record (the guild master may too, and can hand it
-- over). The lead's client tracks the raid group, so presence is kept by one
-- copy and reaches the others through sync. Who was at a boss is worked out
-- from presence at the kill time, so it is not stored twice.

local _, ns = ...
local Tr = ns.Tr

local R = {}
ns.Raids = R

R.COLL = "rsess"
R.STATUS = {
    plan = Tr["Запланирован"], live = Tr["Идёт"], pause = Tr["На паузе"], done = Tr["Завершён"], cancel = Tr["Отменён"],
}
local TICK = 5          -- seconds between roster checks while a raid is live
local SAVE_GAP = 15     -- at most one write per this many seconds, unless something ends
local BEAT_GAP = 300    -- a reload shorter than this keeps presence going

---------------------------------------------------------------------------
-- Validation and rights
---------------------------------------------------------------------------

local function Str(v, max, empty)
    return type(v) == "string" and (empty or v ~= "") and #v <= max * 2
end

local function Spans(v)
    return v == nil or v == "" or (type(v) == "string" and #v <= 4000 and v:match("^[%d%-,]*$") ~= nil)
end

local PLAN_CODES = { S = true, Y = true, L = true, N = true }

function R.Valid(d)
    if type(d) ~= "table" or not Str(d.n, 50) or not R.STATUS[d.st] then return false end
    if type(d.m) ~= "number" or not Str(d.z, 50, true) then return false end
    if d.s ~= nil and type(d.s) ~= "string" then return false end
    if type(d.lead) ~= "string" or type(d.by) ~= "string" or type(d.t) ~= "number" then return false end
    if type(d.ps) ~= "number" or type(d.pe) ~= "number" or d.pe < d.ps then return false end
    if d.note ~= nil and not Str(d.note, 200, true) then return false end
    if d.t0 ~= nil and type(d.t0) ~= "number" then return false end
    if d.t1 ~= nil and type(d.t1) ~= "number" then return false end
    if not Spans(d.pz) then return false end
    if type(d.p) ~= "table" or type(d.bench) ~= "table" or type(d.k) ~= "table" then return false end
    local n = 0
    for name, spans in pairs(d.p) do
        n = n + 1
        if type(name) ~= "string" or not Spans(spans) or n > 80 then return false end
    end
    if #d.bench > 40 or #d.k > 60 then return false end
    for _, name in ipairs(d.bench) do if type(name) ~= "string" then return false end end
    if d.ex ~= nil then
        if type(d.ex) ~= "table" or #d.ex > 40 then return false end
        for _, name in ipairs(d.ex) do if type(name) ~= "string" then return false end end
    end
    for _, k in ipairs(d.k) do
        if type(k) ~= "table" or type(k[1]) ~= "number" or type(k[2]) ~= "number" then return false end
    end
    if d.pm ~= nil then
        if type(d.pm) ~= "table" or #d.pm > 80 then return false end
        for _, name in ipairs(d.pm) do if type(name) ~= "string" or #name > 60 then return false end end
    end
    if d.ev ~= nil and (type(d.ev) ~= "string" or #d.ev > 64) then return false end
    if d.pl ~= nil then
        if type(d.pl) ~= "table" then return false end
        local m = 0
        for name, code in pairs(d.pl) do
            m = m + 1
            if type(name) ~= "string" or #name > 60 or not PLAN_CODES[code] or m > 80 then return false end
        end
    end
    return true
end

local function IsMaster(name)
    return ns.Roster.RankIndex(name) == 0
end

-- openRelay, urgent: whoever logs in later gets the raid from anyone, not only from
-- its lead (core/Events.lua); the author's own right is still checked.
ns.Sync.Register(R.COLL, {
    retry = true,
    openRelay = true,
    urgent = function(d) return d.st == "plan" and type(d.ps) == "number" and d.ps > ns.Now() end,
    canWrite = function(author, data, old)
        if not ns.Roster.IsMember(author) then return false end
        local od = old and not old.x and old.d or nil
        if data == nil then
            if not od then return ns.Perms.Can(author, "raids") end
            return od.st ~= "live" and od.st ~= "pause" and (od.lead == author or IsMaster(author))
        end
        if not R.Valid(data) then return false end
        if not od then
            -- This copy may have missed that the raid was handed over or changed by the master.
            return IsMaster(author) or ns.Perms.Can(data.lead, "raids")
                and (data.lead == author or ns.Perms.Can(author, "officer"))
        end
        if data.by ~= od.by or data.t ~= od.t then return false end
        -- The lead (or the guild master) may hand the raid to someone with the right.
        if data.lead ~= od.lead and not ns.Perms.Can(data.lead, "raids") then return false end
        if author == od.lead or IsMaster(author) then return true end
        if data.lead == od.lead then return false end
        -- An officer names another lead; or the new lead writes and this copy missed that.
        return ns.Perms.Can(author, "officer") or data.lead == author
    end,
})

---------------------------------------------------------------------------
-- Spans: "a-b,c-d,e-" (seconds from t0)
---------------------------------------------------------------------------

-- { { a, b }, ... }; b is nil for an open span.
function R.ParseSpans(text)
    local out = {}
    for a, b in (text or ""):gmatch("(%d+)%-(%d*)") do
        out[#out + 1] = { tonumber(a), tonumber(b) }
    end
    return out
end

function R.JoinSpans(list)
    local parts = {}
    for i, s in ipairs(list) do parts[i] = s[1] .. "-" .. (s[2] and tostring(s[2]) or "") end
    return table.concat(parts, ",")
end

-- Union of two span strings (an open span reaches to "now").
function R.MergeSpans(a, b)
    local list = R.ParseSpans(a)
    for _, sp in ipairs(R.ParseSpans(b)) do list[#list + 1] = sp end
    table.sort(list, function(x, y) return x[1] < y[1] end)
    local out = {}
    for _, sp in ipairs(list) do
        local last = out[#out]
        if last and (last[2] == nil or sp[1] <= last[2]) then
            if last[2] ~= nil and (sp[2] == nil or sp[2] > last[2]) then last[2] = sp[2] end
        else
            out[#out + 1] = { sp[1], sp[2] }
        end
    end
    return R.JoinSpans(out)
end

-- The guild member a bare first name stands for ("Иван" -> "Иван Петров"),
-- when exactly one member has it. Nil when unknown or ambiguous.
-- d: a raid; players of allies in its plan are looked through too.
function R.FullName(short, d)
    if type(short) ~= "string" or short:find(" ") then return nil end
    local found
    for _, m in ipairs(ns.Roster.list or {}) do
        if m.name:sub(1, #short + 1) == short .. " " then
            if found then return nil end
            found = m.name
        end
    end
    for name in pairs(d and ns.RaidReport.Plan(d) or {}) do
        if name ~= found and name:sub(1, #short + 1) == short .. " " and not ns.Roster.IsMember(name) then
            if found then return nil end
            found = name
        end
    end
    return found
end

local function IsOpen(text)
    return text ~= nil and text:sub(-1) == "-"
end

local function OpenSpan(text, at)
    if IsOpen(text) then return text end
    return (text and text ~= "" and (text .. ",") or "") .. at .. "-"
end

local function CloseSpan(text, at)
    if not IsOpen(text) then return text end
    local list = R.ParseSpans(text)
    local last = list[#list]
    last[2] = math.max(last[1], at)
    if last[2] == last[1] then table.remove(list) end
    return R.JoinSpans(list)
end

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function R.Get(id)
    return ns.Sync.Get(R.COLL, id)
end

-- Seconds since t0 now (or at `at`).
local function Offset(d, at)
    return math.max(0, (at or ns.Now()) - (d.t0 or ns.Now()))
end

-- Seconds `name` was in the raid (open spans count up to now, or to the end).
function R.Presence(d, name)
    local total = 0
    local stop = d.t1 and (d.t1 - d.t0) or Offset(d)
    for _, s in ipairs(R.ParseSpans(d.p[name])) do
        total = total + math.max(0, (s[2] or stop) - s[1])
    end
    return total
end

-- Seconds the raid ran, pauses left out.
function R.Duration(d)
    if not d.t0 then return 0 end
    local stop = d.t1 and (d.t1 - d.t0) or Offset(d)
    local paused = 0
    for _, s in ipairs(R.ParseSpans(d.pz)) do paused = paused + math.max(0, (s[2] or stop) - s[1]) end
    return math.max(0, stop - paused)
end

function R.InRaidNow(d, name)
    return (d.st == "live") and IsOpen(d.p[name])
end

-- Names present at `offset` seconds from t0 (for a boss kill).
function R.PresentAt(d, offset)
    local names = {}
    for name, spans in pairs(d.p) do
        for _, s in ipairs(R.ParseSpans(spans)) do
            if s[1] <= offset and (s[2] == nil or s[2] >= offset) then
                names[#names + 1] = name
                break
            end
        end
    end
    table.sort(names)
    return names
end

function R.IsBench(d, name)
    for _, n in ipairs(d.bench) do if n == name then return true end end
    return false
end

-- Everyone in the raid record: present at some point, or on the bench.
function R.People(d)
    local seen, list = {}, {}
    for name in pairs(d.p) do seen[name] = true list[#list + 1] = name end
    for _, name in ipairs(d.bench) do
        if not seen[name] then seen[name] = true list[#list + 1] = name end
    end
    for _, name in ipairs(d.ex or {}) do
        if not seen[name] then seen[name] = true list[#list + 1] = name end
    end
    table.sort(list)
    return list
end

-- Sessions, live and planned first (soonest first), then the rest newest first.
function R.List(days)
    local limit = ns.Now() - (days or 60) * 86400
    local list = {}
    for id, d in ns.Sync.Each(R.COLL) do
        if d.ps > limit or d.st == "live" or d.st == "pause" then list[#list + 1] = { id = id, d = d } end
    end
    local rank = { live = 0, pause = 0, plan = 1, done = 2, cancel = 2 }
    table.sort(list, function(a, b)
        local ra, rb = rank[a.d.st], rank[b.d.st]
        if ra ~= rb then return ra < rb end
        if ra == 1 then return a.d.ps < b.d.ps end
        return (a.d.t0 or a.d.ps) > (b.d.t0 or b.d.ps)
    end)
    return list
end

-- The session this player runs, if any: the live one, else the paused one started last
-- (a raid may stay paused for days while others are run).
function R.MyActive()
    local me = ns.PlayerName()
    local pid, pd
    for id, d in ns.Sync.Each(R.COLL) do
        if d.lead == me then
            if d.st == "live" then return id, d end
            if d.st == "pause" and (not pd or (d.t0 or 0) > (pd.t0 or 0)) then pid, pd = id, d end
        end
    end
    return pid, pd
end

-- Another raid of the same lead that is live now: only one can be tracked at a time.
local function OtherLive(id, lead)
    for other, d in ns.Sync.Each(R.COLL) do
        if other ~= id and d.st == "live" and d.lead == lead then return Tr["У лидера уже идёт другой рейд: завершите его или поставьте на паузу."] end
    end
end

-- The raid linked to an event: id, d; or nil.
function R.OfEvent(ev)
    for id, d in ns.Sync.Each(R.COLL) do
        if d.ev == ev then return id, d end
    end
end

function R.CanSetLead(d)
    return R.CanRun(d) or ns.Perms.ICan("officer")
end

function R.CanCreate()
    return ns.Perms.ICan("raids")
end

function R.CanRun(d)
    local me = ns.PlayerName()
    return d ~= nil and (d.lead == me or IsMaster(me))
end

-- mapID for a raid name (static's raid text, game zone), or 0.
function R.MapForName(name)
    if not name or name == "" then return 0 end
    local id = ns.Data.PlaceID(name)
    return id and ns.Data.Raids[id] and id or 0
end

---------------------------------------------------------------------------
-- Writing
---------------------------------------------------------------------------

local active -- { id, d, dirty, saved }: the raid this client is tracking

local function Copy(d)
    local c = {}
    for k, v in pairs(d) do c[k] = v end
    c.p = {}
    for name, spans in pairs(d.p) do c.p[name] = spans end
    c.bench = {}
    for i, n in ipairs(d.bench) do c.bench[i] = n end
    c.k = {}
    for i, k in ipairs(d.k) do c.k[i] = { k[1], k[2], k[3], k[4] } end
    if d.ex then
        c.ex = {}
        for i, n in ipairs(d.ex) do c.ex[i] = n end
    end
    if d.pl then
        c.pl = {}
        for name, code in pairs(d.pl) do c.pl[name] = code end
    end
    if d.pm then
        c.pm = {}
        for i, name in ipairs(d.pm) do c.pm[i] = name end
    end
    return c
end

local function Trim(text, limit)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[\r\n|]", " ")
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

-- The copy to change: the tracked one while this client runs the raid, so the
-- change is not lost at the next save.
local function Editable(id, d)
    if active and active.id == id then return active.d end
    return Copy(d)
end

local function Store(id, d)
    local ok, err = ns.Sync.Put(R.COLL, id, d)
    if ok and active and active.id == id then active.dirty, active.saved = false, ns.Now() end
    return ok, err
end

-- fields: name, map, static, ps, pe, note. Returns ok, err, id.
function R.Save(id, fields)
    local name = Trim(fields.name, 50)
    if name == "" then return false, Tr["Введите название рейда."] end
    if type(fields.ps) ~= "number" or type(fields.pe) ~= "number" or fields.pe <= fields.ps then
        return false, Tr["Окончание должно быть позже начала."]
    end
    local map = fields.map or 0
    local zone = map ~= 0 and ns.Data.Raid(map) and ns.Data.Raid(map).name or Trim(fields.zone, 50)
    local d
    if id then
        local old = R.Get(id)
        if not old then return false, Tr["Рейд не найден."] end
        if not R.CanRun(old) then return false, Tr["Изменять рейд может только его лидер или глава гильдии."] end
        d = Editable(id, old)
    else
        if not R.CanCreate() then return false, Tr["Нужно право «Проводить рейды»."] end
        local me = ns.PlayerName()
        d = { by = me, lead = me, t = ns.Now(), st = "plan", p = {}, bench = {}, k = {} }
        id = ns.Sync.NewId()
    end
    d.n, d.m, d.z, d.s = name, map, zone, fields.static
    d.ps, d.pe, d.note = fields.ps, fields.pe, Trim(fields.note, 200)
    if fields.event ~= nil then d.ev = fields.event ~= "" and fields.event or nil end
    -- A new raid from a static puts the static's reserve on the bench.
    if fields.static and #d.bench == 0 and d.st == "plan" then
        local st = ns.Statics.Get(fields.static)
        if st then
            for _, e in ipairs(st.bench) do d.bench[#d.bench + 1] = e.n end
        end
    end
    local ok, err = Store(id, d)
    if not ok then return false, err end
    ns.Fire("RAID_CHANGED")
    return true, nil, id
end

-- The event of the raid that is still ahead: without the raid it would be on the "Рейды"
-- page again by itself. Returns its id and whether the player may delete it.
function R.OpenEvent(id)
    local d = R.Get(id)
    local e = d and d.ev and ns.Events.Get(d.ev)
    if e and e.kind == "raid" and not ns.Events.IsPast(e) then return d.ev, ns.Events.CanManage(e) end
end

-- Deletes the raid together with that event.
function R.Delete(id)
    local d = R.Get(id)
    if not d then return false, Tr["Рейд не найден."] end
    if d.st == "live" or d.st == "pause" then return false, Tr["Сначала завершите рейд."] end
    local ev, may = R.OpenEvent(id)
    local ok, err = ns.Sync.Delete(R.COLL, id)
    if ok and ev and may then return ns.Events.Delete(ev) end
    return ok, err
end

function R.SetBench(id, name, on)
    local d = R.Get(id)
    if not d or not R.CanRun(d) then return false, Tr["Только лидер рейда может менять резерв."] end
    d = Editable(id, d)
    local found
    for i, n in ipairs(d.bench) do if n == name then found = i end end
    if on and not found then d.bench[#d.bench + 1] = name end
    if not on and found then table.remove(d.bench, found) end
    return Store(id, d)
end

function R.IsExcused(d, name)
    for _, n in ipairs(d.ex or {}) do if n == name then return true end end
    return false
end

-- Marks an absence as excused (warned in advance, a reason the lead accepts).
function R.SetExcused(id, name, on)
    local d = R.Get(id)
    if not d or not R.CanRun(d) then return false, Tr["Только лидер рейда может отмечать уважительные причины."] end
    d = Editable(id, d)
    d.ex = d.ex or {}
    local found
    for i, n in ipairs(d.ex) do if n == name then found = i end end
    if on and not found then d.ex[#d.ex + 1] = name end
    if not on and found then table.remove(d.ex, found) end
    if #d.ex == 0 then d.ex = nil end
    return Store(id, d)
end

function R.SetLead(id, name)
    local d = R.Get(id)
    if not d or not R.CanSetLead(d) then return false, Tr["Сменить лидера может он сам, офицер или глава гильдии."] end
    if not ns.Perms.Can(name, "raids") then return false, name .. Tr[" не может проводить рейды: нет права."] end
    d = Editable(id, d)
    d.lead = name
    local ok, err = Store(id, d)
    if ok and active and active.id == id then
        -- The new lead's client takes over the tracking.
        active = nil
        GuildCrownDB.raidBeat = nil
    end
    return ok, err
end

---------------------------------------------------------------------------
-- Tracking the raid group (on the lead's client only)
---------------------------------------------------------------------------

-- Guild and non-guild players in the raid group who are online, by name.
local function GroupNow()
    local now = {}
    if IsInRaid and IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, _, _, _, _, _, _, online = GetRaidRosterInfo(i)
            if name and online then
                local m = ns.Roster.FindUnit("raid" .. i)
                name = m and m.name or ns.ShortName(name)
                if name then now[name] = true end
            end
        end
    elseif IsInGroup and IsInGroup() then
        now[ns.PlayerName()] = true
        for i = 1, 4 do
            local unit = "party" .. i
            if UnitExists(unit) and UnitIsConnected(unit) then
                local m = ns.Roster.FindUnit(unit)
                local name = m and m.name or ns.ShortName(GetUnitName(unit, true))
                if name then now[name] = true end
            end
        end
    else
        now[ns.PlayerName()] = true
    end
    return now
end

local function Flush(force)
    if not active or not active.dirty then return end
    local now = ns.Now()
    if not force and now - active.saved < SAVE_GAP then return end
    local ok = ns.Sync.Put(R.COLL, active.id, active.d)
    if ok then
        active.dirty, active.saved = false, now
    end
end

local function Beat()
    if not active then return end
    GuildCrownDB.raidBeat = { id = active.id, at = ns.Now() }
end

-- Opens spans for players who came, closes them for players who left.
-- Names caught before the guild roster loaded are bare first names: the
-- raid roster on this server has no surnames. Join them with the full name
-- once it is known, so one player is not listed twice.
local function FixNames(d)
    local changed = false
    local renames = {}
    for name in pairs(d.p) do
        local full = not ns.Roster.IsMember(name) and R.FullName(name, d)
        if full then renames[name] = full end
    end
    for name, full in pairs(renames) do
        d.p[full] = R.MergeSpans(d.p[full], d.p[name])
        d.p[name] = nil
        changed = true
    end
    for _, list in ipairs({ d.bench, d.ex or {} }) do
        for i = #list, 1, -1 do
            local full = not ns.Roster.IsMember(list[i]) and R.FullName(list[i], d)
            if full then
                local dup = false
                for _, n in ipairs(list) do if n == full then dup = true end end
                if dup then table.remove(list, i) else list[i] = full end
                changed = true
            end
        end
    end
    return changed
end
R.FixNames = FixNames

local function Track(force)
    if not active then return end
    local d = active.d
    if d.st ~= "live" then return end
    if ns.Roster.loaded and FixNames(d) then active.dirty = true end
    local at = Offset(d)
    local now = GroupNow()
    for name, spans in pairs(d.p) do
        if IsOpen(spans) and not now[name] then
            -- A span that closes in the second it opened leaves nothing: drop the
            -- name, or it would show up as "did not come".
            local closed = CloseSpan(spans, at)
            d.p[name] = closed ~= "" and closed or nil
            active.dirty = true
            force = true -- leaving is worth saving at once
        end
    end
    for name in pairs(now) do
        if not IsOpen(d.p[name]) then
            d.p[name] = OpenSpan(d.p[name], at)
            active.dirty = true
        end
    end
    Beat()
    Flush(force)
end

local function Activate(id, d)
    active = { id = id, d = Copy(d), dirty = false, saved = 0 }
end

-- Status changes. Each returns ok, err.
local function Change(id, fn)
    local d = R.Get(id)
    if not d then return false, Tr["Рейд не найден."] end
    if not R.CanRun(d) then return false, Tr["Управлять рейдом может только его лидер или глава гильдии."] end
    d = Editable(id, d)
    local err = fn(d)
    if err then return false, err end
    local ok, perr = Store(id, d)
    if not ok then return false, perr end
    if d.st == "live" or d.st == "pause" then
        -- The lead's client tracks it (R.Tick there picks it up); a change to a paused
        -- raid does not take the place of a live one.
        if d.lead == ns.PlayerName()
            and (d.st == "live" or not active or active.id == id or active.d.st ~= "live") then
            Activate(id, d)
            Beat()
            if d.st == "live" then Track(true) end
        end
    elseif active and active.id == id then
        active = nil
        GuildCrownDB.raidBeat = nil
    end
    ns.Fire("RAID_CHANGED")
    return true
end

function R.Start(id)
    return Change(id, function(d)
        if d.st ~= "plan" then return Tr["Рейд уже начат."] end
        local busy = OtherLive(id, d.lead)
        if busy then return busy end
        d.st, d.t0 = "live", ns.Now()
        ns.RaidReport.KeepPlan(d)
    end)
end

function R.Pause(id)
    return Change(id, function(d)
        if d.st ~= "live" then return Tr["Рейд не идёт."] end
        local at = Offset(d)
        for name, spans in pairs(d.p) do d.p[name] = CloseSpan(spans, at) end
        d.pz = OpenSpan(d.pz, at)
        d.st = "pause"
    end)
end

function R.Resume(id)
    return Change(id, function(d)
        if d.st ~= "pause" then return Tr["Рейд не на паузе."] end
        local busy = OtherLive(id, d.lead)
        if busy then return busy end
        d.pz = CloseSpan(d.pz, Offset(d))
        d.st = "live"
    end)
end

-- Goes on with a finished raid, also days later: the time since the end is a pause.
function R.Reopen(id)
    return Change(id, function(d)
        if d.st ~= "done" or not d.t0 then return Tr["Рейд не завершён."] end
        if ns.EPGP.RaidAwarded(id) then return Tr["За этот рейд уже начислены очки: сначала отмените начисление на вкладке EPGP."] end
        local busy = OtherLive(id, d.lead)
        if busy then return busy end
        d.pz = CloseSpan(OpenSpan(d.pz, Offset(d, d.t1)), Offset(d))
        if d.pz == "" then d.pz = nil end
        d.st, d.t1 = "live", nil
    end)
end

function R.Finish(id)
    return Change(id, function(d)
        if d.st ~= "live" and d.st ~= "pause" then return Tr["Рейд не идёт."] end
        local at = Offset(d)
        for name, spans in pairs(d.p) do d.p[name] = CloseSpan(spans, at) end
        d.pz = CloseSpan(d.pz, at)
        d.st, d.t1 = "done", ns.Now()
        ns.RaidReport.KeepPlan(d)
    end)
end

function R.Cancel(id)
    return Change(id, function(d)
        if d.st ~= "plan" then return Tr["Отменить можно только рейд, который ещё не начат."] end
        d.st = "cancel"
    end)
end

-- Links the raid to an event with the sign-ups ("" or nil unlinks).
function R.SetEvent(id, ev)
    return Change(id, function(d)
        if d.st == "done" or d.st == "cancel" then return Tr["Рейд уже закончен."] end
        d.ev = ev ~= "" and ev or nil
    end)
end

-- Boss pulls: kills and wipes, in order.
local function OnEncounterEnd(encounterID, name, _, _, success)
    if not active or active.d.st ~= "live" or type(encounterID) ~= "number" then return end
    Track(false)
    local d = active.d
    if #d.k >= 60 then return end
    d.k[#d.k + 1] = { encounterID, Offset(d), success == 1 and 1 or 0, Trim(name, 40) }
    active.dirty = true
    Flush(true)
    ns.Fire("RAID_CHANGED")
end

-- After /reload or a new login: pick the raid up again.
local function Restore()
    local id, d = R.MyActive()
    if not id then
        active = nil
        return
    end
    Activate(id, d)
    local beat = GuildCrownDB.raidBeat
    local last = beat and beat.id == id and beat.at or nil
    if d.st == "live" and (not last or ns.Now() - last > BEAT_GAP) then
        -- Away too long: nobody's presence counts for the gap.
        local at = Offset(active.d, last or ns.Now())
        for name, spans in pairs(active.d.p) do active.d.p[name] = CloseSpan(spans, at) end
        active.dirty = true
    end
    Track(true)
    ns.Fire("RAID_CHANGED")
end

R.Tick = function()
    if not active then
        -- The guild master has resumed it, or handed it to this player.
        if R.MyActive() then Restore() end
        return
    end
    -- The record may have been handed to someone else or ended elsewhere.
    local d = R.Get(active.id)
    if not d or d.lead ~= ns.PlayerName() or (d.st ~= "live" and d.st ~= "pause") then
        active = nil
        GuildCrownDB.raidBeat = nil
        return
    end
    if d.st ~= active.d.st then return Restore() end -- paused or resumed by the guild master
    Track(false)
end

ns.On("PLAYER_LOGIN", function() C_Timer.After(3, Restore) end)
ns.On("GROUP_ROSTER_UPDATE", function() if active then Track(false) end end)
ns.On("ENCOUNTER_END", OnEncounterEnd)
ns.On("PLAYER_LOGOUT", function() Flush(true) end)
C_Timer.NewTicker(TICK, function() R.Tick() end)

R.Restore = Restore -- for tests
R.Active = function() return active end
