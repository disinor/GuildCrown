-- Players outside the guild: no EP, not in the finished raid's list nor in the
-- standings. And tooltips without a title or a body.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local E, bad = ns.EPGP, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local GM, OF, GUEST = "Гм Фамилия", "Офицер Второй", "Чужой Игрок"
local t0 = NOW - 7200
local function raid(st) return { n = "УБРС", m = 0, z = "", lead = GM, by = GM, t = t0, ps = t0, pe = t0 + 3600, st = st,
  t0 = t0, t1 = st == "done" and t0 + 3600 or nil, p = { [GM] = "0-3600", [OF] = "0-3600", [GUEST] = "0-3600" }, bench = {}, k = {} } end
ns.Sync.Put("rsess", "s1", raid("done"))
ns.Sync.Put("rsess", "s2", raid("pause"))
local aw = E.RaidAward(ns.Raids.Get("s1"))
check(aw[GM] and aw[OF] and not aw[GUEST], "no EP for a guest")
NOW = NOW + 31 -- the guild data has settled
check(E.AwardRaid("s1"), "award")
for _, d in ns.Sync.Each(E.LEDGER) do check(d.pts[GM] and not d.pts[GUEST], "ledger without the guest") end
-- points given to a guest earlier are not shown
NOW = NOW + 1; check(E.Award("ep", { GUEST }, 10, "раньше"), "old award")
check(#E.Standings("") == 2, "standings: members only")
-- ... unless it is an alt of a member, or the alt is the member
ns.Sync.Put(E.ALTS, GUEST, { main = OF })
check(E.RaidAward(ns.Raids.Get("s1"))[GUEST] ~= nil, "a member's alt counts")
ns.Sync.Delete(E.ALTS, GUEST)
ns.Sync.Put(E.ALTS, OF, { main = GUEST })
check(#E.Standings("") == 2, "row stays while an alt is in the guild")
ns.Sync.Delete(E.ALTS, OF)
-- the page
ns.OpenMain("raids")
local function names()
  local set, n = {}, 0
  for _, p in ipairs(ns.RaidsView.people.items) do set[p.name] = true n = n + 1 end
  return set, n
end
ns.RaidsView.OpenRaid("s1")
local set, n = names()
check(n == 2 and not set[GUEST], "finished raid: members only")
check(ns.RaidsView.counts:GetText():find("Не из гильдии: 1", 1, true), "guests counted")
ns.RaidsView.OpenRaid("s2")
check(names()[GUEST], "a raid under way shows everyone")
-- tooltips
local got
GameTooltip.SetText = function(_, t) got = t end
local line
GameTooltip.AddLine = function(_, t) line = t end
local f = CreateFrame("Frame")
ns.UI.Tooltip(f, function() return nil end, function() return "текст" end)
f:GetScript("OnEnter")(f)
check(got == "GuildCrown" and line == "текст", "no title: the addon's name, not a function")
got, line = nil, nil
f = CreateFrame("Frame")
ns.UI.Tooltip(f, function() return "имя" end, function() return nil end)
f:GetScript("OnEnter")(f)
check(got == "имя" and line == nil, "no body: title only")
got = nil
f = CreateFrame("Frame")
ns.UI.Tooltip(f, function() return nil end, function() return nil end)
f:GetScript("OnEnter")(f)
check(got == nil, "nothing to say: no tooltip")
print("ERRORS", bad + (ERRORS or 0))
