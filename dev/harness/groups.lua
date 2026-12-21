local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
local R = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","Оргриммар","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Офицер Второй-Realm","Офицер",1,25,"Маг","Оргриммар","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {"Рядовой-Realm","Рядовой",4,24,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
}
_G.GetNumGuildMembers = function() return #R, 3 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.UnitLevel = function() return 25 end
_G.GetNumGroupMembers = function() return GROUP_N or 0 end
SENTADDON = {}
_G.C_ChatInfo.SendAddonMessage = function(prefix, text, kind, target) table.insert(SENTADDON, { text = text, kind = kind, to = target }) end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local G = ns.Groups
print("post empty roles", G.Post({ m = "L", d = "dm", r = "", x = "" }))
print("post", G.Post({ m = "L", d = "dm", r = "TH", x = "квест на Ван Клифа" }))
print("mine", G.Mine().m, G.Mine().n, G.Mine().e - G.Mine().t)
-- Офицер posts S via network
local function Put(author, rec) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "lfg", i = author, r = rec }), "GUILD", author) end
Put("Офицер Второй", { v = NOW*1000+1, a = "Офицер Второй", d = { m = "S", d = "sfk", r = "D", x = "", lv = 25, t = NOW, e = NOW + 3600 } })
-- forged: Рядовой writes Офицер's post
Put("Рядовой", { v = NOW*1000+2, a = "Рядовой", d = { m = "S", d = "wc", r = "H", x = "", t = NOW, e = NOW + 3600 } })
for _, e in ipairs(G.List()) do print("LIST", e.name, e.p.m, e.p.d) end
print("fit lvl 25:", #G.List({ level = 25 }), "fit lvl 60:", #G.List({ level = 60 }))
-- direct want from Рядовой
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "D", k = "lfg_want", p = { r = "H" } }), "WHISPER", "Рядовой")
for _, r in ipairs(G.RequestList()) do print("REQ", r.name, r.r, r.whisper) end
print("accept", G.Accept("Рядовой"))
-- whisper + from Офицер (no addon simulation) 
FireEvent("CHAT_MSG_WHISPER", "+", "Офицер Второй", "", "", "", "", 0, 0, "", 0, 50, "Player-1-OF")
for _, r in ipairs(G.RequestList()) do print("REQ2", r.name, r.r, r.whisper) end
print("decline", G.Decline("Офицер Второй"))
print("chat:", G.ChatText())
WHISPERS = {}; print("announce", G.AnnounceToGuild()); print(WHISPERS[1].kind, WHISPERS[1].text)
-- call Офицер
print("call", G.Call("Офицер Второй"))
-- UI
ns.OpenMain("groups")
local v = ns.GroupsView
print("rows shown:", v.list.rows[1].where:GetText(), "|", v.list.rows[1].info:GetText())
print("row2:", v.list.rows[2].where:GetText(), "|", v.list.rows[2].info:GetText(), v.list.rows[2].action.text:GetText())
print("status:", v.status:GetText())
-- group fills
GROUP_N = 3; FireEvent("GROUP_ROSTER_UPDATE"); RunTimers(); print("n after 3:", G.Mine().n)
GROUP_N = 5; FireEvent("GROUP_ROSTER_UPDATE"); RunTimers(); print("mine after 5:", G.Mine())
-- S post and joining group
GROUP_N = 0; print("post S", G.Post({ m = "S", d = "", r = "TD", x = "любое" }))
GROUP_N = 2; _G.UnitIsGroupLeader = function() return false end; FireEvent("GROUP_ROSTER_UPDATE"); RunTimers(); print("mine after join:", G.Mine())
-- expiry
GROUP_N = 0; G.Post({ m = "S", d = "rfc", r = "D", x = "" }); NOW = NOW + 3700
print("list after expiry has me:", #G.List())
print("ERRORS", ERRORS or 0)
