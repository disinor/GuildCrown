-- GuildCrown: the window that plays a boss fight. The same run (BossSim) is shown in one of two
-- ways: "3D" - models of the game in a ModelScene, with the floor drawn under them - or from
-- above, with dots. When the client cannot show a scene, the view from above is used.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local G, Sim, Hall, Voice = ns.BossGuides, ns.BossSim, ns.BossHall, ns.BossVoice

local W = { speed = 1, LOW = 6, HIGH = 85 } -- how far the camera may be tilted, degrees
ns.BossSimWindow = W

local WHITE = "Interface\\Buttons\\WHITE8X8"
local DOT = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local ROLES = "Interface\\AddOns\\GuildCrown\\media\\roles.tga"
local BADGE = { tank = 0, healer = 1, melee = 2, ranged = 3 } -- places in the picture of badges
local VIEW_W, VIEW_H = 900, 500
local LEGEND_W = 212
local SOON, HIT = { 1, 0.55, 0.1 }, { 1, 0.2, 0.05 } -- a place that will be hit, and is hit now
local SAFE = { 0.35, 0.85, 0.55 }
local HURT = { 1, 0.5, 0.4 } -- words about damage
local HELD = { 0.3, 1, 0.45 } -- cannot move
local COLOR = {
    boss = { 1, 0.25, 0.15 }, tank = { 0.35, 0.6, 1 }, healer = { 0.3, 0.95, 0.4 }, melee = { 0.95, 0.65, 0.25 }, ranged = { 0.65, 0.47, 0.95 },
}
-- Helpers of the boss, in the order the fight names them.
local ADD_COLOR = { { 1, 0.45, 0.6 }, { 0.92, 0.92, 0.95 }, { 0.35, 0.9, 0.85 }, { 0.8, 0.85, 0.3 } }
local function ColorOf(u) return COLOR[u.role] or ADD_COLOR[u.kind and u.kind.color or 1] end
-- Models of the client (creature display IDs) that stand for the raid of either side and the adds.
local LOOK = {
    Horde = { tank = { 4694, 4259 }, healer = { 4260, 3826, 4627 }, melee = { 8699, 4259, 7378, 2106 }, ranged = { 11055, 4358, 4260, 1624 } },
    Alliance = { tank = { 1276, 10512 }, healer = { 10512, 12749, 13799 }, melee = { 2274, 4637, 1276, 4401 }, ranged = { 3588, 11281, 12749, 13799 } },
}
local SCALE = { tank = 2.3, healer = 2, melee = 2.1, ranged = 2 }
-- Whose place in the raid the player takes, by class.
local PLACE = { WARRIOR = "m1", ROGUE = "m1", PALADIN = "h1", PRIEST = "h1", SHAMAN = "h1", DRUID = "h1", MAGE = "r1", WARLOCK = "r1", HUNTER = "r1" }
-- Numbers of AnimationData: the usual ones of every creature.
local ANIM = { stand = 0, death = 1, walk = 4, run = 5, fly = 135, breath = 53, roar = 55, attack = 16, aim = 51, heal = 52, ride = 91 }

local win

---------------------------------------------------------------------------
-- From the floor to the picture
---------------------------------------------------------------------------

local function Flat(x, y)
    local k = VIEW_H / (win.sim.def.room * 2 + 8)
    return VIEW_W / 2 + x * k, VIEW_H / 2 + y * k
end

-- What the scene answered, kept in the saved variables: /reload writes it to disk.
local function Note(key, ...)
    if not GuildCrownDB then return end
    local log = GuildCrownDB.sceneLog
    if not log or log.ver ~= ns.VERSION then
        log = { ver = ns.VERSION }
        GuildCrownDB.sceneLog = log
    end
    local t = {}
    for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
    log[key] = table.concat(t, " ")
end

local FOV = math.rad(50)
local LOOK_Z = 5 -- the camera looks at a point this high above the floor

-- Our own count of the picture, from the camera we set; `focus` is measured by the scene.
local function Count(x, y, z)
    local c = win.cam
    local dx, dy, dz = x - c.x, y - c.y, z - c.z
    local depth = dx * c.f[1] + dy * c.f[2] + dz * c.f[3]
    if depth < 1 then return nil end
    local side = dx * c.r[1] + dy * c.r[2]
    local up = dx * c.u[1] + dy * c.u[2] + dz * c.u[3]
    return VIEW_W / 2 + side / depth * win.focus, VIEW_H / 2 + up / depth * win.focus
end

-- The scene answers nothing until it has been drawn once, so it is asked anew at each frame
-- until it does. Its answer is in pixels: a point aside of the middle gives the measure.
local function Measure()
    if win.measured then return end
    win.asked = (win.asked or 0) + 1
    local c = win.cam
    local mx, my = win.scene:Project3DPointTo2D(c.lx, c.ly, LOOK_Z)
    local sx, sy = win.scene:Project3DPointTo2D(c.lx + c.r[1] * 20, c.ly + c.r[2] * 20, LOOK_Z)
    if win.asked <= 3 or win.asked == 60 then Note("project" .. win.asked, mx, my, sx, sy, "scale", win.view:GetEffectiveScale()) end
    if type(mx) == "number" and type(sx) == "number" and mx > 0 and sx > mx then
        local unit = VIEW_W / 2 / mx
        win.focus = (sx - mx) * unit / 20 * c.dist
        win.measured = true
        Note("focus", win.focus, "asked", win.asked)
    end
end

local function Project(x, y, z)
    if W.deep then return Count(x, y, z or 0) end
    return Flat(x, y)
end

-- Where the camera is wanted: the step of the fight says it, until the player takes the mouse.
-- eye = { look x, look y, distance (1 - the whole room), tilt, turn }
local function WantedEye()
    local step = win.sim.def.steps and win.sim.def.steps[win.sim.step]
    if not step then return 0, -5, 1, 38, 0 end
    return step[3], step[4], step[5], step[6], step[7]
end

-- Moves the eye towards the wanted place; true while it still moves. part 1 - at once.
local function MoveEye(part)
    if W.free then return false end
    local want, eye, far = { WantedEye() }, W.eye, false
    if not eye then W.eye = want return true end
    for i = 1, 5 do
        local d = want[i] - eye[i]
        if math.abs(d) > (i == 3 and 0.002 or 0.05) then
            eye[i] = eye[i] + d * part
            far = true
        end
    end
    return far
end

