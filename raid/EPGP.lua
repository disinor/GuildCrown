-- GuildCrown EPGP: points are never stored as totals. Every change is an
-- immutable operation in the "ledger" collection; totals are worked out from
-- the ledger and cached. An undo is a new operation that names the one it
-- cancels: nothing is ever deleted, so the ledger is also the audit log.
--
-- Operation (record data):
--   ty   "ep" | "gp" | "decay" | "undo"
--   pool ""  (whole guild) or a static id
--   pts  { [name] = amount }          ep / gp (amount may be negative)
--   pct  percent                       decay
--   per  "2026-51"                     decay: the week it belongs to (one per pool and week)
--   u    id of the cancelled operation undo
--   kind "raid" | "boss" | "manual" | "loot" | "penalty"
--   s    raid session id (optional), it item id (optional)
--   ref  loot record id: GP for one handed-out item is charged once
--   r    reason, by author, t time
--
-- Some things are given once: EP for a raid, GP for a handed-out item, the decay
-- of a week. Two officers may still write them both before their copies meet;
-- then only the earliest one that is not undone counts (E.Duplicate).
--
-- PR = EP / (base GP + GP). Players below the minimum EP are ranked after
-- everyone who reached it. Alts: an alt's points belong to its main.

local _, ns = ...
local Tr = ns.Tr

local E = {}
ns.EPGP = E

E.LEDGER = "ledger"
E.ALTS = "alts"
E.CFG = "rcfg"   -- id "epgp"

E.DEFAULTS = {
    base = 100,     -- base GP
    minEP = 0,      -- minimum EP for priority
    decay = 10,     -- % per decay
    pools = "guild", -- "guild": one pool; "static": each static has its own
    epRaid = 10,    -- EP for an attended raid (by the attendance rules)
    epBoss = 5,     -- EP for each boss kill the player was there for
    late = 0,       -- EP penalty for being late (0 = off)
    early = 0,      -- EP penalty for leaving early (0 = off)
}

local KINDS = { raid = true, boss = true, manual = true, loot = true, penalty = true }
local MAX_AMOUNT = 100000

local function IsName(s) return type(s) == "string" and #s > 0 and #s <= 60 end

local function CanEPGP(name)
    return ns.Roster.RankIndex(name) == 0 or ns.Perms.Can(name, "epgp")
end
E.CanEPGP = CanEPGP

function E.ICan() return CanEPGP(ns.PlayerName()) end

---------------------------------------------------------------------------
-- Validation and sync
---------------------------------------------------------------------------

