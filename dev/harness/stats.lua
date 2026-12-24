local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
R = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","Оргриммар","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Офицер Второй-Realm","Офицер",1,60,"Маг","Оргриммар","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {"Рядовой-Realm","Рядовой",4,24,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
}
for i = 1, 6 do R[#R+1] = {"Боец"..i.."-Realm","Рядовой",4,60,"Воин","","","",i<4,0,"WARRIOR",0,0,false,false,0,"Player-1-B"..i} end
_G.GetNumGuildMembers = function() return #R, 3 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.UnitLevel = function() return 60 end
_G.GetNumGroupMembers = function() return GROUP_N or 0 end
_G.IsInInstance = function() return INST ~= nil, INST end
_G.GetInstanceInfo = function() return "Курганные глубины", "raid" end
_G.GetRaidRosterInfo = function(i) local r = RAID[i]; return r.n, r.rank or 0, r.g or 1 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local S = ns.Stats
RunTimers()  -- sample + compare (first snapshot)
print("online day", ns.Sync.Get("online", date("!%Y%m%d", NOW) .. "|Гм Фамилия").h[tonumber(date("!%H", NOW)) + 1])
NOW = NOW + 200; S.CompareRoster(); print("snapshot first run, members recs:", ns.Sync.Count("members"))
-- someone joins, someone leaves
table.remove(R, 9); R[#R+1] = {"Новенький-Realm","Новичок",4,10,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-NEW"}
FireEvent("GUILD_ROSTER_UPDATE")
local j, l = S.Changes(); print("joined", #j, j[1] and j[1].name, "left", #l, l[1] and l[1].name)
-- raid: 6 guild members in raid instance, I'm leader
INST = "raid"; IN_RAID = true; GROUP_N = 7
RAID = { { n = "Гм Фамилия", rank = 2 }, { n = "Офицер Второй" }, { n = "Рядовой" }, { n = "Боец1" }, { n = "Боец2" }, { n = "Боец3" }, { n = "Чужой" } }
S.RaidTick(); NOW = NOW + 60; S.RaidTick()
local list = S.RaidList(); print("raids", #list, list[1] and list[1].d.z, list[1] and #list[1].d.p)
-- officer's duplicate record same day same zone
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "raids", i = "o1", r = { v = NOW*1000+5, a = "Офицер Второй", d = { t = NOW, e = NOW, z = "Курганные глубины", p = { "Офицер Второй", "Боец4" }, by = "Офицер Второй" } } }), "GUILD", "Офицер Второй")
local rows, rc, ec = S.Attendance()
for _, r in ipairs(rows) do if r.raid > 0 then io.write(r.name, "=", r.raid, " ") end end print("| distinct raids", rc.raid, rc.party, rc.pvp)
-- dungeon: party of me + Рядовой (first name only from UnitName)
INST = "party"; IN_RAID = false; GROUP_N = 2; NOW = NOW + 3600
_G.UnitExists = function(u) return u == "party1" end
_G.UnitName = function(u) if u == "party1" then return "Рядовой" end return PLAYER end
_G.UnitIsGroupLeader = function(u) return u == "player" end
ns.Stats.RaidTick()
-- BG with 3 guildies, random leader
INST = "pvp"; IN_RAID = true; GROUP_N = 4; NOW = NOW + 3600
RAID = { { n = "Чужой", rank = 2 }, { n = "Гм Фамилия" }, { n = "Боец1" }, { n = "Боец2" } }
ns.Stats.RaidTick()
rows, rc = S.Attendance(); print("runs", rc.raid, rc.party, rc.pvp)
for _, r in ipairs(rows) do if r.name == "Рядовой" or r.name == "Боец1" or r.name == "Гм Фамилия" then print(r.name, r.raid, r.party, r.pvp) end end
-- event in the past with answers
local ok, _, eid = ns.Events.Save(nil, { title = "Хиджал", kind = "raid", at = NOW + 60, note = "", aud = { k = "all" } })
ns.Events.Answer(eid, "Гм Фамилия", "Y"); NOW = NOW + 120
rows = S.Attendance(); for _, r in ipairs(rows) do if r.name == "Гм Фамилия" or r.name == "Рядовой" then print(r.name, r.Y, r.silent, r.invited) end end
ns.OpenMain("stats"); local v = ns.StatsView
print("cards", v.cards.avg:GetText(), v.cards.peak:GetText(), v.cards.joined:GetText(), v.cards.left:GetText(), v.cards.raids:GetText())
print("note", v.chartNote:GetText()); print("act", v.seenPart.text:GetText(), v.awayPart.text:GetText()); v.periodPick:GetScript("OnClick")(v.periodPick); v.periodPick.buttons[2]:GetScript("OnClick")(v.periodPick.buttons[2]); print("act3", v.seenPart.text:GetText(), v.awayPart.text:GetText())
print("ERRORS", ERRORS or 0)
