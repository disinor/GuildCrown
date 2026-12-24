-- Several copies of the addon in one guild, each with its own globals, over a simulated
-- wire: one answers a greeting, long data goes compressed to those who can read it, old
-- copies still sync, a vanished partner is replaced, nothing is lost in a chat lockdown.
-- GC_SV=<GuildCrown.lua of SavedVariables> GC_DEFLATE=<LibDeflate.lua>: figures for real data.
local root = arg[1]
local H = (arg[0]:match("^(.*/)") or "./")
local bad = 0
local function check(label, cond, info) print((cond and "ok   " or "FAIL ") .. label, info or "") if not cond then bad = bad + 1 end end
math.randomseed(7)
table.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end

local clock, epoch = 0, 1800000000
local wire, clients, refused = {}, {}, nil
local log -- { from, prefix, text, dist, to } of everything sent

-- the game's codec: LibDeflate when given, else a stand-in that shrinks six times and has zero bytes
local codec = {}
if os.getenv("GC_DEFLATE") then
  strbyte = string.byte
  local LD = assert(loadfile(os.getenv("GC_DEFLATE")))("LibDeflate", {}) or LibDeflate
  codec.CompressString = function(s) return LD:CompressDeflate(s) end
  codec.DecompressString = function(s) return (LD:DecompressDeflate(s)) end
