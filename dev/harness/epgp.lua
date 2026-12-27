-- EPGP: ledger, PR, min EP, decay (+ repeat guard), undo, alts, raid award, forged ops, pools.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local E, bad = ns.EPGP, 0
local Ser = LibStub("AceSerializer-3.0")
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local function near(a, b) return math.abs(a - b) < 1e-6 end
local GM, OF, PR = "Гм Фамилия", "Офицер Второй", "Рядовой"
check(E.ICan(), "gm can")
local ok, err = E.Award("ep", { GM, OF }, 100, "")
check(not ok and err:find("причину"), "reason required")
check(E.Award("ep", { GM, OF, PR }, 100, "Старт"), "ep 100")
NOW = NOW + 1; check(E.Award("gp", { GM }, 50, "Шлем"), "gp 50")
local ep, gp, pr = E.Points(GM)
check(ep == 100 and gp == 50 and near(pr, 100 / 150), "gm points")
local rows = E.Standings("")
check(rows[1].name ~= GM and rows[3].name == GM, "gm last by PR")
-- min EP
local c = E.Config(); c.minEP = 150; check(E.SaveConfig(c), "save config")
NOW = NOW + 1; E.Award("ep", { PR }, 60, "Бонус")
rows = E.Standings("")
check(rows[1].name == PR and rows[2].below and rows[3].below, "min EP: only Рядовой above")
c.minEP = 0; E.SaveConfig(c)
-- decay
NOW = NOW + 1
local prev = E.DecayPreview("", 10)
check(near(prev[1].ep2, prev[1].ep * 0.9), "preview")
check(E.Decay("", 10), "decay")
ep, gp = E.Points(GM); check(near(ep, 90) and near(gp, 45), "after decay " .. ep .. " " .. gp)
local ok2, err2 = E.Decay("", 10); check(not ok2 and err2:find("неделю"), "decay once a week")
-- undo decay, then decay again allowed
local did = E.DecayDone("", E.Week())
NOW = NOW + 1; check(E.Undo(did, "ошибся"), "undo decay")
ep = E.Points(GM); check(near(ep, 100), "decay undone")
check(not E.Undo(did), "no double undo")
NOW = NOW + 1; check(E.Decay("", 10), "decay again after undo")
-- undo a gp
local gpid
for id, d in ns.Sync.Each(E.LEDGER) do if d.ty == "gp" then gpid = id end end
NOW = NOW + 1; check(E.Undo(gpid, "не тот"), "undo gp")
ep, gp = E.Points(GM); check(gp == 0, "gp undone")
-- alts: officer is an alt of Рядовой -> points merge
check(E.SetMain(OF, PR), "set main")
check(not E.SetMain(PR, OF), "no circle")
ep = E.Points(OF); local ep2 = E.Points(PR); check(near(ep, ep2) and near(ep2, (100 + 60) * 0.9 + 100 * 0.9), "alt merged " .. ep2)
check(#E.Standings("") == 2, "alt row merged")
check(E.SetMain(OF, nil), "unlink")
check(#E.Standings("") == 3, "unlinked")
-- raid award from a finished session
local t0 = NOW - 7200
ns.Sync.Put("rsess", "s1", { n = "Обитель", m = 3052, z = "Обитель", lead = GM, by = GM, t = t0, ps = t0, pe = t0 + 7200,
  st = "done", t0 = t0, t1 = t0 + 7200, p = { [GM] = "0-7200", [OF] = "1800-7200" }, bench = { PR }, k = { { 1, 100, 1, "А" }, { 2, 5000, 1, "Б" } } })
local aw = E.RaidAward(ns.Raids.Get("s1"))
check(aw[GM].ep == 20 and aw[OF].ep == 15 and aw[PR].ep == 20, "award by config: gm 10+2x5, officer 10+1x5, bench all")
c.late = 5; E.SaveConfig(c)
aw = E.RaidAward(ns.Raids.Get("s1")); check(aw[OF].ep == 10 and aw[OF].why:find("опоздание"), "late penalty when on")
c.late = 0; E.SaveConfig(c)
local okW, errW = E.AwardRaid("s1"); check(not okW and errW:find("загружаются") and not E.RaidAwarded("s1"), "not while the guild data is loading")
NOW = NOW + 31; local okA, _, aid = E.AwardRaid("s1"); check(okA, "award raid " .. tostring(_))
check(not E.AwardRaid("s1"), "award once")
NOW = NOW + 1; E.Undo(aid, "пересчёт"); NOW = NOW + 1; check(E.AwardRaid("s1"), "award again after undo")
-- pools per static
c.pools = "static"; E.SaveConfig(c)
local _, _, sid = ns.Statics.Create({ name = "Основа", size = 10, raid = "" })
check(E.PoolOf({ s = sid }) == sid and E.PoolOf({}) == "", "pool of")
NOW = NOW + 1; E.Award("ep", { GM }, 7, "Статик", sid)
check(E.Points(GM, sid) == 7 and #E.Pools() == 2, "static pool")
-- ledger is immutable and forged ops are refused
local n = ns.Sync.Count(E.LEDGER)
check(not ns.Sync.Delete(E.LEDGER, aid), "no delete")
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "ledger", i = "f1", r = { v = NOW * 1000 + 3, a = PR, d = { ty = "ep", pool = "", pts = { [PR] = 9999 }, kind = "manual", r = "x", by = PR, t = NOW } } }), "GUILD", PR)
check(ns.Sync.Get(E.LEDGER, "f1") == nil, "forged op refused")
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "ledger", i = aid, r = { v = NOW * 1000 + 99, a = GM, d = { ty = "ep", pool = "", pts = { [GM] = 9999 }, kind = "manual", r = "x", by = GM, t = NOW } } }), "GUILD", GM)
check(ns.Sync.Get(E.LEDGER, aid).kind == "raid", "existing op cannot be overwritten")
check(ns.Sync.Count(E.LEDGER) == n, "count")
-- history
local h = E.History({ name = PR, pool = "" })
for _, op in ipairs(h) do print("  ", date("%H:%M:%S", op.d.t), E.OpText(op.d, PR), E.Undone(op.id) and "(отменено)" or "") end
print(E.StandingsText(""))
-- long Cyrillic ids (real session ids are "Имя Фамилия-hex-hex", over 40 bytes)
local longId = "Иванко Петренко-6767e1a2-1f3c"
ns.Sync.Put("rsess", longId, { n = "1", m = 3052, z = "Обитель", s = "Иванко Петренко-6767e000-0001", lead = GM, by = GM, t = t0, ps = t0, pe = t0 + 600,
  st = "done", t0 = t0, t1 = t0 + 600, p = { [GM] = "0-600" }, bench = {}, k = {} })
