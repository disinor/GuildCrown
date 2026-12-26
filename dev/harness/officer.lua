-- Favourites and officers' notes (private to the right "officer"), the member filter on
-- "Гильдия" and "Статистика", the addon mark, a day by the hour, Upper Blackrock Spire for 10.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local GM, OF, RY, SP = "Гм Фамилия", "Офицер Второй", "Рядовой", "Спящий"
local R = {
  {GM.."-Realm","Глава",0,60,"Воин","","танк","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-0AAA"},
  {OF.."-Realm","Офицер",1,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-0BBB"},
  {RY.."-Realm","Рядовой",4,24,"Жрец","","хил","",true,0,"PRIEST",0,0,false,false,0,"Player-1-0CCC"},
  {SP.."-Realm","Рядовой",4,40,"Маг","","","",false,0,"MAGE",0,0,false,false,0,"Player-1-0DDD"},
}
GUIDS["Гм"] = "Player-1-0AAA"
_G.GetNumGuildMembers = function() return #R, 3 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.RAID_CLASS_COLORS = { MAGE = { r = 0.2, g = 0.4, b = 0.6 }, WARRIOR = { r = 1, g = 0, b = 0 }, PRIEST = { r = 1, g = 1, b = 1 } }
-- everything sent: { to = name or nil (guild), msg }
local out, parts = {}, {} -- long messages go in parts: \1 first, \2 next, \3 last
ChatThrottleLib.SendAddonMessage = function(_, _, _, text, dist, to, _, cb, arg)
  local mark, key = text:match("^[\1-\3]"), dist .. (to or "")
  if mark then parts[key] = (mark == "\1" and "" or parts[key]) .. text:sub(2) end
  if not mark or mark == "\3" then out[#out + 1] = { dist = dist, to = to, text = mark and parts[key] or (text:gsub("^\4", "")) } end
  if cb then cb(arg, true) end
end
local function sent(t) local list = {}
  for _, o in ipairs(out) do local ok, m = Ser:Deserialize(o.text); if ok and m.t == t then list[#list + 1] = { to = o.to, dist = o.dist, m = m } end end
  return list end
local function leaked(what) for _, o in ipairs(out) do if (o.dist == "GUILD" or o.to == RY) and o.text:find(what, 1, true) then return true end end end
local function recv(msg, sender, dist) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist or "GUILD", sender) end
local function click(b) b:GetScript("OnClick")(b) end

FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE"); RunTimers()
local O, S, A = ns.Officer, ns.Sync, ns.AddonUsers
local function M(n) return ns.Roster.Get(n) end
recv({ t = "HI", ver = "1.46.0" }, OF, "WHISPER"); recv({ t = "HI", ver = "1.46.0" }, RY, "WHISPER"); RunTimers()

-- private records go to officers only
out = {}
check("favourite", O.SetFavorite(SP, true) and O.IsFavorite(SP) and O.Mark(SP) ~= "" and O.Mark(RY) == "")
check("note", O.SetNote(RY, "  секрет|\n1 ") and O.Note(RY) == "секрет  1")
local puts = sent("PUT")
check("whispered to the officer only", #puts == 2 and puts[1].to and puts[1].to:find(OF, 1, true) and puts[2].to:find(OF, 1, true) and not leaked("onote") and not leaked("ofav"))
out = {}; S.SendHello()
local hello = sent("HELLO")[1]
check("hello: private digest apart", hello.m.pdg.onote and not hello.m.dg.onote and not leaked("секрет"))
-- a member asks, in every way
out = {}
recv({ t = "HELLO", ver = "1.46.0", dg = {}, pdg = { ofav = "0:1", onote = "0:1" } }, RY); RunTimers()
recv({ t = "REQ", r = { onote = { RY }, ofav = { SP } } }, RY, "WHISPER"); RunTimers()
recv({ t = "MANIFEST", ver = "1.46.0", m = {} }, RY, "WHISPER"); RunTimers()
recv({ t = "MANIFEST", ver = "1.46.0", priv = true, m = {} }, RY, "WHISPER"); RunTimers()
check("a member gets nothing", #sent("RECS") > 0 and not leaked("секрет") and not leaked("onote") and not leaked("ofav"))
-- an officer who was away
out = {}
recv({ t = "HELLO", ver = "1.46.0", dg = hello.m.dg, pdg = { ofav = "0:5381", onote = "0:5381" } }, OF); RunTimers()
local man; for _, m in ipairs(sent("MANIFEST")) do if m.m.priv then man = m end end
check("an officer is offered them", man and man.to:find(OF, 1, true) and man.m.m.onote[RY] and not man.m.m.polls)
out = {}; recv({ t = "REQ", r = { onote = { RY } } }, OF, "WHISPER"); RunTimers()
check("and gets them", sent("RECS")[1] and sent("RECS")[1].m.recs[1].r.d.n == "секрет  1")
out = {}; recv({ t = "HELLO", ver = "1.45.0", dg = {} }, OF); RunTimers()
local priv = 0; for _, m in ipairs(sent("MANIFEST")) do if m.m.priv then priv = priv + 1 end end
check("an old version is not bothered", priv == 0)
-- writing
local function put(who, coll, id, d, dv) recv({ t = "PUT", c = coll, i = id, r = { v = (NOW + dv) * 1000, a = who, d = d } }, who, "WHISPER") end
put(RY, "onote", RY, { n = "я хороший" }, 5); check("a member cannot write", O.Note(RY) == "секрет  1")
put(OF, "onote", RY, { n = "ок" }, 6); check("an officer can", O.Note(RY) == "ок" and select(2, O.Note(RY)) == OF)
put(OF, "onote", RY, { n = "" }, 7); check("garbage refused", O.Note(RY) == "ок")

-- the guild page
ns.OpenMain("guild"); local g = ns.GuildView; local f = g.filter
local function names(items) local t = {} for _, i in ipairs(items) do t[#t + 1] = i.name end table.sort(t) return table.concat(t, ",") end
local function row(n) for _, r in ipairs(g.list.rows) do if r.item and r.item.name == n then return r end end end
local onlineOnly = names(g.list.items); check("online only at first", not onlineOnly:find(SP, 1, true))
local function set(what, v) f[what]:SetValue(v); ns.Fire("ROSTER") end
click(g.onlineToggle)
check("everybody", #g.list.items == 4)
set("class", "MAGE"); check("class", names(g.list.items) == names({ M(OF), M(SP) })); set("class", "")
set("role", "T"); check("role", names(g.list.items) == GM); set("role", "none"); check("no role", #g.list.items == 0); set("role", "")
f.level.from:SetText("30"); f.level.to:SetText("50"); ns.Fire("ROSTER"); check("level", names(g.list.items) == SP)
click(f.reset); check("reset", #g.list.items == 4)
local real = ns.Playtime.Minutes; ns.Playtime.Minutes = function(m) return m.name == RY and 600 or m.name == GM and 6000 or 0 end
f.time.from:SetText("5"); f.time.to:SetText("20"); ns.Fire("ROSTER"); check("time for 30 days", names(g.list.items) == RY)
f.time.from:SetText(""); f.time.to:SetText("5"); ns.Fire("ROSTER"); check("never seen counts as zero", #g.list.items == 2)
click(f.reset); ns.Playtime.Minutes = real
set("marks", "fav"); check("favourites", names(g.list.items) == SP)
set("marks", "note"); check("with a note", names(g.list.items) == RY); click(f.reset)

-- the star, the colour, the addon mark
local colour; local cell = row(SP).cells.name; rawset(cell, "SetTextColor", function(_, r) colour = r end); ns.Fire("ROSTER")
check("offline: darker class colour", math.abs(colour - 0.2 * 0.55) < 1e-6)
click(row(RY).star); check("star on", O.IsFavorite(RY)); click(row(RY).star); check("star off", not O.IsFavorite(RY))
local tex; rawset(row(SP).addon, "SetTexture", function(_, t) tex = t end); ns.Fire("ROSTER")
check("never seen: a cross", tex:find("close", 1, true) and A.State(SP) == nil)
recv({ t = "RECS", recs = { { c = "played", i = SP, r = { v = (NOW - 5) * 1000, a = SP, d = { t = 5, at = NOW } } } } }, OF, "WHISPER"); ns.Fire("ROSTER")
check("any record of theirs: a tick", tex:find("check", 1, true) and A.State(SP) == "known")
-- greeted before the roster knew they are online
recv({ t = "HI", ver = "1.46.0" }, SP, "WHISPER"); FireEvent("GUILD_ROSTER_UPDATE"); check("not forgotten at login", S.peers[SP] ~= nil)
NOW = NOW + 200; FireEvent("GUILD_ROSTER_UPDATE"); check("forgotten when really away", S.peers[SP] == nil)

-- the card
g.Select(M(RY)); local c = g.Card()
check("card shows the note", c.own:IsShown() and c.ownBox:GetText() == "ок" and c.ownBy:GetText():find(OF, 1, true))
c.ownBox:SetText("новая"); c.ownBox:GetScript("OnTextChanged")(c.ownBox, true); FireEvent("GUILD_ROSTER_UPDATE")
check("typing survives a redraw", c.ownBox:GetText() == "новая")
NOW = NOW + 60; c.ownBox:GetScript("OnEnterPressed")(c.ownBox); check("Enter saves", O.Note(RY) == "новая")
click(c.star); check("card star", O.IsFavorite(RY))
check("card fits the panel", c:GetHeight() + 4 <= c:GetParent():GetHeight())
c.ownBox:SetText(""); c.ownBox:GetScript("OnTextChanged")(c.ownBox, true); click(c.ownSave); check("empty removes", O.Note(RY) == nil)

-- statistics
ns.OpenMain("stats"); local v = ns.StatsView
v.filter.class:SetValue("MAGE"); v.Update(); check("activity filtered", #v.table.items == 2); click(v.filter.reset); check("activity all", #v.table.items == 4)
for _, tab in ipairs({ "time", "addon", "comp" }) do click(v.tabButtons[tab]) end
v.compFilter.marks:SetValue("fav"); v.UpdateComposition(); check("composition filtered", v.compSummary:GetText():find("В таблицах: 2", 1, true))
ns.StatsTime.filter.class:SetValue("PRIEST"); ns.StatsTime.Update(); check("time filtered", #ns.StatsTime.list.items == 1)
ns.StatsAddon.members.level.to:SetText("30"); ns.StatsAddon.Update(); check("addon filtered", #ns.StatsAddon.list.items == 1)

-- a day by the hour, in local time
local t = os.date("*t", NOW); local noon = os.time({ year = t.year, month = t.month, day = t.day, hour = 12 })
local at = noon - 3 * 86400 + 11 * 3600 -- 23:00 local, three days ago
local function sample(ts, n)
  local id = os.date("!%Y%m%d", ts); local old = S.Get("online", id); local d = { h = {}, m = 4 }
  for k, x in pairs(old and old.h or {}) do d.h[k] = x end
  d.h[tonumber(os.date("!%H", ts)) + 1] = n; S.Put("online", id, d)
end
sample(at, 7); sample(at + 3600, 3) -- the second one is 00:00 of the next day
click(v.tabButtons.activity)
local bar = v.dayChart.bars[#v.dayChart.bars - 3]
check("the day by local time", bar.item.v == 7 and v.dayChart.bars[#v.dayChart.bars - 2].item.v == 3)
bar:GetScript("OnMouseUp")(bar)
check("that day by the hour", v.hourChart.bars[24].item.v == 7 and v.hourChart.bars[1].item.v == nil and v.hourTitle:GetText():find(os.date("%d.%m.%Y", at), 1, true) and bar.sel:IsShown() and v.dayReset:IsShown())
bar:GetScript("OnMouseUp")(bar); check("again: 30 days", v.hourChart.bars[1].item.v == 3 and not v.dayReset:IsShown())

-- without the right nothing of it is seen
local can = ns.Perms.Can; ns.Perms.Can = function(n, k) return k ~= "officer" and can(n, k) end
ns.Fire("PERMS"); ns.OpenMain("guild"); g.Select(nil); g.Select(M(SP))
check("no right: no stars, notes, filter", not O.IsFavorite(SP) and not g.list.rows[1].star:IsShown() and not c.own:IsShown() and not c.star:IsShown() and not f.marks:IsShown())
put(OF, "onote", SP, { n = "x" }, 500); ns.Perms.Can = can; check("no right: not even stored", O.Note(SP) == nil)
out = {}; ns.Perms.Can = function(n, k) return k ~= "officer" and can(n, k) end; ns.Fire("PERMS"); S.SendHello(); local pdg = sent("HELLO")[1].m.pdg; check("no private digest", not pdg or (pdg.onote == nil and pdg.ofav == nil))
out = {}; ns.Perms.Can = can; ns.Fire("PERMS"); RunTimers(); check("right given: asks at once", sent("HELLO")[1] and sent("HELLO")[1].m.pdg)

local G = ns.Groups
check("Upper Blackrock Spire: 10", G.Size({ d = "ubrs" }) == 10 and G.Size({ d = "lbrs" }) == 5 and G.Size({ d = "brd", l = "brd,ubrs" }) == 10)
print("ERRORS", ERRORS)