else
  local store = {}
  codec.CompressString = function(s) store[#store + 1] = s local k = "\0\1" .. #store .. "\0" return k .. ("x"):rep(math.max(0, #s // 6 - #k)) end
  codec.DecompressString = function(s) return store[tonumber(s:match("^\0\1(%d+)\0"))] end
end

local MEMBERS = {}
local NEEDED = { Locale = true, Core = true, Roster = true, Permissions = true, Wire = true, Sync = true }
local function client(first, opts)
  opts = opts or {}
  local E = setmetatable({}, { __index = _G }); E._G = E
  local c = { env = E, name = first, timers = {}, online = true }
  local function run(path, ...) return assert(loadfile(path, "t", E))(...) end
  E.arg = {}
  run(H .. "stub.lua")
  E.PLAYER = first; E.GUIDS[first] = "Player-1-" .. first
  E.loadstring = function(s) return load(s, nil, "t", E) end
  E.GetTime = function() return clock end
  E.GetServerTime = function() return math.floor(epoch + clock) end
  E.time = function(t) return t and os.time(t) or math.floor(epoch + clock) end
  E.C_Timer = { After = function(s, fn) c.timers[#c.timers + 1] = { clock + s, fn } end,
    NewTicker = function(s, fn) local function tick() fn() E.C_Timer.After(s, tick) end E.C_Timer.After(s, tick) return {} end }
  E.GetNumGuildMembers = function() return #MEMBERS, #MEMBERS end
  E.GetGuildRosterInfo = function(i) local m = MEMBERS[i]
    local on = false for _, o in ipairs(clients) do if o.name == m and o.online then on = true end end
    return m, "Рядовой", i == 1 and 0 or 4, 60, "Воин", "", "", "", on, 0, "WARRIOR", 0, 0, false, false, 0, "Player-1-" .. m end
  E.DEFAULT_CHAT_FRAME = { AddMessage = function() end }
  if opts.codec ~= false then E.C_EncodingUtil = codec end
  E.C_ChatInfo.InChatMessagingLockdown = function() return c.locked == true end
  E.C_ChatInfo.SendAddonMessage = function(prefix, text, dist, to)
    assert(#text <= 255 and not text:find("\0", 1, true), "cannot be sent")
    if c.locked then return 11 end
    log[#log + 1] = { from = first, prefix = prefix, text = text, dist = dist, to = to, at = clock }
    if c.mute and c.mute(prefix) then return 0 end
    wire[#wire + 1] = { clock + 0.2, first, prefix, text, dist, to }
    return 0
  end
  local ns = {}
  for line in io.lines(root .. "/GuildCrown.toc") do
    local core = line:match("^core\\(%a+)%.lua")
    if line:match("^libs") or line:match("^locale") or core and NEEDED[core] then
      local ok, err = pcall(run, root .. "/" .. line:gsub("\\", "/"), "GuildCrown", ns)
      if not ok then print("LOAD FAIL " .. line .. err) os.exit(1) end
    end
  end
  c.ns, c.ctl = ns, E.ChatThrottleLib
  for coll in pairs(opts.colls or {}) do ns.Sync.Register(coll, { openRelay = true, canWrite = function() return true end }) end
  clients[#clients + 1] = c
  return c
end
local function login(c) c.env.FireEvent("ADDON_LOADED", "GuildCrown"); c.env.FireEvent("PLAYER_LOGIN"); c.env.FireEvent("GUILD_ROSTER_UPDATE") end
local function pass(sec)
  local stop = clock + sec
  while clock < stop do
    clock = clock + 0.1
    local now = wire; wire = {}
    for _, m in ipairs(now) do
      if m[1] > clock then wire[#wire + 1] = m else
        for _, c in ipairs(clients) do
          if c.online and (m[5] == "GUILD" or m[6] == c.name) then c.env.FireEvent("CHAT_MSG_ADDON", m[3], m[4], m[5], m[2]) end
        end
      end
    end
    for _, c in ipairs(clients) do
      if c.online then
        local due, keep = {}, {}
        for _, t in ipairs(c.timers) do if t[1] <= clock then due[#due + 1] = t else keep[#keep + 1] = t end end
        c.timers = keep
        for _, t in ipairs(due) do t[2]() end
        c.ctl.OnUpdate(c.ctl.Frame, 0.1)
      end
    end
  end
end
local function count(c) local n = 0 for _ in c.ns.Sync.Each("test") do n = n + 1 end return n end
local function out(c, kind) local r = c.ns.Wire.traffic.out[kind] return r and r.n or 0 end
local function total(kind) local n = 0 for _, c in ipairs(clients) do n = n + out(c, kind) end return n end
local function fill(c, from, to)
  local store = c.env.GuildCrownSync.guilds[c.ns.GuildKey()].coll; store.test = store.test or {}
  for i = from, to do store.test["id" .. i] = { v = (epoch - 5000 + i) * 1000, a = MEMBERS[2], d = { text = "запись номер " .. i } } end
end
local function world(names, opts)
  clients, wire, log, MEMBERS = {}, {}, {}, { table.unpack(names) }
  local list = {}
  for i, n in ipairs(names) do list[i] = client(n, opts and opts[i]) end
  for _, c in ipairs(list) do login(c) end
  pass(40)
  return list
end

if os.getenv("GC_SV") then
  local sv = {}; assert(loadfile(os.getenv("GC_SV"), "t", sv))()
  local _, g = next(sv.GuildCrownSync.guilds)
  local seen, names = {}, { "Аа", "Бб", "Вв", "Гг", "Дд", "Новый" }
  for _, recs in pairs(g.coll) do for _, r in pairs(recs) do seen[r.a] = true; epoch = math.max(epoch, r.v / 1000 + 5) end end
  for _, z in ipairs({ true, false }) do
    local opts = {} for i = 1, 6 do opts[i] = { colls = g.coll, codec = z } end
    local w = world(names, opts); for n in pairs(seen) do MEMBERS[#MEMBERS + 1] = n end
    for i = 1, 5 do w[i].env.GuildCrownSync.guilds[w[i].ns.GuildKey()].coll = load("return ...")(g.coll) end
    for _, c in ipairs(w) do if c.ns.Wire then c.ns.Wire.traffic.out = {} end c.env.FireEvent("GUILD_ROSTER_UPDATE") end
    log = {}; local t0 = clock; w[6].ns.Sync.SendHello(true); pass(900)
    local last, bytes, from, got = t0, 0, {}, 0
    for _, m in ipairs(log) do if m.to == "Новый" and m.prefix:find("^GuildCrown1") then bytes = bytes + #m.text; if not from[m.from] and #m.text > 200 then from[m.from] = true; got = got + 1 end last = math.max(last, m.at) end end
    print(("compressed %s: long data from %d copies, to the newcomer %.1f KB in %d s"):format(tostring(z), got, bytes / 1024, math.floor(last - t0)))
  end
  os.exit(0)
end

-- one of many answers
local w = world({ "Аа", "Бб", "Вв", "Гг", "Дд", "Новый" })
local N = w[6]
check("this client compresses", N.ns.Wire.CanCompress())
for i = 1, 5 do fill(w[i], 1, 300); w[i].ns.Wire.traffic.out = {} end
fill(N, 301, 320); log = {}
N.ns.Sync.SendHello(); pass(60)
check("one manifest for one greeting", total("MANIFEST") == 1, total("MANIFEST"))
check("everything arrived", count(N) == 320, count(N))
local got = 0 for i = 1, 5 do if count(w[i]) == 320 then got = got + 1 end end
check("and the partner got the newcomer's", got == 1)
local m, r for i = 1, 5 do m = m or w[i].ns.Wire.traffic.out.MANIFEST; r = r or w[i].ns.Wire.traffic.out.RECS end
check("compressed", m.bytes < m.raw / 3 and r.bytes < r.raw / 3)
check("portions are larger", r.n == 5, r.n)
local bulk = 0 for _, x in ipairs(log) do if x.prefix == "GuildCrown1B" then bulk = bulk + 1; assert(x.dist == "WHISPER") end end
check("long data has its own prefix", bulk == m.parts + r.parts or bulk > m.parts, bulk)

-- two take the same player in one moment
w = world({ "Аа", "Бб", "Новый" }); fill(w[1], 1, 30); fill(w[2], 1, 30)
for i = 1, 2 do w[i].ns.Wire.traffic.out = {}; w[i].env.math = setmetatable({ random = function(a) return a and 1 or 0.5 end }, { __index = math }) end
w[3].ns.Sync.SendHello(); pass(30)
check("both spoke at once, the first name stayed", out(w[1], "BUSY") == 1 and out(w[2], "BUSY") == 1 and out(w[1], "MANIFEST") == 1 and out(w[2], "MANIFEST") == 0 and count(w[3]) == 30)

-- the partner falls silent after the promise
w = world({ "Аа", "Бб", "Новый" }); fill(w[1], 1, 30); fill(w[2], 1, 30)
for i = 1, 2 do w[i].ns.Wire.traffic.out = {}; w[i].mute = function(prefix) return prefix == "GuildCrown1B" and not w[3 - i].silent and (function() w[i].silent = true return true end)() end end
w[3].ns.Sync.SendHello(); pass(200)
check("someone else answers", total("MANIFEST") >= 2 and count(w[3]) == 30, count(w[3]))

-- a copy that cannot read compressed data, both ways
w = world({ "Аа", "Бб" }, { {}, { codec = false } }); fill(w[1], 1, 50); fill(w[2], 51, 60)
log = {}; w[2].ns.Sync.SendHello(); pass(60)
local packed = false for _, x in ipairs(log) do packed = packed or x.text:find("Z1", 1, true) ~= nil end
check("plain text for a copy without the codec", not packed and count(w[2]) == 60 and count(w[1]) == 60)

-- a version from before the change: no p, no z, it only knows the old prefix
w = world({ "Аа", "Старый" }); fill(w[1], 1, 25)
w[2].online = false; local Ser = w[1].env.LibStub("AceSerializer-3.0"); log = {}
w[1].env.FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "HELLO", ver = "1.45.0", dg = {} }), "GUILD", "Старый"); pass(30)
local old = true for _, x in ipairs(log) do old = old and x.prefix == "GuildCrown1" and not x.text:find("Z1", 1, true) end
check("an old version is answered the old way", old and out(w[1], "MANIFEST") >= 1)
-- the old one takes the job with its BUSY: we stay quiet
w = world({ "Аа", "Старый", "Новый" }); fill(w[1], 1, 25); w[1].ns.Wire.traffic.out = {}
w[1].env.FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "HELLO", ver = "1.45.0", dg = {} }), "GUILD", "Новый")
w[1].env.FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "BUSY", to = "Новый" }), "GUILD", "Новый"); pass(30)
check("BUSY of an old version is obeyed", out(w[1], "MANIFEST") == 0)