function E.ValidOp(d)
    if type(d) ~= "table" or not IsName(d.by) or type(d.t) ~= "number" then return false end
    if type(d.pool) ~= "string" or #d.pool > 64 then return false end
    if d.r ~= nil and (type(d.r) ~= "string" or #d.r > 120) then return false end
    if d.s ~= nil and (type(d.s) ~= "string" or #d.s > 64) then return false end
    if d.it ~= nil and type(d.it) ~= "number" then return false end
    if d.ref ~= nil and (type(d.ref) ~= "string" or #d.ref > 64) then return false end
    if d.ty == "ep" or d.ty == "gp" then
        if type(d.pts) ~= "table" or not KINDS[d.kind] then return false end
        local n = 0
        for name, v in pairs(d.pts) do
            if not IsName(name) or type(v) ~= "number" or v ~= v or math.abs(v) > MAX_AMOUNT then return false end
            n = n + 1
        end
        return n > 0 and n <= 80
    elseif d.ty == "decay" then
        return type(d.pct) == "number" and d.pct > 0 and d.pct <= 50 and type(d.per) == "string" and #d.per <= 10
    elseif d.ty == "undo" then
        return type(d.u) == "string" and #d.u <= 64
    end
    return false
end

ns.Sync.Register(E.LEDGER, {
    retry = true,
    -- Operations are written once and never changed or deleted.
    canWrite = function(author, data, old)
        if old ~= nil or data == nil then return false end
        if data.by ~= author or not CanEPGP(author) then return false end
        return E.ValidOp(data)
    end,
})

ns.Sync.Register(E.ALTS, {
    canWrite = function(author, data, _, id)
        if not CanEPGP(author) or not IsName(id) then return false end
        if data == nil then return true end
        return type(data) == "table" and IsName(data.main) and data.main ~= id
    end,
})

---------------------------------------------------------------------------
-- Settings (shared record "rcfg"/"epgp")
---------------------------------------------------------------------------

function E.Config()
    local d = ns.Sync.Get(E.CFG, "epgp") or {}
    local c = {}
    for k, v in pairs(E.DEFAULTS) do
        if d[k] ~= nil then c[k] = d[k] else c[k] = v end
    end
    return c
end

function E.ValidConfig(d)
    if type(d) ~= "table" then return false end
    local function Num(v, lo, hi) return type(v) == "number" and v >= lo and v <= hi end
    return Num(d.base, 1, 100000) and Num(d.minEP, 0, 100000) and Num(d.decay, 0, 50)
        and (d.pools == "guild" or d.pools == "static") and Num(d.epRaid, 0, 10000) and Num(d.epBoss, 0, 10000)
        and Num(d.late, 0, 10000) and Num(d.early, 0, 10000)
end

function E.SaveConfig(c)
    if not E.ICan() then return false, Tr["Настройки EPGP меняют глава и те, кто начисляет EP/GP."] end
    local d = {}
    for k in pairs(E.DEFAULTS) do d[k] = c[k] end
    if not E.ValidConfig(d) then return false, Tr["Проверьте числа в настройках."] end
    return ns.Sync.Put(E.CFG, "epgp", d)
end

---------------------------------------------------------------------------
-- Alts
---------------------------------------------------------------------------

function E.Main(name)
    local seen = 0
    while name and seen < 5 do
        local d = ns.Sync.Get(E.ALTS, name)
        if not d then return name end
        name, seen = d.main, seen + 1
    end
    return name
end

function E.AltsOf(main)
    local list = {}
    for alt, d in ns.Sync.Each(E.ALTS) do
        if d.main == main then list[#list + 1] = alt end
    end
    table.sort(list)
    return list
end

function E.SetMain(alt, main)
    if not E.ICan() then return false, Tr["Привязывать альтов могут глава и те, кто начисляет EP/GP."] end
    alt, main = ns.ShortName(alt), main and ns.ShortName(main)
    if not alt or alt == "" then return false, Tr["Не указан альт."] end
    if not main or main == "" or main == alt then return ns.Sync.Delete(E.ALTS, alt) end
    if E.Main(main) == alt then return false, Tr["Получается круг: этот игрок уже альт выбранного."] end
    if #E.AltsOf(alt) > 0 then return false, Tr["У этого игрока свои альты: сначала отвяжите их."] end
    return ns.Sync.Put(E.ALTS, alt, { main = E.Main(main) })
end

---------------------------------------------------------------------------
-- Totals
---------------------------------------------------------------------------

local cache -- { [pool] = { [main] = { ep, gp } } }, undone = set

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == nil or coll == E.LEDGER or coll == E.ALTS or coll == E.CFG then cache = nil end
end)

local function Ops()
    local list, undone = {}, {}
    for id, d in ns.Sync.Each(E.LEDGER) do
        if d.ty == "undo" then undone[d.u] = id end
        list[#list + 1] = { id = id, d = d }
    end
    table.sort(list, function(a, b)
        if a.d.t ~= b.d.t then return a.d.t < b.d.t end
        return a.id < b.id
    end)
    return list, undone
end

-- What an operation may be given for only once; nil when it can be repeated.
local function OnceKey(d)
    if d.ty == "ep" and d.kind == "raid" and d.s then return "raid\n" .. d.s end
    if d.ty == "gp" and d.ref then return "loot\n" .. d.ref end
    if d.ty == "decay" then return "decay\n" .. d.pool .. "\n" .. d.per end
end

local function Build()
    local pools = {}
    local ops, undone = Ops()
    local first, dup = {}, {} -- [key] = id of the one that counts; [id] = the one it repeats
    for _, op in ipairs(ops) do
        local key = not undone[op.id] and OnceKey(op.d)
        if key then
            if first[key] then dup[op.id] = first[key] else first[key] = op.id end
        end
    end
    for _, op in ipairs(ops) do
        local d = op.d
        if not undone[op.id] and not dup[op.id] and d.ty ~= "undo" then
            local pool = pools[d.pool]
            if not pool then
                pool = {}
                pools[d.pool] = pool
            end
            if d.ty == "decay" then
                local k = 1 - d.pct / 100
                for _, p in pairs(pool) do
                    p.ep, p.gp = p.ep * k, p.gp * k
                end
            else
                for name, v in pairs(d.pts) do
                    local main = E.Main(name)
                    local p = pool[main]
                    if not p then
                        p = { ep = 0, gp = 0 }
                        pool[main] = p
                    end
                    if d.ty == "ep" then p.ep = p.ep + v else p.gp = p.gp + v end
                end
            end
        end
    end
    cache = { pools = pools, undone = undone, dup = dup, ops = ops }
    return cache
end

local function Cache() return cache or Build() end

function E.Undone(id) return Cache().undone[id] ~= nil end

-- The operation this one repeats (same raid, item or week), nil when it counts.
function E.Duplicate(id) return Cache().dup[id] end

function E.Points(name, pool)
    local p = (Cache().pools[pool or ""] or {})[E.Main(name)]
    local c = E.Config()
    local ep, gp = p and p.ep or 0, p and p.gp or 0
    return ep, gp, ep / (c.base + gp)
end

-- Points are for the guild: the player or their main is a member. Until the
-- roster is known everyone counts.
function E.InGuild(name)
    local Roster = ns.Roster
    return not Roster.loaded or Roster.IsMember(name) or Roster.IsMember(E.Main(name))
end

-- A row of the standings belongs to the guild when the main or an alt does.
local function RowInGuild(main, alts)
    if E.InGuild(main) then return true end
    for _, alt in ipairs(alts) do
        if ns.Roster.IsMember(alt) then return true end
    end
    return false
end

-- Rows of a pool: { name, ep, gp, pr, below (EP under the minimum), alts },
-- sorted by priority. Players outside the guild are left out; their points
-- stay in the ledger and are back when they join again.
function E.Standings(pool)
    local c = E.Config()
    local rows = {}
    for name, p in pairs(Cache().pools[pool or ""] or {}) do
        local alts = E.AltsOf(name)
        if RowInGuild(name, alts) then
            rows[#rows + 1] = { name = name, ep = p.ep, gp = p.gp, pr = p.ep / (c.base + p.gp),
                below = p.ep < c.minEP, alts = alts }
        end
    end
    table.sort(rows, function(a, b)
        if a.below ~= b.below then return not a.below end
        if math.abs(a.pr - b.pr) > 1e-9 then return a.pr > b.pr end
        return a.name < b.name
    end)
    return rows
end

-- Pools that have operations, plus "" always: { { id, name } }.
function E.Pools()
    local list = { { id = "", name = Tr["Общий"] } }
    local seen = { [""] = true }
    for _, op in ipairs(Cache().ops) do
        local id = op.d.pool
        if id and not seen[id] then
            seen[id] = true
            local st = ns.Statics.Get(id)
            list[#list + 1] = { id = id, name = st and (Tr["Статик «"] .. st.name .. "»") or Tr["Удалённый статик"] }
        end
    end
    if E.Config().pools == "static" then
        for _, item in ipairs(ns.Statics.List()) do
            if not seen[item.id] then
                seen[item.id] = true
                list[#list + 1] = { id = item.id, name = Tr["Статик «"] .. item.d.name .. "»" }
            end
        end
    end
    return list
end

-- The pool a raid's points go to.
function E.PoolOf(session)
    if E.Config().pools == "static" and session and session.s then return session.s end
    return ""
end

-- Ledger entries, newest first; filter: { pool, name, kind }.
function E.History(filter)
    filter = filter or {}
    local out = {}
    local ops = Cache().ops
    for i = #ops, 1, -1 do
        local op = ops[i]
        local d = op.d
        local ok = true
        if filter.pool and d.pool ~= filter.pool and d.ty ~= "undo" then ok = false end
        if ok and filter.name then
            ok = false
            if d.pts then
                local main = E.Main(filter.name)
                for n in pairs(d.pts) do if E.Main(n) == main then ok = true end end
            elseif d.ty == "decay" then
                ok = true
            end
        end
        if ok and filter.pool and d.ty == "undo" then
            local target = ns.Sync.Get(E.LEDGER, d.u)
            ok = target ~= nil and target.pool == filter.pool
        end
        if ok then out[#out + 1] = op end
    end
    return out
end

---------------------------------------------------------------------------
-- Writing operations
---------------------------------------------------------------------------

local function Put(d)
    if not E.ICan() then return false, Tr["Нет права «Начислять EP/GP»."] end
    d.by, d.t = ns.PlayerName(), ns.Now()
    if not E.ValidOp(d) then return false, Tr["Неверные данные операции."] end
    local id = ns.Sync.NewId()
    local ok, err = ns.Sync.Put(E.LEDGER, id, d)
    if not ok then return false, err end
    return true, nil, id
end

local function Reason(r)
    r = (r or ""):gsub("^%s+", ""):gsub("%s+$", "")
    return r:sub(1, 120)
end

-- Manual EP or GP to one or more players. A reason is required.
function E.Award(ty, names, amount, reason, pool, kind)
    amount = tonumber(amount)
    if ty ~= "ep" and ty ~= "gp" then return false, Tr["Неверный тип."] end
    if not amount or amount == 0 or amount ~= amount or math.abs(amount) > MAX_AMOUNT then
        return false, Tr["Укажите количество очков."]
    end
    reason = Reason(reason)
    if reason == "" then return false, Tr["Укажите причину: она видна всем в журнале."] end
    local pts, n = {}, 0
    for _, name in ipairs(names) do
        if not pts[name] then
            pts[name] = amount
            n = n + 1
        end
    end
    if n == 0 then return false, Tr["Не выбраны игроки."] end
    if n > 80 then return false, Tr["Слишком много игроков за раз."] end
    return Put({ ty = ty, pool = pool or "", pts = pts, r = reason, kind = kind or "manual" })
end

function E.Undo(id, reason)
    local d = ns.Sync.Get(E.LEDGER, id)
    if not d then return false, Tr["Операция не найдена."] end
    if d.ty == "undo" then return false, Tr["Отмену отменить нельзя: сделайте новое начисление."] end
    if E.Undone(id) then return false, Tr["Эта операция уже отменена."] end
    -- Its repeats go with it, or the next one would count instead.
    local ids = { id }
    for other, of in pairs(Cache().dup) do
        if of == id then ids[#ids + 1] = other end
    end
    local ok, err, op
    for i = #ids, 1, -1 do
        ok, err, op = Put({ ty = "undo", pool = d.pool, u = ids[i], r = Reason(reason) })
        if not ok then return false, err end
    end
    return ok, err, op
end

-- Week key for decay: one decay per pool and week.
function E.Week(at)
    return date("%Y-%W", at or ns.Now())
end

function E.DecayDone(pool, week)
    for _, op in ipairs(Cache().ops) do
        local d = op.d
        if d.ty == "decay" and d.pool == pool and d.per == week and not E.Undone(op.id) then return op.id end
    end
    return nil
end

-- What a decay would do: rows { name, ep, gp, ep2, gp2 }.
function E.DecayPreview(pool, pct)
    local k = 1 - (pct or E.Config().decay) / 100
    local rows = {}
    for _, r in ipairs(E.Standings(pool)) do
        rows[#rows + 1] = { name = r.name, ep = r.ep, gp = r.gp, ep2 = r.ep * k, gp2 = r.gp * k }
    end
    return rows
end

function E.Decay(pool, pct)
    pct = pct or E.Config().decay
    if not pct or pct <= 0 then return false, Tr["Процент decay не задан в настройках."] end
    local week = E.Week()
    if E.DecayDone(pool or "", week) then return false, Tr["Decay за эту неделю в этом пуле уже был."] end
    return Put({ ty = "decay", pool = pool or "", pct = pct, per = week, r = ("Decay %d%%"):format(pct) })
end

---------------------------------------------------------------------------
-- EP for a raid
---------------------------------------------------------------------------

-- The award for a finished raid by the settings: { [name] = { ep, why } },
-- penalties included (only when they are switched on). Guild members only.
-- `amount`: what someone who was there for every boss gets, instead of the sum
-- by the settings; whoever missed a boss still gets less by the EP for a boss.
function E.RaidAward(session, amount)
    local c = E.Config()
    local out = {}
    for name, f in pairs(ns.Attendance.RaidFacts(session)) do
        if f.present and E.InGuild(name) then
            local ep = c.epRaid + c.epBoss * f.kills
            local why = {}
            if type(amount) == "number" then ep = math.max(0, amount - c.epBoss * (f.killsTotal - f.kills)) end
            if c.epRaid > 0 then why[#why + 1] = (Tr["рейд %d"]):format(c.epRaid) end
            if c.epBoss > 0 and f.kills > 0 then why[#why + 1] = (Tr["боссы %d x %d"]):format(f.kills, c.epBoss) end
            if f.bench then why[#why + 1] = Tr["резерв"] end
            if f.late and not f.bench and c.late > 0 then
                ep = ep - c.late
                why[#why + 1] = (Tr["опоздание -%d"]):format(c.late)
            end
            if f.early and not f.bench and c.early > 0 then
                ep = ep - c.early
                why[#why + 1] = (Tr["ранний уход -%d"]):format(c.early)
            end
            if ep ~= 0 then out[name] = { ep = ep, why = table.concat(why, ", ") } end
        end
    end
    return out
end

-- The amount offered for a raid by the settings: the raid and all its bosses.
function E.DefaultAmount(session)
    local c, kills = E.Config(), 0
    for _, k in ipairs(session.k) do if k[3] == 1 then kills = kills + 1 end end
    return c.epRaid + c.epBoss * kills
end

-- Points typed by hand: "12,5" is fine too. Nil when it is not a positive number.
function E.ParseAmount(text)
    local v = tonumber(((text or ""):gsub(",", "."):gsub("%s", "")))
    if not v or v ~= v or v <= 0 or v > MAX_AMOUNT then return nil end
    return v
end

-- The raid award already given for a session (not undone), if any.
function E.RaidAwarded(sessionID)
    for _, op in ipairs(Cache().ops) do
        local d = op.d
        if d.ty == "ep" and d.kind == "raid" and d.s == sessionID and not E.Undone(op.id) then return op.id end
    end
    return nil
end

function E.AwardRaid(sessionID, amount)
    local s = ns.Raids.Get(sessionID)
    if not s or s.st ~= "done" then return false, Tr["EP за рейд начисляются после его завершения."] end
    if E.RaidAwarded(sessionID) then return false, Tr["EP за этот рейд уже начислены."] end
    -- Someone may have given them already, and the attendance may be incomplete.
    if not ns.Sync.Settled() then
        return false, Tr["Данные гильдии ещё загружаются: возможно, очки уже начислил другой офицер. Подождите немного и нажмите снова."]
    end
    local pts, n = {}, 0
    for name, a in pairs(E.RaidAward(s, amount)) do
        pts[name] = a.ep
        n = n + 1
    end
    if n == 0 then return false, Tr["Начислять некому: проверьте настройки EP и посещаемость."] end
    return Put({ ty = "ep", pool = E.PoolOf(s), pts = pts, kind = "raid", s = sessionID,
        r = Tr["Рейд: "] .. s.n .. " " .. date("%d.%m", s.t0) })
end

---------------------------------------------------------------------------
-- GP for loot
---------------------------------------------------------------------------

-- The GP operation already charged for a loot record (not undone), if any.
function E.Charged(ref)
    for _, op in ipairs(Cache().ops) do
        local d = op.d
        if d.ty == "gp" and d.ref == ref and not E.Undone(op.id) then return op.id end
    end
    return nil
end

-- GP for a handed-out item. Charged once per loot record, only after the
-- item was given (the caller checks that).
function E.ChargeLoot(ref, name, gp, itemID, reason, pool, session)
    if E.Charged(ref) then return false, Tr["GP за этот предмет уже начислен."] end
    gp = tonumber(gp)
    if not gp or gp <= 0 then return true end -- free item: nothing to charge
    local d = { ty = "gp", pool = pool or "", pts = { [name] = gp }, kind = "loot", ref = ref, it = itemID,
        s = session, r = reason }
    return Put(d)
end

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------

local function Num(v)
    if math.abs(v - math.floor(v + 0.5)) < 0.05 then return tostring(math.floor(v + 0.5)) end
    return ("%.1f"):format(v)
end
E.Num = Num

E.KIND_TEXT = { raid = Tr["за рейд"], boss = Tr["за босса"], manual = Tr["вручную"], loot = Tr["лут"], penalty = Tr["штраф"] }

-- One line about an operation for the ledger.
function E.OpText(d, forName)
    if d.ty == "decay" then return ("Decay %d%%"):format(d.pct) end
    if d.ty == "undo" then
        local t = ns.Sync.Get(E.LEDGER, d.u)
        return Tr["Отмена: "] .. (t and E.OpText(t, forName) or Tr["операция"]) .. ((d.r or "") ~= "" and (" (" .. d.r .. ")") or "")
    end
    local count, amount, same = 0, nil, true
    for name, v in pairs(d.pts) do
        count = count + 1
        if amount and amount ~= v then same = false end
        amount = amount or v
    end
    local what = d.ty == "ep" and "EP" or "GP"
    if forName then
        local main = E.Main(forName)
        local mine = 0
        for name, v in pairs(d.pts) do if E.Main(name) == main then mine = mine + v end end
        return ("%s%s %s: %s"):format(mine > 0 and "+" or "", Num(mine), what, d.r or "")
    end
    local who = count == 1 and next(d.pts) or (count .. Tr[" игр."])
    local amt = same and ((amount > 0 and "+" or "") .. Num(amount)) or Tr["разные"]
    return ("%s %s - %s: %s"):format(amt, what, who, d.r or "")
end

function E.StandingsText(pool, title)
    local c = E.Config()
    local lines = { title or "EPGP", (Tr["Base GP %d, мин. EP %d"]):format(c.base, c.minEP), "", Tr["Игрок | EP | GP | PR"] }
    for _, r in ipairs(E.Standings(pool)) do
        lines[#lines + 1] = ("%s | %s | %s | %.3f%s"):format(r.name, Num(r.ep), Num(r.gp), r.pr,
            r.below and Tr[" (EP ниже минимума)"] or "")
    end
    return table.concat(lines, "\n")
end
