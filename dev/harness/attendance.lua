-- Attendance from finished raids: shares, bosses, late/early, bench, excused, statics, periods, filters.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local A, H, bad = ns.Attendance, ns.RaidHistory, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local me = ns.PlayerName()
-- a static: GM, officer, private
local ok, err, sid = ns.Statics.Create({ name = "Основа", size = 10, raid = "Обитель" })
check(ok, "static " .. tostring(err))
ns.Statics.Place(sid, "Гм Фамилия", 1); ns.Statics.Place(sid, "Офицер Второй", 2); ns.Statics.Place(sid, "Рядовой", 3)
local function Raid(id, daysAgo, rec)
  local t0 = NOW - daysAgo * 86400
  local d = { n = rec.n or "Обитель", m = 3052, z = "Обитель", s = rec.s, lead = me, by = me, t = t0 - 100,
    ps = t0, pe = t0 + 7200, st = "done", t0 = t0, t1 = t0 + 7200, p = rec.p, bench = rec.bench or {}, k = rec.k or {}, ex = rec.ex }
  check(ns.Sync.Put("rsess", id, d), "put " .. id)
end
-- raid 1 (2 days ago, from the static, 2 h): GM all, officer late 30 min and left 20 min early, private absent
Raid("r1", 2, { s = sid, p = { ["Гм Фамилия"] = "0-7200", ["Офицер Второй"] = "1800-6000" },
  k = { { 3491, 1000, 1, "Хладовой" }, { 3483, 2000, 0, "Купель" }, { 3483, 2500, 1, "Купель скорби" } } })
-- raid 2 (10 days ago): GM half (3600 of 7200 = 50% -> counts), private on bench, officer excused
Raid("r2", 10, { s = sid, p = { ["Гм Фамилия"] = "0-3600" }, bench = { "Рядовой" }, ex = { "Офицер Второй" },
  k = { { 3491, 600, 1, "Хладовой" }, { 3484, 5000, 1, "Аметракс" } } })
-- raid 3 (40 days ago, no static): only the officer, 20 min -> below 50%
Raid("r3", 40, { n = "Ониксия", p = { ["Офицер Второй"] = "0-1200" } })

local rows, n = A.Summary(A.Range(30))
local by = {} for _, r in ipairs(rows) do by[r.name] = r end
print("raids in 30 days", n)
for _, r in ipairs(rows) do print(r.name, r.attended .. "/" .. r.raids, H.Pct(r.raidPct), H.Pct(r.timePct), H.Pct(r.bossPct), "late", r.late, "early", r.early, "bench", r.bench, "ex", r.excused) end
check(n == 2, "two raids in 30 days")
local gm, of, pr = by["Гм Фамилия"], by["Офицер Второй"], by["Рядовой"]
check(gm.attended == 2 and gm.raids == 2 and gm.raidPct == 1, "gm raids")
check(math.abs(gm.timePct - 0.75) < 0.001, "gm time 75%")
check(gm.kills == 3 and gm.killsTotal == 4, "gm bosses 3/4 (missed Аметракс)")
check(of.raids == 1 and of.excused == 1 and of.attended == 1, "officer: excused raid left out")
check(of.late == 1 and of.early == 1, "officer late and early")
check(of.kills == 1 and of.killsTotal == 2, "officer bosses: was there for Купель only")
check(pr.raids == 2 and pr.attended == 1 and pr.missed == 1 and pr.bench == 1, "private: missed one, bench one")
-- rules: bench does not count
check(A.SaveRules({ share = 50, late = 15, early = 15, bench = false, excused = true }), "save rules")
rows = A.Summary(A.Range(30)); for _, r in ipairs(rows) do by[r.name] = r end
check(by["Рядовой"].attended == 0, "bench not counted when switched off")
A.SaveRules(A.DEFAULTS)
-- all time: officer has raid 3 below the share
rows, n = A.Summary(A.Range(0)); for _, r in ipairs(rows) do by[r.name] = r end
check(n == 3 and by["Офицер Второй"].raids == 2 and by["Офицер Второй"].attended == 1, "all time")
-- a member without rights cannot change the rules
local Ser = LibStub("AceSerializer-3.0")
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "rcfg", i = "att", r = { v = NOW * 1000 + 9, a = "Рядовой", d = { share = 1, late = 0, early = 0, bench = true, excused = true } } }), "GUILD", "Рядовой")
check(A.Rules().share == 50, "forged rules refused")
-- history filters
check(#H.List(0, math.huge, { player = "Рядовой" }) == 1, "filter player (bench counts)")
check(H.RaidText(ns.Raids.Get("r1")):find("Рядовой %- 0 мин %(0%%%), боссов 0/2, не пришёл") ~= nil, "absent static member in the raid text")
check(#H.List(0, math.huge, { boss = 3484 }) == 1, "filter boss")
check(#H.List(0, math.huge, { static = sid }) == 2, "filter static")
check(#H.List(0, math.huge, { map = 3052 }) == 3, "filter map")
check(#H.Bosses(H.List(0, math.huge)) == 3, "bosses list")
print(H.RaidText(ns.Raids.Get("r1")))
print(H.SummaryText(A.Summary(A.Range(30))))
print("ERRORS", bad + (ERRORS or 0))
-- UI
ns.OpenMain("raids")
local v, att, hist = ns.RaidsView, ns.RaidAttView, ns.RaidHistView
v.ShowTab("attendance")
print("summary:", att.summary:GetText())
for _, r in ipairs(att.list.rows) do if r:IsShown() and r.p then local c = r.cells
  print("  ", c.name:GetText(), c.raids:GetText(), c.raidPct:GetText(), c.timePct:GetText(), c.bossPct:GetText(), c.late:GetText(), c.early:GetText(), c.bench:GetText(), c.excused:GetText()) end end
check(att.rows[1].name == "Гм Фамилия", "sorted by raid %")
att.headers.name:GetScript("OnClick")(); check(att.rows[1].name == "Гм Фамилия" and att.rows[3].name == "Рядовой", "sort by name asc")
-- own period
att.period.days = -1; att.period.from:SetText("01.01.2020"); att.period.to:SetText(""); att.Refresh()
check(att.count == 3, "own period all " .. tostring(att.count))
att.period.from:SetText("ерунда"); att.Refresh(); check(att.list.items[1] == nil, "bad period shows nothing")
att.period.days = 30; att.Refresh()
-- rules frame
att.rules:Open(); check(att.rules:IsShown(), "rules open")
-- row click -> history filtered by player
att.list.rows[1]:GetScript("OnClick")(att.list.rows[1])
check(v.tab == "history" and hist.filter.player ~= nil, "to history")
print("history:", hist.count:GetText(), "player", hist.filter.player)
for _, r in ipairs(hist.list.rows) do if r:IsShown() and r.item then print("  ", r.date:GetText(), r.name:GetText(), r.zone:GetText(), r.dur:GetText(), r.people:GetText(), r.bosses:GetText(), r.mine:GetText()) end end
hist.filter = { boss = 3484 }; hist.Refresh(); check(#hist.items == 1, "boss filter in UI")
hist.list.rows[1]:GetScript("OnClick")(hist.list.rows[1]); check(v.tab == "sessions" and v.selected == "r2", "open raid card")
local shown = {} for k, b in pairs(v.buttons) do if b:IsShown() then shown[#shown + 1] = k end end table.sort(shown) print("buttons on done raid", table.concat(shown, " "))
for _, r in ipairs(v.people.rows) do if r:IsShown() and r.p then print("  ", r.name:GetText(), r.time:GetText(), r.state:GetText()) end end
print("ERRORS2", bad + (ERRORS or 0))