-- the game locks addon messages
w = world({ "Аа", "Бб" }); local A, B = w[1], w[2]
A.locked = true; log = {}
A.ns.Sync.Put("test", "x", { text = "1" }); A.ns.Sync.Put("test", "x", { text = "2" }); A.ns.Sync.Put("test", "y", { text = "3" }); pass(20)
check("held, the newest of each", #A.ns.Wire.held == 2 and #log == 0 and B.ns.Sync.Get("test", "x") == nil, #A.ns.Wire.held)
A.locked = false; pass(10)
check("sent after the fight", #A.ns.Wire.held == 0 and B.ns.Sync.Get("test", "x").text == "2" and B.ns.Sync.Get("test", "y") ~= nil)
-- the lock falls in the middle of a long message
fill(A, 1, 400); B.ns.Sync.SendHello()
for _ = 1, 100 do pass(0.1) if A.ns.Wire.traffic.out.RECS then break end end
A.locked = true; pass(20); A.locked = false; pass(90)
check("a cut transfer is sent again", count(B) == 402 and A.ns.Wire.traffic.retried > 0, count(B) .. " " .. A.ns.Wire.traffic.retried)
-- events and polls: the author's copy hands them over itself, also to an old copy that
-- takes them from nobody else, and they go first
local function events(c, relay)
  c.ns.Sync.Register("ev", { openRelay = relay, urgent = function(d) return d.live end, canWrite = function(a) return a == "Автор" end })
end
w = world({ "Аа", "Бб", "Автор", "Новый" })
for i = 1, 4 do events(w[i], i < 4); fill(w[i], 1, i < 4 and 300 or 0) end
w[3].ns.Sync.Put("ev", "e", { live = true }); w[3].ns.Sync.Put("ev", "past", {}); pass(5)
w[4].env.GuildCrownSync.guilds[w[4].ns.GuildKey()].coll.ev = {}
w[4].ns.Sync.SendHello(true); pass(3)
check("an old copy gets the event from its author", w[4].ns.Sync.Get("ev", "e") ~= nil)
w = world({ "Аа", "Автор", "Новый" }); for i = 1, 3 do events(w[i], true) end
fill(w[1], 1, 600); w[2].ns.Sync.Put("ev", "e", { live = true }); pass(5); w[2].online = false
w[3].env.GuildCrownSync.guilds[w[3].ns.GuildKey()].coll.ev = {}
w[3].ns.Sync.SendHello(true)
local had for _ = 1, 600 do pass(0.1) if w[3].ns.Sync.Get("ev", "e") then had = count(w[3]) break end end
check("author offline: the event comes in the first portion", had and had <= 60, had)

-- joined a moment ago: the partner's roster does not know the newcomer yet
w = world({ "Аа", "Новый" }); fill(w[1], 1, 30)
table.remove(MEMBERS); w[1].env.FireEvent("GUILD_ROSTER_UPDATE"); MEMBERS[2] = "Новый"
w[2].ns.Sync.SendHello(true); pass(20)
check("the request waits for the roster", count(w[2]) == 0 and not w[1].ns.Roster.IsMember("Новый"))
w[1].env.FireEvent("GUILD_ROSTER_UPDATE"); pass(15)
check("and is answered then", count(w[2]) == 30, count(w[2]))

-- the request is lost: asked again within minutes
w = world({ "Аа", "Новый" }); fill(w[1], 1, 30)
w[2].ns.Sync.SendHello(true); local lost = false
w[2].mute = function() if not lost and w[2].ns.Wire.traffic.out.REQ then lost = true return true end end
pass(150)
check("a lost request is repeated", lost and count(w[2]) == 30, count(w[2]))

-- garbage
local before = B.env.ERRORS or 0
for _, t in ipairs({ "Z1", "Z1garbage", "Z1\1\2\1", "xx" }) do B.env.FireEvent("CHAT_MSG_ADDON", "GuildCrown1B", t, "WHISPER", "Аа") end
check("garbage is ignored", (B.env.ERRORS or 0) == before)
print("ERRORS", bad)