local function AimCamera()
    if not W.eye then MoveEye(1) end
    local eye = W.eye
    local scene, dist = win.scene, win.sim.def.camera * eye[3]
    local LOOK_X, LOOK_Y = eye[1], eye[2]
    local yaw, pitch = math.rad(90 + eye[5]), math.rad(eye[4])
    local cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
    local f, r, u = { cy * cp, sy * cp, -sp }, { sy, -cy, 0 }, { cy * sp, sy * sp, cp }
    win.cam = { f = f, r = r, u = u, dist = dist, lx = LOOK_X, ly = LOOK_Y,
        x = LOOK_X - f[1] * dist, y = LOOK_Y - f[2] * dist, z = LOOK_Z - f[3] * dist }
    win.groundFor = nil -- the floor is laid anew
    scene:SetCameraFieldOfView(FOV)
    scene:SetCameraNearClip(1)
    scene:SetCameraFarClip(1000)
    scene:SetCameraPosition(win.cam.x, win.cam.y, win.cam.z)
    scene:SetCameraOrientationByYawPitchRoll(yaw, pitch, 0)
    local _, _, fz = scene:GetCameraForward()
    if type(fz) == "number" and fz > 0.05 then -- this client counts the tilt the other way
        scene:SetCameraOrientationByYawPitchRoll(yaw, -pitch, 0)
    end
end

-- True when the client can do all that the 3D view needs.
local function PrepareScene()
    if win.sceneOk ~= nil then return win.sceneOk end
    local step = "frame"
    local ok, err = pcall(function()
        local scene = CreateFrame("ModelScene", nil, win.view)
        win.scene = scene
        scene:SetAllPoints()
        scene:SetFrameLevel(win.view:GetFrameLevel() + 3)
        step = "light"
        local lit, why = pcall(function()
            scene:SetLightVisible(true)
            scene:SetLightAmbientColor(0.75, 0.72, 0.7)
            scene:SetLightDiffuseColor(1, 0.95, 0.85)
            scene:SetLightDirection(0.3, 0.6, -1)
        end)
        Note("light", lit, why)
        step = "camera"
        win.actors = {}
        win.focus = VIEW_H / 2 / math.tan(FOV / 2) -- until the scene is measured
        AimCamera()
        Note("camera forward", scene:GetCameraForward())
        Note("camera right", scene:GetCameraRight())
        Note("camera up", scene:GetCameraUp())
        Note("camera place", scene:GetCameraPosition())
    end)
    win.sceneOk = ok
    Note("prepare", ok, step, err)
    if not ok then W.why = step .. ": " .. tostring(err) end
    return ok
end

---------------------------------------------------------------------------
-- Drawing: zones are fans of four-cornered textures, taken from a pool each frame
---------------------------------------------------------------------------

local function Quad(i, layer)
    local q = win.quads[i]
    if not q then
        q = win.floor:CreateTexture(nil, "ARTWORK")
        q:SetTexture(WHITE)
        q:SetSize(1, 1)
        q:SetPoint("BOTTOMLEFT", 0, 0)
        win.quads[i] = q
    end
    q:SetDrawLayer("ARTWORK", layer)
    q:Show()
    return q
end

-- Corners in the order of the texture: upper left, lower left, upper right, lower right.
local function Corners(q, a, b, c, d)
    q:SetVertexOffset(1, a[1], a[2] - 1)
    q:SetVertexOffset(2, b[1], b[2])
    q:SetVertexOffset(3, c[1] - 1, c[2] - 1)
    q:SetVertexOffset(4, d[1] - 1, d[2])
end

local function Fill(shape, layer, r, g, b, a)
    local mid, pts = Sim.Outline(shape)
    local mx, my = Project(mid[1], mid[2], 0)
    if not mx then return end
    local p = {}
    for i, v in ipairs(pts) do
        local x, y = Project(v[1], v[2], 0)
        if not x then return end
        p[i] = { x, y }
    end
    for i = 1, #p - 1 do
        win.used = win.used + 1
        local q = Quad(win.used, layer)
        local half = { (p[i][1] + p[i + 1][1]) / 2, (p[i][2] + p[i + 1][2]) / 2 }
        Corners(q, p[i], { mx, my }, half, p[i + 1])
        q:SetVertexColor(r, g, b, a)
    end
end

-- The hall moves only with the camera, so it is laid anew only then.
local function Ground()
    local name = W.deep and win.sim.def.hall
    local key = name and name .. win.focus or "none"
    if win.groundFor == key then return end
    win.groundFor = key
    if name then
        win.faces = Hall.Draw(name, win.ground, win.tiles, Project)
        Note("hall", win.faces, "pieces")
    else
        for _, q in ipairs(win.tiles) do q:Hide() end
    end
end

-- A round spot under a figure: one round picture laid on the floor.
local function Spot(n, x, y, size, c)
    local ax, ay = Project(x - size, y + size, 0)
    local bx, by = Project(x - size, y - size, 0)
    local cx, cy = Project(x + size, y + size, 0)
    local dx, dy = Project(x + size, y - size, 0)
    if not (ax and bx and cx and dx) then return n end
    n = n + 1
    local q = win.spots[n]
    if not q then
        q = win.floor:CreateTexture(nil, "OVERLAY")
        q:SetTexture(DOT)
        q:SetSize(1, 1)
        q:SetPoint("BOTTOMLEFT", 0, 0)
        win.spots[n] = q
    end
    Corners(q, { ax, ay }, { bx, by }, { cx, cy }, { dx, dy })
    q:SetVertexColor(c[1], c[2], c[3], 0.6)
    q:Show()
    return n
end

local function Mark(i)
    local m = win.marks[i]
    if not m then
        m = win.over:CreateTexture(nil, "ARTWORK")
        m:SetTexture(DOT)
        win.marks[i] = m
    end
    m:Show()
    return m
end

