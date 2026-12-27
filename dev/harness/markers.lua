-- Ground markers: sane places, the panel's secure buttons, the legend by a message and with the fight.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
_G.PlaySoundFile = function() return true, 1 end
local M, G, W, v, Sim = ns.Markers, ns.BossGuides, ns.BossSimWindow, ns.BossesView, ns.BossSim
local group, lead, fight, locked, out, driver = false, true, false, false, {}, nil
_G.IsInGroup = function() return group end
_G.IsInRaid = function() return group end
_G.UnitIsGroupLeader = function(u) return u == "player" and lead or u == "raid2" end
_G.UnitIsGroupAssistant = function() return false end
_G.InCombatLockdown = function() return fight end
_G.RegisterStateDriver = function(f, k, s) driver = { f, k, s } end
_G.UnregisterStateDriver = function() driver = nil end
ns.Wire.Locked = function() return locked end
M.Send = function(m) out[#out + 1] = m end
-- attributes are kept, to see what a click would do
local create = CreateFrame
_G.CreateFrame = function(kind, name, parent, template)
  local f = create(kind, name, parent)
  local put = f.SetPoint -- where it was put last
  f.SetPoint = function(self, ...) assert(not (fight and self.guard), "moved in a fight") local t = { ... } self.x, self.y = t[#t - 1], t[#t] return put(self, ...) end
  if template == "SecureActionButtonTemplate" then f.secure, f.attr = true, {} f.SetAttribute = function(self, k, x) assert(not fight) self.attr[k] = x end end
  return f
end
for id in pairs(G.list) do check("markers for " .. id, M.list[id] ~= nil) end
for id, rows in pairs(M.list) do
  local g, used, all = G.list[id], {}, {}
  check("a fight for it " .. id, g ~= nil and #rows <= 5)
  for _, r in ipairs(rows) do
    check("words", r[1] ~= "" and r[2] ~= "" and #r >= 3 and #r <= 6 and select(2, r[1]:gsub("[^\128-\191]", "")) <= M.LONG, r[1])
    for k = 3, #r do local m = r[k]
      check(("marker %d once"):format(m[1]), not used[m[1]] and M.COLOR[m[1]] ~= nil) used[m[1]] = true
      check("in the room", m[2] ^ 2 + m[3] ^ 2 < g.sim.room ^ 2)
      for _, o in ipairs(all) do check(("%d: markers %d and %d apart"):format(id, m[1], o[1]), (m[2] - o[2]) ^ 2 + (m[3] - o[3]) ^ 2 > 49) end
      all[#all + 1] = m
    end
  end
end
-- Bandalar: the marked go more than ten yards from the raid, the tank and one another
local b = M.list[3337] local spots = { b[1][3], b[2][3], b[3][3], b[3][4], b[3][5] }
for i = 3, 5 do for k = 1, i - 1 do
  check("apart " .. i .. k, math.sqrt((spots[i][2] - spots[k][2]) ^ 2 + (spots[i][3] - spots[k][3]) ^ 2) > 15) end end
-- Stillwind: the gust throws 30 yards away from the bird, the ground must not end there; the raid is off his cone to the north
for k = 3, 5 do local m = M.list[3343][4][k] local far = math.sqrt(m[2] ^ 2 + m[3] ^ 2)
  check("thrown to the middle " .. k, math.abs(far - 30) < 10 and far < G.list[3343].sim.room - 10, far) end
check("nobody by his tank", M.list[3343][2][3][3] < 0 and M.list[3343][3][3][3] < 0)
-- the panel
fight = true; local ok, err = M.Open(3337); check("not in a fight", ok == false and err ~= nil and M.Frames() == nil); fight = false
local kept = M.list[1084] M.list[1084] = nil -- every fight has markers now: one without them
check("no markers, no panel", M.Open(1084) == false)
M.Open(3337); local p = M.Frames()
check("alone: told so", p:IsShown() and p.status:GetText() ~= "")
group = true; M.Open(3337); check("the leader may", p.status:GetText() == "")
local r = p.rows[3].buttons
check("three buttons for the marked", r[1]:IsShown() and r[3]:IsShown() and not p.rows[1].buttons[2]:IsShown() and not p.rows[4].text:IsShown())
check("a click sets, the right one clears", r[2].secure and r[2].attr.type == "worldmarker" and r[2].attr.marker == 4 and r[2].attr.action1 == "set" and r[2].attr.action2 == "clear")
check("all: no number", p.clear.attr.marker == nil and p.clear.attr.action1 == "clear")
check("the game hides it in a fight", driver and driver[1] == p and driver[3]:find("%[combat%] hide"))
r[1]:GetScript("PostClick")(r[1], "RightButton"); check("cleared: nothing sent", #out == 0)
r[1]:GetScript("PostClick")(r[1], "LeftButton"); r[2]:GetScript("PostClick")(r[2], "LeftButton")
local _, l = M.Frames()
check("the legend sent once", #out == 1 and out[1].id == 3337 and l:IsShown() and l.rows[3]:IsShown() and not l.rows[4]:IsShown(), #out)
locked = true; p.share:GetScript("OnClick")(p.share); check("the game holds messages: said so", #out == 1 and p.status:GetText() ~= ""); locked = false
lead = false; check("not a leader: no", M.Share(3337) == false and #out == 1); lead = true
p.arena:GetScript("OnClick")(p.arena); check("the arena with names, standing", W.marking and not W.playing and W.win:IsShown())
W.win.flag:GetScript("OnClick")(W.win.flag); check("and on", not W.marking and W.playing)
W.SetView(false); local n = 0 for _, f in ipairs(W.win.flags) do if f:IsShown() then n = n + 1 end end
check("five signs on the floor", n == 5, n); W.win:Hide()
for id, rows in pairs(M.list) do
  local want, got = 0, 0 for _, x in ipairs(rows) do want = want + #x - 2 end
  W.ShowMarkers(id, "x") for _, f in ipairs(W.win.flags) do if f:IsShown() then got = got + 1 end end
  check("all signs on the arena " .. id, got == want, got .. " of " .. want); W.win:Hide()
end
W.Open(1084, "x"); check("no signs in another fight", not W.win.flags[1]:IsShown() and not W.win.flag:IsShown()); W.win:Hide()
p.close:GetScript("OnClick")(p.close); check("closed", not p:IsShown() and driver == nil)
-- others: from a leader only, and only what is known
l:Hide()
ns.Notes.IsGroupLead = function(s) return s == "Лид" end
M.Receive({ t = "L", id = 3342 }, "Чужой"); check("not from anybody", not l:IsShown())
M.Receive({ t = "L", id = 5 }, "Лид"); M.Receive("x", "Лид"); M.Receive({ t = "L", id = {} }, "Лид"); check("not anything", not l:IsShown())
M.Receive({ t = "L", id = 3342 }, "Лид"); check("from the leader", l:IsShown() and l.id == 3342 and l.rows[5]:IsShown() and l.title:GetText():find("Миндерел") ~= nil, l.title:GetText())
FireEvent("ENCOUNTER_END", 3342, "", 0, 0, 0); check("a wipe: stays", l:IsShown())
FireEvent("ENCOUNTER_END", 3342, "", 0, 0, 1); check("dead: away", not l:IsShown())
-- words of one's own
group, out = false, {}; M.Open(3337); p.edit:GetScript("OnClick")(p.edit)
check("fields with the words of now", p.editing and p.rows[1].box:IsShown() and not p.rows[1].text:IsShown() and p.rows[1].box:GetText() == b[1][1])
p.rows[1].box:SetText("  Танк |cffff0000сюда  "); p.rows[2].box:SetText(""); p.edit:GetScript("OnClick")(p.edit)
local rec = ns.Sync.Get("mark", "3337")
check("the head of the guild: for all, clean", rec and rec.w[1] == "Танк cffff0000сюда" and rec.w[2] == nil and p.rows[1].text:GetText() == "Танк cffff0000сюда" and p.rows[2].text:GetText() == b[2][1])
check("the arena too, the other fight not", M.Short(3337, b[1]) == "Танк cffff0000сюда" and M.Short(3337, b[2]) == b[2][2] and M.Text(3342, M.list[3342][1]) == M.list[3342][1][1] and #out == 0)
local can, me = ns.Sync.collections.mark.canWrite, ns.PlayerName()
local function May(w, id, who) return can(who or me, { by = who or me, w = w }, nil, id or "3337") end
check("the head may", May({ [1] = "a" }))
check("a member may not", not May({}, nil, "Рядовой"))
check("nor rubbish", not May({ [1] = "a|b" }) and not May({ [1] = ("x"):rep(300) }) and not May({ [9] = "a" }) and not May({}, "5"))
local may = ns.Notes.CanEdit; ns.Notes.CanEdit = function() return false end
group = true; M.SetTexts(3337, { "Моё" }); check("no right: his own", GuildCrownDB.markerWords[3337][1] == "Моё" and M.Text(3337, b[1]) == "Моё" and ns.Sync.Get("mark", "3337").w[1] ~= "Моё")
M.Share(3337); check("the raid gets them", out[#out].w[1] == "Моё")
ns.Notes.CanEdit = may
M.Receive({ t = "L", id = 3337, w = { [1] = "От лида" } }, "Лид"); check("the leader's words", l.rows[1].text:GetText() == "От лида" and M.Text(3337, b[1]) == "От лида")
M.Receive({ t = "L", id = 3337, w = { [1] = "|Hx" } }, "Лид"); check("not rubbish", M.Text(3337, b[1]) == "Моё")
M.Receive({ t = "L", id = 3337, w = { [1] = "От лида" } }, "Лид"); group = false; FireEvent("GROUP_ROSTER_UPDATE"); check("until out of the group", M.Text(3337, b[1]) == "Моё" and not l:IsShown())
M.Open(3337); M.Edit(true); p.reset:GetScript("OnClick")(p.reset); M.SaveTexts()
check("as it was", GuildCrownDB.markerWords == nil and ns.Sync.Get("mark", "3337") == nil and M.Text(3337, b[1]) == b[1][1]); p:Hide()
group = true
-- by itself, when the fight begins
M.SetOn(false); FireEvent("ENCOUNTER_START", 3337); check("switched off", not l:IsShown())
M.SetOn(true); group = false; FireEvent("ENCOUNTER_START", 3337); check("alone: nothing", not l:IsShown())
group = true; FireEvent("ENCOUNTER_START", 3337); check("the fight: the legend", l:IsShown() and l.id == 3337)
l.close:GetScript("OnClick")(l.close); FireEvent("ENCOUNTER_START", 3337); check("once", not l:IsShown())
-- the tab
v.OpenBoss(3342); check("the button and the boss's own name", v.markers:IsShown() and v.name:GetText() == "Старейшина Миндерел", v.name:GetText())
v.OpenBoss(1084); check("not for others", not v.markers:IsShown())
M.list[1084] = kept; v.OpenBoss(1084); check("Onyxia has them too", v.markers:IsShown())
-- the signs of the legend as buttons
local kind = "raid"; _G.GetInstanceInfo = function() return "", kind, 9, "", 0, 0, false, 2981 end
local x, y; local function at(f) return f.x, f.y end
p:Hide(); l:Hide(); lead = true; FireEvent("GROUP_ROSTER_UPDATE"); local _, _, pad = M.Frames(); pad.guard = true for _, b in ipairs(pad.buttons) do b.guard = true end
check("no legend: a strip the game shows with a boss", pad.mode == "strip" and driver and driver[1] == pad and driver[3]:find("boss1") and not pad:IsShown() and pad.buttons[8]:IsShown())
fight = true; M.ShowLegend(3337); x, y = at(l); local px, py = at(pad)
check("it comes in a fight: under the strip, nothing secure is touched", l:IsShown() and pad.mode == "strip" and x == px and y == py - pad.tall)
fight = false; FireEvent("PLAYER_REGEN_ENABLED"); x, y = at(l)
check("after it: buttons over the signs", pad.mode == 3337 and pad:IsShown() and driver == nil and y == py)
local n = 0; for m, b in ipairs(pad.buttons) do if b:IsShown() then n = n + 1 end end; check("only those of this boss", n == 5 and pad.buttons[M.list[3337][1][3][1]]:IsShown(), n)
local b4 = pad.buttons[4]; check("a click moves, the right one clears", b4.attr.type == "worldmarker" and b4.attr.marker == 4 and b4.attr.action1 == "set" and b4.attr.action2 == "clear")
fight = true; M.ShowLegend(3337); x, y = at(l); check("the same one in a fight stays", y == py)
M.ShowLegend(3342); x, y = at(l); check("another one goes under the buttons", y == py - pad.tall)
l:GetScript("OnDragStart")(l); check("not dragged off its buttons", not l.moved)
l:Hide(); check("closed in a fight: no error", pad.mode == 3337); fight = false; FireEvent("PLAYER_REGEN_ENABLED"); check("the strip again", pad.mode == "strip" and not pad:IsShown())
M.ShowLegend(3342); l:GetScript("OnDragStart")(l); check("dragged: the buttons wait", pad.mode == nil and not pad:IsShown())
l:GetScript("OnDragStop")(l); check("and come back", pad.mode == 3342 and pad:IsShown())
UIParent:SetSize(1600, 900); GuildCrownDB.markersAt = { 1500, 40 }; M.ShowLegend(3342)
check("at the edge: both moved back alike", l.x == pad.x and l.y == pad.y and l.x == 1270 and l.y == 36 + 32 * #M.list[3342], l.x .. " " .. l.y); GuildCrownDB.markersAt = nil
lead = false; FireEvent("GROUP_ROSTER_UPDATE"); check("a plain raider: the legend only", l:IsShown() and pad.mode == nil and not pad:IsShown() and driver == nil)
print("ERRORS", ERRORS)
