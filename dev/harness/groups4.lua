-- Groups: several places in one post, own text, dungeons within 8 levels,
-- battleground brackets, "looking for a group" in guild chat.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local R = { {"Гм Фамилия-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"} }
_G.GetNumGuildMembers = function() return #R, 1 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
LEVEL = 25
_G.UnitLevel = function() return LEVEL end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local G = ns.Groups
local function keys(cat, level) local t = {} for _, d in ipairs(G.Places(cat, level)) do t[#t + 1] = d.key end return table.concat(t, ",") end
print("25:", keys("near", 25)); print("60:", keys("near", 60))
check("level 25: 17-33", select(2, G.Near(25)) == 33 and keys("near", 25):find("dm,", 1, true) and not keys("near", 25):find("rfd", 1, true))
check("every dungeon is in one of two lists", #G.Places("near", 40) + #G.Places("far", 40) == #G.DUNGEONS)
check("brackets", G.Bracket(20) == 20 and select(2, G.Bracket(29)) == 29 and G.Bracket(59) == 50 and G.Bracket(60) == 60)
check("battlegrounds by level", keys("bg", 9) == "" and keys("bg", 25) == "wsg,ab" and keys("bg", 50) == "wsg,ab,dsi" and keys("bg", 60) == "wsg,ab,dsi,av")
local lo, hi = G.PlaceLevels(G.BY_KEY.av, 55); check("Alterac at 55 is 51-59", lo == 51 and hi == 59)

check("looking for several places", G.Post({ m = "S", d = "dm,sfk,bfd", r = "D", x = "" }))
check("the first one for older versions", G.Mine().d == "dm" and #G.PlacesOf(G.Mine()) == 3 and G.Size(G.Mine()) == 5)
WHISPERS = {}
check("looking goes to guild chat", G.AnnounceToGuild() and #WHISPERS == 1 and WHISPERS[1].kind == "GUILD")
print(#WHISPERS[1].text, WHISPERS[1].text)
G.Post({ m = "L", d = keys("near", 60), r = "THD", x = "любой ключ" })
print(#G.ChatText(), G.ChatText())
check("a long list fits one line, the end kept", #G.ChatText() <= 255 and G.ChatText():find("и ещё", 1, true) and G.ChatText():find("в шёпот.", 1, true))
check("own text only", G.Post({ m = "S", d = "", r = "D", x = "фарм элиток в ЗПЛ" }) and G.ChatText():find("фарм элиток", 1, true))
G.Post({ m = "L", d = "wsg", r = "D", x = "" })
check("bracket in the text", G.ChatText():find("(20-29)", 1, true))
check("battleground fits its bracket only", G.FitsLevel(G.Mine(), 29) and not G.FitsLevel(G.Mine(), 30))
check("a post of an older version", G.FitsLevel({ d = "dm" }, 25) and G.DungeonText({ d = "dm" }):find("17-26", 1, true))
check("bad place list refused", not G.Valid({ m = "S", d = "dm", l = "dm|x", r = "D", t = 1, e = 1 }))
-- the form
G.Remove(); ns.OpenMain("groups"); local v = ns.GroupsView
check("range in the category", v.cat.text:GetText():find("17-33", 1, true))
v.dungeon:GetScript("OnClick")(v.dungeon)
local b = v.dungeon.buttons
local function click(n) b[n]:GetScript("OnClick")(b[n]) end
check("boxes empty at first", b[1].box:IsShown() and not b[1].box.checked)
click(1); click(2); click(3); click(3)
check("ticked, unticked, list still open", b[1].box.checked and b[2].box.checked and not b[3].box.checked and b[1]:GetParent():IsShown())
check("levels at the right edge", b[1].text:GetText() == "Огненная пропасть" and b[1].right:GetText() == "13-18")
v.Refresh(); check("a refresh keeps the ticks", b[1].box.checked and b[1]:GetParent():IsShown())
v.form.m = "S"; v.form.roles.D = true
v.post:GetScript("OnClick")(v.post)
check("posted from the form", #G.PlacesOf(G.Mine()) == 2)
check("chat button for looking", v.chat:IsEnabled() ~= false)
v.form.places = {}; ns.Pages.groups.OnShow()
check("form loaded back", v.form.cat == "near" and v.form.places.rfc and v.form.places.thanes and not v.form.places.dm)
v.cat:GetScript("OnClick")(v.cat); v.cat.buttons[4]:GetScript("OnClick")(v.cat.buttons[4])
check("another section clears the ticks", not next(v.form.places) and #v.dungeon.items == 2 and not b[1].box.checked)
check("ordinary lists have no boxes", not v.cat.buttons[1].box)
LEVEL = 26; v.Refresh(); check("range follows the level", v.cat.items[1].text:find("18-34", 1, true))
-- "Объявить": the announcement form filled from the post
local function announce() ns.OpenMain("groups"); v.announce:GetScript("OnClick")(v.announce); return ns.AnnounceView.form end
G.Post({ m = "L", d = "sfk,dm", r = "TH", x = "есть ключ" })
local f = announce(); local aud = f.level:Audience()
check("the form is open and filled", ns.IsPageShown("announce") and f.frame:IsShown() and f.catValue == "group" and f.noGroup.checked)
check("its text", f.text:GetText():find("^Собираю: ") and f.text:GetText():find("есть ключ", 1, true) and f.text:GetText():find("«+»", 1, true))
check("from the lowest level of the places", aud.lo == math.min(G.BY_KEY.sfk.lo, G.BY_KEY.dm.lo) and aud.k == "all")
G.Post({ m = "L", d = keys("near", 60), r = "THD", x = ("ы"):rep(80) })
check("a long one fits the form", select(2, announce().text:GetText():gsub("[^\128-\191]", "")) <= ns.Announce.MAX and f.text:GetText():find("в шёпот.", 1, true))
G.Post({ m = "L", d = "ony", r = "D", x = "" }); check("a raid", announce().catValue == (G.BY_KEY.ony and "raid" or "group"))
G.Post({ m = "L", d = "wsg", r = "D", x = "" }); check("a battleground", announce().catValue == "pvp" and f.level:Audience().lo == 20)
G.Post({ m = "S", d = "dm", r = "D", x = "" }); check("looking: any level, grouped too", announce().text:GetText():find("^Ищу группу") and not f.noGroup.checked and not f.level:Audience().lo)
ns.OpenAnnounceForm(); check("an empty form stays empty", f.text:GetText() == "" and f.catValue == "" and not f.noGroup.checked)
G.Remove(); ns.OpenMain("groups"); v.announce:GetScript("OnClick")(v.announce); check("nothing without a post", ns.IsPageShown("groups"))
local can = ns.Perms.Can; ns.Perms.Can = function(n, k) return k ~= "announce" and can(n, k) end
local ican = ns.Perms.ICan; ns.Perms.ICan = function(k) return k ~= "announce" and ican(k) end
v.Refresh(); check("no right, no button", not v.announce:IsShown()); ns.Perms.Can, ns.Perms.ICan = can, ican
print("ERRORS", ERRORS)