-- The model of a creature by its number. The client tells it only for creatures it has seen, and
-- not at once, so it is asked through a hidden model and remembered. Until then - a stand-in.
local probes, known = {}, {}
local function DisplayOf(npc)
    if known[npc] then return known[npc] end
    local p = probes[npc]
    if p == false then return nil end
    if not p then
        local ok, frame = pcall(CreateFrame, "PlayerModel", nil, win)
        if not ok or not frame then probes[npc] = false return nil end
        p = { frame = frame, asked = 0 }
        frame:SetSize(1, 1)
        frame:SetPoint("BOTTOMLEFT")
        frame:SetAlpha(0)
        probes[npc] = p
    end
    p.asked = p.asked + 1
    if p.asked % 30 == 1 then pcall(p.frame.SetCreature, p.frame, npc) end
    local ok, id = pcall(function() return p.frame:GetDisplayInfo() end)
    if ok and type(id) == "number" and id > 0 then
        known[npc] = id
        Note("creature " .. npc, id, "asked", p.asked)
        p.frame:Hide()
        return id
    end
    if p.asked > 900 then probes[npc] = false p.frame:Hide() Note("creature " .. npc, "no answer") end
end

-- Makes a figure as tall as the fight wants it, once its model is loaded.
local function Fit(a)
    if a.fitted or not a.tall then return end
    a.tries = (a.tries or 0) + 1
    if a.tries > 200 then a.fitted = true return end
    if a.IsLoaded and not a:IsLoaded() then return end
    local ok, x1, y1, z1, x2, y2, z2 = pcall(a.GetActiveBoundingBox, a)
    if not ok or not x1 then return end
    if type(x1) == "table" then z1, z2 = x1.z, y1 and y1.z end
    if type(z1) ~= "number" or type(z2) ~= "number" or z2 - z1 < 0.1 then return end
    a.fitted = true
    a.scale = math.max(0.1, math.min(12, a.tall / (z2 - z1)))
    a:SetScale(a.scale)
    Note("fit " .. tostring(a.shown), z2 - z1, "scale", a.scale)
end

