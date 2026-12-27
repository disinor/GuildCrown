-- GuildCrown raid plan and report.
--
-- The plan of a raid is who was expected: the players of its static, and the
-- answers to the event it is linked to or to the static's call (Буду /
-- Опоздаю / Не смогу). The raid keeps a copy of the plan from its start and
-- end (Session field pl), so the history does not change when the call or the
-- event goes away. "План и факт" sets the plan against who really came.
-- The report after the raid adds bosses, loot and EP/GP.

local _, ns = ...
local Tr = ns.Tr

local Rep = {}
ns.RaidReport = Rep

-- The plan now: [name] = "S" | "Y" | "L" | "M" (not sure) | "N". Starts from the saved copy.
function Rep.Snapshot(d)
    local pl = {}
    for name, code in pairs(d.pl or {}) do pl[name] = code end
    for _, name in ipairs(d.pm or {}) do pl[name] = "M" end
    local st = d.s and ns.Statics.Get(d.s)
    if st then
        for i = 1, st.size do
            local e = st.slots[i]
            if e and not pl[e.n] then pl[e.n] = "S" end
        end
        if ns.Statics.ActiveCall(st) then
            local function Ask(name)
                local a = ns.Statics.Answer(d.s, st, name)
                if a then pl[name] = a end
            end
            for i = 1, st.size do if st.slots[i] then Ask(st.slots[i].n) end end
            for _, e in ipairs(st.bench) do Ask(e.n) end
        end
    end
    local ev = d.ev and ns.Events.Get(d.ev)
    if ev then
        local _, list = ns.Events.Signups(d.ev, ev)
        for _, s in ipairs(list) do
            if s.r then pl[s.name] = s.r end
        end
    end
    local n = 0
    for name in pairs(pl) do
        n = n + 1
        if n > 80 or #name > 60 then pl[name] = nil end -- else the whole raid would be refused
    end
    return next(pl) and pl or nil
end

