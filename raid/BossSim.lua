-- GuildCrown: the run of a boss fight for the picture: who is where at a given second.
-- No frames here. sim = S.New(guide.sim); sim:Seek(t); then sim.units, sim.zones, sim.text ...

local _, ns = ...

local S = {}
ns.BossSim = S

local rad, cos, sin, sqrt = math.rad, math.cos, math.sin, math.sqrt
local AFTER = 0.7 -- how long the place of a hit stays lit

local M = {}
M.__index = M

function S.New(def)
    local sim = setmetatable({ def = def }, M)
    sim.order = {}
    for i, e in ipairs(def.events) do sim.order[i] = { e = e, i = i } end
    table.sort(sim.order, function(a, b)
        if a.e[1] ~= b.e[1] then return a.e[1] < b.e[1] end
        return a.i < b.i
    end)
    sim.dodges = {}
    if def.auto then sim:Avoid() end
    sim:Seek(0)
    return sim
end

local function Unit(sim, id, role, x, y, display, face)
    local u = { id = id, role = role, display = display, x = x, y = y, z = 0, face = face or 90,
        fx = x, fy = y, fz = 0, tx = x, ty = y, tz = 0, t0 = 0, dur = 0 }
    sim.units[#sim.units + 1] = u
    sim.byId[id] = u
    return u
end

local function Place(u, t)
    local p = u.dur > 0 and math.min(1, math.max(0, (t - u.t0) / u.dur)) or 1
    u.x, u.y, u.z = u.fx + (u.tx - u.fx) * p, u.fy + (u.ty - u.fy) * p, u.fz + (u.tz - u.fz) * p
    u.moving = p < 1
end

local function Go(u, t, dur, x, y, z)
    Place(u, t)
    u.fx, u.fy, u.fz = u.x, u.y, u.z
    u.tx, u.ty, u.tz, u.t0, u.dur = x, y, z or 0, t, dur
    if math.abs(x - u.x) + math.abs(y - u.y) > 0.1 then u.go = math.deg(math.atan2 and math.atan2(y - u.y, x - u.x) or math.atan(y - u.y, x - u.x)) end
end

-- A group stands around its first one: the places of a sunflower's seeds, never one on another.
local function Aside(k)
    local a, d = k * 2.4, 2.6 * sqrt(k)
    return cos(a) * d, sin(a) * d
end

local DO = {}
function DO.note(sim, e)
    local on = type(e[5]) == "string" and e[5]
    if sim.t < e[1] + e[3] then
        sim.notes[#sim.notes + 1] = { text = e[4], on = on, x = not on and e[5], y = not on and e[6], hit = e.hit }
    end
end
function DO.say(sim, e) sim.text, sim.line = e[3], sim.line + 1 end
function DO.move(sim, e)
    for id, p in pairs(e) do
        if type(p) == "table" then
            local k = e.tight or 1 -- how close to each other a group stands
            for _, u in ipairs(sim.groups[id]) do Go(u, e[1], e[3], p[1] + u.ax * k, p[2] + u.ay * k) end
        end
    end
end
-- A round of the raid around a boss: the tank before it, the others where they are safe from head
-- and tail. { t, "form", seconds, x, y, face, how far the ranged stand }
local FORM = { t1 = { 0, 0 }, t2 = { 70, 11 }, m1 = { 118, 9 }, m2 = { 242, 9 }, r1 = { 132, 0 }, r2 = { 228, 0 }, r3 = { 180, 0 }, h1 = { 152, 0 }, h2 = { 208, 0 } }
local function Turn(b, t, face)
    if b.turnTo ~= face then b.turnFrom, b.turnTo, b.turnAt = b.turnTo or b.face, face, t end
end
function DO.form(sim, e)
    Turn(sim.boss, e[1], e[6]) -- he looks at his tank
    for id, p in pairs(FORM) do
        local group = sim.groups[id]
        if group then
            local a, d = rad(e[6] + p[1]), id == "t1" and (sim.def.boss.size or 5) + 3 or p[2] > 0 and p[2] + (sim.def.boss.size or 5) - 4 or (e[7] or 22) - (id:sub(1, 1) == "h" and 3 or 0)
            local x, y = e[4] + cos(a) * d, e[5] + sin(a) * d
            for _, u in ipairs(group) do Go(u, e[1], e[3], sim:Hold(x + u.ax, y + u.ay)) end
        end
    end
end
function DO.boss(sim, e)
    local b = sim.boss
    Go(b, e[1], e[3], e[4], e[5], e[7])
    b.ride = e.ride -- sits on another one's back: { ..., z, ride = id of that one, name = both names }
    b.name, b.calm = e.name, e.calm -- calm: fights nobody now, no arrow before her
    b.air = (e[7] or 0) > 0 and not e.ride
    -- she turns the short way round, in a second
    Turn(b, e[1], e[6])
end
-- Another enemy walks: { t, "go", seconds, id, x, y, face }; z = height - he flies up there
function DO.go(sim, e)
    local u = sim.byId[e[4]]
    if u then
        Go(u, e[1], e[3], e[5], e[6], e.z)
        u.look = e[7]
    end
end
-- Whom the raid looks at: { t, "focus", kind } or nothing - the boss again.
function DO.focus(sim, e) sim.focus = e[3] end
-- Burning ground: { t, "pool", seconds, zone, spell }; heal - a good place, faint - not a hit,
-- only where nobody may stand
function DO.pool(sim, e)
    sim.casts[#sim.casts + 1] = { spell = e[5], from = e[1], to = e[1], till = e[1] + e[3], zone = e[4], hits = e.hits or {}, pool = true, heal = e.heal, faint = e.faint, stay = e.heal, key = e }
end
-- Marks on players: { t, "mark", spell, seconds, { ids }, radius }: the circle goes with them.
function DO.mark(sim, e)
    for _, id in ipairs(e[5]) do
        sim.casts[#sim.casts + 1] = { spell = e[3], from = e[1], to = e[1] + e[4], zone = { "circle", 0, 0, e[6] }, on = id, hits = { [id] = true }, by = not e.free and (e.from or "boss") or nil, key = e, n = id }
    end
end
function DO.cast(sim, e)
    sim.casts[#sim.casts + 1] = { spell = e[3], from = e[1], to = e[1] + e[4], zone = e[5], hits = e.hits or {}, all = e.all, by = not e.free and (e.from or "boss") or nil, stay = e.stay, key = e }
end
function DO.bolt(sim, e)
    local u = sim.byId[e[4]]
    Place(u, e[1])
    sim.casts[#sim.casts + 1] = { spell = e[3], from = e[1], to = e[1] + 3, zone = { "circle", u.tx, u.ty, e[5] }, hits = { [e[4]] = true }, bolt = e[4], by = e.from or "boss", key = e }
end
-- Helpers come: e.first - the number of the first one, when others of the kind are there already;
-- e.at - whom they look at (one for all, or a list); e.z - they come down from that height.
function DO.add(sim, e)
    local kind, n, from = e[3], e[4], e[5]
    local before = (e.first or 1) - 1
    for i = 1, n do
        local to = e[5 + i] or e[6]
        local a = rad(360 / n * i)
        local r = e[5 + n] and 0 or 4
        local u = Unit(sim, kind .. (before + i), kind, from[1] + (i % 3) * 2, from[2] + i, nil, 90)
        u.fz, u.tz = e.z or 0, e.z or 0
        Go(u, e[1], e.dur or 5, to[1] + cos(a) * r, to[2] + sin(a) * r)
        u.kind = sim.def.adds and sim.def.adds[kind]
        u.at = type(e.at) == "table" and e.at[i] or e.at
    end
end
-- Helpers rise out of the floor one after another, each at his place, and later all walk:
-- { t, "grow", kind, { places }, seconds between }, { t, "walk", kind, seconds, { places } }
function DO.grow(sim, e)
    for i, p in ipairs(e[4]) do
        if e[1] + (i - 1) * e[5] <= sim.t then
            Unit(sim, e[3] .. i, e[3], p[1], p[2]).kind = sim.def.adds[e[3]]
        end
    end
end
function DO.walk(sim, e)
    for i, p in ipairs(e[5]) do Go(sim.byId[e[3] .. i], e[1], e[4], p[1], p[2]) end
end
-- Players who cannot move: { t, "hold", { id = seconds } }; drawn as a small ring at their feet.
function DO.hold(sim, e)
    for id, long in pairs(e[3]) do
        if sim.t < e[1] + long then sim.byId[id].held = true end
    end
end
-- All of a kind are dead, or one of them: { t, "gone", kind, id }
function DO.gone(sim, e)
    for i = #sim.units, 1, -1 do
        local u = sim.units[i]
        if u.role == e[3] and (not e[4] or u.id == e[4]) then table.remove(sim.units, i) sim.byId[u.id] = nil end
    end
end
-- Everybody but one runs about; at the end each is back where he stood. With a radius - only
-- those who stand that near to the boss. { t, "fear", seconds, who is not afraid, radius }
function DO.fear(sim, e)
    local i = 0
    Place(sim.boss, e[1])
    for _, u in ipairs(sim.units) do
        local near = not e.only or e.only[u.id] -- { only = { id = true } }: just these run
        if near and e[5] and u.lead then
            Place(u, e[1])
            near = (u.x - sim.boss.x) ^ 2 + (u.y - sim.boss.y) ^ 2 <= e[5] ^ 2
        end
        if u.lead and u.id ~= e[4] and near then
            i = i + 1
            u.fear = { from = e[1], to = e[1] + e[3], a = i * 77 }
        end
    end
end
-- A broken line on the floor around a place, only to measure: { t, "ring", seconds, x, y, radius }
function DO.ring(sim, e)
    if sim.t >= e[1] + e[3] then return end
    local n = math.max(18, math.floor(e[6] * 0.7))
    for i = 1, n do
        local a = 360 / n * i
        sim.rings[#sim.rings + 1] = { "lane", e[4] + cos(rad(a)) * e[6], e[5] + sin(rad(a)) * e[6], a + 90, e[6] * rad(360 / n) * 0.55, 0.7 }
    end
end
-- A thin broken line on the floor from one to another: { t, "link", seconds, id, id } - who
-- heals, shoots or drains whom. Goes with both of them.
function DO.link(sim, e)
    if sim.t < e[1] + e[3] then sim.links[#sim.links + 1] = e end
end
-- The boss leaves, others go on.
function DO.away(sim)
    sim.boss.away = true
    for i, u in ipairs(sim.units) do if u == sim.boss then table.remove(sim.units, i) break end end
end
-- And is here again: { t, "back" }, where the last "boss" event put him.
function DO.back(sim)
    if sim.boss.away then sim.boss.away = nil sim.units[#sim.units + 1] = sim.boss end
end
-- He takes another shape: { t, "shape", name } from boss.shapes, or nothing - his own again.
function DO.shape(sim, e) sim.boss.shape = e[3] end
function DO.dead(sim) sim.boss.dead = true end

function M:Seek(t)
    local def = self.def
    t = math.max(0, math.min(def.len, t))
    self.t, self.text, self.line, self.focus = t, "", 0, nil
    self.units, self.byId, self.casts, self.zones, self.notes, self.groups, self.rings, self.links = {}, {}, {}, {}, {}, {}, {}, {}
    local b = def.boss
    self.boss = Unit(self, "boss", "boss", b.x, b.y, b.display, b.face)
    for _, r in ipairs(def.raid) do
        local group = {}
        self.groups[r[1]] = group
        for k = 0, (r[5] or 1) - 1 do
            local ax, ay = Aside(k)
            local u = Unit(self, k == 0 and r[1] or r[1] .. "_" .. k, r[2], r[3] + ax, r[4] + ay)
            u.lead, u.ax, u.ay = r[1], ax, ay
            group[k + 1] = u
        end
    end
    for _, o in ipairs(self.order) do
        if o.e[1] > t then break end
        DO[o.e[2]](self, o.e)
    end
    if self.boss.turnTo then
        local p = math.min(1, t - self.boss.turnAt)
        local way = (self.boss.turnTo - self.boss.turnFrom + 180) % 360 - 180
        self.boss.face = self.boss.turnFrom + way * p * p * (3 - 2 * p)
    end
    for _, u in ipairs(self.units) do Place(u, t) end
    for _, d in ipairs(self.dodges) do
        local u = self.byId[d.id]
        if t > d.from and t < d.till + 2 and u then
            local w = t < d.hit and (t - d.from) / math.max(0.1, d.hit - d.from) or t > d.till and 1 - (t - d.till) / 2 or 1
            u.x, u.y = u.x + d.dx * w, u.y + d.dy * w
            if w < 1 then
                u.moving = true
                local back = t > d.till and -1 or 1
                u.go = math.deg((math.atan2 or math.atan)(d.dy * back, d.dx * back))
            end
        end
    end
    for _, u in ipairs(self.units) do
        if u.role ~= "boss" then
            local at = self.boss
            if u.at then at = self.byId[u.at] or at
            elseif u.kind and u.kind.at then at = self.byId[u.kind.at] or at
            elseif u.role == "whelp" then at = self.byId.t3
            elseif u.lead and self.focus then
                local near
                for _, v in ipairs(self.units) do
                    if v.role == self.focus then
                        local d = (v.x - u.x) ^ 2 + (v.y - u.y) ^ 2
                        if not near or d < near then near, at = d, v end
                    end
                end
            end
            u.face = u.moving and u.go or u.look or math.deg((math.atan2 or math.atan)(at.y - u.y, at.x - u.x))
        end
        local f = u.fear
        if f and t >= f.from and t < f.to then
            local p = (t - f.from) / (f.to - f.from)
            local a = rad(f.a + p * 300)
            u.x, u.y, u.moving, u.scared = u.x + cos(a) * 5 * sin(p * math.pi), u.y + sin(a) * 5 * sin(p * math.pi), true, true
            u.face = f.a + p * 300 + 90
        end
    end
    for _, u in ipairs(self.units) do
        for i = 1, u.held and 8 or 0 do
            local a = i * 45
            self.rings[#self.rings + 1] = { "lane", u.x + cos(rad(a)) * 1.5, u.y + sin(rad(a)) * 1.5, a + 90, 0.8, 0.4, held = u.id }
        end
    end
    for _, e in ipairs(self.links) do
        local a, b = self.byId[e[4]], self.byId[e[5]]
        if a and b then
            local dx, dy = b.x - a.x, b.y - a.y
            local long = sqrt(dx * dx + dy * dy)
            local face = math.deg((math.atan2 or math.atan)(dy, dx))
            for d = 3, long - 3, 3 do
                self.rings[#self.rings + 1] = { "lane", a.x + dx / long * d, a.y + dy / long * d, face, 1.5, 0.35, link = true }
            end
        end
    end
    self.casting = {} -- by the id of the caster
    for _, c in ipairs(self.casts) do
        if c.on and self.byId[c.on] then
            local u = self.byId[c.on]
            c.zone = { "circle", u.x, u.y, c.zone[4] }
        end
        if t <= (c.till or c.to + AFTER) then
            local lit = t >= c.to
            self.zones[#self.zones + 1] = { shape = c.zone, lit = lit, pool = c.pool, heal = c.heal, faint = c.faint, p = lit and 1 or (t - c.from) / math.max(0.01, c.to - c.from) }
            if not lit and c.by then self.casting[c.by] = c end
        end
    end
    -- the main things in short, once the fight is won
    self.summary = def.summary and t >= def.summary.from and def.summary or nil
    self.step = 1
    for i, p in ipairs(def.steps or {}) do if t >= p[1] then self.step = i end end
    self.phase = 1
    for _, p in ipairs(def.phases) do if t >= p[1] then self.phase = p[2] end end
end

-- Keeps a place inside the room.
function M:Hold(x, y)
    local rx, ry = (self.def.rx or self.def.room) - 2, (self.def.ry or self.def.rx or self.def.room) - 2
    local k = sqrt((x / rx) ^ 2 + (y / ry) ^ 2)
    if k > 1 then return x / k, y / k end
    return x, y
end

-- Works out beforehand how everyone leaves the places that will be hit: for every danger the
-- nearest spot free of it and of the others of that time. Kept as shifts with their seconds.
function M:Avoid()
    local def, seen = self.def, {}
    local times = {}
    self:Seek(def.len)
    local function Look(at, from, till) times[#times + 1] = { at = at, from = from, till = till } end
    for _, c in ipairs(self.casts) do
        if not c.all and not c.stay then
            Look(c.to, c.from, c.till or c.to + 0.5)
            for s = c.to + 1.5, (c.till or 0) - 0.5, 1.5 do Look(s, s - 1.4, c.till) end
        end
    end
    table.sort(times, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.from < b.from end)
    for _, w in ipairs(times) do
        self:Seek(w.at)
        local danger, marked = {}, {}
        for _, c in ipairs(self.casts) do
            if not c.all and not c.stay and c.from <= w.at + 0.01 and (c.till or c.to + 0.5) >= w.at - 0.01 and (not c.bolt or c.to <= w.at + 0.01) then danger[#danger + 1] = c end
            if c.on then marked[c.on] = true end
        end
        local function Bad(u, x, y, more)
            for _, c in ipairs(danger) do
                if not (c.hits[u.id] or c.hits[u.lead]) then
                    local z = c.zone
                    -- grown by a step, to stand clear of the edge
                    local g = z[1] == "circle" and { "circle", z[2], z[3], z[4] + more } or z[1] == "lane" and { "lane", z[2], z[3], z[4], z[5] + more, z[6] + more * 2 } or { "cone", z[2], z[3], z[4], z[5] + more * 7, z[6] + more }
                    if S.Inside(g, x, y) then return true end
                end
            end
        end
        for n, u in ipairs(self.units) do
            if u.lead and Bad(u, u.x, u.y, 0.3) then
                local done
                for d = 1, 60, 1.5 do
                    for k = 0, 23 do
                        local a = rad((n * 53 + (k % 2 == 0 and k or -k) * 7.5) % 360)
                        local x, y = u.x + cos(a) * d, u.y + sin(a) * d
                        local hx, hy = self:Hold(x, y)
                        if hx == x and hy == y and (x - self.boss.x) ^ 2 + (y - self.boss.y) ^ 2 > ((def.boss.size or 4) - 1) ^ 2 and not Bad(u, x, y, 1.2) then
                            seen[#seen + 1] = { id = u.id, dx = x - u.x, dy = y - u.y, from = math.max(0, math.min(w.from + 0.4, w.at - 1)), hit = math.max(0.1, w.at - 0.15), till = w.till }
                            done = true
                            break
                        end
                    end
                    if done then break end
                end
            end
        end
        self.dodges = seen
    end
end

-- Corners of a zone on the floor: a middle point and the points around it.
function S.Outline(z)
    local kind, x, y = z[1], z[2], z[3]
    local pts = {}
    if kind == "circle" then
        for i = 0, 24 do local a = rad(i * 15) pts[#pts + 1] = { x + cos(a) * z[4], y + sin(a) * z[4] } end
        return { x, y }, pts
    elseif kind == "cone" then
        for i = 0, 12 do local a = rad(z[4] - z[5] / 2 + z[5] * i / 12) pts[#pts + 1] = { x + cos(a) * z[6], y + sin(a) * z[6] } end
        return { x, y }, pts
    end
    local a, len, half = rad(z[4]), z[5], z[6] / 2
    local dx, dy, nx, ny = cos(a), sin(a), -sin(a) * half, cos(a) * half
    pts = { { x + nx, y + ny }, { x + dx * len + nx, y + dy * len + ny }, { x + dx * len - nx, y + dy * len - ny }, { x - nx, y - ny }, { x + nx, y + ny } }
    return { x + dx * len / 2, y + dy * len / 2 }, pts
end

function S.Inside(z, px, py)
    local dx, dy = px - z[2], py - z[3]
    if z[1] == "circle" then return dx * dx + dy * dy <= z[4] * z[4] end
    local a = rad(z[4])
    local along, side = dx * cos(a) + dy * sin(a), -dx * sin(a) + dy * cos(a)
    if z[1] == "lane" then return along >= 0 and along <= z[5] and math.abs(side) <= z[6] / 2 end
    local d = sqrt(dx * dx + dy * dy)
    return d <= z[6] and d > 0 and along / d >= cos(rad(z[5] / 2))
end