local function ActorFor(u)
    local key = u.shape and u.id .. u.shape or u.id -- another shape of the boss is another figure
    local a = win.actors[key]
    local about = u.shape and win.sim.def.boss.shapes[u.shape] or u.role == "boss" and win.sim.def.boss or u.kind
    if a then
        if a.npc and not a.real then -- the stand-in gives place to the true model
            local id = DisplayOf(a.npc)
            if id then
                a.real, a.fitted, a.tries, a.shown = true, nil, 0, id
                if id ~= a.first then a:SetModelByCreatureDisplayID(id) a.anim = nil end
            end
        end
        Fit(a)
        return a
    end
    a = win.scene:CreateActor()
    if not a then error("CreateActor") end
    local side = UnitFactionGroup and UnitFactionGroup("player") == "Alliance" and "Alliance" or "Horde"
    local look = LOOK[side][u.role]
    local first, second = u.id:match("(%d+)_?(%d*)")
    local n = (tonumber(first) or 1) + (tonumber(second) or 0)
    local took
    if u.id == win.me then -- the player's own figure, in the player's own clothes
        local ok, got = pcall(a.SetModelByUnit, a, "player")
        took = ok and got
        win.meShown = took and true or nil
        Note("model player", ok, got)
    end
    if not took then
        local display = about and ((about.npc and DisplayOf(about.npc)) or about.display) or look[(n - 1) % #look + 1]
        took = a:SetModelByCreatureDisplayID(display)
        Note("model " .. u.role .. " " .. tostring(display), took)
        a.first, a.shown = display, display
        a.npc = about and about.npc
        a.real = a.npc and known[a.npc] and true or nil
        a.tall = about and about.fit
    end
    a.late = n * 0.23
    a.scale = SCALE[u.role] or about and about.scale or 1
    a:SetScale(a.scale)
    win.actors[key] = a
    return a
end

-- Still things around the fight. One the client does not have is left out.
local function PlaceProps()
    win.props = win.props or {}
    for i, p in ipairs(win.sim.def.props or Hall.Props(Hall.list[win.sim.def.hall] or {})) do
        local a = win.props[i] or win.scene:CreateActor()
        win.props[i] = a
        local ok, took = pcall(a.SetModelByFileID, a, p[1])
        Note("prop " .. p[1], ok, took)
        a:SetScale(p[4])
        a:SetPosition(p[2] / p[4], p[3] / p[4], (p[5] or 0) / p[4])
        a:SetYaw(i * 1.3)
        a:Show()
    end
end

local function Animate(a, u)
    local want = ANIM.stand
    local cast = win.sim.casting[u.id]
    if u.role == "boss" then
        if u.dead then want = ANIM.death
        elseif u.ride then want = ANIM.ride
        elseif cast and cast.all then want = ANIM.roar
        elseif cast then want = ANIM.breath
        elseif u.air or u.z > 0.5 then want = ANIM.fly
        elseif u.moving then want = ANIM.walk end
    elseif u.kind and u.z > 0.5 then want = ANIM.fly
    elseif u.moving then want = ANIM.run
    elseif cast then want = ANIM.breath
    elseif u.lead and win.sim.t < 5 or win.sim.boss.dead then want = ANIM.stand
    elseif u.role == "ranged" then want = ANIM.aim
    elseif u.role == "healer" then want = ANIM.heal
    elseif not u.kind or not u.kind.calm then want = ANIM.attack end
    if a.anim ~= want then
        a.anim = want
        if u.lead then a:SetAnimation(want, 0, 1, a.late) else a:SetAnimation(want) end -- not all in step
    end
end

local function DrawActors(sim)
    for _, a in pairs(win.actors) do a.used = false end
    for _, u in ipairs(sim.units) do
        local a = ActorFor(u)
        a.used = true
        local k = a.scale -- the game multiplies the place by the scale of the figure
        a:SetPosition(u.x / k, u.y / k, u.z / k)
        a:SetYaw(math.rad(u.face))
        Animate(a, u)
        a:Show()
    end
    for _, a in pairs(win.actors) do if not a.used then a:Hide() end end
end

-- An arrow on the floor: from the boss to where the boss looks. A dark one below makes its edge.
local function Arrow(b)
    local a = math.rad(b.face)
    local dx, dy = math.cos(a), math.sin(a)
    local function At(along, side)
        local x, y = Project(b.x + dx * along - dy * side, b.y + dy * along + dx * side, 0)
        return x and { x, y }
    end
    local from = b.size - 1
    for n, k in ipairs({ 0.7, 0 }) do
        local neck, tip, half, wing = from + 9, from + 16, 1.1 + k, 3.4 + k * 1.6
        local p = { At(from - k, half), At(from - k, -half), At(neck, half), At(neck, -half) }
        local h = { At(neck - k, wing), At(neck - k, -wing), At(tip + k * 1.6, 0) }
        if #p == 4 and #h == 3 then
            local shaft, head = Quad(win.used + 1, 2 + n), Quad(win.used + 2, 2 + n)
            win.used = win.used + 2
            Corners(shaft, p[1], p[2], p[3], p[4])
            Corners(head, h[1], h[2], h[3], h[3])
            for _, q in ipairs({ shaft, head }) do
                if n == 1 then q:SetVertexColor(0.08, 0.03, 0.02, 1) else q:SetVertexColor(1, 0.3, 0.18, 1) end
            end
        end
    end
end

local function Draw()
    local sim = win.sim
    win.used = 0
    local spots = 0
    local room = sim.def.room
    Ground()
    if not (W.deep and sim.def.hall) then
        Fill({ "circle", 0, 0, room + 2 }, -7, 0.30, 0.22, 0.15, 1)
        Fill({ "circle", 0, 0, room }, -6, 0.13, 0.11, 0.10, 1)
    end
    for _, z in ipairs(sim.zones) do
        if z.heal then Fill(z.shape, 0, SAFE[1], SAFE[2], SAFE[3], 0.4)
        elseif z.faint then Fill(z.shape, 0, HIT[1], HIT[2], HIT[3], 0.22)
        elseif z.pool then Fill(z.shape, 0, HIT[1], HIT[2], HIT[3], 0.35)
        elseif z.lit then Fill(z.shape, 2, HIT[1], HIT[2], HIT[3], 0.5)
        else Fill(z.shape, 1, SOON[1], SOON[2], SOON[3], 0.3 + 0.3 * z.p) end
    end
    for _, dash in ipairs(sim.rings) do
        local c = dash.held and HELD or C.gold
        Fill(dash, 2, c[1], c[2], c[3], 0.9)
    end
    if not sim.boss.dead and not sim.boss.away and not sim.boss.calm then Arrow(sim.boss) end
    if W.deep then
        for _, u in ipairs(sim.units) do
            if u.role ~= "boss" then spots = Spot(spots, u.x, u.y, u.kind and u.kind.spot or 1.5, ColorOf(u)) end
        end
        local ok, err = pcall(DrawActors, sim)
        if not ok then
            W.why = "actors: " .. tostring(err)
            Note("actors", err)
            win.sceneOk, win.broken = false, true
        end
    end
    for i = win.used + 1, #win.quads do win.quads[i]:Hide() end
    for i = spots + 1, #win.spots do win.spots[i]:Hide() end
    local n = 0
    if not W.deep then
        for _, u in ipairs(sim.units) do if not BADGE[u.role] then
            n = n + 1
            local m, c = Mark(n), ColorOf(u)
            local x, y = Project(u.x, u.y, 0)
            local size = u.role == "boss" and 44 or u.kind and (u.kind.dot or 12) or 14
            m:SetSize(size, size)
            m:ClearAllPoints()
            m:SetPoint("CENTER", win.view, "BOTTOMLEFT", x, y)
            m:SetVertexColor(c[1], c[2], c[3], u.dead and 0.3 or u.z > 0.5 and 0.55 or 1)
        end end
    end
    for i = n + 1, #win.marks do win.marks[i]:Hide() end
end

-- The badge of the role over every head.
local function DrawBadges(sim)
    local n = 0
    for _, u in ipairs(sim.units) do
        local place = BADGE[u.role]
        local x, y
        if place then x, y = Project(u.x, u.y, 5.6) end
        if x then
            n = n + 1
            local b = win.badges[n]
            if not b then
                b = win.over:CreateTexture(nil, "ARTWORK")
                b:SetTexture(ROLES)
                win.badges[n] = b
            end
            local size = 16
            if W.deep then -- the nearer the bigger
                local x2 = Project(u.x + win.cam.r[1], u.y + win.cam.r[2], 5.6)
                size = math.max(11, math.min(26, ((x2 or x) - x) * 2.1))
            end
            b:SetTexCoord(place / 4, (place + 1) / 4, 0, 1)
            b:SetSize(size, size)
            b:ClearAllPoints()
            b:SetPoint("CENTER", win.view, "BOTTOMLEFT", x, y)
            b:Show()
        end
    end
    for i = n + 1, #win.badges do win.badges[i]:Hide() end
end

-- Ground markers of this boss (raid/Markers.lua): the sign on its place, the word under it while
-- the places are being looked at.
local function DrawMarkers(sim, Say)
    local n = 0
    for _, row in ipairs(ns.Markers.list[win.id] or {}) do
        for k = 3, #row do
            local m = row[k]
            local x, y = Project(m[2], m[3], 0)
            if x and not sim.summary then
                n = n + 1
                local f = win.flags[n]
                if not f then
                    f = win.over:CreateTexture(nil, "BORDER")
                    win.flags[n] = f
                end
                f:SetTexture(ns.Markers.Icon(m[1]))
                f:SetSize(24, 24)
                f:ClearAllPoints()
                f:SetPoint("CENTER", win.view, "BOTTOMLEFT", x, y)
                f:Show()
                if W.marking then Say(ns.Markers.Short(win.id, row), ns.Markers.COLOR[m[1]], m[2], m[3]) end
            end
        end
    end
    for i = n + 1, #win.flags do win.flags[i]:Hide() end
end

-- Small dark plates: names of the enemies and short advices, each at its place.
local function Plate(i)
    local p = win.plates[i]
    if p then return p end
    p = CreateFrame("Frame", nil, win.over)
    p:SetHeight(21)
    UI.Solid(p, "BACKGROUND", 0.05, 0.04, 0.03, 0.82):SetAllPoints()
    p.dot = p:CreateTexture(nil, "ARTWORK")
    p.dot:SetTexture(DOT)
    p.dot:SetSize(8, 8)
    p.dot:SetPoint("LEFT", 7, 0)
    p.text = Text(p, 12, C.text)
    p.text:SetPoint("LEFT", 20, 0)
    win.plates[i] = p
    return p
end

local function DrawPlates(sim)
    local n, stack = 0, {}
    local function Add(text, c, u, x, y, z, lift)
        local px, py = Project(x, y, z)
        if not px then return end
        py = py + (lift or 0)
        n = n + 1
        local p = Plate(n)
        p.text:SetText(text)
        p.dot:SetVertexColor(c[1], c[2], c[3])
        local t = c == HIT and HURT or C.text
        p.text:SetTextColor(t[1], t[2], t[3])
        local w = (p.text:GetStringWidth() or 60) + 28
        p:SetWidth(w)
        if u then
            if not W.deep then py = py + (u.role == "boss" and 38 or 20) end
            py = py + (stack[u.id] or 0)
            stack[u.id] = (stack[u.id] or 0) + 24
        end
        p:ClearAllPoints()
        p:SetPoint("CENTER", win.view, "BOTTOMLEFT", math.max(w / 2 + 4, math.min(VIEW_W - w / 2 - 4, px)), math.max(16, math.min(VIEW_H - 16, py)))
        p:Show()
    end
    local function Over(u) return u.x, u.y, u.z + (u.role == "boss" and sim.def.boss.tall or u.kind and u.kind.tall or 7) end
    local boss, me = sim.boss, win.meShown and sim.byId[win.me]
    -- the bar of a cast stands where the name was
    if not boss.dead and not boss.away then
        if sim.casting.boss then stack.boss = 24 else Add(boss.name or sim.def.boss.name or win.name or "", COLOR.boss, boss, Over(boss)) end
    end
    for _, u in ipairs(sim.units) do if sim.casting[u.id] and u ~= boss then stack[u.id] = 24 end end
    for _, u in ipairs(sim.units) do
        if u.kind and u.kind.plate and u.id ~= boss.ride and not sim.casting[u.id] then Add(u.kind.plate, ColorOf(u), u, Over(u)) end
    end
    if me and W.deep then Add(Tr["Вы"], { 1, 1, 1 }, me, me.x, me.y, 8) end
    for _, note in ipairs(sim.notes) do
        local u = note.on and sim.byId[note.on]
        local c = note.hit and HIT or C.gold
        if u then Add(note.text, c, u, Over(u)) elseif note.x then Add(note.text, c, nil, note.x, note.y, 1) end
    end
    DrawMarkers(sim, function(text, c, x, y) Add(text, c, nil, x, y, 0, -24) end)
    for i = n + 1, #win.plates do win.plates[i]:Hide() end
end

-- The number and the name of the step in the corner, the strip of steps under the picture.
local function DrawSteps(sim)
    local steps = sim.def.steps or {}
    local step = steps[sim.step]
    win.number:SetText(step and sim.step or "")
    win.stepOf:SetText(step and (Tr["шаг из %d"]):format(#steps) or "")
    win.stepName:SetText(step and step[2] or "")
    for i, b in ipairs(win.steps) do
        local s = steps[i]
        if s then
            local till = steps[i + 1] and steps[i + 1][1] or sim.def.len
            local p = math.max(0, math.min(1, (sim.t - s[1]) / (till - s[1])))
            b.fill:SetWidth(math.max(0.1, (b:GetWidth() or 90) * p))
            b.fill:SetShown(p > 0)
            b.fill:SetAlpha(i == sim.step and 0.75 or 0.35)
            local c = i == sim.step and C.text or C.dim
            b.name:SetTextColor(c[1], c[2], c[3])
        end
    end
end

-- A bar over the head of everyone who casts.
local BAR_W, BAR_H = 176, 20
local function Bar(i)
    local b = win.bars[i]
    if b then return b end
    b = CreateFrame("Frame", nil, win.over)
    b:SetSize(BAR_W, BAR_H)
    UI.Solid(b, "BACKGROUND", 0, 0, 0, 0.8):SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(BAR_H, BAR_H)
    b.icon:SetPoint("LEFT")
    b.fill = UI.Solid(b, "BORDER", 0.85, 0.4, 0.1, 0.9)
    b.fill:SetPoint("LEFT", BAR_H + 1, 0)
    b.fill:SetHeight(BAR_H - 4)
    b.name = Text(b, 12, C.text)
    b.name:SetPoint("LEFT", BAR_H + 6, 0)
    b.name:SetPoint("RIGHT", -4, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    win.bars[i] = b
    return b
end

local function DrawBars(sim)
    local n = 0
    for id, c in pairs(sim.casting) do
        local u = sim.byId[id]
        local x, y
        if u then
            local tall = u.role == "boss" and sim.def.boss.tall or u.kind and u.kind.tall or 6
            x, y = Project(u.x, u.y, u.z + tall)
        end
        if x then
            n = n + 1
            local b = Bar(n)
            local name, icon = G.Spell(c.spell)
            b.name:SetText(name)
            b.icon:SetTexture(icon)
            b.fill:SetWidth(math.max(1, (BAR_W - BAR_H - 2) * math.min(1, (sim.t - c.from) / (c.to - c.from))))
            if not W.deep then y = y + (u.role == "boss" and 38 or 20) end
            b:SetFrameLevel(win.over:GetFrameLevel() + 3)
            -- never out of the picture
            x = math.max(BAR_W / 2 + 4, math.min(VIEW_W - BAR_W / 2 - 4, x))
            y = math.max(BAR_H / 2 + 4, math.min(VIEW_H - BAR_H / 2 - 4, y))
            b:ClearAllPoints()
            b:SetPoint("CENTER", win.view, "BOTTOMLEFT", x, y)
            b:Show()
        end
    end
    for i = n + 1, #win.bars do win.bars[i]:Hide() end
end

local function Clock(t) return ("%d:%02d"):format(math.floor(t / 60), math.floor(t % 60)) end

-- What to remember, in the middle of the picture when the boss is dead.
local function DrawSummary(sim)
    local list = sim.summary
    win.sumBox:SetShown(list ~= nil)
    if not list then return end
    win.sum:SetText(table.concat(list, "\n"))
    win.sumBox:SetHeight((win.sum:GetStringHeight() or 100) + 62)
end

local function Update()
    local sim = win.sim
    sim.boss.size = sim.def.boss.size
    Draw()
    DrawBadges(sim)
    DrawPlates(sim)
    DrawSteps(sim)
    DrawSummary(sim)
    win.say:SetText(sim.text)
    win.sayBox:SetHeight(math.max(34, (win.say:GetStringHeight() or 16) + 18))
    win.sayBox:SetShown(sim.text ~= "")
    local p = win.guide.phases[sim.phase]
    win.phase:SetText(("%s  |c%s%s|r"):format(p.name, UI.Hex(C.dim), p.hp))
    win.clock:SetText(Clock(sim.t) .. " / " .. Clock(sim.def.len))
    DrawBars(sim)
    if W.playing and sim.line ~= win.spoken then
        win.spoken = sim.line
        Voice.Say(win.id, sim.line, sim.text, W.speed)
    end
end
W.Update = Update

local function VoiceText()
    local on = Voice.On()
    win.voice.text:SetText(on and Tr["Голос: вкл"] or Tr["Голос: выкл"])
    if on and win.sceneOk and not Voice.Ready(win.id) then
        win.hint:SetText(Tr["Голоса нет: в системе не найден женский голос."])
    end
end

local function Play(on)
    W.playing = on
    if on then W.marking = nil end
    if not on then Voice.Stop() end
    win.play.text:SetText(on and Tr["Пауза"] or Tr["Пуск"])
end

-- A jump puts the camera on its place at once.
function W.Seek(t)
    win.sim:Seek(t)
    if W.deep and MoveEye(1) then AimCamera() end
    Update()
end

-- To the beginning of a step; the camera is the guide's again.
function W.Step(i)
    local steps = win.sim.def.steps
    if not (steps and steps[i]) then return end
    W.free = nil
    win.spoken = nil -- a chosen step is read from its first line
    win.sim:Seek(steps[i][1])
    Update()
end

function W.SetView(deep)
    if deep and not PrepareScene() then
        deep = false
        win.hint:SetText(Tr["3D не открылось, показан вид сверху: "] .. tostring(W.why or "?"):sub(-70))
    else
        win.hint:SetText(deep and Tr["Мышь крутит камеру: вбок, вверх и вниз. Колесо приближает."] or "")
    end
    W.deep = deep
    if win.scene then win.scene:SetShown(deep) end
    win.mode.text:SetText(deep and Tr["Вид сверху"] or Tr["Вид 3D"])
    if deep then
        W.free = nil
        MoveEye(1)
        AimCamera()
    end
    Update()
end

-- What the colours mean, right of the picture. The adds have their own names in every fight.
local function BuildLegend()
    local p = CreateFrame("Frame", nil, win)
    p:SetPoint("TOPLEFT", win.view, "TOPRIGHT", 10, 0)
    p:SetSize(LEGEND_W, VIEW_H)
    UI.Solid(p, "BACKGROUND", 0, 0, 0, 0.35):SetAllPoints()
    UI.Border(p, C.bronze[1], C.bronze[2], C.bronze[3], 0.5, 0)
    win.legend = { rows = {} }
    local rows = {
        { head = Tr["Рейд"] },
        { COLOR.tank, DOT, Tr["Танки"], Tr["держат босса и его помощников"] },
        { COLOR.healer, DOT, Tr["Лекари"], Tr["лечат рейд"] },
        { COLOR.melee, DOT, Tr["Ближний бой"], Tr["бьют сбоку, не у морды и не у хвоста"], look = "melee" },
        { COLOR.ranged, DOT, Tr["Дальний бой"], Tr["стоят в стороне, расходятся в воздухе"], look = "ranged" },
        { head = Tr["Враги"] },
        { COLOR.boss, DOT, Tr["Босс"], Tr["стрелка на полу показывает, куда он смотрит"] },
        { ADD_COLOR[1], DOT, add = 1 },
        { ADD_COLOR[2], DOT, add = 2 },
        { ADD_COLOR[3], DOT, add = 3 },
        { ADD_COLOR[4], DOT, add = 4 },
        { head = Tr["Пол"] },
        { SOON, WHITE, Tr["Скоро ударит"], Tr["уйдите отсюда, пока полоска заклинания не заполнилась"] },
        { HIT, WHITE, Tr["Удар"], Tr["кто стоит здесь, получает урон или страх"] },
        { SAFE, WHITE, Tr["Безопасно"], Tr["рейд стоит здесь: не спереди и не сзади"], safe = true },
        { HELD, WHITE, Tr["В корнях"], Tr["зелёное кольцо у ног: игрок не может двигаться"], held = true },
    }
    for i, d in ipairs(rows) do
        local row = CreateFrame("Frame", nil, p)
        row:SetWidth(LEGEND_W - 20)
        row.name = Text(row, 13, d.head and C.gold or C.text)
        if d.head then
            row.name:SetPoint("TOPLEFT", 0, -4)
            row.name:SetText(d.head)
        else
            local dot = row:CreateTexture(nil, "ARTWORK")
            dot:SetTexture(d[2])
            dot:SetSize(14, 14)
            dot:SetPoint("TOPLEFT", 0, -1)
            dot:SetVertexColor(UI.Unpack(d[1]))
            for role, place in pairs(BADGE) do
                if d[1] == COLOR[role] then
                    dot:SetTexture(ROLES)
                    dot:SetTexCoord(place / 4, (place + 1) / 4, 0, 1)
                    dot:SetVertexColor(1, 1, 1)
                    dot:SetSize(17, 17)
                end
            end
            row.name:SetPoint("TOPLEFT", 22, 0)
            row.name:SetText(d[3] or "")
            row.info = Text(row, 11, C.dim)
            row.info:SetPoint("TOPLEFT", 22, -16)
            row.info:SetWidth(LEGEND_W - 42)
            row.info:SetJustifyH("LEFT")
            row.info:SetWordWrap(true)
            row.info:SetText(d[4] or "")
        end
        row.def = d
        win.legend.rows[i] = row
    end
end

local function FillLegend()
    local adds, y = {}, -8
    -- same: a kind without a row of its own, it goes with another of its color
    for _, k in pairs(win.guide.sim.adds or {}) do if not k.same then adds[k.color or 1] = k end end
    for _, row in ipairs(win.legend.rows) do
        local d = row.def
        local add = d.add and adds[d.add]
        row:SetShown((not d.add or add ~= nil) and (not d.safe or win.guide.sim.safe == true) and (not d.held or win.guide.sim.held == true))
        if d.look then row.info:SetText((win.guide.sim.looks or {})[d.look] or d[4]) end
        if add then
            row.name:SetText(add[1])
            row.info:SetText(add[2])
        end
        if row:IsShown() then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", win.view, "TOPRIGHT", 20, y)
            local h = d.head and 24 or 22 + math.max(12, row.info:GetStringHeight() or 12)
            row:SetHeight(h)
            y = y - h
        end
    end
end

local function FillSteps()
    local steps = win.sim.def.steps or {}
    local names, x = 0, 12
    for i, s in ipairs(steps) do
        local b = win.steps[i]
        if not b then
            b = CreateFrame("Button", nil, win)
            b:SetHeight(28)
            UI.Solid(b, "BACKGROUND", 0, 0, 0, 0.55):SetAllPoints()
            b.fill = UI.Solid(b, "BORDER", 0.62, 0.36, 0.12, 1)
            b.fill:SetPoint("TOPLEFT")
            b.fill:SetPoint("BOTTOMLEFT")
            b.name = Text(b, 12, C.dim)
            b.name:SetPoint("LEFT", 6, 0)
            b.name:SetPoint("RIGHT", -3, 0)
            b.name:SetJustifyH("LEFT")
            b.name:SetWordWrap(false)
            b:SetScript("OnClick", function() W.Step(i) end)
            win.steps[i] = b
        end
        b.name:SetText(i .. "  " .. s[2])
        b.need = (b.name.GetUnboundedStringWidth and b.name:GetUnboundedStringWidth() or b.name:GetStringWidth() or 60) + 12
        names = names + b.need
        b:Show()
    end
    -- the room left over is shared out evenly, so long names fit
    local spare = (VIEW_W - (#steps - 1) * 2 - names) / math.max(1, #steps)
    for i = 1, #steps do
        local b = win.steps[i]
        b:SetWidth(b.need + spare)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, -(VIEW_H + 46))
        x = x + b.need + spare + 2
    end
    for i = #steps + 1, #win.steps do win.steps[i]:Hide() end
end

local function Build()
    win = CreateFrame("Frame", "GuildCrownBossSimFrame", UIParent)
    W.win = win
    win:SetSize(VIEW_W + LEGEND_W + 36, VIEW_H + 126)
    win:SetPoint("CENTER")
    win:SetFrameStrata("FULLSCREEN")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    UI.Solid(win, "BACKGROUND", 0.07, 0.055, 0.04, 0.98):SetAllPoints()
    UI.Border(win, C.gold[1], C.gold[2], C.gold[3], 0.8, 0)
    win.title = Text(win, 16, C.gold)
    win.title:SetPoint("TOPLEFT", 14, -12)
    win.phase = Text(win, 13, C.text)
    win.phase:SetPoint("TOPRIGHT", -46, -14)
    local close = UI.Button(win, 26, 26, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() win:Hide() end)

    local view = CreateFrame("Frame", nil, win)
    win.view = view
    view:SetSize(VIEW_W, VIEW_H)
    view:SetPoint("TOPLEFT", 12, -40)
    view:SetClipsChildren(true)
    win.sky = UI.Solid(view, "BACKGROUND", 0.03, 0.025, 0.02, 1)
    win.sky:SetAllPoints()
    win.ground = CreateFrame("Frame", nil, view)
    win.ground:SetAllPoints()
    win.ground:SetFrameLevel(view:GetFrameLevel() + 1) -- above the black back of the view
    win.floor = CreateFrame("Frame", nil, view)
    win.floor:SetAllPoints()
    win.floor:SetFrameLevel(view:GetFrameLevel() + 2)
    win.over = CreateFrame("Frame", nil, view)
    win.over:SetAllPoints()
    win.over:SetFrameLevel(view:GetFrameLevel() + 7)
    win.quads, win.marks, win.tiles, win.bars, win.used = {}, {}, {}, {}, 0
    win.spots, win.badges, win.plates, win.steps, win.flags = {}, {}, {}, {}, {}
    -- the 3D view is turned with the mouse
    win.over:EnableMouse(true)
    win.over:EnableMouseWheel(true)
    win.over:SetScript("OnMouseDown", function() win.grab, win.grabY = GetCursorPosition() end)
    win.over:SetScript("OnMouseUp", function() win.grab = nil end)
    win.over:SetScript("OnMouseWheel", function(_, d)
        if not W.deep then return end
        W.free = true -- until the next chosen step
        W.eye[3] = math.max(0.35, math.min(1.4, W.eye[3] - d * 0.08))
        AimCamera()
        Update()
    end)

    -- on the picture: the step in the corner, what happens now at the bottom
    local top = CreateFrame("Frame", nil, win.over)
    top:SetAllPoints()
    top:SetFrameLevel(win.over:GetFrameLevel() + 5)
    win.number = Text(top, 40, C.gold)
    win.number:SetPoint("TOPLEFT", 14, -8)
    win.stepOf = Text(top, 11, C.dim)
    win.stepOf:SetPoint("TOPLEFT", win.number, "TOPRIGHT", 10, -4)
    win.stepName = Text(top, 20, C.text)
    win.stepName:SetPoint("TOPLEFT", win.stepOf, "BOTTOMLEFT", 0, -2)
    win.sayBox = CreateFrame("Frame", nil, top)
    win.sayBox:SetPoint("BOTTOMLEFT", 12, 12)
    win.sayBox:SetSize(430, 34)
    UI.Solid(win.sayBox, "BACKGROUND", 0.05, 0.04, 0.03, 0.88):SetAllPoints()
    local edge = UI.Solid(win.sayBox, "ARTWORK", C.gold[1], C.gold[2], C.gold[3], 1)
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(3)
    win.say = Text(win.sayBox, 15, C.text)
    win.say:SetPoint("LEFT", 14, 0)
    win.say:SetWidth(404)
    win.say:SetJustifyH("LEFT")
    win.say:SetWordWrap(true)

    win.sumBox = CreateFrame("Frame", nil, top)
    win.sumBox:SetPoint("CENTER", 0, 20)
    win.sumBox:SetWidth(560)
    UI.Solid(win.sumBox, "BACKGROUND", 0.05, 0.04, 0.03, 0.92):SetAllPoints()
    UI.Border(win.sumBox, C.gold[1], C.gold[2], C.gold[3], 0.8, 0)
    local head = Text(win.sumBox, 18, C.gold)
    head:SetPoint("TOPLEFT", 20, -16)
    head:SetText(Tr["Главное"])
    win.sum = Text(win.sumBox, 14, C.text)
    win.sum:SetPoint("TOPLEFT", 20, -44)
    win.sum:SetWidth(520)
    win.sum:SetJustifyH("LEFT")
    win.sum:SetWordWrap(true)
    win.sum:SetSpacing(6)
    win.sumBox:Hide()

    win.play = UI.Button(win, 90, 26, Tr["Пауза"], "gold")
    win.play:SetPoint("BOTTOMLEFT", 12, 12)
    win.play:SetScript("OnClick", function()
        if not W.playing and win.sim.t >= win.sim.def.len then win.spoken = nil W.Seek(0) end
        Play(not W.playing)
    end)
    win.back = UI.Button(win, 34, 26, "<", "dark")
    win.back:SetPoint("LEFT", win.play, "RIGHT", 6, 0)
    win.back:SetScript("OnClick", function() -- to the start of this step, and from the start - to the one before
        local i = win.sim.step
        local s = win.sim.def.steps and win.sim.def.steps[i]
        W.Step(s and win.sim.t - s[1] < 2 and math.max(1, i - 1) or i)
    end)
    win.next = UI.Button(win, 34, 26, ">", "dark")
    win.next:SetPoint("LEFT", win.back, "RIGHT", 4, 0)
    win.next:SetScript("OnClick", function() W.Step(win.sim.step + 1) end)
    win.fast = UI.Button(win, 60, 26, "x1", "dark")
    win.fast:SetPoint("LEFT", win.next, "RIGHT", 6, 0)
    win.fast:SetScript("OnClick", function()
        W.speed = W.speed == 1 and 2 or W.speed == 2 and 0.5 or 1
        win.fast.text:SetText("x" .. W.speed)
    end)
    win.mode = UI.Button(win, 110, 26, Tr["Вид сверху"], "dark")
    win.mode:SetPoint("LEFT", win.fast, "RIGHT", 6, 0)
    win.mode:SetScript("OnClick", function() W.SetView(not W.deep) end)
    win.voice = UI.Button(win, 110, 26, Tr["Голос: вкл"], "dark")
    win.voice:SetPoint("LEFT", win.mode, "RIGHT", 6, 0)
    win.voice:SetScript("OnClick", function()
        GuildCrownDB.bossVoiceOff = Voice.On() or nil
        ns.BossAlerts.Auras()
        if Voice.On() then win.spoken = nil else Voice.Stop() end
        VoiceText()
        Update()
    end)
    Voice.OnFail = function() win.hint:SetText(Tr["Голос не ответил: игра не смогла прочитать текст."]) end
    win.clock = Text(win, 12, C.dim)
    win.clock:SetPoint("BOTTOMRIGHT", -14, 18)
    win.hint = Text(win, 12, C.dim)
    win.flag = UI.Button(win, 90, 26, Tr["Метки"], "dark")
    win.flag:SetPoint("LEFT", win.voice, "RIGHT", 6, 0)
    win.flag:SetScript("OnClick", function()
        W.marking = not W.marking
        Play(not W.marking)
        Update()
    end)
    UI.Tooltip(win.flag, Tr["Метки на полу"], Tr["Остановить бой и подписать, где какая метка."])

    BuildLegend()
    win:SetScript("OnUpdate", function(_, dt)
        if win.broken then
            win.broken = nil
            W.SetView(true) -- goes to the view from above and says why
        end
        if W.deep and not win.measured and (win.asked or 0) < 300 then
            local ok, err = pcall(Measure)
            if not ok then win.asked = 300 Note("measure", err) end
            if win.asked == 60 then
                local b = win.actors.boss
                Note("boss loaded", b and b.IsLoaded and b:IsLoaded())
                if b and b.GetActiveBoundingBox then
                    local x1, y1, z1, x2, y2, z2 = b:GetActiveBoundingBox()
                    if type(x1) == "table" then x1, y1, z1, x2, y2, z2 = x1.x, x1.y, x1.z, y1.x, y1.y, y1.z end
                    Note("boss box", x1, y1, z1, x2, y2, z2)
                end
            end
            if win.measured then Update() end
        end
        if win.grab and W.deep then
            local x, y = GetCursorPosition()
            if x ~= win.grab or y ~= win.grabY then
                W.free = true
                W.eye[5] = W.eye[5] - (x - win.grab) * 0.3
                -- down with the mouse - a look from above; never under the floor
                W.eye[4] = math.max(W.LOW, math.min(W.HIGH, W.eye[4] - (y - win.grabY) * 0.25))
                win.grab, win.grabY = x, y
                AimCamera()
            end
        end
        local moved = W.deep and MoveEye(math.min(1, dt * 2.5)) -- glides to the place of the step
        if moved then AimCamera() end
        if W.playing then
            win.sim:Seek(win.sim.t + math.min(dt, 0.2) * W.speed)
            if win.sim.t >= win.sim.def.len then Play(false) end
            Update()
        elseif moved or win.grab and W.deep then
            Update()
        end
    end)
    tinsert(UISpecialFrames, "GuildCrownBossSimFrame")
    win:Hide()
    win:SetScript("OnShow", function() ns.Fire("BOSS_SIM") end) -- the tab puts its model away
    win:SetScript("OnHide", function() win.grab = nil Play(false) ns.Fire("BOSS_SIM") end)
end

-- Opens the fight of an encounter; false when there is none.
function W.Open(id, name)
    local g = G.list[id]
    if not (g and g.sim) then return false end
    if not win then Build() end
    win.guide = g
    win.sim = Sim.New(g.sim)
    win.title:SetText((Tr["Симуляция боя: %s"]):format(name or ""))
    win.id, win.spoken = id, nil
    local marked = ns.Markers.list[id] ~= nil
    win.flag:SetShown(marked)
    win.hint:ClearAllPoints()
    win.hint:SetPoint("LEFT", marked and win.flag or win.voice, "RIGHT", 12, 0)
    win.name, W.eye, W.free, win.meShown = name, nil, nil, nil
    local class = UnitClass and select(2, UnitClass("player"))
    win.me = PLACE[class or ""] or "r1"
    win.measured, win.asked, win.groundFor = nil, 0, nil
    if win.sceneOk == false then win.sceneOk = nil end -- try once more
    for _, a in pairs(win.actors or {}) do a:Hide() a:ClearModel() end
    if win.actors then win.actors = {} end
    FillSteps()
    FillLegend()
    win:Show()
    local sky = (Hall.list[g.sim.hall] or {}).sky or { 0.03, 0.025, 0.02 }
    win.sky:SetVertexColor(sky[1], sky[2], sky[3], 1)
    W.SetView(true)
    for _, a in pairs(win.props or {}) do a:Hide() end
    if W.deep then
        local ok, err = pcall(PlaceProps)
        if not ok then Note("props", err) end
    end
    Play(true)
    VoiceText()
    return true
end

-- The arena with the ground markers, standing still.
function W.ShowMarkers(id, name)
    if not W.Open(id, name) then return false end
    Play(false)
    W.marking = true
    Update()
    return true
end