-- Writes the plan of now into the raid. "Not sure" goes into a list of its own, pm:
-- copies older than 1.46.0 refuse the whole raid for a code they do not know.
function Rep.KeepPlan(d)
    local pl, pm = Rep.Snapshot(d) or {}, {}
    for name, code in pairs(pl) do if code == "M" then pm[#pm + 1] = name end end
    for _, name in ipairs(pm) do pl[name] = nil end
    table.sort(pm)
    d.pl, d.pm = next(pl) and pl or nil, pm[1] and pm or nil
end

-- The plan to show: the saved copy for a finished raid, else the plan now.
function Rep.Plan(d)
    if d.st == "done" or d.st == "cancel" then
        local pl = {}
        for name, code in pairs(d.pl or {}) do pl[name] = code end
        for _, name in ipairs(d.pm or {}) do pl[name] = "M" end
        return pl
    end
    return Rep.Snapshot(d) or {}
end

function Rep.HasPlan(d)
    return next(Rep.Plan(d)) ~= nil
end


-- Plan against fact.
-- rows: { name, plan, came, cat } where cat is
--   "ok"      expected and came
--   "warned"  said he would not come, or was not sure, and did not
--   "silent"  expected, did not come, no warning (not bench, not excused)
--   "excused" expected, did not come, on the bench or excused by the lead
--   "extra"   came without being in the plan (or came after "Не смогу")
-- n: counts per cat, expected (S/Y/L, and those not sure who came).
function Rep.PlanFact(d)
    local R = ns.Raids
    local plan = Rep.Plan(d)
    local rows, n = {}, { ok = 0, warned = 0, silent = 0, excused = 0, extra = 0, expected = 0 }
    local seen = {}
    local function Came(name) return R.Presence(d, name) > 0 or R.InRaidNow(d, name) end
    for name, code in pairs(plan) do
        seen[name] = true
        local came = Came(name)
        local cat
        if code == "N" then
            cat = came and "extra" or "warned"
        elseif code == "M" and not came then
            cat = "warned"
        else
            n.expected = n.expected + 1
            if came then cat = "ok"
            elseif R.IsBench(d, name) or R.IsExcused(d, name) then cat = "excused"
            else cat = "silent" end
        end
        n[cat] = n[cat] + 1
        rows[#rows + 1] = { name = name, plan = code, came = came, cat = cat }
    end
    if next(plan) then
        for name in pairs(d.p) do
            if not seen[name] and Came(name) and not R.IsBench(d, name) then
                n.extra = n.extra + 1
                rows[#rows + 1] = { name = name, came = true, cat = "extra" }
            end
        end
    end
    table.sort(rows, function(a, b) return a.name < b.name end)
    return rows, n
end

local function Names(rows, cat)
    local out = {}
    for _, r in ipairs(rows) do if r.cat == cat then out[#out + 1] = r.name end end
    return out
end
Rep.Names = Names

-- One line for the raid card, or nil without a plan.
function Rep.PlanLine(d)
    local rows, n = Rep.PlanFact(d)
    if #rows == 0 then return nil end
    return (Tr["План %d: пришли %d, предупредили %d, без предупреждения %d, вне плана %d"]):format(
        n.expected, n.ok, n.warned, n.silent, n.extra)
end

---------------------------------------------------------------------------
-- Loot and points of the raid
---------------------------------------------------------------------------

-- Items given in the raid: { { name, item text, gp } } in order.
function Rep.Loot(id)
    local list = {}
    for _, r in ns.Sync.Each(ns.Loot.COLL) do
        if r.s == id and r.st == "given" then list[#list + 1] = r end
    end
    table.sort(list, function(a, b) return (a.t or 0) < (b.t or 0) end)
    local out = {}
    for _, r in ipairs(list) do
        local info = ns.LootPrice.Info(r.lk or r.it)
        out[#out + 1] = { name = r.w, item = info and info.name or ("#" .. tostring(r.it)), gp = r.gp or 0, boss = r.en }
    end
    return out
end

-- EP and GP written for the raid (not undone): ep total, players with EP, gp total.
function Rep.Points(id)
    local ep, gp, who = 0, 0, {}
    for opId, d in ns.Sync.Each("ledger") do
        if d.s == id and not ns.EPGP.Undone(opId) and not ns.EPGP.Duplicate(opId) then
            for name, v in pairs(d.pts or {}) do
                if d.ty == "ep" then
                    ep = ep + v
                    who[name] = true
                elseif d.ty == "gp" then
                    gp = gp + v
                end
            end
        end
    end
    local n = 0
    for _ in pairs(who) do n = n + 1 end
    return ep, n, gp
end

---------------------------------------------------------------------------
-- Report
---------------------------------------------------------------------------

local function Kills(d)
    local kills, wipes = 0, 0
    for _, k in ipairs(d.k) do
        if k[3] == 1 then kills = kills + 1 else wipes = wipes + 1 end
    end
    return kills, wipes
end

local function Dur(sec)
    return ns.RaidHistory.Dur(sec)
end

-- The full report (for the copy window).
function Rep.Text(id)
    local d = ns.Raids.Get(id)
    if not d then return "" end
    local lines = { ns.RaidHistory.RaidText(d), "" }
    local rows, n = Rep.PlanFact(d)
    if #rows > 0 then
        lines[#lines + 1] = (Tr["План и факт: ждали %d, пришли %d, предупредили %d, без предупреждения %d, вне плана %d."])
            :format(n.expected, n.ok, n.warned, n.silent, n.extra)
        local function List(title, cat)
            local names = Names(rows, cat)
            if #names > 0 then lines[#lines + 1] = title .. ": " .. table.concat(names, ", ") end
        end
        List(Tr["Не пришли без предупреждения"], "silent")
        List(Tr["Предупредили"], "warned")
        List(Tr["Резерв или уважительно"], "excused")
        List(Tr["Пришли вне плана"], "extra")
        lines[#lines + 1] = ""
    end
    local loot = Rep.Loot(id)
    if #loot > 0 then
        lines[#lines + 1] = Tr["Лут:"]
        for _, l in ipairs(loot) do
            lines[#lines + 1] = ("  %s - %s%s%s"):format(l.item, l.name, l.gp > 0 and (", " .. ns.EPGP.Num(l.gp) .. " GP") or "",
                l.boss and (" (" .. l.boss .. ")") or "")
        end
        lines[#lines + 1] = ""
    end
    local ep, epN, gp = Rep.Points(id)
    if ep > 0 or gp > 0 then
        lines[#lines + 1] = (Tr["Очки: EP %s (%d игрокам), GP %s."]):format(ns.EPGP.Num(ep), epN, ns.EPGP.Num(gp))
    end
    return table.concat(lines, "\n")
end

-- A few short lines for the guild chat (no special characters).
function Rep.ChatLines(id)
    local d = ns.Raids.Get(id)
    if not d then return {} end
    local out = {}
    local kills, wipes = Kills(d)
    out[1] = (Tr["[GuildCrown] Рейд «%s»: %s - %s, %s. Боссов убито: %d%s."]):format(d.n,
        date("%H:%M", d.t0 or d.ps), date("%H:%M", d.t1 or ns.Now()), Dur(ns.Raids.Duration(d)), kills,
        wipes > 0 and (Tr[", вайпов: "] .. wipes) or "")
    local rows, n = Rep.PlanFact(d)
    if #rows > 0 then
        local line = (Tr["По плану пришли %d из %d"]):format(n.ok, n.expected)
        if n.warned > 0 then line = line .. (Tr[", предупредили %d"]):format(n.warned) end
        local silent = Names(rows, "silent")
        if #silent > 0 then line = line .. Tr[". Не пришли без предупреждения: "] .. table.concat(silent, ", ") end
        out[#out + 1] = line .. "."
    else
        local came = 0
        for name in pairs(d.p) do if ns.Raids.Presence(d, name) > 0 then came = came + 1 end end
        out[#out + 1] = (Tr["Участников: %d."]):format(came)
    end
    local loot = Rep.Loot(id)
    local ep, epN = Rep.Points(id)
    if #loot > 0 or ep > 0 then
        local parts = {}
        if #loot > 0 then parts[#parts + 1] = (Tr["Роздано предметов: %d"]):format(#loot) end
        if ep > 0 then parts[#parts + 1] = (Tr["EP начислены %d игрокам"]):format(epN) end
        out[#out + 1] = table.concat(parts, ", ") .. "."
    end
    for i, l in ipairs(out) do out[i] = ns.FitChat(l) end
    return out
end

---------------------------------------------------------------------------
-- An event for a planned raid: players sign up in the Events page.
---------------------------------------------------------------------------

-- Who a raid's sign-up is for, before the level and gear score limits.
function Rep.EventAudience(static)
    return static and ns.Statics.Get(static) and { k = "static", s = static } or { k = "all" }
end

-- aud: the audience with limits; without it the raid's static or the whole guild.
-- allies: who else sees it (core/AllyEvents.lua).
function Rep.CreateEvent(id, aud, allies)
    local d = ns.Raids.Get(id)
    if not d then return false, Tr["Рейд не найден."] end
    if not ns.Raids.CanRun(d) then return false, Tr["Это может только лидер рейда."] end
    if d.ev and ns.Events.Get(d.ev) then return false, Tr["У рейда уже есть событие."] end
    aud = aud or Rep.EventAudience(d.s)
    local ok, err, ev = ns.Events.Save(nil, { title = d.n, kind = "raid", at = d.ps, note = d.note or "", aud = aud, lead = d.lead, allies = allies })
    if not ok then return false, err end
    local ok2, err2 = ns.Raids.SetEvent(id, ev)
    if not ok2 then return false, err2 end
    return true, nil, ev
end

-- Events a raid can be linked to: raid-kind events from a day ago on.
function Rep.EventItems()
    local items = {}
    for _, it in ipairs(ns.Events.List()) do
        local e = it.d
        if e.at > ns.Now() - 86400 then
            items[#items + 1] = { value = it.id, text = ns.Events.WhenText(e.at) .. "  " .. e.title }
        end
    end
    return items
end
