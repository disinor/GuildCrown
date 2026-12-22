-- "Объявления" page: category, level, "not to players in a group", who read an
-- announcement and who got a whisper, the way from the home page.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local function member(name, rank, level, online, guid)
  return { name .. "-Realm", rank == 0 and "Глава" or "Рядовой", rank, level, "Воин", "", "", "", online, 0, "WARRIOR", 0, 0, false, false, 0, guid }
end
local R = {
  member("Гм Фамилия", 0, 60, true, "Player-1-GM"), member("Офицер Второй", 1, 60, true, "Player-1-OF"),
  member("Одиночка", 4, 60, true, "Player-1-A"), member("Спутник", 4, 60, true, "Player-1-B"),
  member("Мой Друг", 4, 60, true, "Player-1-C"), member("Малыш", 4, 20, true, "Player-1-D"),
  member("Спящий", 4, 60, false, "Player-1-E"),
}
_G.GetNumGuildMembers = function() return #R, 6 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
local group = {} -- unit -> guid
_G.IsInGroup = function() return next(group) ~= nil end
_G.IsInRaid = function() return false end
_G.UnitExists = function(u) return group[u] ~= nil end
_G.UnitGUID = function(u) if u == "player" then return "Player-1-GM" end return group[u] end
_G.GetUnitName = function(u) return u end
local OF = "Офицер Второй"
local function recv(msg, dist, from) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist or "GUILD", from or OF) end
local function timers() for _ = 1, 3 do RunTimers() end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE"); timers()
local N, S = ns.Announce, ns.Sync
recv({ t = "HI", ver = "1.45.0" }, "WHISPER")
local asked, told = 0, {}
local realGuild = S.SendGuild
S.SendGuild = function(k, p) if k == "ann_grp" then asked = asked + 1 end return realGuild(k, p) end
S.SendTo = function(to, k, p) told[#told + 1] = { to = to, k = k, p = p } end

-- the form: category, level, no grouped players, whispers
group.party1 = "Player-1-C"
ns.OpenAnnounceForm()
local v = ns.AnnounceView; local f = v.form
f.text:SetText("Нужен танк"); f.catValue = "raid"; f.guild:SetChecked(false); f.pm:SetChecked(true)
f.level.value = "lo"; f.level.box:SetText("60"); f.level:Update()
check("without the tick everyone at 60", #N.Recipients(f.level:Audience()) == 4)
f.noGroup:GetScript("OnClick")(f.noGroup)
check("the tick asks the guild", asked == 1)
check("own companion left out", f.about:GetText():find("в сети: 3 (ещё 1 в группе)", 1, true))
WHISPERS = {}
f.send:GetScript("OnClick")(f.send)
local id = v.selected
local d = N.Get(id)
check("record", d and d.cat == "raid" and d.ng == true and d.aud.lo == 60 and not f.frame:IsShown())
-- the officer's copy: in a group, with a player who has no addon
recv({ t = "D", k = "ann_in", p = { n = { "Спутник", "Чужой" } } }, "WHISPER")
for _ = 1, 10 do N.Tick() end
check("one whisper, with the category", #WHISPERS == 1 and WHISPERS[1].to:find("Одиночка", 1, true) and WHISPERS[1].text:find("Сбор в рейд: Нужен танк", 1, true))
check("marks of the sender", N.StateOf(id, "Одиночка") == "W" and N.StateOf(id, "Спутник") == "G" and N.StateOf(id, "Мой Друг") == "G")

do -- guild chat and whispers together
  ns.OpenAnnounceForm()
  check("whispers are off at first", f.guild.checked and not f.pm.checked)
  f.text:SetText("Всем"); f.pm:GetScript("OnClick")(f.pm); WHISPERS = {}
  f.send:GetScript("OnClick")(f.send)
  check("the guild line goes in the click", #WHISPERS == 1 and WHISPERS[1].kind == "GUILD")
  for _ = 1, 10 do N.Tick() end
  check("then the whispers", #WHISPERS == 6 and WHISPERS[2].kind == "WHISPER" and N.Get(v.selected).ch == "guild" and N.Get(v.selected).pm == true)
  check("both in the details", v.channel:GetText() == "Куда: чат гильдии, личные сообщения")
  v.selected = id
end

do -- several classes
  R[3][11], R[4][11] = "MAGE", "PRIEST"; FireEvent("GUILD_ROSTER_UPDATE")
  ns.OpenAnnounceForm()
  local function pick(cf) for _, b in ipairs(f.classes.buttons) do if b.item.value == cf then b:GetScript("OnClick")(b) end end end
  check("all classes at first", f.classes.text:GetText() == "Все классы" and f.level:Audience().c == nil)
  pick("MAGE"); pick("PRIEST"); pick("DRUID"); pick("DRUID")
  check("two classes chosen", f.level:Audience().c == "PRIEST,MAGE" and #ns.Audience.Members(f.level:Audience()) == 2)
  f.guild:SetChecked(false); f.pm:SetChecked(true); f.text:SetText("Магам"); WHISPERS = {}
  f.send:GetScript("OnClick")(f.send)
  for _ = 1, 10 do N.Tick() end
  local _, c = N.Receipts(v.selected, N.Get(v.selected))
  check("whispers only to them", #WHISPERS == 2 and c.total == 2 and c.W == 2)
  check("kept in the record and the text", N.Get(v.selected).aud.c == "PRIEST,MAGE" and v.aud:GetText():find("классы:", 1, true))
  check("copies and bad values", ns.Audience.Copy({ k = "all", c = "MAGE" }).c == "MAGE" and not ns.Audience.Valid({ k = "all", c = 5 }))
  ns.OpenAnnounceForm(); check("the next form is clean", f.level:Audience().c == nil)
  f.frame:Hide(); v.selected = id
end

-- marks of other copies
local function mark(name, s, from) recv({ t = "PUT", c = "annread", i = id .. "|" .. name, r = { v = NOW * 1000 + (s == "R" and 9 or 5), a = from or OF, d = { s = s, at = NOW } } }) end
mark(OF, "S"); check("shown", N.StateOf(id, OF) == "S")
mark(OF, "R"); check("read", N.StateOf(id, OF) == "R")
mark("Одиночка", "R"); check("nobody marks for another", N.StateOf(id, "Одиночка") == "W")
local _, n = N.Receipts(id, d)
check("counts: author and low level aside", n.total == 5 and n.R == 1 and n.W == 1 and n.G == 2 and n.none == 1)
v.Refresh()
check("list of players", v.people.rows[1].name:GetText() == OF and v.people.rows[1].state:GetText() == "прочитал" and v.people.rows[5].name:GetText() == "Спящий")
print(v.counts:GetText()); print(v.people.rows[5].state:GetText())

-- the receiving side
timers() -- the player's own window
local banners = 0
ns.Listen("ANNOUNCE", function() banners = banners + 1 end)
local function ann(i, ng) recv({ t = "PUT", c = "ann", i = i, r = { v = NOW * 1000 + 20, a = OF, d = { text = "текст " .. i, aud = { k = "all" }, by = OF, t = NOW, e = NOW + 3600, ng = ng, cat = "новая" } } }) timers() end
local function mine(i) return N.StateOf(i, "Гм Фамилия") end
ann("a1", true)
check("in a group: no window, a mark", banners == 0 and mine("a1") == "G")
ann("a2")
check("without the tick the window opens", banners == 1 and mine("a2") == "S")
check("unknown category is plain", N.CategoryText(N.Get("a2")) == "Объявление")
group = {}
N.ShowNew(); check("not shown later", banners == 1)
ann("a3", true); check("alone: shown", banners == 2 and mine("a3") == "S")
local b = ns.Notice.BannerFrame()
b.ok:GetScript("OnClick")(b.ok)
for _ = 1, 9 do if b:IsShown() then b.ok:GetScript("OnClick")(b.ok) end end
check("«Понятно» is reading", mine("a2") == "R" and mine("a3") == "R")

-- answering who is in a group
told = {}
recv({ t = "D", k = "ann_grp" }); timers()
check("alone: silent", #told == 0)
group.party1 = "Player-1-C"; group.party2 = "Player-1-OF"
recv({ t = "D", k = "ann_grp" }); timers()
check("in a group: answers, names those without the addon", #told == 1 and told[1].to == OF and #told[1].p.n == 1 and told[1].p.n[1] == "Мой Друг")

-- from the home page
ns.OpenMain("home")
local rows = ns.HomeView.ann.rows
for _, r in ipairs(rows) do if r.item and r.item.id == "a1" then r:GetScript("OnClick")(r) break end end
check("home opens the announcement and it is read", ns.IsPageShown("announce") and v.selected == "a1" and mine("a1") == "R")
ns.HomeView.ann.button:GetScript("OnClick")(ns.HomeView.ann.button)
check("home button opens the form", f.frame:IsShown() and ns.IsPageShown("announce"))

-- old marks go away and are not taken again
NOW = NOW + 9 * 86400
mark(OF, "R"); recv({ t = "PUT", c = "annread", i = "old|" .. OF, r = { v = NOW * 1000, a = OF, d = { s = "R", at = NOW - 9 * 86400 } } })
check("an old mark is refused", S.Get("annread", "old|" .. OF) == nil)
print("ERRORS", ERRORS)
