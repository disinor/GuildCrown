-- GuildCrown raid history: filters over finished raids and plain-text export
-- (shown in a copy window: the game has no other way to hand text out).

local _, ns = ...
local Tr = ns.Tr

local H = {}
ns.RaidHistory = H

local function Dur(sec)
    local m = math.floor(sec / 60)
    if m < 60 then return m .. Tr[" мин"] end
    return (Tr["%d ч %02d мин"]):format(math.floor(m / 60), m % 60)
end
H.Dur = Dur

function H.Kills(d)
    local n = 0
    for _, k in ipairs(d.k) do if k[3] == 1 then n = n + 1 end end
    return n
end

-- f: { player = name, static = id, map = mapID, boss = encounterID } (any may be nil)
function H.Matches(d, f)
    if f.static and d.s ~= f.static then return false end
    if f.map and d.m ~= f.map then return false end
    if f.player then
        local found = d.p[f.player] ~= nil or ns.Raids.IsBench(d, f.player) or ns.Raids.IsExcused(d, f.player)
        if not found then return false end
    end
    if f.boss then
        local killed = false
        for _, k in ipairs(d.k) do if k[1] == f.boss and k[3] == 1 then killed = true end end
        if not killed then return false end
    end
    return true
end

function H.List(from, to, f)
    local out = {}
    for _, item in ipairs(ns.Attendance.Raids(from, to)) do
        if H.Matches(item.d, f or {}) then out[#out + 1] = item end
    end
    return out
end

-- Bosses killed in the raids of the list: { { id, name } } in kill order of first sight.
function H.Bosses(list)
    local seen, out = {}, {}
    for _, item in ipairs(list) do
        for _, k in ipairs(item.d.k) do
            if k[3] == 1 and not seen[k[1]] then
                seen[k[1]] = true
                out[#out + 1] = { id = k[1], name = ns.Data.BossName(k[1], k[4]) }
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------

function H.LineText(d)
    local count = 0
    for _ in pairs(d.p) do count = count + 1 end
    local raid = d.m ~= 0 and ns.Data.Raid(d.m)
    return (Tr["%s | %s | %s | %s | лидер %s | игроков %d | боссы %d%s"]):format(
        date("%d.%m.%Y %H:%M", d.t0), d.n, d.z ~= "" and ns.Data.PlaceName(d.z) or "-", Dur(ns.Raids.Duration(d)), d.lead, count,
        H.Kills(d), raid and ("/" .. #raid.bosses) or "")
end

function H.ListText(list, title)
    local lines = { title or Tr["Журнал рейдов"], "" }
    for _, item in ipairs(list) do lines[#lines + 1] = H.LineText(item.d) end
    if #list == 0 then lines[#lines + 1] = Tr["Рейдов нет."] end
    return table.concat(lines, "\n")
end

function H.RaidText(d)
    local R = ns.Raids
    local lines = { H.LineText(d), "" }
    if d.note and d.note ~= "" then lines[#lines + 1] = Tr["Заметка: "] .. d.note end
    local kills = {}
    for _, k in ipairs(d.k) do
        kills[#kills + 1] = ("%s %s%s"):format(date("%H:%M", d.t0 + k[2]), ns.Data.BossName(k[1], k[4]),
            k[3] == 1 and "" or Tr[" (вайп)"])
    end
    lines[#lines + 1] = Tr["Боссы: "] .. (#kills > 0 and table.concat(kills, ", ") or Tr["нет"])
    lines[#lines + 1] = ""
    local total = R.Duration(d)
    local facts = ns.Attendance.RaidFacts(d)
    local names = {}
    for name in pairs(facts) do names[#names + 1] = name end
    table.sort(names, function(a, b)
        local pa, pb = R.Presence(d, a), R.Presence(d, b)
        if pa ~= pb then return pa > pb end
        return a < b
    end)
    for _, name in ipairs(names) do
        local sec = R.Presence(d, name)
        local f = facts[name] or {}
        local tags = {}
        if R.IsBench(d, name) then tags[#tags + 1] = Tr["резерв"] end
        if R.IsExcused(d, name) then tags[#tags + 1] = Tr["уважительно"] end
        if f.late and not f.bench then tags[#tags + 1] = Tr["опоздал"] end
        if f.early and not f.bench then tags[#tags + 1] = Tr["ушёл раньше"] end
        local unsure = false
        for _, who in ipairs(d.pm or {}) do unsure = unsure or who == name end
        if sec == 0 and not R.IsBench(d, name) and not R.IsExcused(d, name) then
            tags[#tags + 1] = (d.pl and d.pl[name] == "N") and Tr["не пришёл, предупредил"]
                or unsure and Tr["не пришёл, не был уверен"] or Tr["не пришёл"]
        end
        lines[#lines + 1] = (Tr["%s - %s (%d%%), боссов %d/%d%s"]):format(name, Dur(sec),
            total > 0 and math.floor(sec / total * 100 + 0.5) or 0, f.kills or 0, f.killsTotal or H.Kills(d),
            #tags > 0 and (", " .. table.concat(tags, ", ")) or "")
    end
    return table.concat(lines, "\n")
end

local function Pct(v)
    return v and (math.floor(v * 100 + 0.5) .. "%") or "-"
end
H.Pct = Pct

function H.SummaryText(rows, raidCount, title)
    local lines = { title or Tr["Посещаемость"], (Tr["Рейдов: %d"]):format(raidCount), "",
        Tr["Игрок | рейды | % рейдов | % времени | % боссов | опоздания | ушёл раньше | резерв | уважительно"] }
    for _, p in ipairs(rows) do
        lines[#lines + 1] = ("%s | %d/%d | %s | %s | %s | %d | %d | %d | %d"):format(p.name, p.attended, p.raids,
            Pct(p.raidPct), Pct(p.timePct), Pct(p.bossPct), p.late, p.early, p.bench, p.excused)
    end
    return table.concat(lines, "\n")
end
