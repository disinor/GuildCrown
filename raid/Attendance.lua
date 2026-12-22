-- GuildCrown raid attendance, worked out from finished raid sessions.
--
-- A raid counts for a player when it is "theirs": they were there, were on its
-- reserve, or are in the static the raid was made from. Raids that have
-- nothing to do with a player are left out.
--   raid  — share of their raids attended (present at least rules.share of the time)
--   time  — share of the raid time they were present
--   boss  — share of boss kills they were present for
-- Late / left early are counted, never punished here: what to do with them is
-- up to the guild (EPGP penalties are off unless switched on).
--
-- The rules are one record of the "rcfg" collection, id "att", written by the
-- guild master or a player with the right «Проводить рейды».

local _, ns = ...
local Tr = ns.Tr

local A = {}
ns.Attendance = A

A.CFG = "rcfg"
A.DEFAULTS = {
    share = 50,     -- % of the raid time to count the raid as attended
    late = 15,      -- minutes after the start that are not "late"
    early = 15,     -- minutes before the end that are not "left early"
    bench = true,   -- the reserve counts as attended (full time, all bosses)
    excused = true, -- an excused absence leaves the raid out of the player's count
}
A.PERIODS = {
    { days = 7, text = Tr["7 дней"] }, { days = 30, text = Tr["30 дней"] }, { days = 60, text = Tr["60 дней"] },
    { days = 90, text = Tr["90 дней"] }, { days = 0, text = Tr["Всё время"] },
}

ns.Sync.Register(A.CFG, {
    canWrite = function(author, data, _, id)
        if id == "epgp" then
            -- EPGP settings: see raid/EPGP.lua.
            if not ns.EPGP or not ns.EPGP.CanEPGP(author) then return false end
            return data == nil or ns.EPGP.ValidConfig(data)
        end
        if id == "prep" then
            -- Raid requirements: see raid/Prep.lua.
            if not ns.Prep or not ns.Prep.CanEdit(author) then return false end
            return data == nil or ns.Prep.ValidConfig(data)
        end
        if id == "loot" then
            -- Loot settings: see raid/LootPrice.lua.
            if not ns.EPGP or not ns.EPGP.CanEPGP(author) then return false end
            return data == nil or ns.LootPrice.ValidConfig(data)
        end
        if id ~= "att" or not ns.Roster.IsMember(author) then return false end
        if ns.Roster.RankIndex(author) ~= 0 and not ns.Perms.Can(author, "raids") then return false end
        if data == nil then return true end
        return type(data.share) == "number" and data.share >= 0 and data.share <= 100
            and type(data.late) == "number" and data.late >= 0 and data.late <= 240
            and type(data.early) == "number" and data.early >= 0 and data.early <= 240
            and type(data.bench) == "boolean" and type(data.excused) == "boolean"
    end,
})

function A.Rules()
    local d = ns.Sync.Get(A.CFG, "att") or {}
    local r = {}
    for k, v in pairs(A.DEFAULTS) do
        if d[k] ~= nil then r[k] = d[k] else r[k] = v end
    end
    return r
end

function A.CanEditRules()
    return ns.Roster.RankIndex(ns.PlayerName()) == 0 or ns.Perms.ICan("raids")
end

function A.SaveRules(r)
    if not A.CanEditRules() then return false, Tr["Правила меняют глава гильдии и те, кто проводит рейды."] end
    return ns.Sync.Put(A.CFG, "att", {
        share = math.floor(r.share), late = math.floor(r.late), early = math.floor(r.early),
        bench = r.bench and true or false, excused = r.excused and true or false,
    })
end

-- Everyone who may see the whole guild's numbers; others see their own.
function A.CanSeeAll()
    return ns.Roster.RankIndex(ns.PlayerName()) == 0 or ns.Perms.ICan("stats") or ns.Perms.ICan("raids")
end

---------------------------------------------------------------------------
-- One raid
---------------------------------------------------------------------------

local function StaticMembers(d)
    local set = {}
    local st = d.s and ns.Statics.Get(d.s)
    if st then
        for _, slot in pairs(st.slots) do if slot.n then set[slot.n] = true end end
        for _, e in ipairs(st.bench) do set[e.n] = true end
    end
    return set
end

