-- Faults found by the review before 1.50.0, each in a world of its own: several clients of two
-- guilds joined by a "server" (as in allies.lua).
local root, H = arg[1], arg[1] .. "/dev/harness/"
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info == nil and "" or tostring(info)) ERRORS = ERRORS + 1 end end

local function World(scenario)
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

local function rosters() for _, c in ipairs(clients) do if c.guild and c.online then fire(c, "GUILD_ROSTER_UPDATE") end end end
local function on(c) c.online=true; rosters(); fire(c,"PLAYER_ENTERING_WORLD"); c.ns.Sync.SendHello() end
local function off(c) c.online=false; for _,ch in pairs(channels) do ch[c]=nil end; c.chans={}; rosters() end
local function ser(d) if not d then return "nil" end local t={} for k,v in pairs(d) do t[#t+1]=k.."="..(type(v)=="table" and "{"..table.concat(v,",").."}" or tostring(v)) end table.sort(t) return table.concat(t," ") end

local GA, OA, ME = Client("Гма Первый", "Альфа", 0), Client("Офа Второй", "Альфа", 1), Client("Мем Четвёртый", "Альфа", 4)
local GB, OB = Client("Гмб Третий", "Бета", 0), Client("Вба Младший", "Бета", 1)
local FR = Client("Вася", nil)
for _, c in ipairs(clients) do start(c) end
run(100)
local A, B = GA.ns.Allies, GB.ns.Allies
local kA, kB = GA.ns.Realm.Key("Альфа"), GA.ns.Realm.Key("Бета")
A.SetShown(true) A.SaveCard({ x = "", r = true }) B.SetShown(true) B.SaveCard({ x = "", r = true }) run(100)
local function ally() A.Offer(kB, "") run(100) B.Accept(kA) run(100) end
local w = { GA = GA, OA = OA, ME = ME, GB = GB, OB = OB, FR = FR, A = A, B = B, kA = kA, kB = kB, run = run, on = on, off = off, ally = ally, said = said, click = click,
  skip = function(s) NOW = NOW + s end, now = function() return NOW end }
scenario(w)
for _, c in ipairs(clients) do if c.env.ERRORS ~= 0 then check("no errors of " .. c.name, false, c.env.ERRORS) end end
end

World(function(w)
  w.off(w.ME) w.run(5) w.A.Offer(w.kB, "hi") w.run(100)
  w.off(w.GA) w.off(w.OA) w.run(5) w.on(w.ME) w.run(300)
  w.B.Accept(w.kA) w.run(200)
  check("a member who has not seen the offer does not answer for the guild", w.B.Get(w.kA).st == "ally" and w.B.Get(w.kA).q == "Y")
  w.on(w.GA) w.run(1500)
  check("the master is back: both are allies", w.A.Get(w.kB).st == "ally" and w.B.Get(w.kA).st == "ally" and w.B.Get(w.kA).q == nil)
end)
World(function(w)
  w.off(w.ME) w.run(5) w.ally()
  w.off(w.GA) w.off(w.OA) w.run(5) w.on(w.ME) w.run(300)
  w.B.Break(w.kA) w.run(200) w.on(w.GA) w.run(1500)
  check("the end of an alliance is not lost either", w.A.Get(w.kB) == nil and w.B.Get(w.kA) == nil)
end)
World(function(w)
  w.A.AddManual("Бета", "друзья") w.run(5) w.A.Offer(w.kB, "") w.run(100) w.A.Break(w.kB) w.run(100)
  local d = w.A.Get(w.kB)
  check("an offer taken back leaves the mark made by hand", d and d.m and d.note == "друзья" and d.st == "man", d and d.st)
  w.A.Break(w.kB) w.run(5) w.off(w.GB) w.off(w.OB) w.run(5)
  w.A.Offer(w.kB, "") w.run(5) w.A.Break(w.kB) w.run(5)
  check("taking back what nobody got is no refusal", not w.said(w.GA, "не приняла"))
end)
World(function(w)
  for i = 1, 30 do w.FR.ns.Realm.Whisper("Гма Первый", { t = "A", k = "A", n = "Фейк" .. i, e = {} }) if i % 20 == 0 then w.run(60) end end
  w.run(70)
  check("one stranger, one offer", w.A.Incoming() == 1, w.A.Incoming())
end)
World(function(w)
  w.off(w.GB) w.off(w.OB) w.run(800)
  local card = { t = "C", n = "Бета", c = 1, o = 1, m = "", e = { "+Вася" }, x = "", r = true, l = 0, s = 0 }
  w.FR.ns.OpenMain("allies") w.run(40) w.FR.ns.Realm.Broadcast(card) w.run(5)
  check("after a long silence another may speak", w.GA.ns.Realm.Guild(w.kB).by:find("^Вася"))
  w.on(w.GB) for _ = 1, 4 do w.run(300) w.FR.ns.Realm.Broadcast(card) end
  check("the real ones take their card back", w.GA.ns.Realm.Guild(w.kB).by:find("^Гмб"), w.GA.ns.Realm.Guild(w.kB).by)
end)
World(function(w)
  local P = w.FR.ns.Applications
  w.FR.ns.OpenMain("allies") w.run(100) P.Apply(w.kA, { r = "D", h = "", x = "" }) w.run(5)
  check("applied", #w.GA.ns.Applications.List() == 1)
  for _, c in ipairs({ w.GA, w.OA, w.ME }) do w.off(c) end
  w.run(60) P.Withdraw(w.kA) w.run(10) w.on(w.GA) w.on(w.OA) w.run(1500)
  check("taken back while nobody was there: they learn it later", #w.GA.ns.Applications.List() == 0 and P.Mine(w.kA) == nil and next(w.FR.env.GuildCrownDB.apps) == nil)
  P.Apply(w.kA, { r = "D", h = "", x = "" }) w.run(5)
  for _, c in ipairs({ w.GA, w.OA, w.ME }) do w.off(c) end
  w.skip(4 * 86400) w.run(60)
  local seen for _, g in ipairs(w.FR.ns.Allies.List()) do seen = seen or g.key == w.kA end
  check("a silent guild with an application stays in the list", seen and w.FR.ns.Realm.Guild(w.kA) == nil)
  w.skip(40 * 86400) w.run(130)
  check("and is forgotten after a month", P.ActiveCount() == 0)
end)
World(function(w)
  local E, X = w.GA.ns.Events, w.GB.ns.AllyEvents
  w.ally() w.off(w.OA) w.off(w.ME) w.run(5)
  local _, _, id = E.Save(nil, { title = "Рейд", kind = "raid", at = w.now() + 86400, note = "", aud = { k = "all" }, allies = "all" })
  w.run(100)
  local xid = w.kA .. "|" .. tostring(id)
  check("the ally signs up", X.Answer(xid, "Y") == true) w.run(5) w.OB.ns.AllyEvents.Answer(xid, "Y") w.run(100)
  local function guests() return #w.GA.ns.AllyEvents.Guests(id, (E.Get(id))) end
  check("two guests", guests() == 2, guests())
  w.GB.ns.Realm.Whisper("Гма Первый", { t = "S", n = "Бета", i = id, h = 1, l = { { n = "Гмб Третий", r = "N", c = "MAGE", l = 60, s = 0, t = 5 } } }) w.run(5)
  local g = w.GA.ns.AllyEvents.Guests(id, (E.Get(id)))
  check("an old list takes nobody away and changes no newer answer", #g == 2 and g[1].r == "Y" and g[2].r == "Y")
  w.GB.ns.Realm.Whisper("Гма Первый", { t = "S", n = "Бета", i = id, h = 2, l = {}, g = { "Вба Младший" } }) w.run(5)
  check("who has left their guild goes", guests() == 1, guests())
  w.GA.ns.Realm.Whisper("Гмб Третий", { t = "E", n = "Альфа", h = 3, l = {} }) w.run(3) X.Tidy() w.run(2)
  check("the event vanishes, the answer waits", X.Get(xid) == nil and X.AnswerOf(xid, "Гмб Третий") == "Y")
end)
World(function(w)
  w.ally() w.off(w.ME) w.run(5)
  local function has(c, text) for _, l in ipairs(c.ns.AllyChat.List()) do if l.x == text then return true end end return false end
  local G = w.GA.ns
  G.AllyChat.Send("one") w.run(30)
  G.Wire.Locked = function() return true end
  w.OA.ns.AllyChat.Send("in the fight") w.run(60)
  G.Wire.Locked = function() return false end
  w.OA.ns.AllyChat.Send("after") w.run(60)
  check("what the speaker could not tell in a fight comes later", has(w.GB, "in the fight") and has(w.GB, "after"))
  w.on(w.ME) w.run(1) w.GA.ns.AllyChat.Send("first live") w.run(200)
  check("history is asked from before the first live line", has(w.ME, "one") and has(w.ME, "first live"))
end)
World(function(w)
  local G = w.GA.ns
  w.ally() G.AllyChat.Send("before") w.run(100)
  w.skip(5) local d = {} for k, v in pairs(w.A.Get(w.kB)) do d[k] = v end
  check("the time of the alliance is kept", type(d.s) == "number")
  d.s = w.now() + 1 G.Sync.Put("ally", w.kB, d)
  local got = 0
  local old = G.Realm.Whisper
  G.Realm.Whisper = function(to, msg) if msg.t == "L" then got = got + #msg.l end return old(to, msg) end
  w.GB.ns.Realm.Whisper("Гма Первый", { t = "LQ", n = "Бета", s = 0 }) w.run(5)
  check("lines from before the alliance are not given", got == 0, got)
  w.OA.ns.Sync.SendTo("Гма Первый", "xc_h", { l = { { i = "ab", t = w.now(), a = "Гма Первый", x = "forged" } } }) w.run(5)
  local forged for _, l in ipairs(G.AllyChat.List()) do forged = forged or l.x == "forged" end
  check("history nobody asked for is not taken", not forged)
end)
print("ERRORS", ERRORS)
