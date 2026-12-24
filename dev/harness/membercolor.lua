-- Names of offline members: the class colour, darker.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
_G.RAID_CLASS_COLORS = { MAGE = { r = 0.4, g = 0.8, b = 1 } }
local R = {
  {"Первый-Realm","Глава",0,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-A"},
  {"Второй-Realm","Рядовой",4,60,"Маг","","","",false,0,"MAGE",0,0,false,false,0,"Player-1-B"},
}
_G.GetNumGuildMembers = function() return #R, 1 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local UI = ns.UI
local on, off = UI.MemberColor(ns.Roster.Get("Первый")), UI.MemberColor(ns.Roster.Get("Второй"))
check("online: the class colour", on[1] == 0.4 and on[2] == 0.8 and on[3] == 1)
check("offline: the same hue, darker", off[3] < 0.7 and math.abs(off[1] / off[3] - 0.4) < 1e-6 and math.abs(off[2] / off[3] - 0.8) < 1e-6)
local fallback = { 1, 0, 0 }
check("not in the guild: the fallback", UI.MemberColor(nil, fallback) == fallback)
check("inline names differ", UI.ColorName("Первый"):sub(1, 10) ~= UI.ColorName("Второй"):sub(1, 10))
check("unknown name is not coloured", UI.ColorName("Чужой") == "Чужой")
print("ERRORS", ERRORS)
