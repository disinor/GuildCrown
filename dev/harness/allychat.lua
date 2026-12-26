-- The chat of allied guilds: several clients in two guilds, as in allies.lua.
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


local GA, OA, GB, OB, BAD = Client("Гма Первый", "Альфа", 0), Client("Офа Второй", "Альфа", 1), Client("Гмб Третий", "Бета", 0), Client("Обе Пятый", "Бета", 3), Client("Обманщик", nil)
for _, c in ipairs(clients) do start(c) end
Serializer = GA.env.LibStub("AceSerializer-3.0")
run(60)
local function rosters() for _, c in ipairs(clients) do if c.online and c.guild then fire(c, "GUILD_ROSTER_UPDATE") end end run(2) end
local kA, kB = GA.ns.Realm.Key("Альфа"), GA.ns.Realm.Key("Бета")
local function chat(c) return c.ns.AllyChat end
local function texts(c) local r = {} for _, l in ipairs(chat(c).List()) do r[#r + 1] = l.x end return table.concat(r, ",") end
check("no ally: no chat", not chat(OA).On() and not chat(OA).Send("эй"))
OA.ns.OpenMain("home"); OA.ns.OpenMain("messages")
check("no ally: no row", OA.ns.MessagesView.list.items[2] == nil)
GA.ns.Allies.SetShown(true); GB.ns.Allies.SetShown(true); run(60)
GA.ns.Allies.Offer(kB, ""); run(30); GB.ns.Allies.Accept(kA); run(60)
check("allied", GA.ns.Allies.IsAlly("Бета") and OB.ns.Allies.IsAlly("Альфа") and chat(OA).On())
check("the row appears", OA.ns.MessagesView.list.items[2] and OA.ns.MessagesView.list.items[2].room == "allies")

check("sent by one who does not speak for the guild", chat(OA).Send("  всем |привет ")); run(1)
check("own guild at once", texts(GA) == "всем  привет", texts(GA))
run(8)
check("the ally's guild, everyone", texts(GB) == "всем  привет" and texts(OB) == "всем  привет", texts(OB))
local l = chat(OB).Last()
check("who and from where", l.n == "Офа Второй" and l.g == "Альфа" and l.k == kA and l.new and l.c == "MAGE" and chat(OA).Last().g == nil)
chat(GB).Send("ответ"); run(8)
check("and back, once each", texts(OA) == "всем  привет,ответ" and texts(GA) == texts(OA) and chat(OA).Last().g == "Бета", texts(OA))

-- the page
local v, shown = OA.ns.MessagesView, {}
v.chats.allies.log.AddMessage = function(_, t) shown[#shown + 1] = t end
v.chats.allies.log.Clear = function() shown = {} end
v.OpenChat("allies")
check("opened, read", v.chats.allies:IsShown() and not v.chats.guild:IsShown() and chat(OA).Unread() == 0 and #shown == 2 and shown[2]:find("<Бета>", 1, true) and shown[2]:find("|Hgcplayer:Гмб Третий|h", 1, true))
local link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Меч |Hx]|h|r"
run(2); chat(OB).Send("вот |cffa335ee|Hitem:19019::::60|h[Меч]|h|r и |Hplayer:Зло|h[клик]|h"); run(8)
check("an item link stays, others do not", #shown == 3 and shown[3]:find("|cffa335ee|Hitem:19019::::60|h[Меч]|h|r", 1, true) and not shown[3]:find("|Hplayer", 1, true), shown[3])
check("a false link is only text", not (chat(OA).Clean(link) or ""):find("|", 1, true))
local menu, told
OA.ns.UI.ContextMenu = function(_, items) menu = items end
OA.ns.GuildActions.Whisper = function(m) told = m.fullName end
v.chats.allies.log:GetScript("OnHyperlinkClick")(v.chats.allies.log, "gcplayer:Обе Пятый", "", "LeftButton")
menu[1].func(); check("a click on an ally: a whisper", #menu == 1 and told == "Обе Пятый")
run(2); check("too long", not chat(OA).Send(("я"):rep(201)) and select(2, chat(OA).Send(("я"):rep(201))):find("200"))
check("empty", not chat(OA).Send("  "))
check("too fast", chat(OA).Send("раз") and not chat(OA).Send("два")); run(8)

-- one who was not in the game
OB.online = false; rosters(); chat(OA).Send("без Обе"); run(8)
check("not there", not texts(OB):find("без Обе")); OB.online = true; rosters()
local LATE = Client("Новенький", "Бета", 4); start(LATE); rosters(); run(40)
check("a newcomer gets what was said, of both guilds", texts(LATE) == texts(GB) and chat(LATE).List()[1].g == "Альфа" and chat(LATE).List()[2].g == nil, texts(LATE))

-- nobody of the ally is in the game: they ask when they come
local all = { GB, OB, LATE }
for _, c in ipairs(all) do c.online = false end rosters(); run(5)
chat(OA).Send("пока никого"); run(30)
for _, c in ipairs(all) do c.online = true end rosters(); run(700)
check("got when they are back, everyone", texts(GB):find("пока никого") and texts(LATE):find("пока никого"), texts(GB))
check("in the order of time, no doubles", select(2, texts(GB):gsub("пока никого", "")) == 1 and select(2, texts(GB):gsub("ответ", "")) == 1)

-- strangers and false names
local n = #chat(GA).List()
local function push(c, msg, who) c.ns.Realm.Receive(Serializer:Serialize(msg), "WHISPER", who) run(1) end
local line = { i = "abc", t = NOW, a = "Кто-то", c = "MAGE", x = "обман" }
push(GA, { t = "L", n = "Бета", l = { line } }, "Обманщик"); push(GA, { t = "L", n = "Гамма", l = { line } }, "Обманщик")
check("a stranger is not believed", #chat(GA).List() == n)
push(GA, { t = "L", n = "Бета", l = { { i = "abd", t = NOW, a = "Офа Второй", c = "", x = "я офицер" }, { i = 5 }, 7, { i = "abe", t = NOW, a = "Х", x = {} } } }, "Гмб Третий")
check("an ally cannot speak as our member, nonsense is dropped", #chat(GA).List() == n)
for i = 1, 30 do OA.ns.Sync.SendGuild("xc", { i = ("%x"):format(i), t = NOW, x = "спам", c = "" }) end run(8)
check("a flood is cut", select(2, texts(GA):gsub("спам", "")) <= 20)

-- quiet when nothing is said
sentBy = {}; run(3600)
check("an hour of silence is cheap", (sentBy["Гмб Третий"] or 0) <= 60, sentBy["Гмб Третий"])
print("messages of a speaker in an hour", sentBy["Гмб Третий"])

-- the end of the alliance
v.OpenChat("allies"); GA.ns.Allies.Break(kB); run(60)
check("the end: no chat, the guild's one is open", not chat(OA).On() and v.room == "guild" and v.chats.guild:IsShown() and not v.chats.allies:IsShown())
n = #chat(GB).List(); run(2); check("nothing goes there any more", not chat(OA).Send("эй") and #chat(GB).List() == n)
for _, c in ipairs(clients) do if c.env.ERRORS > 0 then ERRORS = ERRORS + c.env.ERRORS print(c.name) for _, p in ipairs(c.prints) do if p:find("ERR") then print(p) end end end end
print("ERRORS", ERRORS)
