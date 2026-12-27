-- A raid goes on days later: from a pause, and after it was finished.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local R, bad = ns.Raids, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local ME, DAY = "Гм Фамилия", 86400
local function New(name) local _, err, id = R.Save(nil, { name = name, map = 3052, ps = NOW + 60, pe = NOW + 3660, note = "" }); check(id, err) return id end
local a, b = New("Первый"), New("Второй")
check(R.Start(a), "start")
local t0 = R.Get(a).t0
NOW = NOW + 1000; FireEvent("ENCOUNTER_END", 3491, "Хладовой", 0, 10, 1)
check(R.Pause(a), "pause")

-- Two days later, with a relog and another raid in between
NOW = NOW + DAY; R.Restore()
check(R.Get(a).st == "pause", "still paused after a relog")
check(R.Start(b), "another raid while the first is paused")
check(R.MyActive() == b and R.Active().id == b, "the live one is tracked")
check(not R.Resume(a), "not two live raids")
check(R.SetEvent(a, nil) and R.Active().id == b, "a change to the paused one keeps the live one tracked")
NOW = NOW + 600; R.Tick()
check(R.Finish(b), "finish the second"); NOW = NOW + DAY; R.Tick()
check(R.Resume(a), "resume two days later")
NOW = NOW + 500; R.Tick()
check(R.Duration(R.Get(a)) == 1500, "the days are not counted " .. R.Duration(R.Get(a)))
check(R.Finish(a), "finish")

-- Finished by mistake: on again three days later, through the button
NOW = NOW + 3 * DAY
ns.OpenMain("raids"); ns.RaidsView.OpenRaid(a)
local v = ns.RaidsView
check(v.buttons.reopen:IsShown() and not v.buttons.resume:IsShown(), "the button on a finished raid")
v.buttons.reopen:GetScript("OnClick")(v.buttons.reopen)
local c = ns.UI.ConfirmFrame(); c.yes:GetScript("OnClick")(c.yes)
local d = R.Get(a)
check(d.st == "live" and not d.t1 and #d.k == 1 and d.t0 == t0, "on again with its bosses")
check(R.Valid(d), "valid for the other copies")
NOW = NOW + 500; R.Tick(); check(R.Finish(a), "finish again")
d = R.Get(a)
check(R.Duration(d) == 2000 and R.Presence(d, ME) == 2000, "only the played time " .. R.Duration(d) .. " " .. R.Presence(d, ME))

-- Not after the points were given
local real = ns.EPGP.RaidAwarded
ns.EPGP.RaidAwarded = function() return "x" end
check(not R.Reopen(a) and R.Get(a).st == "done", "points given: refused")
ns.EPGP.RaidAwarded = real

-- The guild master goes on with a raid of another lead: tracked by the lead's client only
check(ns.Perms.Can("Офицер Второй", "raids"), "the officer may lead")
check(R.SetLead(a, "Офицер Второй"), "hand over")
local before = R.Get(a).p[ME]
check(R.Reopen(a) and R.Get(a).p[ME] == before and R.Active() == nil, "the master's own group is not written")
-- and the lead's client picks it up by itself
check(R.SetLead(a, ME), "back")
R.Tick()
check(R.Active() and R.Active().id == a and R.Get(a).p[ME]:sub(-1) == "-", "picked up")
print("ERRORS", bad + (ERRORS or 0))
