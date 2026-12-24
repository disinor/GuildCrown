-- GuildCrown: the hall of a boss fight, built of four-cornered pieces with the client's own
-- textures. An addon's scene can load creatures and things but no halls, so the relief is our own:
-- a floor, a stone rim around it, pools of lava and walls, measured in yards like the fight.

local _, ns = ...

local H = {}
ns.BossHall = H

local WHITE = "Interface\\Buttons\\WHITE8X8"
local sqrt, max, floor = math.sqrt, math.max, math.floor

-- The same number for the same place at every run: the stones do not jump.
local function Rough(i, k)
    local v = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
    return v - floor(v)
end

H.list = {}

-- Onyxia's Lair. Half of the hall, the other half is its mirror. A station: x, y of the edge of
-- the floor, x, y of the foot of the wall, true - lava between them.
H.list.onyxia = {
    tex = { floor = 127871, lava = 127872, rock = 128574, hot = 128578, wall = 128579, crystal = 128580, top = 128575, spike = 128583 },
    stations = {
        { 0, 53, 0, 66 }, { 12, 51, 16, 65 }, { 24, 46, 32, 59 }, { 34, 39, 44, 50 }, { 41, 29, 54, 37 }, { 43, 17, 54, 20 },
        { 44, 5, 52, 6 }, { 45, -5, 54, -8 }, { 43, -13, 63, -14, true }, { 39, -21, 70, -22, true }, { 33, -29, 71, -33, true },
        { 31, -39, 69, -44, true }, { 31, -49, 60, -55, true }, { 26, -59, 59, -68, true }, { 16, -66, 52, -83, true },
        { 9, -73, 36, -91, true }, { 8, -86, 20, -98, true },
    },
    -- half the width of the floor from the north to the south
    floor = { { 53, 3 }, { 49, 17 }, { 45, 26 }, { 38, 35 }, { 29, 41 }, { 19, 43 }, { 9, 44 }, { 0, 45 }, { -10, 44 }, { -20, 40 },
        { -29, 33 }, { -39, 31 }, { -49, 31 }, { -59, 26 }, { -67, 15 }, { -76, 9 }, { -86, 8 }, { -97, 8 } },
    cracks = {
        { 3, 51, 2, 47, 10, 45, 17, 48, 24, 44 }, { 10, 45, 10, 33, 18, 29, 22, 33 }, { 18, 29, 24, 26, 30, 22, 37, 24, 41, 20 },
        { 17, 17, 28, 16, 36, 14 }, { 32, 15, 31, 3, 35, -6, 42, -8 }, { 19, 1, 25, 0, 27, -8, 19, -11 }, { 27, -8, 33, -20 },
        { 17, -27, 16, -34, 24, -40, 30, -36 }, { 16, -34, 10, -45, 14, -54 },
        { 3, 19, 4, 12, -2, 4, -4, -3, one = true }, { -2, 4, 6, -2, 8, -9, one = true }, { -4, -21, 2, -26, 5, -32, 0, -36, one = true },
        { -6, -52, 0, -58, 3, -66, one = true },
    },
    -- shards out of the walls: x, y, z of the foot, of the point, half the width of the foot
    spikes = {
        { 27, 60, 6, 19, 43, 22, 4 }, { 58, 32, 8, 45, 27, 24, 4 }, { 60, -8, 6, 42, -9, 21, 4 }, { 72, -27, 0, 57, -25, 20, 4 },
        { 71, -47, -2, 54, -43, 17, 5 }, { 60, -72, -4, 42, -66, 14, 4 }, { 40, 55, 10, 34, 45, 30, 3 },
    },
    light = { 1, 0.93, 0.82 },
}

