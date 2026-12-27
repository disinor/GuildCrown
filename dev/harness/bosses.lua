-- Boss guides: spells and places are sane, nobody but the named ones is hit in the played fight,
-- the tab and the window work with and without a 3D scene.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = 0
-- The bosses take long. BOSS_PART="2/3" checks the second third of them, the rest of the file is always checked.
local function Mine()
  local part, of = (os.getenv("BOSS_PART") or "1/1"):match("(%d+)/(%d+)")
  local ids, i = {}, 0
  for id in pairs(ns.BossGuides.list) do ids[#ids + 1] = id end
  table.sort(ids)
  return function()
    repeat i = i + 1 until not ids[i] or i % tonumber(of) == part % tonumber(of)
    return ids[i], ids[i] and ns.BossGuides.list[ids[i]]
  end
end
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
for id, g in Mine() do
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
    if e[2] == "add" or e[2] == "grow" or e[2] == "walk" or e[2] == "gone" or (e[2] == "focus" and e[3]) then check("known kind " .. tostring(e[3]), kinds[e[3]]) end
    if e[2] == "say" and e[1] < g.sim.len - 4 then
      check(("time to say it: %s at %s"):format(id, e[1]), not lastSay or e[1] - lastSay >= 4, lastSay) lastSay = e[1]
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
        local skip = u.role == "boss" or not u.lead or c.all or e.stay or c.hits[u.lead or u.id] or c.hits[u.id]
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
        if u.lead and not c.hits[u.lead] and not c.hits[u.id] and not u.moving and Sim.Inside(c.zone, u.x, u.y) then
          BURN = (BURN or 0) + 1 check(("%s: %s out of the fire at %d"):format(id, u.id, t), false, ("%.1f %.1f, fire %s %s"):format(u.x, u.y, c.zone[2], c.zone[3])) end
      end end
    end
  end
  for _, e in ipairs(g.sim.events) do if e[2] == "mark" then
    sim:Seek(e[1] + e[4] - 0.01)
    for _, c in ipairs(sim.casts) do if c.on and c.key == e then for _, u in ipairs(sim.units) do
      if u.lead and u.lead ~= c.on and u.id ~= c.on then check(("%s: mark on %s misses %s"):format(id, c.on, u.id), not Sim.Inside(c.zone, u.x, u.y)) end
    end end end
  end end
  if id == 1084 then
  sim:Seek(50); local x = sim.byId.t3.x; sim:Seek(100); sim:Seek(50)
  check("the same second is always the same", sim.byId.t3.x == x and sim.phase == 2)
  -- on the ground everyone but the tank is in the wedge at her left side, out of both sectors
  for _, t in ipairs({ 17.5, 26 }) do
    sim:Seek(t)
    local green, red = nil, {}
    for _, c in ipairs(sim.casts) do if c.pool and t < c.till then if c.heal then green = c.zone else red[#red + 1] = c.zone end end end
    check("a wedge, two sectors", green and green[1] == "cone" and #red == 2 and red[1][1] == "cone" and red[2][1] == "cone", #red)
    for _, u in ipairs(sim.units) do if u.lead and u.lead ~= "t1" then
      check(("%s in the wedge at %s"):format(u.id, t), Sim.Inside(green, u.x, u.y) and not Sim.Inside(red[1], u.x, u.y) and not Sim.Inside(red[2], u.x, u.y), ("%.1f %.1f"):format(u.x, u.y))
    end end
  end
  -- the deep breath: twice, from two of her places, 50 yards wide; nobody is left in it
  local lanes = {}
  for _, e in ipairs(g.sim.events) do if e[2] == "cast" and e[3] == 17086 then
    lanes[#lanes + 1] = e[5]
    sim:Seek(e[1]) local bx, by = sim.boss.x, sim.boss.y
    check("she hangs still at the line", not sim.boss.moving and sim.boss.z > 5 and Sim.Inside(e[5], bx, by) and sim.boss.face % 360 == e[5][4] % 360, sim.boss.face)
    sim:Seek(e[1] - 1.5) local a = {} for _, u in ipairs(sim.units) do if u.lead then a[u.id] = { u.x, u.y } end end
    sim:Seek(e[1]) local gone = 0 for _, u in ipairs(sim.units) do if u.lead and (u.x - a[u.id][1]) ^ 2 + (u.y - a[u.id][2]) ^ 2 > 1 then gone = gone + 1 end end
    check("the raid goes before the cast", gone > 20, gone)
    sim:Seek(e[1] + e[4])
    for _, u in ipairs(sim.units) do if u.lead then check(("the lane at %d is empty of %s"):format(e[1], u.id), not Sim.Inside(e[5], u.x, u.y), ("%.1f %.1f"):format(u.x, u.y)) end end
  end end
  check("two breaths of 50 yards", #lanes == 2 and lanes[1][6] == 50 and lanes[2][6] == 50 and lanes[1][4] ~= lanes[2][4], #lanes)
  -- the roar: the shooters and healers beyond 35 yards, the healers within 40 of the tank
  local roars = 0
  for _, e in ipairs(g.sim.events) do if e[2] == "cast" and e[3] == 22686 then
    roars = roars + 1
    sim:Seek(e[1] + e[4]) local tank = sim.byId.t1
    for _, u in ipairs(sim.units) do if u.role == "ranged" or u.role == "healer" then
      check(("%s is out of the roar at %s"):format(u.id, e[1]), (u.x - sim.boss.x) ^ 2 + (u.y - sim.boss.y) ^ 2 > 35 ^ 2, ("%.1f %.1f"):format(u.x, u.y))
      if u.role == "healer" then check(u.id .. " reaches the tank", (u.x - tank.x) ^ 2 + (u.y - tank.y) ^ 2 <= 40 ^ 2) end
    end end
  end end
  check("two roars", roars == 2, roars)
  local function Scared(t) local n, far = {}, 0 sim:Seek(t) for _, u in ipairs(sim.units) do if u.scared then n[u.lead] = true
    if u.role == "ranged" or u.role == "healer" then far = far + 1 end end end return n, far end
  local n, far = Scared(124); check("the first roar: melee in fear, the tank stands", n.m1 and n.t2 and not n.t1 and far == 0, far)
  n, far = Scared(135); check("the second: the tank runs, the second takes her", n.t1 and not n.t2 and far == 0, far)
  sim:Seek(137.5); check("the second tank is at her head", sim.byId.t2.x == 0 and sim.byId.t2.y == 38 and sim.boss.face % 360 == 90)
  -- whelps out of both caves, never two of one name; each of the three tanks has his own
  sim:Seek(50.1); local names, west, east, twice = {}, 0, 0, false
  for _, u in ipairs(sim.units) do twice = twice or names[u.id] names[u.id] = true if u.role == "whelp" then if u.x < 0 then west = west + 1 else east = east + 1 end end end
  check("whelps from the west and the east", west == 6 and east == 6 and not twice, west .. " " .. east)
  sim:Seek(65); local a, b, t2, t3 = sim.byId.guard1, sim.byId.guard2, sim.byId.t2, sim.byId.t3
  check("guards farther apart than two bursts", math.abs(a.x - b.x) > 24)
  check("each guard at his tank", (a.x - t2.x) ^ 2 + (a.y - t2.y) ^ 2 < 100 and (b.x - t3.x) ^ 2 + (b.y - t3.y) ^ 2 < 100)
  check("their backs to the raid", math.sin(math.rad(a.face)) < -0.7 and math.sin(math.rad(b.face)) < -0.7)
  sim:Seek(120); check("the circle of the roar is drawn", #sim.rings > 10) sim:Seek(60); check("only then", #sim.rings == 0)
  sim:Seek(147.5); check("no summary before the end", not sim.summary) sim:Seek(149); check("the summary", sim.summary and #sim.summary == 5)
  -- without a radius the fear takes everyone, as in the other fights
  local wide = Sim.New({ len = 9, room = 50, boss = { x = 0, y = 0 }, phases = { { 0, 1 } }, raid = { { "t1", "tank", 0, 5 }, { "r1", "ranged", 45, 0 }, { "m1", "melee", 5, 0 } }, events = { { 1, "fear", 4, "t1" } } })
  wide:Seek(2); check("fear without a radius: all", wide.byId.r1.scared and wide.byId.m1.scared and not wide.byId.t1.scared)
  wide = Sim.New({ len = 9, room = 50, boss = { x = 0, y = 0 }, phases = { { 0, 1 } }, raid = { { "t1", "tank", 0, 5 }, { "r1", "ranged", 45, 0 }, { "m1", "melee", 5, 0 } }, events = { { 1, "fear", 4, "t1", 35 } } })
  wide:Seek(2); check("with it: only the near", not wide.byId.r1.scared and wide.byId.m1.scared)
  end
  if id == 3337 then
  local function Far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  local function Kin(kind) local n = {} for _, u in ipairs(sim.units) do if u.role == kind then n[#n + 1] = u end end return n end
  -- the whole fight: only the main tank in front, the others behind his back unless marked
  local out = {}
  for _, e in ipairs(g.sim.events) do if e[2] == "mark" then for _, m in ipairs(e[5]) do out[#out + 1] = { m, e[1], e[1] + e[4] + 6 } end end end
  check("two wraths of three", #out == 6, #out)
  for t = 9, 99 do sim:Seek(t)
    for _, u in ipairs(sim.units) do if u.lead and u.lead ~= "t1" then
      check(("%s is not in front at %d"):format(u.id, t), not Sim.Inside({ "cone", 6, 6, 45, 90, 15 }, u.x, u.y), ("%.1f %.1f"):format(u.x, u.y))
      local away for _, o in ipairs(out) do away = away or o[1] == u.id and t >= o[2] and t <= o[3] end
      if not away then check(("%s stands with the raid at %d"):format(u.id, t), (u.x + 0.5) ^ 2 + (u.y + 1.5) ^ 2 < 11 ^ 2 and u.x + u.y < 12, ("%.1f %.1f"):format(u.x, u.y)) end
    end end
    check("looks away from the raid at " .. t, sim.boss.face % 360 == 45, sim.boss.face)
    check("the tank before him at " .. t, Sim.Inside({ "cone", 6, 6, 45, 60, 12 }, sim.byId.t1.x, sim.byId.t1.y))
  end
  -- the marked are out: ten yards from everyone, twice as much from one another, so the circles do not meet
  for _, e in ipairs(g.sim.events) do if e[2] == "mark" then
    sim:Seek(e[1] + e[4])
    for i, m in ipairs(e[5]) do local a = sim.byId[m]
      for k = i + 1, 3 do check(m .. " and " .. e[5][k] .. " are apart", Far(a, sim.byId[e[5][k]]) > 20, Far(a, sim.byId[e[5][k]])) end
      check(m .. " stands still at the blast", not a.moving)
    end
  end end
  -- the rooted do not move until freed; one of the marked is among them
  local held, both = 0, 0
  for _, e in ipairs(g.sim.events) do if e[2] == "hold" then
    local n = 0
    for who, long in pairs(e[3]) do n = n + 1
      sim:Seek(e[1]) local x, y = sim.byId[who].x, sim.byId[who].y
      check(who .. " is held", sim.byId[who].held)
      sim:Seek(e[1] + long - 0.05) check(who .. " did not move in roots", sim.byId[who].held and sim.byId[who].x == x and sim.byId[who].y == y)
      sim:Seek(e[1] + long + 0.05) check(who .. " is free", not sim.byId[who].held)
      for _, o in ipairs(out) do if o[1] == who and o[2] > e[1] and o[2] < e[1] + long then both = both + 1 end end
    end
    check("five in roots", n == 5, n) held = held + 1
    sim:Seek(e[1] + 1) local dashes = 0 for _, d in ipairs(sim.rings) do if d.held then dashes = dashes + 1 end end
    check("rings at five", dashes == 40, dashes)
  end end
  check("two roots, a marked one in each", held == 2 and both == 2, both)
  -- treants: one after another, all seven walk to the raid, none through anybody
  sim:Seek(24.6); check("the first treant", #Kin("treant") == 1, #Kin("treant")) sim:Seek(29); check("not all at once", #Kin("treant") == 4, #Kin("treant"))
  sim:Seek(33.5); check("seven", #Kin("treant") == 7, #Kin("treant"))
  for _, t in ipairs({ 37.6, 43, 78 }) do sim:Seek(t)
    check("seven at " .. t, #Kin("treant") == 7)
    for i, a in ipairs(Kin("treant")) do
      check(("treant %d came to the raid at %s"):format(i, t), a.x ^ 2 + (a.y + 1) ^ 2 < 14.5 ^ 2, ("%.1f %.1f"):format(a.x, a.y))
      for _, u in ipairs(sim.units) do if u ~= a then check(("treant %d is not on %s at %s"):format(i, u.id, t), Far(a, u) > (u.lead and 2 or 3), Far(a, u)) end end
    end
  end
  sim:Seek(46); check("killed before the roots", #Kin("treant") == 0) sim:Seek(82); check("both times", #Kin("treant") == 0)
  local hits = 0 for _, e in ipairs(g.sim.events) do if e[2] == "note" and e.hit then hits = hits + 1 end end
  check("damage is shown in red", hits >= 8, hits)
  sim:Seek(103); check("its summary", sim.summary and #sim.summary == 5)
  end
  -- the labels on the floor do not cover one another (so many pixels in a yard, a label is 21 high)
  local px = ({ [3337] = 12, [3344] = 10, [3338] = 10, [3345] = 10, [3346] = 9, [3339] = 9, [3340] = 9, [3341] = 7, [3342] = 7, [3343] = 7, [3347] = 7, [3348] = 7, [3349] = 7, [3491] = 7, [3486] = 7, [3484] = 7, [3489] = 7, [3483] = 7, [3487] = 7, [3485] = 7, [3490] = 7, [3488] = 7 })[id]
  for i = 0, px and 2 * g.sim.len or -1 do sim:Seek(i / 2)
    local all, up = { { x = sim.boss.x, y = sim.boss.y + g.sim.boss.tall, w = 180 / px, text = "boss" } }, { boss = 3 }
    for _, n in ipairs(sim.notes) do
      local u, l = n.on and sim.byId[n.on], ({ n.text:gsub("[\128-\191]", "") })[1]
      local o = { text = n.text, w = (#l * 6.5 + 28) / px, x = u and u.x or n.x, y = u and u.y + (n.on == "boss" and g.sim.boss.tall or 7) + (up[n.on] or 0) or n.y }
      if u then up[n.on] = (up[n.on] or 0) + 3 end
      for _, b in ipairs(all) do check(("%d: %s / %s apart at %s"):format(id, b.text, o.text, i / 2), math.abs(o.x - b.x) > (o.w + b.w) / 2 or math.abs(o.y - b.y) > 29 / px, ("%.1f %.1f, %.1f %.1f"):format(o.x, o.y, b.x, b.y)) end
      all[#all + 1] = o
    end
    check("not too many labels at " .. i / 2, #all <= 6, #all)
  end
  -- the labels are inside the picture, as the camera of the window sees them (900 x 500, 50 degrees)
  for i = 0, px and 4 * g.sim.len or -1 do local t = i / 4 sim:Seek(t)
    local st = g.sim.steps[sim.step]
    if t > st[1] + 1.2 then for _, n in ipairs(sim.notes) do
      local u = n.on and sim.byId[n.on]
      local x, y = u and u.x or n.x, u and u.y or n.y
      local yaw, tilt, dist = math.rad(90 + st[7]), math.rad(st[6]), g.sim.camera * st[5]
      local dx, dy, dz = x - st[3], y - st[4], (u and 7 or 1) - 5
      local along = dx * math.cos(yaw) + dy * math.sin(yaw)
      local depth = dist + along * math.cos(tilt) - dz * math.sin(tilt)
      local sx = 450 + (dx * math.sin(yaw) - dy * math.cos(yaw)) / depth * 536
      local sy = 250 + (along * math.sin(tilt) + dz * math.cos(tilt)) / depth * 536
      local _, letters = n.text:gsub("[^\128-\191]", "") local half = letters * 3.4 + 4
      if sx - half < 0 or sx + half > 900 or sy < 12 or sy > 488 then check(("%d: %s inside the picture"):format(id, n.text), false, ("%.0f..%.0f, %.0f"):format(sx - half, sx + half, sy)) end
    end end
  end
  if id == 3344 then
  local function Far(a, x, y) return math.sqrt((a.x - x) ^ 2 + (a.y - y) ^ 2) end
  -- at the edge, his back to the raid, from place to place with the clock
  local last
  for _, w in ipairs({ { 15, 62, "t1" }, { 59.9, 62, "t2" }, { 76, 342, "t2" }, { 92, 342, "t1" }, { 107, 242, "t1" } }) do
    sim:Seek(w[1]) local b, tank = sim.boss, sim.byId[w[3]]
    check("at the edge at " .. w[1], b.x ^ 2 + b.y ^ 2 > 26 ^ 2 and b.face % 360 == w[2], b.face)
    check(w[3] .. " holds him at " .. w[1], Sim.Inside({ "cone", b.x, b.y, w[2], 30, 11 }, tank.x, tank.y))
    for _, u in ipairs(sim.units) do if u.lead and u ~= tank then check(("%s is not in front at %s"):format(u.id, w[1]), not Sim.Inside({ "cone", b.x, b.y, w[2], 90, 16 }, u.x, u.y)) end end
    if last and last ~= w[2] then check("with the clock", (last - w[2]) % 360 < 180) end last = w[2]
  end
  -- everyone who is ill leaves the raid, on the side the raid does not go to, and is cured there: the patch lies where he stood
  local ill, patches = 0, {}
  for _, e in ipairs(g.sim.events) do if e[2] == "pool" and e[4][1] == "circle" then patches[#patches + 1] = e end end
  check("seven patches", #patches == 7, #patches)
  for _, e in ipairs(g.sim.events) do if e[2] == "mark" then ill = ill + 1
    local who, t = e[5][1], e[1] + e[4]
    sim:Seek(t) local u = sim.byId[who] local mine
    for _, p in ipairs(patches) do if math.abs(p[1] - t) < 0.06 and Far(u, p[4][2], p[4][3]) < 0.2 then mine = p end end
    check(who .. " is cured in his own patch", mine ~= nil and not u.moving, ("%.1f %.1f"):format(u.x, u.y))
    local side = (math.deg((math.atan2 or math.atan)(u.y, u.x)) - sim.boss.face + 180) % 360 - 180
    check(who .. " went where the raid came from", side > 0 and side < 90, side)
    for _, v in ipairs(sim.units) do if v.lead and v ~= u then check(who .. " is away from " .. v.id, Far(v, u.x, u.y) > 4, Far(v, u.x, u.y)) end end
    for _, p in ipairs(patches) do if p ~= mine and p[1] < t then check(who .. " keeps off the old patches", Far(u, p[4][2], p[4][3]) > 5) end end
  end end
  check("seven ill: three, one by mistake, three", ill == 7, ill)
  -- nobody else ever touches a patch, even walking
  for i = 0, 5 * g.sim.len do local t = i / 5 sim:Seek(t)
    for _, p in ipairs(patches) do if t > p[1] + 3 and t < p[1] + p[3] then for _, u in ipairs(sim.units) do
      if u.lead and not (p.hits and p.hits[u.id]) then local d = Far(u, p[4][2], p[4][3]) if d < 2.6 then check(("%s off the patch at %s"):format(u.id, t), false, ("%.1f %.1f"):format(u.x, u.y)) end end
    end end end
  end
  -- every mushroom grows under somebody, and at the burst all are five yards away
  local n = 0
  for _, e in ipairs(g.sim.events) do if e[2] == "cast" and e[3] == 1315458 then n = n + 1
    sim:Seek(e[1]) local near = 99 for _, u in ipairs(sim.units) do if u.lead then near = math.min(near, Far(u, e[5][2], e[5][3])) end end
    check("a mushroom under somebody at " .. e[1], near < 0.3, near)
    sim:Seek(e[1] + 5) for _, u in ipairs(sim.units) do if u.lead then check(("%s is out of the burst at %s"):format(u.id, e[1] + 5), Far(u, e[5][2], e[5][3]) > 5) end end
  end end
  check("many mushrooms", n >= 16, n)
  sim:Seek(115); check("its summary", sim.summary and #sim.summary == 5)
  end
  if id == 3338 then
  local function Far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  local function Of(kind) for _, u in ipairs(sim.units) do if u.role == kind then return u end end end
  -- the tank between him and the slope, nobody else in front, all fight
  for t = 7, 110 do if t < 72 or t > 78 then sim:Seek(t) local b, tank = sim.boss, sim.byId.t1
    check("the tank at the slope at " .. t, tank.x ^ 2 + tank.y ^ 2 > 34 ^ 2 and Sim.Inside({ "cone", b.x, b.y, b.face, 30, 11 }, tank.x, tank.y))
    for _, u in ipairs(sim.units) do if u.lead and u ~= tank or u.kind then check(("%s is not in front at %d"):format(u.id, t), not Sim.Inside({ "cone", b.x, b.y, b.face, 90, 13 }, u.x, u.y)) end end
  end end
  -- the raid is one heap behind him between the horrors
  for _, t in ipairs({ 11, 20, 30, 36, 66, 90, 100 }) do sim:Seek(t)
    for _, u in ipairs(sim.units) do if u.lead and u.role ~= "tank" then local d = Far(u, sim.boss) check(("%s in the heap at %d"):format(u.id, t), d > 6 and d < 24, d) end end
  end
  -- the second tank always near the beast, and nobody stands in it
  for t = 19, 111 do sim:Seek(t) local l = Of("lurker") check("the beast by its tank at " .. t, l and Far(l, sim.byId.t2) < 9, l and Far(l, sim.byId.t2))
    for _, u in ipairs(sim.units) do if u.lead and not u.moving then check(("%s out of the beast at %d"):format(u.id, t), Far(u, l) > 4, Far(u, l)) end end
    check("the beast and the boss apart at " .. t, Far(l, sim.boss) > 10) end
  -- the first one is far, the second near until the boss is led away
  sim:Seek(47) local h = Of("horror") check("the first horror is far", Far(h, sim.boss) > 40, Far(h, sim.boss)) check("found by the second tank", Far(h, sim.byId.t2) < 15)
  for _, w in ipairs({ { 53, 0 }, { 72, 0 }, { 82, 1 } }) do sim:Seek(w[1]) h = Of("horror")
    local with = 0
    for _, u in ipairs(sim.units) do if u.role == "healer" and Far(u, sim.byId.t1) < 30 and Far(u, sim.boss) < 20 then with = with + 1 end
      if u.role == "melee" then local d = Far(u, h) check(("%s hits the horror at %d"):format(u.id, w[1]), d > 2.4 and d < 8.5, d) end
      if u.role == "ranged" then local d = Far(u, h) check(("%s shoots the horror at %d"):format(u.id, w[1]), d > 6 and d < 20, d) end end
    check("two healers with the tank at " .. w[1], w[1] == 53 and with == 2 or w[1] > 53 and with >= 2, with)
  end
  sim:Seek(70) check("the second one is near him", Far(Of("horror"), sim.boss) < 30) sim:Seek(78) check("led away", Far(Of("horror"), sim.boss) > 32, Far(Of("horror"), sim.boss))
  sim:Seek(62) check("the first is dead", not Of("horror")) sim:Seek(85) check("the second is dead", not Of("horror"))
  sim:Seek(115); check("its summary", sim.summary and #sim.summary == 6)
  end
  if id == 3345 then
  local function Far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  local function Wet(u) return u.x ^ 2 + u.y ^ 2 > 31 ^ 2 end
  local function She() return sim.byId.kathris1 end
  -- at the shore, looking along it, his tank before him and nobody else but the other tank
  for _, w in ipairs({ { 12.5, "t1" }, { 20, "t1" }, { 27, "t1" }, { 34, "t1" }, { 45, "t1" }, { 58, "t1" }, { 66.5, "t2" }, { 73, "t1" }, { 78, "t1" }, { 117.5, "t1" } }) do
    sim:Seek(w[1]) local b, tank = sim.boss, sim.byId[w[2]]
    local out = math.deg((math.atan2 or math.atan)(b.y, b.x))
    check("at the shore at " .. w[1], b.x ^ 2 + b.y ^ 2 > 21 ^ 2 and math.abs((out - b.face) % 360 - 90) < 2, b.face)
    check(w[2] .. " holds him at " .. w[1], Sim.Inside({ "cone", b.x, b.y, b.face, 40, 14 }, tank.x, tank.y))
    if w[1] > 17 then for _, u in ipairs(sim.units) do if u.lead and u.role ~= "tank" then check(("%s is not in front at %s"):format(u.id, w[1]), not Sim.Inside({ "cone", b.x, b.y, b.face, 80, 14 }, u.x, u.y)) end end end
  end
  -- everyone apart, on the land
  for _, t in ipairs({ 17, 20, 34, 41, 58, 78, 90, 103, 117 }) do sim:Seek(t)
    for i, u in ipairs(sim.units) do if u.lead then check(("%s on the land at %d"):format(u.id, t), not Wet(u))
      if u.role ~= "tank" then check(("%s is not inside the boss at %d"):format(u.id, t), Far(u, sim.boss) > 7, Far(u, sim.boss)) end
      for k = i + 1, #sim.units do local v = sim.units[k] if v.lead then local need = (u.role == "ranged" or u.role == "healer") and (v.role == "ranged" or v.role == "healer") and 6 or t > 80 and t < 110 and 2 or 3.5
        check(("%s and %s apart at %d"):format(u.id, v.id, t), Far(u, v) > need, Far(u, v)) end end end end
  end
  -- miasma: washed off in the water, and nobody is in the lake when it boils
  local washed, boils = 0, 0
  for _, e in ipairs(g.sim.events) do
    if e[2] == "mark" then washed = washed + 1 sim:Seek(e[1] + e[4]) check(e[5][1] .. " is in the water when it goes", Wet(sim.byId[e[5][1]])) end
    if e[2] == "pool" and e[5] == 1328846 then boils = boils + 1 for d = 0, 4 do sim:Seek(e[1] + d / 2) for _, u in ipairs(sim.units) do if u.lead then check(("%s is out of the boiling lake at %s"):format(u.id, e[1] + d / 2), not Wet(u) and not Sim.Inside(e[4], u.x, u.y)) end end end end
  end
  check("four with miasma", washed == 4, washed) check("the lake boils twice", boils == 32, boils)
  -- the acid catches one, and nobody stands in it after two seconds
  for _, e in ipairs(g.sim.events) do if e[2] == "pool" and e[5] == 1263733 then
    sim:Seek(e[1]) local n = 0 for _, u in ipairs(sim.units) do if u.lead and Sim.Inside(e[4], u.x, u.y) then n = n + 1 end end check("the acid catches one", n == 1, n)
    for k = 0, 90 do local t = e[1] + 3 + k * 0.4 if t < e[1] + e[3] then sim:Seek(t) for _, u in ipairs(sim.units) do if u.lead then check(("%s out of the acid at %.1f"):format(u.id, t), not Sim.Inside(e[4], u.x, u.y), ("%.1f %.1f"):format(u.x, u.y)) end end end end
  end end
  -- she comes out in the middle with her tank by her, all on her; then away
  for _, t in ipairs({ 87.5, 95, 103, 126 }) do sim:Seek(t) local k = She()
    check("she is in the middle at " .. t, k and k.x ^ 2 + k.y ^ 2 < 8 ^ 2) check("the body is still at " .. t, not sim.boss.moving and not sim.casting.boss)
    if k then check("her tank by her at " .. t, Far(k, sim.byId.t1) < 9, Far(k, sim.byId.t1)) check("and they look at each other", k.at == "t1")
      for _, u in ipairs(sim.units) do if u.role == "melee" then check(("%s hits her at %s"):format(u.id, t), Far(u, k) < 8, Far(u, k)) end end end
  end
  for _, t in ipairs({ 80, 110, 117, 135 }) do sim:Seek(t) check("she is not out at " .. t, not She()) end
  sim:Seek(136); check("its summary", sim.summary and #sim.summary == 6)
  end
  if id == 3346 then
  local function Far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  local function Souls() local n = 0 for _, u in ipairs(sim.units) do if u.role == "soul" then n = n + 1 end end return n end
  local pools, waves = {}, {}
  for _, e in ipairs(g.sim.events) do
    if e[2] == "pool" and e[5] == 1289433 then pools[#pools + 1] = e end
    if e[2] == "mark" and e[3] == 1269555 then waves[#waves + 1] = e end
  end
  check("5, 8 and 10 marks", #waves == 3 and #waves[1][5] == 5 and #waves[2][5] == 8 and #waves[3][5] == 10) check("a pool from each", #pools == 23, #pools)
  -- she stays, looks at the one tank, and nobody else is near him
  for t = 18, 170 do sim:Seek(t) local b, tank = sim.boss, sim.byId.t1
    check("she stays at " .. t, b.x == 0 and b.y == -15 and b.face % 360 == 270) check("the tank before her at " .. t, Far(b, tank) < 8 and tank.y < b.y and tank.face % 360 == 90)
    if t < 33 or t > 40 then for _, u in ipairs(sim.units) do if u.lead and u ~= tank then check(("%s is away from the tank at %d"):format(u.id, t), Far(u, tank) > 8, Far(u, tank)) end end end
    if t > 60 and t < 107 or t > 121 and t < 140 or t > 145 then for _, u in ipairs(sim.units) do if u.lead then check(("%s is out of the fear at %d"):format(u.id, t), Far(u, b) > 5.5, Far(u, b)) end end end
  end
  -- the marked are behind the stone ring, near each other but not close, on a new place each time: right, middle, left
  local at = {}
  for k, e in ipairs(waves) do sim:Seek(e[1] + e[4]) local x = 0
    for i, id in ipairs(e[5]) do local u = sim.byId[id] x = x + u.x / #e[5]
      check(id .. " is there and past the ring", not u.moving and Far(u, sim.boss) > 23, Far(u, sim.boss))
      for j = i + 1, #e[5] do check(id .. " is not close to " .. e[5][j], Far(u, sim.byId[e[5][j]]) > 5.9, Far(u, sim.byId[e[5][j]])) end
    end at[k] = x
    check("so many souls", Souls() == #e[5], Souls())
  end
  check("right, middle, left", at[1] > 15 and math.abs(at[2]) < 3 and at[3] < -15)
  -- nobody ever goes through a pool but the one it lies under, and he leaves it soon
  for i = 0, 5 * g.sim.len do local t = i / 5 sim:Seek(t)
    for _, p in ipairs(pools) do if t > p[1] then for _, u in ipairs(sim.units) do if u.lead and (not p.hits[u.id] or t > p[1] + 3) then
      if Sim.Inside(p[4], u.x, u.y) then check(("%s off the pool at %s"):format(u.id, t), false, ("%.1f %.1f"):format(u.x, u.y)) end end end end end
  end
  sim:Seek(105) check("one soul gets through", Souls() == 1, Souls()) sim:Seek(110) check("none left after the first", Souls() == 0) sim:Seek(141) check("all eight are dead before the tether ends", Souls() == 0, Souls())
  sim:Seek(170) check("she is burnt while ten still float", Souls() == 10, Souls())
  for _, u in ipairs(sim.units) do if u.role == "soul" then check(u.id .. " has not reached her", Far(u, sim.boss) > 10, Far(u, sim.boss)) end end
  sim:Seek(173); check("its summary", sim.summary and #sim.summary == 6)
  end
  if id == 3339 then
  local function Far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  local spot = { x = -15, y = 3 }
  local function Now(kind) for _, u in ipairs(sim.units) do if u.role == kind then return u end end end
  -- each commander in his time on the one spot, looking at his tank, the shooters far from him
  for _, w in ipairs({ { 23, "boss", "t1" }, { 40, "boss", "t2" }, { 60, "boss", "t2" }, { 80, "boss", "t2" }, { 90, "basalt", "t1" }, { 103, "basalt", "t1" }, { 111.5, "basalt", "t1" }, { 125, "basalt", "t1" }, { 137, "astraea", "t2" }, { 155, "astraea", "t2" }, { 170, "astraea", "t2" }, { 193, nil }, { 197, "astraea", "t2" } }) do
    sim:Seek(w[1]) if w[2] then local c, tank = Now(w[2]), sim.byId[w[3]]
      check(w[2] .. " on the spot at " .. w[1], c and Far(c, spot) < 0.5, c and Far(c, spot)) check(w[3] .. " holds him at " .. w[1], Sim.Inside({ "cone", spot.x, spot.y, 180, 40, 8 }, tank.x, tank.y) and math.abs(c.face % 360 - 180) < 6, c.face)
      for _, u in ipairs(sim.units) do if u.role == "ranged" or u.role == "healer" then local d = Far(u, spot) check(("%s is far at %s"):format(u.id, w[1]), d > 23 and d < 40, d) end end
    end
  end
  -- the next comes while the last is there, and the free tank is by him at once
  for _, w in ipairs({ { 72.5, "basalt", "boss", "t1" }, { 123.4, "astraea", "basalt", "t2" }, { 166.4, "vael", "astraea", "t1" } }) do sim:Seek(w[1])
    check(w[2] .. " and " .. w[3] .. " together", Now(w[2]) and Now(w[3])) check(w[4] .. " grabs the new one", Far(Now(w[2]), sim.byId[w[4]]) < 8, Far(Now(w[2]), sim.byId[w[4]])) end
  for _, w in ipairs({ { 83, "boss" }, { 132, "basalt" }, { 177, "astraea" }, { 186, "vael" }, { 192.3, "basalt" }, { 206.5, "astraea" } }) do sim:Seek(w[1]) check(w[2] .. " is gone at " .. w[1], not Now(w[2])) end
  sim:Seek(35) check("the fire goes north", sim.byId.t1.y > 28, sim.byId.t1.y)
  -- nobody but the branded one ever walks through the fire or the bloom
  for i = 0, 5 * g.sim.len do local t = i / 5 sim:Seek(t)
    for _, c in ipairs(sim.casts) do if c.pool and t < c.till then for _, u in ipairs(sim.units) do if u.lead and not c.hits[u.id] and Sim.Inside(c.zone, u.x, u.y) then check(("%s off the fire at %s"):format(u.id, t), false, ("%.1f %.1f"):format(u.x, u.y)) end end end end
  end
  -- the archers fall to melee, soldiers come three times by the gap in the wall
  sim:Seek(52.5) for _, u in ipairs(sim.units) do if u.role == "archer" then local n = 0 for _, v in ipairs(sim.units) do if v.role == "melee" and Far(u, v) < 5 then n = n + 1 end end check("two melee on " .. u.id, n >= 2, n) end end
  for i = 0, 5 * g.sim.len do sim:Seek(i / 5) for _, u in ipairs(sim.units) do if math.abs(u.x + 37.5) < 1.5 then check(("%s goes through the gap at %s"):format(u.id, i / 5), u.y > -6 and u.y < 11, u.y) end end end
  sim:Seek(200.5) check("the third tank has the huntress", Now("hunt") and Now("hunt").at == "m8")
  -- three boulders: two hit those who stood wrong, the third nobody
  local hit = {} for _, e in ipairs(g.sim.events) do if e[2] == "cast" and e[3] == 1291088 then local n = 0 for _ in pairs(e.hits or {}) do n = n + 1 end hit[#hit + 1] = n end end
  check("boulders", #hit == 3 and hit[1] == 1 and hit[2] == 2 and hit[3] == 0) sim:Seek(114) check("he looks where he throws", math.abs((Now("basalt").face + 22 + 180) % 360 - 180) < 1, Now("basalt").face)
  sim:Seek(208); check("its summary", sim.summary and #sim.summary == 6)
  end
  if id == 3340 then
  local function Far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  local function Storm() return sim.byId.storm1 end
  local first, second = { x = -8, y = 0 }, { x = 7, y = 1 }
  -- whom the raid fights, on his spot, his back to the raid, the right tank before him
  for _, w in ipairs({ { 38, "she", "t1" }, { 53, "she", "t1" }, { 65.5, "she", "t2" }, { 73, "she", "t2" }, { 81.8, "she", "t1" }, { 96, "he", "t1" }, { 103, "he", "t1" }, { 117, "he", "t1" }, { 131, "he", "t1" }, { 139, "he", "t1" }, { 154, "both", "t1" }, { 178, "both", "t1" }, { 190, "both", "t1" }, { 205, "both", "t1" } }) do
    sim:Seek(w[1]) local spot = w[2] == "both" and second or first
    local foe = w[2] == "she" and sim.boss or Storm()
    check(w[2] .. " on the spot at " .. w[1], foe and Far(foe, spot) < 0.3, foe and Far(foe, spot))
    if foe then check("looks from the raid at " .. w[1], math.abs((foe.face + 180) % 360 - 180) < 12, foe.face) end
    check(w[3] .. " before the foe at " .. w[1], Sim.Inside({ "cone", spot.x, spot.y, 0, 40, 8 }, sim.byId[w[3]].x, sim.byId[w[3]].y))
    for _, u in ipairs(sim.units) do if u.lead and u.role ~= "tank" then check(("%s is not in front at %s"):format(u.id, w[1]), not Sim.Inside({ "cone", spot.x, spot.y, 0, 90, 14 }, u.x, u.y)) end end
    -- ranged and healers: ten yards from everybody but those stepping out of the rain, far from the foe
    for _, u in ipairs(sim.units) do if u.role == "ranged" or u.role == "healer" then local d = Far(u, spot) check(("%s is far at %s"):format(u.id, w[1]), d > 18 and d < 40, d)
      for _, v in ipairs(sim.units) do if v.lead and v ~= u then check(("%s and %s ten yards apart at %s"):format(u.id, v.id, w[1]), Far(u, v) > 10, Far(u, v)) end end end end
  end
  -- where each of the two is
  sim:Seek(10) check("he is there before the pull", Storm() and Storm().z == 0) sim:Seek(18.8) check("he flies off", Storm() and Storm().z > 10) sim:Seek(50) check("he is away", not Storm())
  sim:Seek(90) check("he comes down", Storm() and Storm().z > 3) sim:Seek(92) check("he is down", Storm().z == 0) check("she stands aside, on her own", Far(sim.boss, second) < 0.1 and sim.boss.calm and not sim.boss.ride)
  -- from 60% she is always on his back
  for i = 0, 5 * 64 do sim:Seek(142.2 + i / 5) local he = Storm() check("she sits on him at " .. sim.t, he and sim.boss.ride == "storm1" and Far(sim.boss, he) < 0.1 and sim.boss.z > 1 and he.z == 0, he and Far(sim.boss, he)) end
  -- nobody stays in the rain longer than three seconds
  local rains = 0
  for _, e in ipairs(g.sim.events) do if e[2] == "pool" then rains = rains + 1
    for i = 0, 5 * (e[3] - 3) do sim:Seek(e[1] + 3 + i / 5 - 0.01) for _, u in ipairs(sim.units) do if u.lead and Sim.Inside(e[4], u.x, u.y) then check(("%s is out of the rain at %.1f"):format(u.id, sim.t), false, ("%.1f %.1f"):format(u.x, u.y)) end end end
    sim:Seek(e[1]) for _, u in ipairs(sim.units) do if u.lead then check(("the rain of %s on %s"):format(e[1], u.id), Sim.Inside(e[4], u.x, u.y) == (e.hits[u.id] or false)) end end
  end end
  check("three rains", rains == 3, rains)
  -- a leap catches one and no more
  local leaps = 0
  for _, e in ipairs(g.sim.events) do if e[2] == "cast" and e[3] == 1272959 then leaps = leaps + 1 sim:Seek(e[1] + e[4]) local n = 0
    for _, u in ipairs(sim.units) do if u.lead and Sim.Inside(e[5], u.x, u.y) then n = n + 1 check(u.id .. " is the one", e.hits[u.id]) end end check("one under the leap", n == 1, n) end end
  check("two leaps", leaps == 2, leaps)
  local cursed = {} for _, e in ipairs(g.sim.events) do if e[2] == "mark" and e[3] == 1272973 then cursed[#cursed + 1] = e[5][1] check("cured in time", e[4] < 15) end end check("five cursed twice", #cursed == 10, #cursed)
  sim:Seek(209); check("its summary", sim.summary and #sim.summary == 6)
  end
  if id == 3341 then
  local function Far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  local function Angle(u) return math.deg((math.atan2 or math.atan)(u.y, u.x)) end
  -- everybody close around her, the right tank before her
  for _, w in ipairs({ { 15, "t1" }, { 23, "t1" }, { 36, "t2" }, { 56, "t2" }, { 77, "t1" }, { 94, "t1" }, { 121, "t1" }, { 141, "t1" }, { 153, "t2" }, { 179, "t1" }, { 195.5, "t1" } }) do sim:Seek(w[1])
    local b = sim.boss check(w[2] .. " holds her at " .. w[1], Sim.Inside({ "cone", b.x, b.y, b.face, 30, 8 }, sim.byId[w[2]].x, sim.byId[w[2]].y), b.face)
    for _, u in ipairs(sim.units) do if u.lead then check(("%s is close at %s"):format(u.id, w[1]), Far(u, b) < 17.5, Far(u, b)) end end
  end
  -- always clockwise: in the moon, then the dark, then the moon again
  local last for _, t in ipairs({ 15, 23, 62, 83, 93, 121, 179, 189, 195.5 }) do sim:Seek(t) local a = Angle(sim.boss) if last then local turn = (last - a) % 360 check("clockwise at " .. t, turn > 5 and turn < 140, turn) end last = a end
  -- the burning tank is out before the fire is taken off, nobody else in the burst; not later than about four seconds, unless the pull is on
  local fires, stars, holes, falls = 0, 0, 0, 0
  for _, e in ipairs(g.sim.events) do
    if e[2] == "mark" and (e[3] == 1270650 or e[3] == 1270651) then fires = fires + 1 sim:Seek(e[1] + e[4]) local who = sim.byId[e[5][1]]
      check("taken off in time at " .. e[1], e[4] < 4.5 or e[1] + e[4] > 171, e[4]) check("the burning tank stands at " .. e[1], not who.moving)
      for _, u in ipairs(sim.units) do if u.lead and u ~= who then check(("%s is out of the burst at %s"):format(u.id, e[1]), Far(u, who) > 10.5, Far(u, who)) end end
    end
    -- marks: at the edge, near but apart, far from the raid; a star or a hole where each stood
    if e[2] == "mark" and (e[3] == 1271351 or e[3] == 1271352) then sim:Seek(e[1] + e[4]) local put = 0
      for i, m in ipairs(e[5]) do local a = sim.byId[m] check(m .. " is at the edge", a.x ^ 2 + a.y ^ 2 > 38 ^ 2 and not a.moving, math.sqrt(a.x ^ 2 + a.y ^ 2)) check(m .. " is far from her", Far(a, sim.boss) > 20, Far(a, sim.boss))
        for k = i + 1, 3 do local d = Far(a, sim.byId[e[5][k]]) check(m .. " near, not on top", d > (e[3] == 1271352 and 9 or 5) and d < 24, d) end
        for _, p in ipairs(g.sim.events) do if p[2] == "pool" and p[5] == e[3] and math.abs(p[1] - e[1] - e[4]) < 0.2 and Far(a, { x = p[4][2], y = p[4][3] }) < 0.2 then put = put + 1 end end end
      check("three on the floor after " .. e[1], put == 3, put) if e[3] == 1271351 then stars = stars + 1 else holes = holes + 1 end
    end
    -- starfall: the circles are where they stood at the end of the cast, and all but one are gone
    if e[2] == "cast" and e[3] == 1286114 and e[5][1] == "circle" and e[5][4] == 3 then falls = falls + 1
      sim:Seek(e[1]) local near = 99 for _, u in ipairs(sim.units) do if u.lead then near = math.min(near, Far(u, { x = e[5][2], y = e[5][3] })) end end check("a star on somebody at " .. e[1], near < 0.4, near)
      sim:Seek(e[1] + e[4]) for _, u in ipairs(sim.units) do if u.lead then check(("the star of %s and %s"):format(e[1], u.id), Sim.Inside(e[5], u.x, u.y) == (e.hits[u.id] or false), ("%.1f %.1f"):format(u.x, u.y)) end end
    end
  end
  check("four fires, three moons of marks, one dark", fires == 4 and stars == 3 and holes == 1, fires .. " " .. stars .. " " .. holes) check("many stars", falls >= 7, falls)
  -- nobody walks through a star, a hole or the vortex
  for i = 0, 5 * g.sim.len do local t = i / 5 sim:Seek(t) for _, c in ipairs(sim.casts) do if c.pool and t > c.from + (c.spell == 1293989 and 0 or 1.2) and t < c.till then for _, u in ipairs(sim.units) do if u.lead and Sim.Inside(c.zone, u.x, u.y) then check(("%s off the floor of %d at %s"):format(u.id, c.spell, t), false, ("%.1f %.1f"):format(u.x, u.y)) end end end end
    for _, u in ipairs(sim.units) do if u.lead and u.x ^ 2 + u.y ^ 2 > 50 ^ 2 then check(("%s on the platform at %s"):format(u.id, t), false) end end end
  -- the cascade: all on one side, thrown farther with every hit, and still together
  for _, t in ipairs({ 106, 116 }) do sim:Seek(t) check("she is in the middle at " .. t, sim.boss.x == 0 and sim.boss.y == 0) for _, u in ipairs(sim.units) do if u.lead then local off = (Angle(u) - 255 + 180) % 360 - 180 check(("%s on the dark side at %s"):format(u.id, t), math.abs(off) < 42, off) end end end
  local r = 0 for _, t in ipairs({ 107.9, 109.8, 112.4, 115 }) do sim:Seek(t) local d = Far(sim.byId.h4, sim.boss) check("thrown away at " .. t, d > r + 4, d) r = d end
  -- the end of the pull: only the one who stayed is by the vortex
  sim:Seek(171) for _, u in ipairs(sim.units) do if u.lead then check(u.id .. " at the end of the pull", (u.x ^ 2 + u.y ^ 2 < 19 ^ 2) == (u.id == "m1"), math.sqrt(u.x ^ 2 + u.y ^ 2)) end end
  sim:Seek(198); check("its summary", sim.summary and #sim.summary == 6)
  end
  if id == 3342 then
  local function Far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  local function Count(kind) local n = 0 for _, u in ipairs(sim.units) do if u.role == kind then n = n + 1 end end return n end
  local function Looks(u, v) local d = (math.deg((math.atan2 or math.atan)(v.y - u.y, v.x - u.x)) - u.face + 180) % 360 - 180 return math.abs(d) < 40 end
  -- he is under the shield and nobody's enemy until the bear is healed
  sim:Seek(60) check("he waits", sim.boss.calm and sim.phase == 1) sim:Seek(136) check("he fights", not sim.boss.calm and sim.phase == 2 and Count("syl") + Count("ael") == 0)
  for t = 1, 198 do sim:Seek(t) check("the bear is there at " .. t, sim.byId.alaro1 ~= nil) end
  -- a tank at each huntress, face to face; the melee at the right one
  for _, w in ipairs({ { 20, "t1", "syl1" }, { 20, "t2", "ael1" }, { 60, "t1", "syl1" }, { 60, "t2", "ael1" }, { 88, "t2", "ael1" }, { 100, "t2", "syl1" }, { 118, "t2", "ael1" } }) do sim:Seek(w[1]) local a, b = sim.byId[w[2]], sim.byId[w[3]]
    check(("%s holds %s at %s"):format(w[2], w[3], w[1]), Far(a, b) < 8 and Looks(a, b) and Looks(b, a), ("%.1f %.0f %.0f"):format(Far(a, b), a.face, b.face)) end
  for _, w in ipairs({ { 20, "syl1" }, { 60, "syl1" }, { 88, "ael1" }, { 100, "syl1" }, { 118, "ael1" }, { 140, "boss" } }) do sim:Seek(w[1]) for i = 1, 8 do check(("m%d at %s at %s"):format(i, w[2], w[1]), Far(sim.byId["m" .. i], sim.byId[w[2]]) < 7) end end
  -- the shooters and healers: north, near enough, never in a heap
  for _, t in ipairs({ 20, 60, 100, 118, 145 }) do sim:Seek(t) for _, u in ipairs(sim.units) do if u.role == "ranged" or u.role == "healer" then check(("%s in the north at %s"):format(u.id, t), u.y > 7 and u.y < 21)
    for _, v in ipairs(sim.units) do if v ~= u and v.lead then check(("%s and %s apart at %s"):format(u.id, v.id, t), Far(u, v) > 4.9, Far(u, v)) end end end end end
  -- the rage: once each, on her; all but the one shown are out, her tank too but not far
  local rages = {}
  for _, e in ipairs(g.sim.events) do if e[2] == "cast" and e[3] == 1306794 then rages[e.from] = (rages[e.from] or 0) + 1
    for i = 0, 74 do local t = e[1] + 5 + i / 5 sim:Seek(t) local her = sim.byId[e.from] if her then check("the circle is hers", Far(her, { x = e[5][2], y = e[5][3] }) < 0.2)
      for _, u in ipairs(sim.units) do if u.lead and Far(u, her) < 12 then check(("%s in the rage at %s"):format(u.id, t), e.from == "syl1" and u.id == "m1" and i < 25) end end end end
  end end
  check("one rage each", rages.syl1 == 1 and rages.ael1 == 1) sim:Seek(86) check("her tank waits near", Far(sim.byId.t1, sim.byId.syl1) < 18)
  -- the ravens on the icebergs, not on the field; only two of the melee go over the water
  sim:Seek(57) local w, e = sim.byId.talon1, sim.byId.talon2 check("two ravens", Count("talon") == 2 and w.x < -28 and w.y > 25 and e.x > 28 and e.y > 22)
  local hall = ns.BossHall.list.icebay
  for i = 0, 4 * g.sim.len do local t = i / 4 sim:Seek(t) for _, u in ipairs(sim.units) do if u.lead then
    for _, d in ipairs(hall.discs) do if d.from and not ((u.id == "m7" or u.id == "m8") and t > 64 and t < 78) then check(("%s in the water at %s"):format(u.id, t), Far(u, d) > d.r, ("%.1f %.1f"):format(u.x, u.y)) end end
    for _, b in ipairs(hall.blocks) do check(("%s in the ice at %s"):format(u.id, t), not (u.x > b[1] and u.x < b[3] and u.y > b[2] and u.y < b[4]), ("%.1f %.1f"):format(u.x, u.y)) end end end end
  -- the bear druid: after the hunter, always behind, far from the raid
  for _, t in ipairs({ 122, 124, 126, 128 }) do sim:Seek(t) local c, h = sim.byId.claw1, sim.byId.r1 check("the hunter keeps ahead at " .. t, Far(c, h) > 5, Far(c, h)) if t > 123 then for _, u in ipairs(sim.units) do if u.lead and u ~= h then check(("%s is far from the bear at %s"):format(u.id, t), Far(c, u) > 9, Far(c, u)) end end end end
  -- the cyclone catches one, the melee step aside and come back
  sim:Seek(164) check("stunned", sim.byId.h1.held and not sim.byId.h2.held)
  -- the tanks change on the faerie fire
  for _, w in ipairs({ { 169, "t1" }, { 176, "t2" } }) do sim:Seek(w[1]) check(w[2] .. " in front at " .. w[1], Sim.Inside({ "cone", 0, 0, 270, 40, 9 }, sim.byId[w[2]].x, sim.byId[w[2]].y)) end
  -- the thin lines go from one to the other and end in time
  sim:Seek(16) local n = 0 for _, r in ipairs(sim.rings) do if r.link then n = n + 1 end end check("lines to the bear", n > 20, n) sim:Seek(45) n = 0 for _, r in ipairs(sim.rings) do if r.link then n = n + 1 end end check("no lines", n == 0, n)
  sim:Seek(201); check("its summary", sim.summary and #sim.summary == 6)
  end
  if id == 3343 or id == 3347 or id == 3348 or id == 3349 or id == 3491 or id == 3486 or id == 3484 or id == 3489 or id == 3483 or id == 3487 or id == 3485 or id == 3490 or id == 3488 then
  local function Far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  local function Count(kind) local n = 0 for _, u in ipairs(sim.units) do if u.role == kind then n = n + 1 end end return n end
  local function Looks(u, v) local d = (math.deg((math.atan2 or math.atan)(v.y - u.y, v.x - u.x)) - u.face + 180) % 360 - 180 return math.abs(d) < 40 end
  local function Raid(f) for _, u in ipairs(sim.units) do if u.lead then f(u) end end end
  local by = sim.byId
  local function At(t) sim:Seek(t) by = sim.byId end
  local function Holds(t, tank, foe) At(t) local a, b = by[tank], by[foe] or sim.boss check(("%s holds %s at %s"):format(tank, b.id, t), Far(a, b) < (id == 3348 and 27 or 10) and Looks(a, b) and Looks(b, a), ("%.1f %.0f %.0f"):format(Far(a, b), a.face, b.face)) end
  local hits, last = 0, nil
  for _, e in ipairs(g.sim.events) do if e[2] == "note" and e.hit then hits = hits + 1 end
    if e[2] == "say" then check("time to say it at " .. e[1], not last or e[1] - last >= 4) last = e[1] end end
  check("damage is shown in red", hits >= 4, hits)
  -- nobody walks out of the room, but for the one the wind throws off the ridge
  for i = 0, 2 * g.sim.len do At(i / 2) Raid(function(u) check(("%s in the room at %s"):format(u.id, i / 2), Far(u, { x = 0, y = 0 }) < g.sim.room - 1 or id == 3343 and u.id == "m1" and i / 2 > 105 and i / 2 < 121) end) end
  if id == 3343 then
    Holds(20, "t1") Holds(62, "t1") Holds(72, "t2") Holds(132, "t2")
    for _, t in ipairs({ 20, 62, 80, 140 }) do At(t) for i = 1, 8 do local m = by["m" .. i] check("melee behind him at " .. t, m.y < sim.boss.y - 1.5 and Far(m, sim.boss) < 13) end
      Raid(function(u) if u.role == "ranged" or u.role == "healer" then local d = Far(u, sim.boss) check(u.id .. " far enough at " .. t, d > 11.9 and d < 22, d) end end) end
    for t = 24, 38 do At(t) Raid(function(u) if u.id ~= "t1" then check(u.id .. " by the burning tank at " .. t, Far(u, by.t1) > 5) end end) end
    -- all go toward the bird, and the gust throws them away from it
    At(99.3) local x = {} Raid(function(u) x[u.id] = u.x end) At(110) check("the bird is in the east", by.bird1.x > 40) Raid(function(u) check(u.id .. " against the wind", u.id == "m1" and u.x < x.m1 or u.x > x[u.id] + 8) x[u.id] = u.x end)
    At(111.6) Raid(function(u) check(u.id .. " is thrown", u.x < x[u.id] - 15) end) check("over the edge", by.m1.x < -45)
    At(149) check("the bird is in the north", by.bird1.y > 40)
  elseif id == 3347 then
    Holds(23, "t3")
    for _, t in ipairs({ 40, 80, 120, 150 }) do Holds(t, "t1", "baelin1") Holds(t, "t2", "mave1") end Holds(180, "t1", "bear1")
    for _, t in ipairs({ 42, 80, 110 }) do At(t) local d = Far(by.r1, by.star1) check("the warlock holds her", d > 21 and d < 27 and Looks(by.star1, by.r1), d) end
    for t = 46, 196 do At(t) Raid(function(u) local south = u.id == "t3" or u.id == "h1" or u.id == "h2" or u.id == "r2" or u.id == "r3"
      if not south then check(u.id .. " out of reach at " .. t, Far(u, sim.boss) > 40) check(u.id .. " out of her aura at " .. t, Far(u, by.star1) > 20) end end) end
    At(110) check("five treants", Count("treant") == 5) At(150) check("ten treants", Count("treant") == 10)
    for t = 112, 194, 3 do At(t) for _, u in ipairs(sim.units) do if u.role == "treant" and t > 143 then check("behind the paladin at " .. t, Far(u, by.t3) > 1 and Far(u, by.t3) < 11, Far(u, by.t3)) end end check("he follows at " .. t, Far(sim.boss, by.t3) < 13 and Looks(sim.boss, by.t3)) end
  elseif id == 3348 then
    Holds(40, "t1") Holds(70, "t1") Holds(92, "t2") Holds(114, "t2")
    for t = 38, 160 do At(t) for _, r in ipairs({ "r1", "r2" }) do Raid(function(u) if u.id ~= r and u.role ~= "tank" then check(("%s and %s at %s"):format(r, u.id, t), Far(u, by[r]) > 13) end end) end end
    At(96) check("five roots", Count("bramble") == 5 and by.r1.held and by.m4.held) At(114) check("the bait last", Count("bramble") == 1) At(118) check("all free", Count("bramble") == 0)
    for _, t in ipairs({ 10, 62, 100, 150 }) do At(t) check("he never moves", sim.boss.x == g.sim.boss.x and sim.boss.y == g.sim.boss.y) end
  elseif id == 3349 then
    Holds(20, "t1") Holds(44, "t1") Holds(84, "t1") Holds(117, "t1") Holds(126, "t2") Holds(200, "t2") Holds(217, "t1")
    for _, w in ipairs({ { 20 }, { 50, "spider" }, { 90, "lizard" }, { 125, "raven" }, { 150 }, { 200, "wild" } }) do At(w[1]) check("his shape at " .. w[1], sim.boss.shape == w[2] and (not w[2] or g.sim.boss.shapes[w[2]] ~= nil), sim.boss.shape) end
    At(45) Raid(function(u) check(u.id .. " gathers", Far(u, sim.boss) < 11) end)
    for _, t in ipairs({ 80, 82, 88 }) do At(t) Raid(function(u) if u.id ~= "t1" then check(u.id .. " away from the lightning", Far(u, by.t1) > 10) end if u.role == "ranged" or u.role == "healer" then Raid(function(v) if v ~= u then check(u.id .. " and " .. v.id .. " apart", Far(u, v) > 5) end end) end end) end
    At(101.6) Raid(function(u) check(u.id .. " and the leap", (Far(u, sim.boss) < 15) == (u.id == "r3")) end) check("stunned", (function() At(103) return by.r3.held end)())
    At(130) local n = 0 Raid(function(u) if u.scared then n = n + 1 end end) check("five are afraid", n == 5, n)
    At(155) check("a spirit", Count("spirit") == 1) At(167.4) check("led past the king", Far(by.spirit2, sim.boss) < 9 and Far(by.spirit2, by.h4) > 5) At(175) check("no spirits", Count("spirit") == 0)
  elseif id == 3486 then
    for _, t in ipairs({ 14, 40, 58, 90, 122 }) do Holds(t, "t1") check("he stays in place at " .. t, sim.boss.x == g.sim.boss.x) end
    for t = 13, 124 do At(t) Raid(function(u) if u.role == "ranged" or u.role == "healer" then Raid(function(v) if u ~= v then check(("%s and %s apart at %s"):format(u.id, v.id, t), Far(u, v) > 12, Far(u, v)) end end) end end) end
    for _, w in ipairs({ { 40, "fire1" }, { 57, "water1" }, { 75, "wind1" }, { 84, "earth1" }, { 103, "fire1" }, { 112, "water1" }, { 116, "wind1" }, { 119, "earth1" } }) do At(w[1]) for i = 1, 4 do check("melee at " .. w[2], by[w[2]] and Far(by["m" .. i], by[w[2]]) < 4) end end
    At(60) check("in the bubble", by.h2.held) At(89) check("seven servants", Count("rock") == 7) At(92) check("gone with the totem", Count("rock") == 0) At(98) check("all four are back", by.fire1 and by.water1 and by.wind1 and by.earth1) At(122) check("no totems", not (by.fire1 or by.water1 or by.wind1 or by.earth1))
  elseif id == 3484 then
    Holds(14, "t1") Holds(46, "t1") Holds(58, "t2") Holds(70, "t1") Holds(94, "t2")
    local at = {} for i, t in ipairs({ 30, 60, 94, 106 }) do At(t) at[i] = { x = sim.boss.x, y = sim.boss.y } check("along the wall at " .. t, Far(sim.boss, { x = 0, y = 0 }) > 28) end
    for i = 2, 4 do check("far from the last crystal " .. i, Far(at[i], at[i - 1]) > 25) end
    for i, from in ipairs({ 43, 83, 104 }) do for t = from, 112 do At(t) Raid(function(u) check(u.id .. " away from the crystal at " .. t, Far(u, at[i]) > 25, Far(u, at[i])) end) end end
    for _, t in ipairs({ 14, 48, 94, 106 }) do At(t) Raid(function(u) if u.role == "ranged" or u.role == "healer" then check(u.id .. " far enough at " .. t, Far(u, sim.boss) > 24 and Far(u, sim.boss) < 41, Far(u, sim.boss)) end end) end
  elseif id == 3489 then
    for _, t in ipairs({ 14, 40, 60, 90, 105 }) do Holds(t, "t1") end
    for _, w in ipairs({ { 24, 39, "r2" }, { 60, 74, "r3" }, { 85, 99, "r1" } }) do for t = w[1], w[2] do At(t) local d = Far(by.khalith1, by[w[3]]) check(w[3] .. " is chased at " .. t, d > 2.5 and d < 16, d) end end
    At(46) check("in the cocoon", by.r2.held) At(50.5) check("two at the cocoon", Far(by.m1, by.r2) < 5 and Far(by.m2, by.r2) < 5) At(53) check("free", not by.r2.held) At(109.5) check("both die", Count("khalith") == 0)
  elseif id == 3483 then
    Holds(14, "t1") Holds(88, "t1")
    for t = 12, 114 do At(t) check("she stays in place", sim.boss.x == g.sim.boss.x) local n = 0 Raid(function(u) if Far(u, sim.boss) < 10 then n = n + 1 end end) check("somebody at the well at " .. t, n >= 1) end
    for t = 35, 64 do At(t) for _, c in ipairs({ "m4", "r2", "r3" }) do Raid(function(u) if u.id ~= c then check(("%s and %s at %s"):format(c, u.id, t), Far(u, by[c]) > 8, Far(u, by[c])) end end) end end
    At(53) check("three tears at the tank", Count("tear") == 3) for i = 1, 3 do check("tear " .. i, Far(by["tear" .. i], by.t1) < 7) end At(66) check("no tears", Count("tear") == 0)
  elseif id == 3487 then
    Holds(14, "t1") Holds(32, "t2") Holds(62, "t1") Holds(100, "t1")
    At(22.5) check("the first tank runs out", Far(by.t1, sim.boss) > 20) At(50) check("the second tank runs out", Far(by.t2, sim.boss) > 20)
    At(56.4) local im = {} for i = 1, 4 do im[i] = { x = by["image" .. i].x, y = by["image" .. i].y } end
    for t = 59, 74 do At(t) Raid(function(u) for i = 1, 4 do check(u.id .. " away from the images at " .. t, Far(u, im[i]) > 8, Far(u, im[i])) end end) end
    for _, w in ipairs({ { 84, 26 }, { 86.5, 8 }, { 89, -10 } }) do At(w[1]) Raid(function(u) check(u.id .. " out of the wall at " .. w[1], u.x < w[2] - 10, u.x) end) end
    At(106) Raid(function(u) check(u.id .. " is stunned", u.held) end)
  elseif id == 3485 then
    for _, t in ipairs({ 14, 50, 80, 115 }) do Holds(t, "t1") Holds(t, "t2", "darlissa1") end
    for t = 0, 124 do At(t) local d = Far(sim.boss, by.darlissa1) check("never close at " .. t, d > 19.9 and (t < 12 or d > 40), d) end
    for t = 12, 124 do At(t) for _, h in ipairs({ "h1", "h2" }) do check(h .. " out of both novas at " .. t, Far(by[h], sim.boss) > 30 and Far(by[h], by.darlissa1) > 30) check(h .. " reaches the tanks at " .. t, Far(by[h], by.t1) < 40 and Far(by[h], by.t2) < 40) end end
    At(72) for _, c in ipairs({ "r3", "m3" }) do Raid(function(u) if u.id ~= c then check(c .. " alone, " .. u.id, Far(u, by[c]) > 10) end end) end
    for t = 87, 105 do At(t) check("m2 stopped in time at " .. t, Far(by.m2, sim.boss) > 15) check("r2 stopped in time at " .. t, Far(by.r2, by.darlissa1) > 15) end
    At(125.5) check("together", by.darlissa1 ~= nil) At(126.5) check("both are dead", not by.darlissa1 and sim.boss.dead)
  elseif id == 3490 then
    Holds(14, "t1") Holds(30, "t2") Holds(42, "t2") Holds(98.4, "t1") Holds(140, "t1") Holds(140, "t2", "avatar1") Holds(168, "t1")
    for _, t in ipairs({ 12, 34, 44, 118, 170 }) do At(t) Raid(function(u) local out = u.id == "r1" or u.id == "r2" check(u.id .. " in his place at " .. t, out == (Far(u, sim.boss) > 8)) if out then Raid(function(v) if u ~= v then check(u.id .. " far from " .. v.id .. " at " .. t, Far(u, v) > 13, Far(u, v)) end end) end end) end
    for _, t in ipairs({ 60, 76, 85, 94.6 }) do At(t) check("she is hidden at " .. t, sim.boss.away) end At(98) check("she is back", not sim.boss.away)
    for _, t in ipairs({ 73.4, 82.9, 92.4 }) do At(t) check("she is seen at " .. t, not sim.boss.away) Raid(function(u) check(u.id .. " out of the knives at " .. t, Far(u, sim.boss) > 10, Far(u, sim.boss)) end) end
    At(160) check("seven spirits", Count("spirit") == 7) At(161.5) check("gone with the Avatar", Count("spirit") == 0 and Count("avatar") == 0)
  elseif id == 3488 then
    for _, t in ipairs({ 14, 22, 29, 45, 92, 126, 170, 215 }) do Holds(t, "t1") end
    -- every shared slash: he looks at the raid, all ten are in the cone
    for _, t in ipairs({ 22, 34.4 }) do At(t) Raid(function(u) local a = (math.deg((math.atan2 or math.atan)(u.y - sim.boss.y, u.x - sim.boss.x)) - sim.boss.face + 180) % 360 - 180 check(u.id .. " shares the slash at " .. t, math.abs(a) < 37 and Far(u, sim.boss) < 40, a) end) end
    for _, t in ipairs({ 14, 45, 127, 170 }) do At(t) Raid(function(u) Raid(function(v) if u ~= v then check(("%s and %s apart at %s"):format(u.id, v.id, t), Far(u, v) > 4.9, Far(u, v)) end end) end) end
    for t = 65, 217 do At(t) Raid(function(u) for i = 1, 2 do local f = by["infernal" .. i] if f and t > 65 and (i == 1 or t > 87) then check(u.id .. " away from the infernal at " .. t, Far(u, f) > 10, Far(u, f)) end end end) end
    At(92) check("twelve imps", Count("imp") == 12) At(116) check("no imps", Count("imp") == 0)
    for t = 131, 143 do At(t) check("led at " .. t, Far(by.felguard1, by.r3) > 7, Far(by.felguard1, by.r3)) end At(146) check("the melee reach the Felguard", Far(by.felguard1, by.m3) < 6) At(150) check("the Felguard is dead", Count("felguard") == 0)
    At(158) check("four felhunters", Count("hunter") == 4) At(200) check("eight felhunters", Count("hunter") == 8 and Count("imp") == 12)
    for t = 181, 217 do At(t) check("the second one is led at " .. t, Far(by.felguard2, by.r3) > 11, Far(by.felguard2, by.r3)) end
  else
    Holds(24, "t1") Holds(48, "t1") Holds(92, "t1") Holds(112, "t2") Holds(136, "t2")
    for _, t in ipairs({ 22, 45, 60, 92, 112, 136 }) do At(t) Raid(function(u) Raid(function(v) if u ~= v then check(("%s and %s apart at %s"):format(u.id, v.id, t), Far(u, v) > 4.9, Far(u, v)) end end) end) end
    for _, t in ipairs({ 73.8, 127.8 }) do At(t) Raid(function(u) check(u.id .. " out of the leap at " .. t, Far(u, sim.boss) > 20.5, Far(u, sim.boss)) end) end
    for t = 90, 138 do At(t) Raid(function(u) check(u.id .. " off the ice at " .. t, Far(u, { x = 12, y = 18 }) > 12) end) end
    At(60) local a = { x = sim.boss.x, y = sim.boss.y } At(95) check("far from the first ice", Far(sim.boss, a) > 30) local b = { x = sim.boss.x, y = sim.boss.y } At(136) check("and from the second", Far(sim.boss, b) > 30 and Far(sim.boss, a) > 30)
  end
  At(g.sim.len) check("its summary", sim.summary and #sim.summary >= 5)
  end
  sim:Seek(g.sim.len); check("the boss dies", sim.boss.dead or id == 3487 and sim.boss.away) -- Del'lynar leaves through a portal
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
for i = 1, 900 do tick(W.win, 0.2) end
check("plays to the end and stops", W.win.sim.t == W.win.sim.def.len and not W.playing)
W.win.play:GetScript("OnClick")(W.win.play); check("again from the start", W.playing and W.win.sim.t == 0)
check("the model of the tab is away under the fight", not v.model:IsShown())
v.Select(v.boss); check("and stays away for another boss", not v.model:IsShown())
W.win:Hide(); check("hidden: paused", not W.playing)
check("the model of the tab is back", v.model:IsShown())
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
W.Seek(18)
local tankAt
for id, a in pairs(W.win.actors) do if id == "t1" then tankAt = a.pos end end
check("the place is divided by the scale", tankAt and math.abs(tankAt[2] * W.win.actors.t1.scale - 45) < 0.01)
local shown = 0
for _, row in ipairs(W.win.legend.rows) do if row:IsShown() and not row.def.head then shown = shown + 1 check("legend: " .. tostring(row.name:GetText()), (row.name:GetText() or "") ~= "" and (row.info:GetText() or "") ~= "") end end
check("the legend names everything", shown == 10, shown)
W.Seek(50); check("adds come", #actors == men + 12 + #G.list[1084].sim.props, #actors)
check("the camera looks down", aim[3] < 0)
local tiles = 0
for _, q in ipairs(W.win.tiles) do if q:IsShown() then tiles = tiles + 1 end end
check("the floor is laid", tiles > 200, tiles)
local function count(t) local n = 0 for _, q in ipairs(t) do if q:IsShown() then n = n + 1 end end return n end
check("a badge over everyone", count(W.win.badges) == men - 1, count(W.win.badges))
check("a spot under everyone", count(W.win.spots) == men - 1 + 12, count(W.win.spots))
check("steps", count(W.win.steps) == #G.list[1084].sim.steps and W.win.stepName:GetText() == G.list[1084].sim.steps[6][2], W.win.stepName:GetText())
local eye = W.eye[2]
W.win.steps[7]:GetScript("OnClick")(W.win.steps[7]); check("a click goes to the step", W.win.sim.t == 58 and W.win.sim.step == 7)
for i = 1, 60 do W.win:GetScript("OnUpdate")(W.win, 0.05) end
check("the camera glides there", math.abs(W.eye[2] + 18) < 0.5 and W.eye[2] ~= eye, W.eye[2])
W.win.over:GetScript("OnMouseWheel")(W.win.over, 1); local held = W.eye[3]
W.win:GetScript("OnUpdate")(W.win, 0.1); check("the wheel frees the camera", W.free and W.eye[3] == held)
W.win.next:GetScript("OnClick")(W.win.next); check("next step", W.win.sim.step == 8 and not W.free)
W.win.back:GetScript("OnClick")(W.win.back); check("and back", W.win.sim.step == 7)
W.Seek(61.5); check("advice at its place", count(W.win.plates) >= 2, count(W.win.plates))
W.Seek(68)
local bars = 0
for _, b in ipairs(W.win.bars) do if b:IsShown() then bars = bars + 1 end end
check("one bar, over the guard", bars == 1 and W.win.sim.casting.guard1 ~= nil, bars)
W.Seek(123); check("lava is cast by nobody", next(W.win.sim.casting) == nil and #W.win.sim.zones >= 2)
check("no summary in the fight", not W.win.sumBox:IsShown())
W.Seek(150); check("the summary stays at the end", W.win.sumBox:IsShown() and (W.win.sum:GetText() or ""):find("5.", 1, true) ~= nil)
W.Seek(123); check("and goes away with a step back", not W.win.sumBox:IsShown())
W.win.mode:GetScript("OnClick")(W.win.mode); check("the other view", W.deep == false)
W.SetView(true)
-- every fight in the window
for id, g in Mine() do
  W.Open(id, "x")
  local kinds, rows = 0, 0
  for _, a in pairs(g.sim.adds) do
    if not a.same then kinds = kinds + 1 else local own = false for _, b in pairs(g.sim.adds) do own = own or not b.same and b.color == a.color end check("a row for its color", own) end
  end
  for _, row in ipairs(W.win.legend.rows) do if row:IsShown() and row.def.add then rows = rows + 1 end end
  check(("legend of %s names its helpers"):format(id), rows == kinds, rows .. " of " .. kinds)
  local function Row(name) for _, row in ipairs(W.win.legend.rows) do if row.name:GetText() == name then return row end end end
  check(("legend of %s: roots only where they are"):format(id), Row(ns.Tr["В корнях"]):IsShown() == (id == 3337))
  check(("legend of %s: where the shooters stand"):format(id), Row(ns.Tr["Дальний бой"]).info:GetText() == (g.sim.looks and g.sim.looks.ranged or ns.Tr["стоят в стороне, расходятся в воздухе"]))
  for t = 0, g.sim.len, 3 do W.Seek(t) W.win:GetScript("OnUpdate")(W.win, 0.05) end
  check(("fight %s plays in 3D"):format(id), W.deep and not W.win.broken, W.why)
end
-- the voice: a line once, silent on pause, a woman's voice of our language only
for id, g in Mine() do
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