c.pools = "static"; E.SaveConfig(c)
NOW = NOW + 1; local okL, errL = E.AwardRaid(longId); check(okL, "award with long ids " .. tostring(errL))
-- UI
c.pools = "guild"; E.SaveConfig(c)
ns.OpenMain("raids")
local rv, v = ns.RaidsView, ns.RaidEPGPView
rv.ShowTab("epgp")
print("formula", v.formula:GetText(), "pool shown", v.poolDrop:IsShown())
for _, r in ipairs(v.list.rows) do if r:IsShown() and r.r then print("  ", r.rank:GetText(), r.name:GetText(), r.ep:GetText(), r.gp:GetText(), r.pr:GetText()) end end
for i, r in ipairs(v.ops.rows) do if r:IsShown() and r.op and i <= 4 then print("  op", r.when:GetText(), r.text:GetText()) end end
-- pick two rows and award via the form
v.list.rows[1].pick:GetScript("OnClick")(v.list.rows[1].pick)
v.list.rows[2].pick:GetScript("OnClick")(v.list.rows[2].pick)
print("picked:", v.pickedText:GetText())
v.award:Open(); v.award.amount:SetText("15"); v.award.reason:SetText("Подготовка к рейду")
local before = ns.Sync.Count(E.LEDGER)
v.award.save:GetScript("OnClick")(v.award.save)
check(ns.Sync.Count(E.LEDGER) == before + 1 and v.status:GetText() == "Начислено.", "award from UI")
check(next(v.picked) == nil, "picked cleared")
-- focus a player: ledger shows their history
v.list.rows[1]:GetScript("OnClick")(v.list.rows[1])
print("ledger:", v.ledgerTitle:GetText(), #v.ops.items)
-- decay overlay: already done this week
v.decay:Open(); print("decay:", v.decay.status:GetText(), v.decay.save:IsShown())
-- alts overlay by first name
v.alts:Open(); v.alts.alt:SetText("Офицер"); v.alts.main:SetText("гм")
v.alts.link:GetScript("OnClick")(v.alts.link)
check(E.Main(OF) == GM, "alt linked from UI by first names " .. tostring(v.alts.status:GetText()))
-- settings overlay
v.settings:Open(); v.settings.boxes.base:SetText("50"); v.settings.save:GetScript("OnClick")(v.settings.save)
check(E.Config().base == 50, "settings saved")
v.settings:Open(); v.settings.boxes.decay:SetText("99"); v.settings.save:GetScript("OnClick")(v.settings.save)
check(E.Config().decay == 10 and v.settings.status:GetText() ~= "", "bad settings refused")
-- undo from the ledger menu
local row = v.ops.rows[1]
print("menu on", row.text:GetText())
-- raid card: award button hidden (already awarded)
rv.OpenRaid("s1")
check(not rv.buttons.award:IsShown(), "award button hidden after award")
-- «Начислить очки» on the raid card: the amount is filled in, one click awards it
c = E.Config(); c.epRaid, c.epBoss, c.late, c.early, c.pools = 20, 5, 0, 0, "guild"; E.SaveConfig(c)
ns.Sync.Put("rsess", "s3", { n = "УБРС", m = 0, z = "", lead = GM, by = GM, t = t0, ps = t0, pe = t0 + 7200,
  st = "done", t0 = t0, t1 = t0 + 7200, p = { [GM] = "0-7200", [OF] = "1800-7200" }, bench = {}, k = { { 1, 100, 1, "А" }, { 2, 5000, 1, "Б" } } })
rv.OpenRaid("s3")
check(rv.buttons.award:IsShown() and not rv.award:IsShown(), "award button")
rv.buttons.award:GetScript("OnClick")(rv.buttons.award)
local aw3 = rv.award
check(aw3:IsShown() and aw3.amount:GetText() == "30", "default 20 + 2 x 5: " .. tostring(aw3.amount:GetText()))
check(aw3.info:GetText():find("2, всего 55 EP", 1, true) and aw3.info:GetText():find(OF .. " 25", 1, true), "preview " .. aw3.info:GetText())
for _, t in ipairs({ "", "0", "-5", "абв", "nan", "1000000" }) do
  aw3.amount:SetText(t); aw3.save:GetScript("OnClick")(aw3.save)
  check(not E.RaidAwarded("s3") and aw3.status:GetText() ~= "", "refused: " .. t)
end
NOW = NOW + 1; aw3.amount:SetText("40"); aw3.save:GetScript("OnClick")(aw3.save)
local given = ns.Sync.Get(E.LEDGER, E.RaidAwarded("s3") or "")
check(given and given.pts[GM] == 40 and given.pts[OF] == 35, "own amount given")
check(not aw3:IsShown() and not rv.buttons.award:IsShown(), "window and button gone")
rv.buttons.award:GetScript("OnClick")(rv.buttons.award)
aw3.setup:GetScript("OnClick")(aw3.setup)
check(rv.tab == "epgp" and v.settings:IsShown() and not aw3:IsShown(), "to the settings")
v.picked = {}; v.award:Open()
check(v.award.amount:GetText() == "20" and v.award.reason:GetText() ~= "", "the EPGP tab's form is filled in too")
-- the same thing given by two officers before their copies met: the earliest counts
do
  v.award:Hide()
  E.SetMain(OF, nil)
  local can = ns.Perms.Can
  ns.Perms.Can = function(n, k) if n == OF and k == "epgp" then return true end return can(n, k) end
  local function From(id, d)
    d.by, d.pool = OF, d.pool or ""
    FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "ledger", i = id, r = { v = NOW * 1000 + 5, a = OF, d = d } }), "GUILD", OF)
    check(ns.Sync.Get(E.LEDGER, id), "came: " .. id)
  end
  ns.Sync.Put("rsess", "s4", { n = "Двойной", m = 0, z = "", lead = GM, by = GM, t = t0, ps = t0, pe = t0 + 7200,
    st = "done", t0 = t0, t1 = t0 + 7200, p = { [GM] = "0-7200" }, bench = {}, k = {} })
  NOW = NOW + 100
  local ep0, gp0 = E.Points(GM)
  local _, _, mine = E.AwardRaid("s4", 25)
  check(near(E.Points(GM), ep0 + 25), "mine counts while it is the only one")
  From("d1", { ty = "ep", kind = "raid", s = "s4", pts = { [GM] = 30 }, r = "Рейд", t = NOW - 50 })
  check(near(E.Points(GM), ep0 + 30), "the earlier one counts, once " .. E.Points(GM))
  check(E.RaidAwarded("s4") == "d1" and E.Duplicate(mine) == "d1" and not E.Duplicate("d1"), "mine is the repeat")
  check(ns.RaidReport.Points("s4") == 30, "the report counts it once")
  v.focus = nil; v.Refresh()
  local seen
  for _, r in ipairs(v.ops.rows) do if r.op and r.op.id == mine then
    seen = r.text:GetText():find("повтор", 1, true)
  end end
  check(seen, "marked in the ledger")
  NOW = NOW + 1; check(E.Undo(mine, "повтор") and near(E.Points(GM), ep0 + 30), "undoing the repeat changes nothing")
  From("d2", { ty = "ep", kind = "raid", s = "s4", pts = { [GM] = 30 }, r = "Рейд", t = NOW })
  NOW = NOW + 1; check(E.Undo("d1", "x") and near(E.Points(GM), ep0) and not E.RaidAwarded("s4"), "undoing the award takes its repeats too")
  NOW = NOW + 1; check(E.AwardRaid("s4", 10) and near(E.Points(GM), ep0 + 10), "and it can be given again")
  -- GP for one item
  E.ChargeLoot("loot1", GM, 40, 1, "Шлем")
  From("g1", { ty = "gp", kind = "loot", ref = "loot1", pts = { [GM] = 40 }, r = "Шлем", t = NOW + 2 })
  local _, gp1 = E.Points(GM); check(near(gp1, gp0 + 40), "GP for an item once")
  -- the decay of a week
  local week, eb = "2030-01", E.Points(GM)
  From("w1", { ty = "decay", pct = 10, per = week, t = NOW + 3 })
  From("w2", { ty = "decay", pct = 10, per = week, t = NOW + 4 })
  check(near(E.Points(GM), eb * 0.9), "one decay a week")
  -- by hand the same can be given again and again
  local em = E.Points(GM)
  NOW = NOW + 10; E.Award("ep", { GM }, 5, "Бонус"); E.Award("ep", { GM }, 5, "Бонус")
  check(near(E.Points(GM), em + 10), "manual awards are never repeats")
  ns.Perms.Can = can
end
print("ERRORS", bad + (ERRORS or 0))
