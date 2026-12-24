-- Boss guides: spells and places are sane, nobody but the named ones is hit in the played fight,
-- the tab and the window work with and without a 3D scene.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
_G.PlaySoundFile = function() return true, 1 end
_G.IsInRaid = _G.IsInRaid or function() return false end
_G.IsInGroup = _G.IsInGroup or function() return false end
_G.GetCursorPosition = _G.GetCursorPosition or function() return 0, 0 end
local G, Sim, W, v = ns.BossGuides, ns.BossSim, ns.BossSimWindow, ns.BossesView
local known, live = {}, 0
for _, raid in pairs(ns.Data.Raids) do for _, e in ipairs(raid[4]) do known[e[1]] = raid[3] end end
for id in pairs(G.NPC) do check("boss " .. id .. " is in a live raid", known[id] == true) live = live + 1 end
check("23 bosses in the list", live == 23, live)
for id, g in pairs(G.list) do
  local seen = {}
  for _, s in ipairs(g.spells) do
    check("spell " .. s.id, not seen[s.id] and s.does ~= "" and s.todo ~= "") seen[s.id] = true
  end
  check("roles", #g.roles.tank > 0 and #g.roles.healer > 0 and #g.roles.dps > 0)
  local began = os.clock()
  local sim = Sim.New(g.sim)
  check("prepared quickly " .. id, os.clock() - began < 0.35, ("%.2f s"):format(os.clock() - began))
  check("its hall " .. id, ns.BossHall.list[g.sim.hall] ~= nil)
  local kinds, steps = {}, 0
  for k, a in pairs(g.sim.adds) do check("add " .. k, a.color and a.display and a[1] ~= "" and a[2] ~= "") kinds[k] = true end
  for i = 2, #g.sim.steps do check("steps in order " .. id, g.sim.steps[i][1] > g.sim.steps[i - 1][1]) end
  for _, p in ipairs(g.sim.phases) do check("phase", g.phases[p[2]] ~= nil) end
  local lastSay
  for _, e in ipairs(g.sim.events) do
    check(("event %s at %s fits"):format(e[2], e[1]), e[1] <= g.sim.len)
    if e[2] == "add" or e[2] == "gone" or (e[2] == "focus" and e[3]) then check("known kind " .. tostring(e[3]), kinds[e[3]]) end
    if e[2] == "say" and e[1] < g.sim.len - 4 then
      check(("time to say it: %s at %s"):format(id, e[1]), not lastSay or e[1] - lastSay >= 4 or id == 1084, lastSay) lastSay = e[1]
    end
    if e[2] == "go" then sim:Seek(e[1]) check("somebody to go " .. tostring(e[4]), sim.byId[e[4]] ~= nil) end
    if e.from then sim:Seek(e[1]) check(("the caster %s is there at %s"):format(e.from, e[1]), sim.byId[e.from] ~= nil) end
    if e[2] == "mark" then check("known mark " .. e[3], seen[e[3]]) end
    if e[2] == "cast" or e[2] == "bolt" then
      check("known spell in the fight " .. e[3], seen[e[3]])
      local at = e[1] + (e[2] == "cast" and e[4] or 3)
      sim:Seek(at - 0.01)
      local c
      for _, x in ipairs(sim.casts) do if x.from == e[1] and x.spell == e[3] and (not x.bolt or x.bolt == e[4]) then
        if e[2] == "bolt" or x.zone == e[5] then c = x end end end
      for _, u in ipairs(sim.units) do
        local skip = u.role == "boss" or not u.lead or c.all or e.stay or c.hits[u.lead or u.id]
        if not skip then check(("%s at %s misses %s"):format(e[3], e[1], u.id), not Sim.Inside(c.zone, u.x, u.y), ("%s %.1f %.1f"):format(id, u.x, u.y)) end
      end
    end
  end
  for t = 0, g.sim.len do
    sim:Seek(t)
    for _, u in ipairs(sim.units) do if u.x * u.x + u.y * u.y > (g.sim.room + 2) ^ 2 then check("in the room " .. u.id .. " at " .. t, false, ("%s %.1f %.1f"):format(id, u.x, u.y)) end end
    -- nobody stays in burning ground or next to a mark that goes off
    for _, c in ipairs(sim.casts) do
      local pool = c.pool and not c.heal and t > c.from + 2.6 and t < c.till - 0.2
      if pool then for _, u in ipairs(sim.units) do
        if u.lead and not c.hits[u.lead] and not u.moving and Sim.Inside(c.zone, u.x, u.y) then
          BURN = (BURN or 0) + 1 check(("%s: %s out of the fire at %d"):format(id, u.id, t), false, ("%.1f %.1f, fire %s %s"):format(u.x, u.y, c.zone[2], c.zone[3])) end
      end end
    end
  end
  for _, e in ipairs(g.sim.events) do if e[2] == "mark" then
    sim:Seek(e[1] + e[4] - 0.01)
    for _, c in ipairs(sim.casts) do if c.on and c.key == e then for _, u in ipairs(sim.units) do
      if u.lead and u.lead ~= c.on then check(("%s: mark on %s misses %s"):format(id, c.on, u.id), not Sim.Inside(c.zone, u.x, u.y)) end
    end end end
  end end
  if id == 1084 then
  sim:Seek(50); local x = sim.byId.t3.x; sim:Seek(100); sim:Seek(50)
  check("the same second is always the same", sim.byId.t3.x == x and sim.phase == 2)
  end
  sim:Seek(g.sim.len); check("the boss dies", sim.boss.dead)
end
check("everyone has a guide", (function() for id in pairs(G.NPC) do if not G.list[id] then return false end end return true end)())
-- the tab
ns.OpenMain("raids")
ns.RaidsView.tabButtons.bosses:GetScript("OnClick")(ns.RaidsView.tabButtons.bosses)
check("the tab shows the first written boss", v.boss and v.boss.id == 1084 and v.simButton:IsShown())
local other
other = { id = 1, name = "x", raid = "x", npc = 1 }
v.Select(other); check("a boss without tactics: no fight button", not v.simButton:IsShown() and not v.chat:IsShown())
v.Select((function() for _, b in ipairs(G.Bosses()) do if b.guide then return b end end end)())
for _, l in ipairs(G.ChatLines(v.boss)) do check("chat line fits", #l <= 255, #l) end
v.chat:GetScript("OnClick")(v.chat); check("not in a group: nothing is sent", #WHISPERS == 0)
-- the window without a scene
local real = CreateFrame
_G.CreateFrame = function(kind, ...) if kind == "ModelScene" then error("no such widget") end return real(kind, ...) end
v.simButton:GetScript("OnClick")(v.simButton)
_G.CreateFrame = real
check("the reason is kept", (GuildCrownDB.sceneLog or {}).prepare and W.win.hint:GetText():find("no such widget", 1, true) ~= nil)
check("no scene: from above", W.win and W.win:IsShown() and W.deep == false and W.playing)
local tick = W.win:GetScript("OnUpdate")
for i = 1, 700 do tick(W.win, 0.2) end
check("plays to the end and stops", W.win.sim.t == W.win.sim.def.len and not W.playing)
W.win.play:GetScript("OnClick")(W.win.play); check("again from the start", W.playing and W.win.sim.t == 0)
W.win:Hide(); check("hidden: paused", not W.playing)
-- and with one
local plain = CreateFrame
local actors, aim = {}, {}
_G.CreateFrame = function(kind, ...)
  local f = plain(kind, ...)
  if kind ~= "ModelScene" then return f end
  rawset(f, "SetCameraOrientationByYawPitchRoll", function(_, y, p) aim = { math.cos(p) * math.cos(y), math.cos(p) * math.sin(y), math.sin(p) } end)
  rawset(f, "GetCameraForward", function() return aim[1], aim[2], aim[3] end)
  -- as in the game: nothing at first, then pixels
  local asked = 0
  rawset(f, "Project3DPointTo2D", function(_, x, y, z) asked = asked + 1 if asked > 6 then return 300 + x * 3, 170 + y * 2 + z, 1 end end)
  rawset(f, "CreateActor", function() local a = plain("Actor"); actors[#actors + 1] = a; rawset(a, "SetPosition", function(s, x, y, z) s.pos = { x, y, z } end) return a end)
  return f
end
local men = 1
for _, r in ipairs(G.list[1084].sim.raid) do men = men + (r[5] or 1) end
check("a raid of 39", men == 40, men)
check("opens again", W.Open(1084, "x"))
check("with a scene: 3D", W.deep == true, W.why)
check("a figure for everyone", #actors == men + #G.list[1084].sim.props, #actors)
check("not measured at the first frame", not W.win.measured)
for i = 1, 5 do W.win:GetScript("OnUpdate")(W.win, 0.01) end
check("measured when the scene answers", W.win.measured and math.abs(W.win.focus - 3 * 450 / 300 * W.win.cam.dist) < 1, W.win.focus)
W.Seek(15)
local tankAt
for id, a in pairs(W.win.actors) do if id == "t1" then tankAt = a.pos end end
check("the place is divided by the scale", tankAt and math.abs(tankAt[2] * W.win.actors.t1.scale - 45) < 0.01)
local shown = 0
for _, row in ipairs(W.win.legend.rows) do if row:IsShown() and not row.def.head then shown = shown + 1 check("legend: " .. tostring(row.name:GetText()), (row.name:GetText() or "") ~= "" and (row.info:GetText() or "") ~= "") end end
check("the legend names everything", shown == 9, shown)
W.Seek(50); check("adds come", #actors == men + 6 + #G.list[1084].sim.props, #actors)
check("the camera looks down", aim[3] < 0)
local tiles = 0
for _, q in ipairs(W.win.tiles) do if q:IsShown() then tiles = tiles + 1 end end
check("the floor is laid", tiles > 200, tiles)
local function count(t) local n = 0 for _, q in ipairs(t) do if q:IsShown() then n = n + 1 end end return n end
check("a badge over everyone", count(W.win.badges) == men - 1, count(W.win.badges))
check("a spot under everyone", count(W.win.spots) == men - 1 + 6, count(W.win.spots))
check("steps", count(W.win.steps) == #G.list[1084].sim.steps and W.win.stepName:GetText() == G.list[1084].sim.steps[5][2], W.win.stepName:GetText())
local eye = W.eye[2]
W.win.steps[6]:GetScript("OnClick")(W.win.steps[6]); check("a click goes to the step", W.win.sim.t == 54 and W.win.sim.step == 6)
for i = 1, 60 do W.win:GetScript("OnUpdate")(W.win, 0.05) end
check("the camera glides there", math.abs(W.eye[2] + 18) < 0.5 and W.eye[2] ~= eye, W.eye[2])
W.win.over:GetScript("OnMouseWheel")(W.win.over, 1); local held = W.eye[3]
W.win:GetScript("OnUpdate")(W.win, 0.1); check("the wheel frees the camera", W.free and W.eye[3] == held)
W.win.next:GetScript("OnClick")(W.win.next); check("next step", W.win.sim.step == 7 and not W.free)
W.win.back:GetScript("OnClick")(W.win.back); check("and back", W.win.sim.step == 6)
W.Seek(46); check("advice at its place", count(W.win.plates) >= 2, count(W.win.plates))
W.Seek(64)
local bars = 0
for _, b in ipairs(W.win.bars) do if b:IsShown() then bars = bars + 1 end end
check("one bar, over the guard", bars == 1 and W.win.sim.casting.guard1 ~= nil, bars)
W.Seek(93); check("lava is cast by nobody", next(W.win.sim.casting) == nil and #W.win.sim.zones >= 2)
W.win.mode:GetScript("OnClick")(W.win.mode); check("the other view", W.deep == false)
W.SetView(true)
-- every fight in the window
for id, g in pairs(G.list) do
  W.Open(id, "x")
  local kinds, rows = 0, 0
  for _ in pairs(g.sim.adds) do kinds = kinds + 1 end
  for _, row in ipairs(W.win.legend.rows) do if row:IsShown() and row.def.add then rows = rows + 1 end end
  check(("legend of %s names its helpers"):format(id), rows == kinds, rows .. " of " .. kinds)
  for t = 0, g.sim.len, 3 do W.Seek(t) W.win:GetScript("OnUpdate")(W.win, 0.05) end
  check(("fight %s plays in 3D"):format(id), W.deep and not W.win.broken, W.why)
end
-- the voice: a line once, silent on pause, a woman's voice of our language only
for id, g in pairs(G.list) do
  local n = 0
  for _, e in ipairs(g.sim.events) do if e[2] == "say" then n = n + 1 end end
  check(("every line of %s is recorded"):format(id), ns.BossVoice.files[id] and ns.BossVoice.files[id].ru == n, n)
  for i = 1, n do
    local f = io.open(("%s../../media/voice/%d_ru_%02d.ogg"):format(H, id, i), "rb")
    check(("recording %d of %s"):format(i, id), f and f:read(4) == "OggS") if f then f:close() end
  end
end
local played = {}
_G.PlaySoundFile = function(p, ch) played[#played + 1] = p return true, #played end
W.Open(1084, "x"); W.win:GetScript("OnUpdate")(W.win, 0.1)
check("a recording is played in Russian", ns.LOCALE == "en" or (played[1] or ""):find("1084_ru_01.ogg", 1, true) ~= nil, played[1])
W.win:Hide()
ns.BossVoice.files = {} -- from here on: the speech of the computer
local said, stops = {}, 0
_G.C_VoiceChat = { GetTtsVoices = function() return { { voiceID = 1, name = "Samantha" }, { voiceID = 7, name = "Milena (Enhanced)" } } end,
  SpeakText = function(v, t) said[#said + 1] = { v, t } end, StopSpeakingText = function() stops = stops + 1 end }
W.Open(1084, "x"); W.win:GetScript("OnUpdate")(W.win, 0.1); W.win:GetScript("OnUpdate")(W.win, 0.1)
check("the first line is read once", #said == 1 and said[1][1] == (ns.LOCALE == "en" and 1 or 7) and said[1][2] == W.win.sim.text, #said)
W.win.play:GetScript("OnClick")(W.win.play); check("pause: silence", stops == 1)
W.win.play:GetScript("OnClick")(W.win.play); W.win:GetScript("OnUpdate")(W.win, 0.1); check("the same line is not read again", #said == 1)
W.Step(6); check("a step is read", #said == 2)
W.win.voice:GetScript("OnClick")(W.win.voice); W.Step(7); check("voice off", #said == 2 and GuildCrownDB.bossVoiceOff)
W.win.voice:GetScript("OnClick")(W.win.voice); check("voice on: reads what is shown", #said == 3 and said[3][2] == W.win.sim.text)
local function pick(...) -- which voice reads with these in the system
  local list = {} for i, n in ipairs({ ... }) do list[i] = { voiceID = i, name = n } end
  _G.C_VoiceChat.GetTtsVoices = function() return list end
  local n = #said W.Step(3) local got = said[n + 1] and said[n + 1][1] for i = #said, n + 1, -1 do said[i] = nil end return got
end
local ru = ns.LOCALE ~= "en"
check("macOS in Russian", pick("Helena [de-DE]", "Саманта [en-US]", "Милена [ru-RU]") == (ru and 3 or 2))
check("macOS in English", pick("Helena [de-DE]", "Samantha [en-US]", "Milena [ru-RU]") == (ru and 3 or 2))
check("Windows", pick("Microsoft Zira Desktop - English (United States)", "Microsoft Irina Desktop - Russian") == (ru and 2 or 1))
check("a foreign voice is not taken", pick("Helena [de-DE]", "Daria [bg-BG]", "Microsoft Hedda Desktop - German") == nil)
_G.C_VoiceChat.GetTtsVoices = function() return {} end
W.Step(2); check("no voices: said so, nothing breaks", #said == 3 and not ns.BossVoice.Ready(1084))
W.Seek(4.5); local f = W.win.sim.boss.face; check("the boss turns smoothly", f ~= 90 and f ~= 270 and f ~= -90, f)
W.Seek(6); check("and ends where told", W.win.sim.boss.face % 360 == 90, W.win.sim.boss.face)
W.SetView(true)
_G.CreateFrame = plain
rawset(W.win.scene, "CreateActor", function() error("refused") end); W.win.actors = {}
W.Update(); W.win:GetScript("OnUpdate")(W.win, 0.01)
check("a broken scene: from above", W.deep == false and W.why:find("refused") ~= nil, W.why)
check("no such fight", W.Open(1, "x") == false)
check("command", ns.SlashCommand("scene") == true)
print("ERRORS", ERRORS)
