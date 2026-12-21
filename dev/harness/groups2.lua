local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local R = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","Оргриммар","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Рядовой-Realm","Рядовой",4,24,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
}
_G.GetNumGuildMembers = function() return #R, 2 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.UnitLevel = function() return 60 end
_G.GetNumGroupMembers = function() return GROUP_N or 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local G = ns.Groups
print("post wsg", G.Post({ m = "L", d = "wsg", r = "HD", x = "" }))
print("chat:", G.ChatText())
print("bg filter", #G.List({ kind = "bg" }), "dungeon filter", #G.List({ kind = "dungeon" }), "level 60", #G.List({ level = 60 }))
GROUP_N = 5; IN_RAID = false; FireEvent("GROUP_ROSTER_UPDATE"); RunTimers()
print("after 5: post", G.Mine() ~= nil, "raid", IN_RAID, "n", G.Mine().n)
GROUP_N = 10; FireEvent("GROUP_ROSTER_UPDATE"); RunTimers(); print("after 10:", G.Mine())
ns.OpenMain("groups"); print("ERRORS", ERRORS or 0)
