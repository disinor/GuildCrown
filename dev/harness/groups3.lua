local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local R = { {"Гм Фамилия-Realm","Глава",0,60,"Воин","Оргриммар","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"} }
_G.GetNumGuildMembers = function() return #R, 1 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.UnitLevel = function() return 60 end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local G = ns.Groups
for _, c in ipairs(G.CATEGORIES) do print(c.key, #G.Places(c.key, 60)) end
ns.OpenMain("groups"); local v = ns.GroupsView
-- pick category raid
v.cat:GetScript("OnClick")(v.cat); v.cat.buttons[3]:GetScript("OnClick")(v.cat.buttons[3])
v.dungeon:GetScript("OnClick")(v.dungeon); v.dungeon.buttons[2]:GetScript("OnClick")(v.dungeon.buttons[2])
local shown = v.dungeon.items
print("cat", v.form.cat, "place items", #shown, shown[2].text, "| shown:", v.dungeon.text:GetText())
v.form.roles.D = true
v.post:GetScript("OnClick")(v.post)
print("post", G.Mine() and G.Mine().d, "size", G.Size(G.Mine()), "status", v.status:GetText())
print("raid filter", #G.List({ kind = "raid" }), "dungeon", #G.List({ kind = "dungeon" }))
print("chat", G.ChatText())
print("ERRORS", ERRORS or 0)
