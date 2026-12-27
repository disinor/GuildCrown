-- "Объявить сбор": who is asked, four first, then a raid and the rest.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local bad = 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local R, Ga = ns.Raids, ns.RaidGather
IN_RAID, GROUP_N = false, 0
local asked, converted, timers = {}, 0, {}
C_PartyInfo.InviteUnit = function(n) asked[#asked + 1] = n end
C_PartyInfo.ConvertToRaid = function() converted = converted + 1 end
C_Timer.After = function(_, fn) timers[#timers + 1] = fn end

-- The list, from a plan
local realPlan, realGet, realNames = ns.RaidReport.Plan, ns.Roster.Get, ns.Loot.GroupNames
local d = { bench = { "Резервный" }, p = {}, k = {}, n = "Тест", st = "plan" }
local online = { ["Да"] = true, ["Поздно"] = true, ["Состав"] = true, ["Нет"] = true, ["Может"] = true, ["Резервный"] = true, ["Тут"] = true }
ns.RaidReport.Plan = function() return { ["Да"] = "Y", ["Поздно"] = "L", ["Состав"] = "S", ["Нет"] = "N", ["Может"] = "M",
    ["Резервный"] = "Y", ["Тут"] = "Y", ["Спит"] = "Y", [ns.PlayerName()] = "Y" } end
ns.Roster.Get = function(n) return { name = n, fullName = n .. "-Р", online = online[n] } end
ns.Loot.GroupNames = function() return { ["Тут"] = "party1" } end
local names, off, unsure = Ga.List(d)
check(table.concat(names, ",") == "Да-Р,Поздно-Р,Состав-Р", "list " .. table.concat(names, ","))
check(off == 1 and unsure == 1, "offline and unsure " .. off .. unsure)

-- Ten players, nobody in the group
local plan = {}
for i = 0, 9 do plan["И" .. i] = "Y"; online["И" .. i] = true end
ns.RaidReport.Plan = function() return plan end
local ok, n = Ga.Start(d)
check(ok and n == 10 and #asked == 4 and converted == 0, "four first " .. #asked)
timers[1]()
check(#asked == 8, "nobody came: the next four " .. #asked)
GROUP_N = 2; FireEvent("GROUP_ROSTER_UPDATE")
check(converted == 1 and #asked == 8, "somebody came: to a raid")
IN_RAID = true; FireEvent("GROUP_ROSTER_UPDATE")
check(#asked == 10, "the rest " .. #asked)
local seen = {}; for _, a in ipairs(asked) do check(not seen[a], "twice " .. a); seen[a] = true end
FireEvent("GROUP_ROSTER_UPDATE"); for _, t in ipairs(timers) do t() end
check(#asked == 10, "over")
-- Not the leader
_G.UnitIsGroupLeader = function() return false end
check(not Ga.Start(d) and #asked == 10, "only the leader")
_G.UnitIsGroupLeader = function() return true end
ns.RaidReport.Plan, ns.Roster.Get, ns.Loot.GroupNames = realPlan, realGet, realNames

-- The button
IN_RAID, GROUP_N = false, 0
local now = NOW + 3600
local s, err, id = R.Save(nil, { name = "Кнопка", map = 3052, ps = now, pe = now + 3600, note = "" })
check(s, err)
ns.OpenMain("raids"); ns.RaidsView.OpenRaid(id)
local v = ns.RaidsView
check(v.gather:IsShown(), "shown for the lead")
plan = {}; for _, m in ipairs(ns.Roster.list) do plan[m.name] = "Y"; m.online = true end
ns.RaidReport.Plan = function() return plan end
local box; ChatFrameUtil.OpenChat = function(t) box = t end
asked = {}
v.gather:GetScript("OnClick")(v.gather)
check(#asked == 0, "asks first")
local c = ns.UI.ConfirmFrame(); c.yes:GetScript("OnClick")(c.yes)
check(#asked > 0 and box and box:find("Кнопка", 1, true), "invites and the text in the chat box")
ns.RaidReport.Plan = realPlan
R.Cancel(id); v.OpenRaid(id)
check(not v.gather:IsShown(), "not for a cancelled raid")
print("ERRORS", bad + (ERRORS or 0))
