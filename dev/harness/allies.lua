-- Guilds talk to each other: several clients, each in its own copy of the game stub, joined
-- by a "server" that passes addon messages of guilds, whispers and channels.
local root, H = arg[1], arg[0]:match("^(.*/)") or "./"
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info == nil and "" or tostring(info)) ERRORS = ERRORS + 1 end end
local NOW, clients, queue, channels, BANNED = os.time(), {}, {}, {}, {}
local guilds = { ["Альфа"] = {}, ["Бета"] = {} }
local function byName(n) n = n:match("^([^%-]+)") for _, c in ipairs(clients) do if c.name == n then return c end end end

local function Client(name, guild, rank)
  local e = setmetatable({}, { __index = _G }); e._G = e
  local c = { name = name, guild = guild, env = e, ns = {}, timers = {}, tickers = {}, prints = {}, online = true, invites = {} }
  assert(loadfile(H .. "stub.lua", "t", e))()
  e.ERRORS = 0
  e.table = setmetatable({ wipe = e.wipe }, { __index = table })
  if guild then
    guilds[guild][#guilds[guild] + 1] = { name = name, rank = rank, c = c }
  end
  e.PLAYER = name
  e.UnitName = function() return name end
  e.UnitGUID = function(u) return u == "player" and "Player-1-" .. name or nil end
  e.UnitClass = function() return "Маг", "MAGE" end
  e.UnitLevel = function() return c.level or 60 end
  e.IsInGuild = function() return c.guild ~= nil end
  e.GetGuildInfo = function(u) if u == "player" then return c.guild, "x", 0 end return c.tipGuild end
  e.GetNumGuildMembers = function() return c.guild and #guilds[c.guild] or 0, 1 end
  e.GetGuildRosterInfo = function(i)
    local m = guilds[c.guild][i]
    return m.name .. "-Realm", "r" .. m.rank, m.rank, 60, "Маг", "", "", "", m.c.online, 0, "MAGE", 0, 0, false, false, 0, "Player-1-" .. m.name
  end
  e.GetServerTime = function() return NOW end
  e.GetTime = function() return NOW end
  e.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) c.prints[#c.prints + 1] = m end }
  e.C_Timer = { After = function(s, fn) c.timers[#c.timers + 1] = { at = NOW + s, fn = fn } end,
    NewTicker = function(s, fn) local t = { every = s, at = NOW + s, fn = fn } c.tickers[#c.tickers + 1] = t t.Cancel = function(x) x.dead = true end return t end,
    NewTimer = function(s, fn) local t = { at = NOW + s, fn = fn } c.timers[#c.timers + 1] = t t.Cancel = function(x) x.dead = true end return t end }
  e.C_GuildInfo.Invite = function(n) c.invites[#c.invites + 1] = n end
  e.C_ChatInfo.SendAddonMessage = function(prefix, text, dist, target) queue[#queue + 1] = { from = c, prefix = prefix, text = text, dist = dist, to = target } return 0 end
  c.chans = {}
  e.JoinTemporaryChannel = function(n) if BANNED[name .. n] == "password" then return end c.chans[#c.chans + 1] = n channels[n] = channels[n] or {} channels[n][c] = true end
  e.LeaveChannelByName = function(n) for i, x in ipairs(c.chans) do if x == n then table.remove(c.chans, i) end end if channels[n] then channels[n][c] = nil end end
  e.GetChannelName = function(n) for i, x in ipairs(c.chans) do if x == n then return i, x end end return 0 end
  e.GetChannelList = function() local l = {} for i, x in ipairs(c.chans) do l[#l + 1] = i l[#l + 1] = x l[#l + 1] = false end return table.unpack(l) end
  e.C_FriendList.SendWho = function(q) c.who = q:match('"(.-)"') end
  e.C_FriendList.GetNumWhoResults = function() return 1, 1 end
  e.C_FriendList.GetWhoInfo = function() local w = byName(c.who) return { fullName = c.who .. "-Realm", fullGuildName = w and w.guild or "", level = 60, filename = "MAGE" } end
  for line in io.lines(root .. "/GuildCrown.toc") do
    if not line:match("^##") and line:match("%S") then
      local f = line:gsub("\\", "/")
      local ok, err = pcall(assert(loadfile(root .. "/" .. f, "t", e)), "GuildCrown", c.ns)
      if not ok then print("LOAD FAIL " .. f .. ": " .. tostring(err)) os.exit(1) end
    end
  end
  clients[#clients + 1] = c
  return c
end
local function fire(c, ...) c.env.FireEvent(...) end
local function start(c)
  fire(c, "ADDON_LOADED", "GuildCrown"); fire(c, "PLAYER_LOGIN"); fire(c, "PLAYER_ENTERING_WORLD")
  if c.guild then fire(c, "GUILD_ROSTER_UPDATE") end
end
local sentBy = {}
local function deliver()
  while #queue > 0 do
    local q = queue; queue = {}
    for _, m in ipairs(q) do
      if m.prefix == "GuildCrownR" then sentBy[m.from.name] = (sentBy[m.from.name] or 0) + 1 end
      for _, c in ipairs(clients) do
        local hit = c.online and (m.dist == "GUILD" and c.guild and c.guild == m.from.guild
          or m.dist == "WHISPER" and c.name == tostring(m.to):match("^([^%-]+)")
          or m.dist == "CHANNEL" and channels[m.from.chans[m.to]] and channels[m.from.chans[m.to]][c] and not BANNED[m.from.name .. m.from.chans[m.to]])
        if hit then fire(c, "CHAT_MSG_ADDON", m.prefix, m.text, m.dist, m.from.name .. "-Realm") end
      end
    end
  end
end
-- Tickers of other modules may want game functions the stub does not have; that is not the
-- point here. Anything else is an error.
local function try(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok and not tostring(err):find("attempt to call a nil value (global", 1, true) then print("FAIL ticker: " .. tostring(err)) ERRORS = ERRORS + 1 end
end
local function run(seconds)
  for _ = 1, seconds do
    NOW = NOW + 1
    for _, c in ipairs(clients) do if c.online then
      local due = {}
      for i = #c.timers, 1, -1 do if c.timers[i].at <= NOW then table.insert(due, 1, table.remove(c.timers, i)) end end
      for _, t in ipairs(due) do if not t.dead then try(t.fn) end end
      for _, t in ipairs(c.tickers) do if not t.dead and t.at <= NOW then t.at = NOW + t.every try(t.fn, t) end end
      local ctl = c.env.ChatThrottleLib
      if ctl and ctl.bQueueing then ctl.OnUpdate(ctl.Frame, 1) end
    end end
    deliver()
  end
end
local function said(c, text) for _, p in ipairs(c.prints) do if p:find(text, 1, true) then return true end end return false end
local Serializer
local function click(b) b:GetScript("OnClick")(b) end

local MA
local GA, OA, GB, FR, BAD = Client("Гма Первый", "Альфа", 0), Client("Офа Второй", "Альфа", 1), Client("Гмб Третий", "Бета", 0), Client("Вася", nil), Client("Обманщик", nil)
for _, c in ipairs(clients) do start(c) end
Serializer = GA.env.LibStub("AceSerializer-3.0")
run(60)
local A1, A2, B = GA.ns.Allies, OA.ns.Allies, GB.ns.Allies
local kA, kB = GA.ns.Realm.Key("Альфа"), GA.ns.Realm.Key("Бета")

check("nothing is sent without consent", next(sentBy) == nil and next(channels) == nil)
check("only the guild master is asked", A1.ShouldAsk() and not A2.ShouldAsk())
check("officers have no right by default", A1.ICan() and not A2.ICan() and OA.ns.Perms.ICan("recruit"))
check("an officer cannot show the guild", not A2.SetShown(true) and not A2.IsShown())
GA.ns.OpenMain("home")
GA.env.GuildCrownDB.cardAsked = nil
A1.AskConsent()
check("asked once", GA.env.GuildCrownDB.cardAsked == true or GA.ns.Schedule.ShouldAsk())
check("shown", A1.SetShown(true) and A1.IsSpeaker() and A1.SaveCard({ x = "Рейды |cffff0000Ср|r\nи Вс", r = true, l = "50", s = "" }))
GB.ns.Allies.SetShown(true); B.SaveCard({ x = "", r = false })
run(60)
check("each guild sees the other", GA.ns.Realm.Guild(kB) ~= nil and GB.ns.Realm.Guild(kA) ~= nil)
local card = GB.ns.Realm.Guild(kA)
check("the card", card.c == 2 and card.o == 2 and card.m == "Гма Первый" and card.e[1].n == "Гма Первый" and card.e[1].on and card.l == 50 and card.r and not card.x:find("[|\n]"), card.x)
check("the officer sits out of the channel", #OA.chans == 0 and #GA.chans == 1)

-- the page of a member without the right brings the channel, and it goes again
OA.ns.OpenMain("allies"); run(40)
check("an open page fills the catalogue", OA.ns.Realm.Guild(kB) ~= nil and #OA.chans == 1)
local vo = OA.ns.AlliesView
check("no buttons without the right", not vo.add:IsShown() and not vo.ours:IsShown() and #vo.all == 2)
vo.selected = kB; vo.Refresh(); check("the same for a guild", not vo.info.main:IsShown() and not vo.info.second:IsShown() and vo.info.rows[1]:IsShown())
OA.env.GuildCrownMainFrame:Hide(); run(150)
check("a closed page leaves the channel", #OA.chans == 0)

-- an envoy: named, asked, agrees
check("named", A1.AddEnvoy("Офа Второй")); run(5)
check("asked, not an envoy yet", A2.EnvoyQuestion() == "Гма Первый" and not A1.IsEnvoy("Офа Второй"))
A2.AnswerEnvoy(true); run(5)
check("agreed, known to the master", A1.IsEnvoy("Офа Второй") and A2.EnvoyQuestion() == nil)
check("one speaks", A1.IsSpeaker() and not A2.IsSpeaker())

-- alliance by the page: /who, offer, answer
GA.ns.OpenMain("allies"); local v = GA.ns.AlliesView
v.selected = kB; v.Refresh(); v.words:SetText("ходим вместе"); click(v.info.main)
fire(GA, "WHO_LIST_UPDATE"); run(70)
check("offered and heard", A1.Get(kB).st == "out" and A1.Get(kB).q == nil and B.Get(kA) and B.Get(kA).st == "in" and B.Get(kA).x == "ходим вместе")
check("the other master is told", said(GB, "предлагает союз") and B.Incoming() == 1)
check("no ally yet", not A1.IsAlly("Бета") and not B.IsAlly("Альфа"))
GB.ns.OpenMain("allies"); local vb = GB.ns.AlliesView
vb.selected = kA; vb.Refresh(); click(vb.info.main); fire(GB, "WHO_LIST_UPDATE"); run(70)
check("allies on both sides", A1.IsAlly("бета") and B.IsAlly("Альфа") and A1.Get(kB).q == nil and B.Get(kA).q == nil)
check("the whole guild knows", A2.IsAlly("Бета") and said(OA, "заключён союз"))

-- the tooltip
GA.tipGuild = "Бета"
GA.env.UnitIsPlayer = function() return true end
local e = GA.env
e.GameTooltip.GetUnit = function() return "x", "mouseover" end
e.GameTooltipTextLeft2 = e.CreateFrame("Frame"); e.GameTooltipTextLeft2:SetText("<Бета>")
check("green in the tooltip", A1.PaintTooltip(e.GameTooltip) and e.GameTooltipTextLeft2:GetText():find("^|cff40ff40<Бета>"))
GA.tipGuild = "Чужая"; e.GameTooltipTextLeft2:SetText("<Чужая>")
check("others are not", not A1.PaintTooltip(e.GameTooltip) and e.GameTooltipTextLeft2:GetText() == "<Чужая>")

-- the button says where it leads
click(v.ours); check("our card, the way back", v.card:IsShown() and not v.info:IsShown() and v.ours.text:GetText() == "Назад к гильдиям")
click(v.ours); check("and back", v.info:IsShown() and v.ours.text:GetText() == "Наша гильдия")
click(v.ours); click(v.list.rows[1]); check("a guild chosen in the list: the same", v.info:IsShown() and v.ours.text:GetText() == "Наша гильдия")

-- our own guild in the list
GA.env.GuildCrownSync.catalog = GA.env.GuildCrownSync.catalog or {}
for _, cat in pairs(GA.env.GuildCrownSync.catalog) do cat[kA] = { n = "Альфа", c = 1, o = 1, m = "", x = "старое", e = {}, b = {}, l = 0, s = 0, by = "Кто-то", at = NOW } end -- heard by an alt
v.Refresh()
local own = 0; for _, g in ipairs(v.all) do if g.key == kA then own = own + 1 end end
check("ours is first and once, from our own data", own == 1 and v.all[1].own and v.all[1].card.c == 2 and v.all[1].card.x ~= "старое")
click(v.list.rows[1])
check("no buttons for ourselves", v.info.title:GetText() == "Альфа" and not v.info.main:IsShown() and not v.info.second:IsShown() and not v.words:IsShown() and v.info.rows[1]:IsShown() and not v.info.rows[1].tell:IsShown())
v.selected = kB; v.Refresh(); check("another guild has them", v.info.rows[1].tell:IsShown() and v.info.second:IsShown())
for _, cat in pairs(GA.env.GuildCrownSync.catalog) do cat[kA] = nil end

-- lies
local R5 = BAD.ns.Realm
local fake = { t = "C", n = "Бета", c = 1, o = 1, m = "", e = { "+Обманщик" }, x = "", r = true, l = 0, s = 0 }
BAD.ns.OpenMain("allies"); run(40); R5.Broadcast(fake); run(5)
check("a stranger's card does not replace the guild's", GA.ns.Realm.Guild(kB).by:find("^Гмб Третий"))
R5.Whisper("Гма Первый", { t = "A", k = "X", n = "Бета", e = {} }); run(5)
check("a stranger does not end the alliance", A1.IsAlly("Бета"))
R5.Whisper("Гма Первый", { t = "A", k = "Y", n = "Гамма", e = {} }); run(5)
check("a yes nobody asked for", not A1.IsAlly("Гамма"))
for _, junk in ipairs({ { t = "C" }, { t = "C", n = 5 }, { t = "C", n = "Г", c = "x", e = 7 }, { t = "A", k = "A" }, { t = "J" }, { t = "J", n = "Альфа", l = {}, c = 7 }, { t = "JS" }, { t = "AK" }, { t = "X" } }) do
  R5.Whisper("Гма Первый", junk); R5.Broadcast(junk) end
run(10)
check("an odd application is made harmless", GA.ns.Applications.List()[1].d.l == 0 and GA.ns.Sync.Delete("gapp", "Обманщик")); run(5)
check("junk breaks nothing", GA.env.ERRORS == 0, GA.env.ERRORS)
for i = 1, 60 do R5.Broadcast({ t = "C", n = "Спам" .. i, e = {} }) end
run(5); check("one player, one guild", (function() local n = 0 for _, g in ipairs(GA.ns.Realm.Guilds()) do if g.key:find("спам") then n = n + 1 end end return n <= 1 end)())

-- events for allies
local E1, X1, XB = GA.ns.Events, GA.ns.AllyEvents, GB.ns.AllyEvents
local function ev(title, allies) local _, err, id = E1.Save(nil, { title = title, kind = "raid", at = NOW + 7200, note = "за|метка", aud = { k = "all", lo = 60 }, allies = allies }) assert(id, err) return id end
local e1, e2, e3 = ev("Ониксия", "all"), ev("Своё"), ev("Для Беты", { kB })
local e4 = ev("Для других", { "гамма" })
run(60)
local function seen() local t = {} for _, it in ipairs(XB.List()) do t[#t + 1] = it.d.x end table.sort(t) return table.concat(t, ",") end
check("the ally sees what is open to it, no more", seen() == "Для Беты,Ониксия", seen())
local got = GB.ns.Sync.Get("xev", kA .. "|" .. e1)
check("what is said of it", got.lo == 60 and got.b == "Гма Первый" and got.s == 0 and got.z:find("^за") and not got.z:find("|") and said(GB, "зовёт: Ониксия"))
E1.Answer(e1, "Гма Первый", "Y"); run(30)
check("the number waits", GB.ns.Sync.Get("xev", kA .. "|" .. e1).s == 0)
run(320); check("and comes", GB.ns.Sync.Get("xev", kA .. "|" .. e1).s == 1)
GB.ns.OpenMain("events"); local ve = GB.ns.EventsView
ve.selected = "al:" .. kA .. "|" .. e1; ve.Refresh()
check("on the events page", #ve.list.items == 2 and ve.ally:IsShown() and not ve.detail:IsShown() and ve.ally.who == "Гма Первый" and ve.ally.count:GetText():find("записались: 1"), ve.ally.count:GetText())
GB.ns.OpenMain("raids"); local vr1 = GB.ns.RaidsView
vr1.selected = "al:" .. kA .. "|" .. e1; vr1.Refresh()
local any = false; for _, b in pairs(vr1.buttons) do any = any or b:IsShown() end
check("on the raids page, nothing to press but the letter", vr1.selected and #vr1.list.items == 2 and vr1.ally:IsShown() and not vr1.detailBody:IsShown() and not any)
-- the ally signs up
GB.level = 50; GB.ns.OpenMain("events"); ve.selected = "al:" .. kA .. "|" .. e1
local xid = kA .. "|" .. e1
local canB = GB.ns.Audience.WhyNot
GB.ns.Audience.WhyNot = function() return "мал уровень" end; ve.Refresh()
check("who does not fit cannot", not XB.Answer(xid, "Y") and ve.ally.hint:GetText():find("мал уровень"))
GB.ns.Audience.WhyNot = canB; ve.Refresh()
click(ve.ally.buttons.Y); check("answered at home", XB.AnswerOf(xid, "Гмб Третий") == "Y" and ve.ally.ours:GetText():find("Гмб Третий"), ve.status:GetText()); run(30)
local function guest(c) local _, list = c.ns.Events.Signups(e1, c.ns.Events.Get(e1)) for _, it in ipairs(list) do if it.guild then return it end end end
local gst = guest(GA)
check("the raid's guild has them, all copies", gst and gst.name == "Гмб Третий" and gst.guild == "Бета" and gst.r == "Y" and gst.m.classFile == "MAGE" and guest(OA) ~= nil)
check("counted", E1.Signups(e1, E1.Get(e1)).Y == 2)
click(ve.ally.buttons.L); run(30); check("another answer", guest(GA).r == "L")
GA.ns.OpenMain("events"); GA.ns.EventsView.selected = e1; GA.ns.EventsView.Refresh()
local sl, row = GA.ns.EventsView.signup, nil
for _, r in ipairs(sl.list.rows) do if r:IsShown() and r.item and r.item.guild then row = r end end
check("in the list with the guild", row and row.info:GetText():find("«Бета»"))
local menu, realMenu = {}, GA.ns.UI.ContextMenu
GA.ns.UI.ContextMenu = function(_, items) for _, i in ipairs(items) do if i.text then menu[i.text] = true end end end
row:GetScript("OnClick")(row, "RightButton"); GA.ns.UI.ContextMenu = realMenu
check("write, invite, no answer for them", menu["Написать в ЛС"] and menu["Пригласить в группу"] and not menu["Буду"])
run(320); local x1 = GB.ns.Sync.Get("xev", xid); check("the numbers go back", x1.s == 2 and x1.o == 1, x1.s .. " " .. x1.o)
local n0 = sentBy["Гмб Третий"]; run(600); check("said once", sentBy["Гмб Третий"] - n0 <= 6, sentBy["Гмб Третий"] - n0)
GA.ns.Sync.Delete("xin", e1 .. "|" .. kB); run(1300); check("lost there: told again", guest(GA) ~= nil)
BAD.ns.Realm.Whisper("Гма Первый", { t = "S", n = "Бета", h = 1, i = e1, l = {} }); run(3)
check("a stranger signs nobody off", guest(GA) ~= nil)
GB.ns.Realm.Whisper("Гма Первый", { t = "S", n = "Бета", h = 1, i = e2, l = { { n = "Лишний", c = "MAGE", l = 60, s = 0, r = "Y" } } })
for _, l in ipairs({ { 5 }, { { n = {}, r = "Y" } }, { { n = "А", r = 7 } }, { { n = "Б", r = "Y", l = "x", c = {}, s = {} } } }) do GB.ns.Realm.Whisper("Гма Первый", { t = "S", n = "Бета", h = 1, i = e3, l = l }) end
run(5); check("not for an event that is not theirs", GA.ns.Sync.Get("xin", e2 .. "|" .. kB) == nil and GA.env.ERRORS == 0)
local cw = GB.ns.Sync.collections.xans.canWrite
check("nobody answers for another", cw("Гмб Третий", { r = "Y", c = "MAGE", l = 60, s = 0, at = 1 }, nil, xid .. "|Гмб Третий") and not cw("Гмб Третий", { r = "Y", c = "MAGE", l = 60, s = 0, at = 1 }, nil, xid .. "|Кто-то") and not cw("Гмб Третий", nil, nil, xid .. "|Кто-то"))
local warned; GB.ns.Listen("EVENT_REMINDER", function(_, d) warned = d.title end)
E1.Save(e1, { title = "Ониксия", kind = "raid", at = NOW + 3500, note = "", aud = { k = "all", lo = 60 } }); run(60); GB.ns.Events.CheckReminders()
check("reminded", warned == "Ониксия", warned)
BAD.ns.Realm.Whisper("Гмб Третий", { t = "E", n = "Альфа", h = 1, l = {} }); run(3)
check("a stranger takes nothing away", seen() == "Для Беты,Ониксия")
for _, l in ipairs({ 5, { 7 }, { { i = "x" } }, { { i = "a|b", k = "raid", a = NOW + 9, x = "z" } }, { { i = "q", k = "raid", a = NOW + 99, x = {}, c = 5, s = "k" } } }) do
  GA.ns.Realm.Whisper("Гмб Третий", { t = "E", n = "Альфа", h = 1, l = l }) end
run(5); check("junk is not taken", GB.env.ERRORS == 0)
E1.Save(e1, { title = "Ониксия 2", kind = "raid", at = NOW + 7200, note = "", aud = { k = "all" } }); E1.Save(e3, { title = "Для Беты", kind = "raid", at = NOW + 7200, note = "", aud = { k = "all" }, allies = "" }); run(60)
check("changed: told at once, the choice stays; hidden: gone", seen() == "Ониксия 2", seen())
E1.Delete(e1); run(260); check("deleted: gone", seen() == "", seen())
check("the guests go with it", GA.ns.Sync.Get("xin", e1 .. "|" .. kB) == nil)
check("the answers wait until its time has passed", GB.ns.Sync.Count("xans") > 0, GB.ns.Sync.Count("xans"))

-- groups for allies
local GG, GO, GBg = GA.ns.Groups, OA.ns.Groups, GB.ns.Groups
check("posts", GG.Post({ m = "L", d = "strat", r = "TH", x = "ключ|есть", al = "all" }) and GO.Post({ m = "S", d = "ubrs", r = "D", x = "" })); run(60)
local function board(c, name) for _, it in ipairs(c.ns.Groups.List()) do if it.name == name then return it end end end
local bp = board(GB, "Гма Первый")
check("the ally has it on the board", bp and bp.guild == "Бета" == false and bp.guild == "Альфа" and bp.p.d == "strat" and bp.p.c == "MAGE" and bp.p.al == nil)
check("not what is for the guild only", board(GB, "Офа Второй") == nil and board(OA, "Гма Первый").guild == nil)
check("told at the top of the screen", GB.ns.GroupAlerts.Frame() and GB.ns.GroupAlerts.Frame().title:GetText():find("«Альфа»"))
GB.ns.OpenMain("groups"); local vg = GB.ns.GroupsView
local gr; for _, r in ipairs(vg.list.rows) do if r:IsShown() and r.item and r.item.guild then gr = r end end
check("the row says whose", gr and gr.info:GetText():find("«Альфа»") and gr.action:IsShown())
GA.ns.OpenMain("groups"); local vga = GA.ns.GroupsView
check("asks", GBg.Want("Гма Первый", "H")); run(3)
local rq = GG.RequestList()[1]
check("the leader sees who", rq and rq.name == "Гмб Третий" and rq.guild == "Бета" and rq.r == "H" and rq.m.level == 50 and said(GA, "хочет в группу"))
vga.Refresh(); check("in the list of requests", vga.reqList.rows[1].name:GetText():find("«Бета»"))
local asked; GA.env.C_PartyInfo = { InviteUnit = function(n) asked = n end }
check("invited", GG.Accept("Гмб Третий") and asked:find("^Гмб Третий") and #GG.RequestList() == 0, asked)
GBg.Want("Гма Первый", "T"); run(3); GG.Decline("Гмб Третий"); run(3)
check("declined, and told", said(GB, "не берёт вас") and GBg.sent["Гма Первый"] == nil)
GB.env.IsInGroup = function() return true end; GBg.Want("Гма Первый", "T"); run(3)
check("from another group", GG.RequestList()[1].g == true and select(3, GG.Accept("Гмб Третий")) == true); run(3)
check("asked to leave it", said(GB, "Выйдите из своей группы"))
GB.env.IsInGroup = function() return false end; fire(GB, "GROUP_ROSTER_UPDATE"); run(5)
check("free now: the leader knows", GG.RequestList()[1] and not GG.RequestList()[1].g)
BAD.ns.Realm.Whisper("Гма Первый", { t = "GW", n = "Гамма", r = "T" }); BAD.ns.Realm.Whisper("Гмб Третий", { t = "GC", n = "Альфа", d = "" }); BAD.ns.Realm.Whisper("Гмб Третий", { t = "G", n = "Альфа", h = 1, l = {} }); run(3)
check("strangers: no request, no call, nothing taken away", #GG.RequestList() == 1 and not said(GB, "Обманщик") and board(GB, "Гма Первый"))
for _, l in ipairs({ { 5 }, { { t = 1, e = NOW + 9 } }, { { t = NOW, e = NOW + 90, m = "L", d = "нет", r = "T", x = "", a = "Я" } } }) do GA.ns.Realm.Whisper("Гмб Третий", { t = "G", n = "Альфа", h = 1, l = l }) end
run(5); check("junk", GB.env.ERRORS == 0 and #GB.ns.AllyGroups.List() == 0)
GG.Extend(); run(60); check("the next list brings it back", board(GB, "Гма Первый"))
GG.Remove(); run(60); check("taken off: gone", board(GB, "Гма Первый") == nil)
check("one who looks for a group", GBg.Post({ m = "S", d = "strat", r = "HD", x = "", al = { kA } })); run(60)
check("called by an ally", board(GA, "Гмб Третий") and GG.Call("Гмб Третий") and asked:find("^Гмб Третий")); run(3)
check("knows who calls", said(GB, "зовёт вас в группу"))
GBg.Remove(); GO.Remove(); run(60); check("nothing left", #GG.List() == 0 and #GBg.List() == 0)
vga.allies:Set("all"); vga.form.places = { strat = true }; vga.form.roles = { T = true }; click(vga.post)
check("the form gives the choice to the post", GG.Mine() and GG.Mine().al == "all"); GG.Remove()

-- the forms
local vp = GA.ns.EventsView; GA.ns.OpenMain("events"); vp.OpenForm(e2)
local pick = vp.form.allies
local function tick(i) click(pick.buttons[i]) end
check("nobody by default", pick:Get() == nil and pick.text:GetText() == "Только наша гильдия" and #pick.items == 3 and pick.items[3].text == "Бета")
tick(3); check("one guild", type(pick:Get()) == "table" and pick:Get()[1] == kB and pick.text:GetText() == "«Бета»")
tick(2); check("all", pick:Get() == "all"); tick(1); check("nobody again", pick:Get() == nil)
tick(3); click(vp.form.save); check("saved with the event", E1.Get(e2).al and E1.Get(e2).al[1] == kB and vp.meta:GetText():find("союзники: «Бета»"), vp.form.status:GetText())
GA.ns.OpenMain("raids"); local vq = GA.ns.RaidsView; vq.OpenForm(nil)
local rf = vq.form
check("the raid form asks too", rf.aud:IsShown() and rf.allies:IsShown() and rf.audValue == "all")
rf.name:SetText("Рейд с союзом"); rf.day = 1; rf.audValue = "rank:1"; click(rf.allies.buttons[2]); click(rf.save)
local rd = GA.ns.Raids.Get(vq.selected)
local re = rd and E1.Get(rd.ev)
check("the event knows for whom it is", re and re.al == "all" and re.aud.k == "rank" and re.aud.r == 1 and re.aud.lo == 60, rf.status:GetText())
vq.OpenForm(vq.selected); check("shown when opened again", rf.audValue == "rank:1" and rf.allies:Get() == "all")
rf.audValue = "all"; click(rf.allies.buttons[1]); click(rf.save); re = E1.Get(rd.ev)
check("changed from the raid", re.al == nil and re.aud.k == "all")
click(rf.allies.buttons[2]); vq.OpenForm(vq.selected); click(rf.allies.buttons[2]); click(rf.save); run(60)
check("the ally sees the raid", seen():find("Рейд с союзом", 1, true), seen())
GA.ns.Raids.Cancel(vq.selected); run(60); check("cancelled: gone from the ally", not seen():find("Рейд с союзом", 1, true), seen())
local rid = vq.selected; GA.ns.Raids.Delete(rid); E1.Delete(e4)
run(60); check("one is left for the end", seen() == "Своё", seen())

check("ended by one side", A1.Break(kB)); run(70)
check("their events end with the alliance", #XB.List() == 0); E1.Delete(e2)
check("ended on both", not A1.IsAlly("Бета") and not B.IsAlly("Альфа") and A1.Get(kB) == nil and B.Get(kA) == nil and said(GB, "больше нет"))
A1.Offer(kB, ""); run(70); B.Break(kA); run(70)
check("an offer refused", A1.Get(kB) == nil and B.Get(kA) == nil and said(GA, "не приняла"))

-- the master is away: the officer speaks
GA.online = false; fire(OA, "GUILD_ROSTER_UPDATE"); run(60)
check("the next envoy takes over", A2.IsSpeaker() and #OA.chans == 1)
run(360); check("and is believed", GB.ns.Realm.Guild(kA).by:find("^Офа Второй"), GB.ns.Realm.Guild(kA).by)

-- a player without a guild
FR.ns.OpenMain("home")
local vf, P = FR.ns.AlliesView, FR.ns.Applications
for _, cat in pairs(FR.env.GuildCrownSync.catalog or {}) do for k in pairs(cat) do cat[k] = nil end end
vf.selected = nil; vf.Refresh()
check("nothing heard yet: the button and why it is off", vf.info.main:IsShown() and vf.appWords:IsShown() and vf.status:GetText():find("выберите гильдию"))
run(30)
check("the first guild is chosen by itself", vf.selected ~= nil and vf.info.main.text:GetText() == "Подать заявку в гильдию")
check("without a guild: the search opens", FR.ns.IsPageShown("allies") and vf.title:GetText() == "Поиск гильдии" and not vf.ours:IsShown())
check("the guilds are listed", FR.ns.Realm.Guild(kA) ~= nil and FR.ns.Realm.Guild(kB) ~= nil)
check("a closed guild takes nobody", P.WhyNot(kB) ~= nil)
FR.level = 20; check("the level", P.WhyNot(kA):find("50")); FR.level = 60
vf.selected = kA; vf.Refresh(); vf.role = "H"; vf.appTime:SetText("вечером"); vf.appWords:SetText("хочу в рейд")
click(vf.info.main); run(5)
check("applied and received", P.Mine(kA).st == "sent" and said(FR, "получила вашу заявку"))
local PA = OA.ns.Applications
local item = PA.List()[1]
check("the officer sees it", item and item.name == "Вася" and item.d.r == "H" and item.d.x == "хочу в рейд" and item.d.l == 60 and PA.NewCount() == 1)
check("twice is not needed", not P.Apply(kA, { r = "H" }))
GA.online = true; fire(GA, "GUILD_ROSTER_UPDATE"); fire(OA, "GUILD_ROSTER_UPDATE"); fire(GA, "PLAYER_ENTERING_WORLD"); run(120)
OA.ns.OpenMain("recruit"); local vr = OA.ns.RecruitView
check("the recruit page opens on applications", vr.apps and OA.ns.ApplicationList.list ~= nil)
check("declined", PA.Decline("Вася")); run(10)
check("the player is told", P.Mine(kA).st == "no" and said(FR, "отклонила вашу заявку"), P.Mine(kA).st)
check("a pause after a refusal", P.WhyNot(kA):find("7"))
NOW = NOW + 8 * 86400; run(400)
check("a week later", P.WhyNot(kA) == nil and P.Apply(kA, { r = "D", h = "", x = "" }), P.WhyNot(kA)); run(70)
check("a new one", PA.NewCount() == 1, PA.NewCount())
check("invited", PA.Invite("Вася") and OA.invites[1]:find("^Вася")); run(10)
check("the player knows", P.Mine(kA).st == "inv")
FR.guild = "Альфа"; guilds["Альфа"][3] = { name = "Вася", rank = 4, c = FR }
for _, c in ipairs({ FR, GA, OA }) do fire(c, "PLAYER_GUILD_UPDATE", "player"); fire(c, "GUILD_ROSTER_UPDATE") end
run(150)
check("joined: nothing is left", next(FR.env.GuildCrownDB.apps or {}) == nil and OA.ns.Sync.Get("gapp", "Вася") == nil)
check("a plain member does not get applications", next(FR.ns.Applications.List()) == nil and FR.ns.Sync.Raw("gapp", "Вася") == nil)
check("the new member knows the envoys", FR.ns.Allies.IsShown() and FR.ns.Allies.IsEnvoy("Офа Второй") and FR.ns.Allies.IsEnvoy("Гма Первый"))

-- only a plain member of ours is in the game: the alliance and the applications go on
MA = FR; GA.online, OA.online = false, false
local function rosters() for _, c in ipairs(clients) do if c.guild and c.online then fire(c, "GUILD_ROSTER_UPDATE") end end end
rosters(); run(200)
local M = MA.ns.Allies
check("a plain member carries", M.IsSpeaker() and not M.ICan() and #MA.chans == 1, M.Speaker())
run(1000)
check("the guild stays in the catalogue, the carrier unseen", GB.ns.Realm.Guild(kA).by:find("^Вася") and #GB.ns.Realm.Guild(kA).e == 2 and not GB.ns.Realm.Guild(kA).e[1].on)
check("the other guild offers", B.Offer(kA, "к вам")); run(100)
check("a carrier takes it", M.Get(kB).st == "in" and B.Get(kA).q == nil and not M.IsAlly("Бета"))
check("but does not decide", not M.Accept(kB) and not M.Break(kB))
local NEW = Client("Петя", nil); start(NEW); run(30); NEW.ns.OpenMain("allies"); run(40)
local PN = NEW.ns.Applications
check("an application by a carrier", PN.Apply(kA, { r = "T", h = "", x = "секрет" })); run(10)
check("the player hears it has come", PN.Mine(kA).st == "sent" and MA.env.GuildCrownDB.carried["Петя"] ~= nil)
check("the carrier sees nothing of it", #MA.ns.Applications.List() == 0 and MA.ns.Applications.NewCount() == 0 and not MA.ns.Applications.Decline("Петя"))
-- the officer comes later, without the right to alliances; the carrier hands over
OA.online = true; rosters(); fire(OA, "PLAYER_ENTERING_WORLD"); OA.ns.Sync.SendHello(); run(150)
check("handed over to the officer", PA.List()[1] and PA.List()[1].name == "Петя" and PA.List()[1].d.x == "секрет" and next(MA.env.GuildCrownDB.carried) == nil)
check("the officer has the offer too", A2.Get(kB) and A2.Get(kB).st == "in")
A2.RemoveEnvoy("Офа Второй"); run(100)
check("the officer is an envoy no more; still first in turn", A2.IsSpeaker() and not M.IsSpeaker() and not A2.IsEnvoy("Офа Второй"))
A2.SetCarry(false); run(150)
check("switched off: the member again", M.IsSpeaker() and not A2.IsSpeaker() and #OA.chans <= 1)
PA.Decline("Петя"); run(20)
check("the refusal goes through the carrier", PN.Mine(kA).st == "no", PN.Mine(kA).st)
-- the master comes, accepts and leaves at once, before it is told: the member tells it
GB.online = false; GA.online = true; rosters(); fire(GA, "PLAYER_ENTERING_WORLD"); GA.ns.Sync.SendHello(); run(150)
check("the master has the offer", A1.Get(kB) and A1.Get(kB).st == "in")
check("accepted while they are away", A1.Accept(kB, A1.Bringer(kB)) and A1.Get(kB).q == "Y"); run(30)
GA.online = false; rosters(); run(60)
GB.online = true; rosters(); fire(GB, "PLAYER_ENTERING_WORLD"); run(1100)
check("told later by the member", B.IsAlly("Альфа") and M.Get(kB).q == nil and M.IsAlly("Бета"))
check("the carriers are known to the ally", (function() for _, n in ipairs(B.Get(kA).h or {}) do if n == "Вася" then return true end end end)())
-- one they do not know
local LATE = Client("Новенький", "Альфа", 4); start(LATE); rosters(); run(200)
GB.ns.Sync.Put("ally", kA, (function() local d = {} for k, x in pairs(B.Get(kA)) do d[k] = x end d.h = { "Вася" } return d end)())
B.Break(kA); M.SetCarry(false); run(1500)
check("the newcomer speaks", LATE.ns.Allies.IsSpeaker(), LATE.ns.Allies.Speaker())
check("the end reaches even so", not LATE.ns.Allies.IsAlly("Бета") and B.Get(kA) == nil)
BAD.ns.Realm.Whisper("Новенький", { t = "A", k = "A", n = "Дельта", e = {}, h = { "Обманщик" } }); run(5)
check("a stranger's offer waits for the master", LATE.ns.Allies.Get(BAD.ns.Realm.Key("Дельта")).st == "in" and not LATE.ns.Allies.IsAlly("Дельта"))
-- rights of records: a copy cannot make an alliance nobody decided
local can = LATE.ns.Sync.collections.ally.canWrite
check("no alliance without a decision", not can("Вася", { n = "Гамма", st = "ally", t = 1 }, nil, BAD.ns.Realm.Key("Гамма")) and not can("Вася", { n = "Гамма", st = "ally", t = 1, o = "Вася" }, nil, BAD.ns.Realm.Key("Гамма"))
  and can("Вася", { n = "Гамма", st = "ally", t = 1, o = "Гма Первый" }, nil, BAD.ns.Realm.Key("Гамма")))
M.SetCarry(true); A2.SetCarry(true); GA.online = true; rosters(); fire(GA, "PLAYER_ENTERING_WORLD"); GA.ns.Sync.SendHello(); run(200)
check("the master speaks again", A1.IsSpeaker() and not M.IsSpeaker() and #LATE.chans == 0)

-- review: an impostor speaks for a silent guild and says "got it"
GB.ns.OpenMain("home"); GB.ns.Allies.SetShown(true)
local kD = A1.IsAlly("Бета") and kB
if not kD then A1.Offer(kB, ""); run(100); B.Accept(kA, B.Bringer(kA)); run(100) end
check("allies again", A1.IsAlly("Бета") and B.IsAlly("Альфа"))
GB.online = false; run(800)
fake.n = "Бета"; BAD.ns.Realm.On("A", function(msg, sender) BAD.got = msg.k; BAD.ns.Realm.Whisper(sender, { t = "AK", k = msg.k, n = "Бета", h = { "Обманщик" } }) end)
BAD.ns.OpenMain("allies"); run(40); BAD.ns.Realm.Broadcast(fake); run(3)
check("the impostor holds the card of the silent guild", GA.ns.Realm.Guild(kB).by:find("^Обманщик"))
A1.Break(kB); BAD.ns.Realm.Broadcast(fake); run(70)
check("their word does not end the matter", BAD.got == "X" and A1.Get(kB) and A1.Get(kB).q == "X" and (A1.Get(kB).h or {})[1] ~= "Обманщик")
BAD.ns.Realm.Whisper("Гма Первый", { t = "A", k = "A", n = "Бета", e = {} }); run(3)
check("nor does their offer push it out", A1.Get(kB).st == "end")
GB.online = true; fire(GB, "PLAYER_ENTERING_WORLD"); run(1300)
check("the true guild is told in the end", A1.Get(kB) == nil and B.Get(kA) == nil, A1.Get(kB) and A1.Get(kB).st)

-- the addon switched off while playing on; an officer with an old version
local peers = GA.ns.Sync.peers
peers["Офа Второй"] = peers["Офа Второй"] or { ver = "1.50.0", p = 2, seen = NOW }; peers["Офа Второй"].seen = NOW
check("answers", A1.Answers("Офа Второй"))
peers["Офа Второй"].seen = NOW - 3600
check("silent for an hour: does not", not A1.Answers("Офа Второй")); peers["Офа Второй"].seen = NOW
check("an old version does not", not A1.Answers("Никто Такой"))

-- a new guild master: what the old one has written goes on under the new name
guilds["Альфа"][1].rank, guilds["Альфа"][2].rank = 4, 0
rosters(); run(200)
local _, rec = OA.ns.Sync.Get("gcard", "show")
check("the card goes over to the new master", rec.a == "Офа Второй" and A1.IsShown())
check("the envoy stays", A2.IsEnvoy("Гма Первый") and OA.ns.Sync.Get("envoy", "Гма Первый").by == "Офа Второй")
guilds["Альфа"][1].rank, guilds["Альфа"][2].rank = 0, 1
rosters(); run(200); check("and back", select(2, GA.ns.Sync.Get("gcard", "show")).a == "Гма Первый")

-- old alliances are no news for a newcomer
LATE.prints = {}
LATE.ns.Sync.collections.ally.canWrite = function() return true end
A1.AddManual("Давняя", ""); LATE.ns.Sync.Put("ally", "старая", { n = "Старая", st = "ally", t = NOW }); run(3)
check("no news of an old alliance", not said(LATE, "заключён союз"))
LATE.ns.Sync.Delete("ally", "старая"); A1.Break(GA.ns.Realm.Key("Давняя")); run(3)

-- one who cannot get into the channel lets the next one speak
local state = GA.ns.Realm.State
check("the master speaks", A1.IsSpeaker())
GA.ns.Realm.State = function() return "full" end; run(75)
check("too many channels: the next one speaks", not A1.IsSpeaker() and A2.Speaker() == "Офа Второй" and A1.Speaker() == "Офа Второй" and A2.IsSpeaker())
GA.ns.Realm.State = state; run(950)
check("later the first one again", A1.IsSpeaker() and not A2.IsSpeaker())

-- who has said no may be asked again; who has agreed is not asked twice
A2.RemoveEnvoy("Офа Второй"); run(3); A1.AddEnvoy("Офа Второй"); run(3); A2.AnswerEnvoy(false); run(3)
check("refused", not A2.IsEnvoy("Офа Второй") and A2.EnvoyQuestion() == nil)
A1.AddEnvoy("Офа Второй"); run(3); check("asked again", A2.EnvoyQuestion() == "Гма Первый")
A2.AnswerEnvoy(true); run(3); A1.AddEnvoy("Офа Второй"); run(3); check("the consent stays", A1.IsEnvoy("Офа Второй"))

-- carriers do not wait for the records of the guild
local SLOW = Client("Медленный", "Альфа", 4); SLOW.ns.Sync.Settled = function() return false end
start(SLOW); rosters(); run(120)
check("a carrier while the data is still loading", SLOW.ns.Sync.Get("carry", "Медленный") ~= nil)

-- an application written anew takes the place of the old one
local form = { t = "J", n = "Альфа", c = "MAGE", l = 60, s = 0, r = "D", h = "", x = "первая" }
GA.ns.Realm.Receive(Serializer:Serialize(form), "WHISPER", "Правка"); run(3)
form.x, form.r = "вторая", "H"; GA.ns.Realm.Receive(Serializer:Serialize(form), "WHISPER", "Правка"); run(3)
local ap = GA.ns.Sync.Get("gapp", "Правка")
check("the application as written last", ap.x == "вторая" and ap.r == "H" and ap.st == "new")

-- by hand
check("by hand", A1.AddManual("Без Аддона", "друзья") and A1.IsAlly("без аддона")); run(5)
check("the guild has it", A2.IsAlly("Без Аддона") and A1.Break(GA.ns.Realm.Key("Без Аддона")) and not A1.IsAlly("Без Аддона"))

-- no more shown
A1.SetShown(false); run(5)
v.Refresh(); check("ours says it is hidden", v.list.rows[1].state:GetText():find("не видна другим"))
check("hidden: gone from the others", GB.ns.Realm.Guild(kA) == nil)
GA.env.GuildCrownMainFrame:Hide(); OA.env.GuildCrownMainFrame:Hide(); run(150)
check("and nobody of the guild is in the channel", #GA.chans == 0 and #OA.chans == 0)

-- a channel that swallows our messages
BANNED["Гмб Третий" .. "GuildCrownH"] = true
run(1000)
check("the next channel name", GB.chans[1] == "GuildCrownH2", GB.chans[1])
BANNED["Гмб Третий" .. "GuildCrownH"] = nil; run(2400)
check("back on the first name when it works", GB.chans[1] == "GuildCrownH", GB.chans[1])
sentBy = {}; run(3600)
check("an hour of a speaker is cheap", (sentBy["Гмб Третий"] or 0) <= 40 and (sentBy["Офа Второй"] or 0) == 0, sentBy["Гмб Третий"])
print("messages of a speaker in an hour", sentBy["Гмб Третий"])
for _, c in ipairs(clients) do if c.env.ERRORS > 0 then ERRORS = ERRORS + c.env.ERRORS print(c.name) for _, p in ipairs(c.prints) do if p:find("ERR") then print(p) end end end end
print("ERRORS", ERRORS)