-- A round arena by a few words: rx, ry - half sizes; floor, scale - its picture and how many yards
-- it takes; disc - another picture in the middle; rim - a stone edge; out - what lies behind it;
-- wall - a wall around (none - open sky). Used by all fights without a hall of their own.
local SECTORS = 28
local function Round(def)
    local faces, L = {}, def.light or { 1, 1, 1 }
    local rx, ry = def.rx, def.ry or def.rx
    local function Face(layer, file, k, tint, a, b, c, d, tc)
        tint = tint or L
        faces[#faces + 1] = { layer = layer, file = file or WHITE, opaque = true, a = a, b = b, c = c, d = d, tc = tc,
            r = math.min(1, tint[1] * k), g = math.min(1, tint[2] * k), bl = math.min(1, tint[3] * k) }
    end
    local function Flat(scale, a, b, c, d)
        return { a[1] / scale, -a[2] / scale, b[1] / scale, -b[2] / scale, c[1] / scale, -c[2] / scale, d[1] / scale, -d[2] / scale }
    end
    local function At(i, k, z) -- a point of the ring k times the size of the arena
        local a = math.pi / 2 - i * 2 * math.pi / SECTORS -- clockwise from the north
        return { math.cos(a) * rx * k, math.sin(a) * ry * k, z }
    end
    -- the floor in rings, so that its edge is round
    for i = 0, SECTORS - 1 do
        local from = 0.001
        for n, k in ipairs({ 0.25, 0.5, 0.75, 1 }) do
            local a, b, c, d = At(i, k, 0), At(i, from, 0), At(i + 1, k, 0), At(i + 1, from, 0)
            Face(-4, def.floor, 0.92 + 0.08 * Rough(i, n), def.tint, a, b, c, d, Flat(def.scale or 12, a, b, c, d))
            from = k
        end
        local disc = def.disc
        if disc then
            local k0, k1 = (disc.from or 0.001) / rx, disc.r / rx
            for n = 1, 2 do
                local p, q = k0 + (k1 - k0) * (n - 1) / 2, k0 + (k1 - k0) * n / 2
                local a, b, c, d = At(i, q, 0), At(i, p, 0), At(i + 1, q, 0), At(i + 1, p, 0)
                Face(-3, disc.tex, 1, disc.tint or def.tint, a, b, c, d, Flat(disc.scale or 10, a, b, c, d))
            end
        end
        -- rings outwards: rim, ground behind it, wall
        local function Ring(n, k, z, rough)
            local w = Rough(n % SECTORS, math.floor(k * 100)) - 0.5
            return At(n, k * (1 + w * 0.05 * (rough or 0)), z + w * (rough or 0) * 3)
        end
        local rim, out, wall = def.rim, def.out, def.wall
        local k, z = 1, 0
        if rim then
            local a, b, c, d = Ring(i, 1.06, rim.h, 1), At(i, 1, 0), Ring(i + 1, 1.06, rim.h, 1), At(i + 1, 1, 0)
            Face(-1, rim.tex, 0.62 + 0.3 * Rough(i, 5), rim.tint, a, b, c, d, { i / 4, 0, i / 4, 0.4, (i + 1) / 4, 0, (i + 1) / 4, 0.4 })
            k = 1.14
            z = out and out.z or 0
            local e, g = Ring(i, k, z, 0), Ring(i + 1, k, z, 0)
            Face(-2, rim.tex, 0.45 + 0.3 * Rough(i, 6), rim.tint, e, a, g, c, { i / 4, 0.4, i / 4, 0, (i + 1) / 4, 0.4, (i + 1) / 4, 0 })
        end
        local far = def.far or 1.7
        if out then
            local prev = k
            for n = 1, 2 do
                local q = k + (far - k) * n / 2
                local a, b, c, d = Ring(i, q, z, 0), Ring(i, prev, z, 0), Ring(i + 1, q, z, 0), Ring(i + 1, prev, z, 0)
                Face(-5, out.tex, (n == 1 and 0.85 or 0.55), out.tint, a, b, c, d, Flat(out.scale or 14, a, b, c, d))
                prev = q
            end
            k = far
        end
        if wall then
            local h, low, lk = wall.h or 40, z, k
            for n = 1, 3 do
                local up, uk = z + h * (n == 1 and 0.3 or n == 2 and 0.62 or 1), k * (1 + 0.05 * n)
                local a, b, c, d = Ring(i, uk, up, 1.6), Ring(i, lk, low, n > 1 and 1.6 or 0), Ring(i + 1, uk, up, 1.6), Ring(i + 1, lk, low, n > 1 and 1.6 or 0)
                Face(-5 - n, wall.tex, (n == 1 and 0.75 or n == 2 and 0.5 or 0.25) * (0.75 + 0.35 * Rough(i, 20 + n)), wall.tint, a, b, c, d,
                    { i / 3, 1 - n / 3, i / 3, 1 - (n - 1) / 3, (i + 1) / 3, 1 - n / 3, (i + 1) / 3, 1 - (n - 1) / 3 })
                low, lk = up, uk
            end
        end
    end
    return faces
