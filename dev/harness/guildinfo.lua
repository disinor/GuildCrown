-- "О гильдии": officers write the text and the links, the others only read and copy.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local NAMES = { "Гм Фамилия", "Офицер Второй", "Рядовой Третий", "Рядовой Четвёртый" }
local RANK = { 0, 1, 4, 4 }
_G.GetNumGuildMembers = function() return #NAMES, #NAMES end
_G.GetGuildRosterInfo = function(i)
  return NAMES[i] .. "-Realm", "Ранг", RANK[i], 60, "Маг", "", "", "", true, 0, "MAGE", 0, 0, false, false, 0, "Player-1-" .. (i == 1 and "GM" or i) end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local I, V = ns.GuildInfo, ns.GuildInfoTab
local OF, RY = NAMES[2], NAMES[3]
local real = ns.PlayerName
local function as(name, fn) ns.PlayerName = function() return name end fn() ns.PlayerName = real end
local function click(b) b:GetScript("OnClick")(b) end
local v = NOW * 1000
local function recs(id, rec) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "RECS", recs = { { c = I.COLL, i = id, r = rec } } }), "WHISPER", RY) end

-- rights
as(RY, function()
  check("a member cannot write", not I.CanEdit() and not I.SetAbout("x") and not I.SaveLink(nil, "a", "https://a.b") )
end)
as(OF, function() check("an officer can", I.CanEdit()) end)
recs("l1", { v = v, a = OF, d = { n = "Discord", u = "https://discord.gg/abc", t = NOW } })
check("an officer's link comes through any member", #I.Links() == 1 and I.Links()[1].by == OF)
recs("l2", { v = v, a = NAMES[4], d = { n = "Чужая", u = "https://bad.example", t = NOW } })
recs("l1", { v = v + 1, a = NAMES[4], x = true })
check("a member's link and delete are refused", #I.Links() == 1)
recs("l3", { v = v, a = OF, d = { n = "|cffff0000x", u = "https://a.b", t = NOW } })
recs("l4", { v = v, a = OF, d = { n = "x", u = "два слова.ру", t = NOW } })
check("bad records are refused", #I.Links() == 1)

-- the page of an officer
ns.OpenMain("guild"); ns.GuildView.ShowTab("info")
check("the tab", V.frame:IsShown() and not ns.GuildView.content:IsShown() and V.edit:IsShown() and V.add:IsShown())
click(V.edit); V.box:SetText("Правила:\n1. Не |ниндзя|\n"); click(V.save)
check("the text is saved with its lines", I.About() == "Правила:\n1. Не  ниндзя", I.About())
check("back to reading", not V.editing and V.edit:IsShown() and V.box:GetText() == I.About())
V.box:SetText("испорчено"); V.box:GetScript("OnTextChanged")(V.box, true)
check("typing changes nothing", V.box:GetText() == I.About())
click(V.edit); V.box:SetText("Моё")
recs("about", { v = v + 5000, a = OF, d = { text = "Офицер успел раньше" } })
check("an unfinished text is not lost", V.box:GetText() == "Моё" and I.About() == "Офицер успел раньше")
click(V.save)
check("asks before replacing", ns.UI.ConfirmFrame():IsShown() and I.About() == "Офицер успел раньше")
click(ns.UI.ConfirmFrame().yes); check("replaced", I.About() == "Моё")
check("too long", not I.SetAbout(("я"):rep(2001)) and I.SetAbout(("я"):rep(2000)))

local f = V.form
click(V.add); f.name:SetText("Сайт"); f.url:SetText("просто слово"); click(f.save)
check("a wrong link: says so, stays open", f.frame:IsShown() and f.status:GetText() ~= "" and #I.Links() == 1)
f.url:SetText("  https://guild.example/raids?x=1  "); click(f.save)
check("added", not f.frame:IsShown() and #I.Links() == 2 and #V.links.items == 2)
local row; for _, r in ipairs(V.links.rows) do if r.item and r.item.n == "Сайт" then row = r end end
check("the field to copy from", row.url:GetText() == "https://guild.example/raids?x=1")
row.url:SetText("x"); row.url:GetScript("OnTextChanged")(row.url, true)
check("which cannot be changed", row.url:GetText() == "https://guild.example/raids?x=1")
click(row.edit); f.name:SetText("Сайт гильдии"); click(f.save)
check("changed, not doubled", #I.Links() == 2 and row.name:GetText() == "Сайт гильдии", row.name:GetText())
click(row.delete); click(ns.UI.ConfirmFrame().yes)
check("deleted", #I.Links() == 1)

-- the page of a member
as(RY, function()
  V.Update()
  check("a member sees no buttons", not V.edit:IsShown() and not V.save:IsShown() and not V.add:IsShown()
    and not V.links.rows[1].edit:IsShown() and not V.links.rows[1].delete:IsShown())
  check("but reads and copies", V.box:GetText() == I.About() and V.links.rows[1].url:GetText() == "https://discord.gg/abc")
end)
ns.GuildView.ShowTab("prof"); check("other tabs hide it", not V.frame:IsShown())
ns.GuildView.ShowTab("roster")
print("ERRORS", ERRORS)