-- What one finished raid means for each player concerned:
-- [name] = { present, sec, share, late, early, bench, excused, kills, killsTotal }
function A.RaidFacts(d, rules)
    rules = rules or A.Rules()
    local R = ns.Raids
    local out = {}
    if not d.t0 or not d.t1 then return out end
    local total = R.Duration(d)
    local stop = d.t1 - d.t0
    local kills = {}
    for _, k in ipairs(d.k) do if k[3] == 1 then kills[#kills + 1] = k[2] end end
    local concerned = StaticMembers(d)
    for name in pairs(d.p) do concerned[name] = true end
    for _, name in ipairs(d.bench) do concerned[name] = true end
    for _, name in ipairs(d.ex or {}) do concerned[name] = true end
    local excused = {}
    for _, name in ipairs(d.ex or {}) do excused[name] = true end
    for name in pairs(concerned) do
        local spans = R.ParseSpans(d.p[name])
        local sec = R.Presence(d, name)
        local f = { sec = sec, share = total > 0 and math.min(1, sec / total) or 0, bench = R.IsBench(d, name),
            excused = excused[name] or false, kills = 0, killsTotal = #kills }
        if #spans > 0 then
            f.late = spans[1][1] > rules.late * 60
            f.early = (spans[#spans][2] or stop) < stop - rules.early * 60
        end
        for _, at in ipairs(kills) do
            for _, s in ipairs(spans) do
                if s[1] <= at and (s[2] or stop) >= at then
                    f.kills = f.kills + 1
                    break
                end
            end
        end
        if f.bench and rules.bench and f.share * 100 < rules.share then
            -- The reserve stood by for the whole raid.
            f.share, f.sec, f.kills = 1, total, #kills
        end
        f.present = f.share * 100 >= rules.share and f.share > 0
        out[name] = f
    end
    return out
end

---------------------------------------------------------------------------
-- Period
---------------------------------------------------------------------------

-- Finished raids that started in [from, to].
function A.Raids(from, to)
    local list = {}
    for id, d in ns.Sync.Each(ns.Raids.COLL) do
        if d.st == "done" and d.t0 and d.t0 >= (from or 0) and d.t0 <= (to or math.huge) then
            list[#list + 1] = { id = id, d = d }
        end
    end
    table.sort(list, function(a, b) return a.d.t0 > b.d.t0 end)
    return list
end

-- Per player over the raids in [from, to]:
-- { name, raids, attended, raidPct, sec, secTotal, timePct, kills, killsTotal, bossPct,
--   late, early, bench, excused, missed }   (percentages are nil when there is nothing to count)
function A.Summary(from, to)
    local rules = A.Rules()
    local per = {}
    local raids = A.Raids(from, to)
    for _, item in ipairs(raids) do
        local total = ns.Raids.Duration(item.d)
        for name, f in pairs(A.RaidFacts(item.d, rules)) do
            local p = per[name]
            if not p then
                p = { name = name, raids = 0, attended = 0, sec = 0, secTotal = 0, kills = 0, killsTotal = 0,
                    late = 0, early = 0, bench = 0, excused = 0, missed = 0 }
                per[name] = p
            end
            if f.excused and rules.excused and not f.present then
                p.excused = p.excused + 1
            else
                p.raids = p.raids + 1
                p.secTotal = p.secTotal + total
                p.killsTotal = p.killsTotal + f.killsTotal
                p.sec = p.sec + f.sec
                p.kills = p.kills + f.kills
                if f.present then p.attended = p.attended + 1 else p.missed = p.missed + 1 end
                if f.bench then p.bench = p.bench + 1 end
                if f.late and not f.bench then p.late = p.late + 1 end
                if f.early and not f.bench then p.early = p.early + 1 end
            end
        end
    end
    local list = {}
    for _, p in pairs(per) do
        p.raidPct = p.raids > 0 and p.attended / p.raids or nil
        p.timePct = p.secTotal > 0 and p.sec / p.secTotal or nil
        p.bossPct = p.killsTotal > 0 and p.kills / p.killsTotal or nil
        list[#list + 1] = p
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list, #raids
end

-- [from, to] for a period of `days` (0 = all time).
function A.Range(days)
    if not days or days == 0 then return 0, math.huge end
    return ns.Now() - days * 86400, math.huge
end