end

-- Things scattered around an arena: scatter = { { files }, how many, from, to (times the size), scale, height }.
-- The south is left free: the camera looks from there.
function H.Props(def)
    local list = {}
    for n, s in ipairs(def.scatter or {}) do
        for i = 1, s[2] do
            local a = math.rad(-50 + 280 * (i - 0.5 + 0.6 * (Rough(i, n) - 0.5)) / s[2])
            local k = s[3] + (s[4] - s[3]) * Rough(i, n + 30)
            local files = s[1]
            list[#list + 1] = { files[(i - 1) % #files + 1], math.cos(a) * def.rx * k, math.sin(a) * (def.ry or def.rx) * k, s[5] * (0.8 + 0.4 * Rough(i, n + 60)), s[6] or 0 }
        end
    end
    return list
end

local function Build(def)
    if def.rx then return Round(def) end
    local faces, tex = {}, def.tex
    local L = def.light
    -- a, b, c, d: upper left, lower left, upper right, lower right, as seen from inside
    local function Face(layer, file, k, a, b, c, d, u1, v1, u2, v2, both)
        faces[#faces + 1] = { layer = layer, file = file, a = a, b = b, c = c, d = d, both = both,
            tc = u1 and { u1, v1, u1, v2, u2, v1, u2, v2 }, r = L[1] * k, g = L[2] * k, bl = L[3] * k }
    end
    -- the floor: rows of eight pieces
    for i = 1, #def.floor - 1 do
        local n, s = def.floor[i], def.floor[i + 1]
        for j = 0, 7 do
            local p, q = j / 4 - 1, (j + 1) / 4 - 1
            local a, b, c, d = { p * n[2], n[1], 0 }, { p * s[2], s[1], 0 }, { q * n[2], n[1], 0 }, { q * s[2], s[1], 0 }
            Face(-4, tex.floor, (s[1] < -80 and 0.45 or 0.95), a, b, c, d)
            local f = faces[#faces]
            f.tc = { a[1] / 17.7, -a[2] / 17.7, b[1] / 17.7, -b[2] / 17.7, c[1] / 17.7, -c[2] / 17.7, d[1] / 17.7, -d[2] / 17.7 }
        end
    end
    -- the rim, the lava and the walls: rings of points outwards from the floor
    local rings = {}
    for i, s in ipairs(def.stations) do
        local dx, dy = s[3] - s[1], s[4] - s[2]
        local len = sqrt(dx * dx + dy * dy)
        local ox, oy = dx / len, dy / len
        local function At(out, z, k)
            local w = i > 1 and (Rough(i, k) - 0.5) or 0
            return { s[1] + ox * out, s[2] + oy * out, z + w * (k > 3 and 9 or k > 1 and 2 or 0) }
        end
        if s[5] then
            rings[i] = { At(0, 0, 0), At(len * 0.14, 4, 2), At(len * 0.34, -7, 1), At(len, -7, 1), At(len + 2, 12, 4), At(len + 5, 34, 5), At(len + 2, 70, 6) }
        else
            rings[i] = { At(0, 0, 0), At(len * 0.4, 3.5, 2), At(len * 0.75, 5, 3), At(len, 9, 3), At(len + 3, 24, 4), At(len + 5, 42, 5), At(len + 2, 72, 6) }
        end
        rings[i].lava = s[5]
    end
    local LAYER = { -1, -2, -5, -6, -7, -8 }
    local LIGHT = { 0.8, 0.85, 0.8, 0.8, 0.5, 0.22 }
    for side = 1, -1, -2 do
        local along = 0
        for i = 1, #rings - 1 do
            local p, q = rings[i], rings[i + 1]
            local step = sqrt((p[4][1] - q[4][1]) ^ 2 + (p[4][2] - q[4][2]) ^ 2) / 22
            for k = 1, 6 do
                local lava = p.lava and q.lava
                local file = k == 1 and tex.rock or k == 2 and tex.hot or k == 3 and (lava and tex.lava or tex.hot)
                    or k == 4 and (i % 3 == 0 and tex.crystal or tex.wall) or tex.top
                local light = LIGHT[k] * (0.72 + 0.4 * Rough(i + side, k + 9))
                if k == 3 and lava then light = 1 end
                local a, b, c, d = p[k + 1], p[k], q[k + 1], q[k]
                local v1, v2 = 0, k <= 2 and 0.45 or 1
                if side < 0 then
                    local function Mirror(v) return { -v[1], v[2], v[3] } end
                    a, b, c, d = Mirror(c), Mirror(d), Mirror(a), Mirror(b)
                end
                Face(LAYER[k], file, math.min(1, light), a, b, c, d, along, v1, along + step, v2)
                if k == 3 and lava then -- lava lies flat: its picture goes by the place, not by the ring
                    faces[#faces].tc = { a[1] / 20, a[2] / 20, b[1] / 20, b[2] / 20, c[1] / 20, c[2] / 20, d[1] / 20, d[2] / 20 }
                end
            end
            along = along + step
        end
        for i, s in ipairs(def.spikes) do
            local foot, tip = { s[1] * side, s[2], s[3] }, { s[4] * side, s[5], s[6] }
            local w = s[7]
            local mid = { foot[1], foot[2], foot[3] + w * 1.6 }
            Face(0, tex.spike, 0.95, tip, { foot[1], foot[2] - w, foot[3] }, tip, mid, 0.05, 0.05, 0.35, 0.6, true)
            Face(0, tex.spike, 0.55, tip, mid, tip, { foot[1], foot[2] + w, foot[3] }, 0.05, 0.05, 0.35, 0.6, true)
            faces[#faces].spike, faces[#faces - 1].spike = true, true
        end
    end
    -- cracks in the floor: a wide glow and a bright line in it
    for _, c in ipairs(def.cracks) do
        for side = 1, c.one and 1 or -1, -2 do
            for i = 1, #c - 3, 2 do
                local x1, y1, x2, y2 = c[i] * side, c[i + 1], c[i + 2] * side, c[i + 3]
                local len = max(0.1, sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2))
                local nx, ny = (y2 - y1) / len, -(x2 - x1) / len
                -- a crack is never straight: three bends in every stretch, and it gets thinner and wider
                local bend, wide = { [0] = 0, 0, 0, 0, 0 }, {}
                for q = 0, 4 do
                    if q > 0 and q < 4 then bend[q] = (Rough(x1 * 3 + q, y1 + y2) - 0.5) * math.min(2.4, len * 0.25) end
                    wide[q] = 0.55 + 0.9 * Rough(x2 + q, y1 * 2)
                end
                for q = 0, 3 do for n, w in ipairs({ 0.7, 0.2 }) do
                    local w1, w2 = w * wide[q], w * wide[q + 1]
                    local ax, ay = x1 + (x2 - x1) * q / 4 + nx * bend[q], y1 + (y2 - y1) * q / 4 + ny * bend[q]
                    local bx, by = x1 + (x2 - x1) * (q + 1) / 4 + nx * bend[q + 1], y1 + (y2 - y1) * (q + 1) / 4 + ny * bend[q + 1]
                    faces[#faces + 1] = { layer = -3, file = WHITE, both = true, glow = n,
                        a = { ax - nx * w1, ay - ny * w1, 0 }, b = { ax + nx * w1, ay + ny * w1, 0 }, c = { bx - nx * w2, by - ny * w2, 0 }, d = { bx + nx * w2, by + ny * w2, 0 },
                        r = n == 1 and 0.3 or 0.9, g = n == 1 and 0.08 or 0.36, bl = n == 1 and 0.01 or 0.06, alpha = n == 1 and 0.6 or 0.8 }
                end end
            end
        end
    end
    return faces
end

function H.Faces(name)
    local def = H.list[name]
    if not def then return nil end
    def.faces = def.faces or Build(def)
    return def.faces
end

-- Lays the hall on the frame. Project(x, y, z) gives a point of the picture or nil when it is
-- behind the eye; a piece whose back is turned to us is not drawn, so near walls do not hide the fight.
function H.Draw(name, frame, pool, Project)
    local n = 0
    for _, f in ipairs(H.Faces(name) or {}) do
        local ax, ay = Project(f.a[1], f.a[2], f.a[3])
        local bx, by = Project(f.b[1], f.b[2], f.b[3])
        local cx, cy = Project(f.c[1], f.c[2], f.c[3])
        local dx, dy = Project(f.d[1], f.d[2], f.d[3])
        if ax and bx and cx and dx then
            local turn = (dx - ax) * (cy - by) - (dy - ay) * (cx - bx)
            if (f.both or turn > 0) and not (f.spike and by < 0) then -- a shard at our feet would cover all
                n = n + 1
                local q = pool[n]
                if not q then
                    q = frame:CreateTexture(nil, "BACKGROUND")
                    q:SetSize(1, 1)
                    q:SetPoint("BOTTOMLEFT", 0, 0)
                    pool[n] = q
                end
                if q.face ~= f then
                    q.face = f
                    if f.file == WHITE then q:SetTexture(WHITE) else q:SetTexture(f.file, "REPEAT", "REPEAT") end
                    q:SetDrawLayer("BACKGROUND", f.layer)
                    if f.tc then q:SetTexCoord(unpack(f.tc)) else q:SetTexCoord(0, 0, 0, 1, 1, 0, 1, 1) end
                    q:SetVertexColor(f.r, f.g, f.bl, f.alpha or 1)
                    if q.SetBlendMode then q:SetBlendMode(f.opaque and "DISABLE" or "BLEND") end
                end
                q:SetVertexOffset(1, ax, ay - 1)
                q:SetVertexOffset(2, bx, by)
                q:SetVertexOffset(3, cx - 1, cy - 1)
                q:SetVertexOffset(4, dx - 1, dy)
                q:Show()
            end
        end
    end
    for i = n + 1, #pool do pool[i]:Hide() end
    return n
end

-- The arenas of the other fights: plain round places of the right look, not exact copies.
local TREES, OAKS, PINES = { 201999, 202000, 202001, 202002 }, { 201223, 201224, 201226, 201228 }, { 202857, 202858, 202859 }
local STONES, COLD = { 201195, 201196, 201197, 201198 }, { 202845, 202847, 202849, 202851 }
H.list.snowcave = { rx = 34, floor = 189051, scale = 14, tint = { 0.8, 0.88, 1 }, disc = { r = 16, tex = 189037, scale = 12 }, rim = { tex = 189049, h = 3 },
    out = { tex = 189051 }, wall = { tex = 189049, h = 34 }, far = 1.35, light = { 0.62, 0.74, 0.95 }, sky = { 0.03, 0.05, 0.08 }, scatter = { { COLD, 10, 1.05, 1.2, 1 } } }
H.list.dirtcave = { rx = 34, floor = 188544, scale = 12, tint = { 1.1, 0.95, 0.8 }, disc = { r = 14, tex = 186846, scale = 12, tint = { 0.6, 0.52, 0.42 } }, rim = { tex = 188849, h = 3 },
    out = { tex = 188849 }, wall = { tex = 188849, h = 34 }, far = 1.35, light = { 0.95, 0.8, 0.62 }, sky = { 0.05, 0.035, 0.02 }, scatter = { { STONES, 9, 1.05, 1.2, 1 } } }
H.list.webcave = { rx = 34, floor = 188849, scale = 12, tint = { 1.1, 0.92, 0.8 }, rim = { tex = 188553, h = 3 },
    out = { tex = 188849 }, wall = { tex = 188553, h = 34 }, far = 1.35, light = { 0.72, 0.68, 0.72 }, sky = { 0.03, 0.03, 0.04 }, scatter = { { { 190882, 190883 }, 9, 1.05, 1.25, 1.5 }, { STONES, 6, 1.05, 1.2, 1 } } }
H.list.well = { rx = 34, floor = 188553, scale = 12, tint = { 0.7, 0.8, 0.95 }, disc = { r = 9, tex = 189043, scale = 9, tint = { 0.25, 0.6, 0.85 } }, rim = { tex = 188553, h = 4 },
    out = { tex = 188553 }, wall = { tex = 188553, h = 34 }, far = 1.35, light = { 0.55, 0.65, 0.82 }, sky = { 0.02, 0.03, 0.06 }, scatter = { { STONES, 9, 1.05, 1.2, 1 } } }
H.list.crystal = { rx = 40, floor = 188479, scale = 12, tint = { 1, 0.85, 1.15 }, rim = { tex = 188479, h = 4 },
    out = { tex = 188479 }, wall = { tex = 188479, h = 36 }, far = 1.35, light = { 0.95, 0.75, 1 }, sky = { 0.05, 0.02, 0.07 }, scatter = { { { 202123, 202129 }, 14, 1.02, 1.2, 1.6 } } }
H.list.prison = { rx = 35, floor = 188553, scale = 9, tint = { 0.72, 0.7, 0.85 }, disc = { r = 14, tex = 327692, scale = 9, tint = { 0.7, 0.68, 0.85 } }, rim = { tex = 327692, h = 1 },
    out = { tex = 188553 }, wall = { tex = 327690, h = 30 }, far = 1.25, light = { 0.62, 0.6, 0.78 }, sky = { 0.02, 0.02, 0.05 } }
H.list.felcave = { rx = 38, floor = 188479, scale = 12, tint = { 0.7, 0.72, 0.65 }, disc = { r = 15, tex = 188463, scale = 12, tint = { 0.5, 0.6, 0.45 } }, rim = { tex = 188479, h = 4 },
    out = { tex = 188465, tint = { 0.6, 0.8, 0.5 } }, wall = { tex = 188479, h = 36, tint = { 0.6, 0.75, 0.5 } }, far = 1.4, light = { 0.7, 0.9, 0.6 }, sky = { 0.02, 0.05, 0.02 }, scatter = { { STONES, 9, 1.05, 1.2, 1.1 } } }
H.list.stoneplat = { rx = 29, floor = 188556, scale = 11, tint = { 0.85, 0.75, 0.62 }, disc = { r = 10, tex = 326942, scale = 9 }, rim = { tex = 188553, h = 2 },
    out = { tex = 188549, z = -4 }, far = 2.6, sky = { 0.16, 0.2, 0.22 }, scatter = { { TREES, 12, 1.6, 2.3, 0.8, -4 }, { STONES, 8, 1.2, 1.6, 1, -4 } } }
H.list.forest = { rx = 36, floor = 188549, scale = 12, out = { tex = 186836 }, disc = { r = 14, tex = 186836, scale = 12 }, far = 2.2, sky = { 0.1, 0.15, 0.12 },
    scatter = { { TREES, 13, 1.15, 1.9, 0.8 }, { STONES, 9, 1.05, 1.3, 1 } } }
H.list.meadow = { rx = 35, floor = 186832, scale = 12, tint = { 0.85, 0.9, 0.8 }, disc = { r = 26, from = 20, tex = 188544, scale = 10, tint = { 1.5, 1.3, 1 } }, out = { tex = 186832, tint = { 0.8, 0.85, 0.75 } }, far = 2.2, sky = { 0.2, 0.27, 0.32 },
    scatter = { { OAKS, 11, 1.3, 1.95, 0.6 }, { STONES, 5, 1.05, 1.3, 0.8 } } }
H.list.clearing = { rx = 35, floor = 188544, scale = 12, tint = { 1.4, 1.2, 1 }, out = { tex = 189051 }, far = 2.2, sky = { 0.16, 0.18, 0.22 },
    scatter = { { PINES, 12, 1.15, 1.9, 0.8 }, { COLD, 7, 1.05, 1.3, 1 } } }
H.list.swamp = { rx = 38, floor = 188840, scale = 12, tint = { 0.42, 0.48, 0.32 }, disc = { r = 16, tex = 188849, scale = 12 }, rim = { tex = 188852, h = 2, tint = { 0.6, 0.6, 0.5 } }, out = { tex = 188840, tint = { 0.3, 0.36, 0.24 } }, far = 2, sky = { 0.1, 0.12, 0.07 },
    scatter = { { TREES, 11, 1.15, 1.8, 0.8 }, { { 190375, 190376 }, 9, 1.05, 1.5, 1.4 }, { STONES, 5, 1.05, 1.2, 1 } } }
H.list.lakeplat = { rx = 37, floor = 189043, scale = 16, tint = { 0.2, 0.42, 0.45 }, disc = { r = 24, tex = 186840, scale = 11 }, out = { tex = 189043, tint = { 0.16, 0.34, 0.38 } }, far = 2.2, sky = { 0.1, 0.14, 0.15 },
    scatter = { { TREES, 11, 1.35, 1.95, 0.8 }, { { 342692, 342693 }, 9, 1.02, 1.4, 1 } } }
H.list.tiles = { rx = 35, floor = 326942, scale = 10, tint = { 0.8, 0.85, 0.85 }, disc = { r = 12, tex = 327692, scale = 9, tint = { 0.7, 0.72, 0.85 } }, rim = { tex = 188553, h = 2 }, out = { tex = 188549 }, wall = { tex = 326940, h = 22 }, far = 1.3,
    light = { 0.75, 0.8, 0.88 }, sky = { 0.05, 0.06, 0.09 } }
H.list.snowtemple = { rx = 36, floor = 327692, scale = 10, tint = { 0.8, 0.82, 0.95 }, disc = { r = 15, tex = 189043, scale = 10, tint = { 0.75, 0.8, 1 } }, rim = { tex = 188553, h = 2 }, out = { tex = 189051, z = -2 }, far = 2.2, sky = { 0.13, 0.16, 0.25 },
    scatter = { { PINES, 11, 1.35, 1.95, 0.8, -2 }, { COLD, 7, 1.2, 1.5, 1, -2 } } }
H.list.icewater = { rx = 36, floor = 189051, scale = 14, disc = { r = 13, tex = 189037, scale = 12 }, out = { tex = 189043, tint = { 0.15, 0.32, 0.45 }, z = -1 }, rim = { tex = 189049, h = 1 }, far = 2.2, sky = { 0.12, 0.17, 0.25 },
    scatter = { { COLD, 10, 1.05, 1.4, 1 }, { PINES, 7, 1.02, 1.12, 0.7 } } }
H.list.iceplat = { rx = 34, floor = 189035, scale = 14, disc = { r = 9, tex = 189037, scale = 9 }, rim = { tex = 189049, h = 0.6 }, out = { tex = 189051, z = -12, tint = { 0.6, 0.7, 0.85 } }, far = 2.6, sky = { 0.18, 0.23, 0.32 },
    scatter = { { COLD, 9, 1.5, 2.2, 1.6, -12 } } }
H.list.grove = { rx = 36, floor = 186836, scale = 12, disc = { r = 15, tex = 186838, scale = 10 }, out = { tex = 188549 }, far = 2.2, sky = { 0.1, 0.14, 0.11 },
    scatter = { { OAKS, 11, 1.2, 1.9, 0.6 }, { STONES, 9, 1.05, 1.25, 1.1 } } }
H.list.dreamwood = { rx = 38, floor = 188549, scale = 12, tint = { 0.8, 1.05, 0.85 }, disc = { r = 17, tex = 186846, scale = 14, tint = { 0.6, 0.75, 0.55 } }, out = { tex = 188549, tint = { 0.7, 1, 0.8 } }, far = 2.2, sky = { 0.05, 0.16, 0.11 },
    scatter = { { TREES, 13, 1.15, 1.9, 0.9 }, { STONES, 7, 1.05, 1.25, 1 } } }
H.list.wildgrove = { rx = 36, floor = 186836, scale = 12, tint = { 0.85, 0.85, 1 }, disc = { r = 12, tex = 326942, scale = 9, tint = { 0.75, 0.75, 0.9 } }, out = { tex = 188549, tint = { 0.8, 0.8, 1 } }, far = 2.2, sky = { 0.06, 0.08, 0.15 },
    scatter = { { OAKS, 12, 1.2, 1.9, 0.6 }, { STONES, 7, 1.05, 1.25, 1 } } }
