-- GuildCrown audience: who a poll, event or announcement is for.
--   { k = "all" }                 — the whole guild
--   { k = "rank", r = index }     — ranks 0..index (this rank and higher)
--   { k = "static", s = id }      — the players of a static (slots and reserve)
-- Any of them may also have  lo = level  (this level and higher) and / or
-- hi = level  (this level and lower), and  gs = score: players known to have a
-- lower gear score are left out, those whose score nobody knows are not.
--   c = "MAGE,PRIEST"  — only these classes (copies older than 1.45.0 ignore it)

local _, ns = ...
local Tr = ns.Tr

local A = {}
ns.Audience = A

A.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

function A.ClassName(classFile)
    return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile] or classFile
end

-- { MAGE = true, ... } -> the `c` field; nil when none or all are chosen.
function A.ClassField(set)
    local list = {}
    for _, cf in ipairs(A.CLASSES) do
        if set[cf] then list[#list + 1] = cf end
    end
    if #list > 0 and #list < #A.CLASSES then return table.concat(list, ",") end
end

-- "Маг, Жрец" for the `c` field.
function A.ClassText(c)
    local names = {}
    for cf in c:gmatch("[^,]+") do names[#names + 1] = A.ClassName(cf) end
    return table.concat(names, ", ")
end

local function HasClass(c, classFile)
    return classFile ~= nil and ("," .. c .. ","):find("," .. classFile .. ",", 1, true) ~= nil
end

local function ValidLevel(v)
    return v == nil or (type(v) == "number" and v % 1 == 0 and v >= 1 and v <= 100)
end

function A.Valid(a)
    if type(a) ~= "table" then return false end
    if a.gs ~= nil and (type(a.gs) ~= "number" or a.gs % 1 ~= 0 or a.gs < 1 or a.gs > 99999) then return false end
    if not ValidLevel(a.lo) or not ValidLevel(a.hi) then return false end
    if a.c ~= nil and (type(a.c) ~= "string" or #a.c > 100 or not a.c:find("^[A-Z,]+$")) then return false end
    if a.k == "all" then return true end
    if a.k == "rank" then return type(a.r) == "number" and a.r >= 0 and a.r <= 9 end
    if a.k == "static" then return type(a.s) == "string" and #a.s <= 64 end
    return false
end

-- Is guild member `name` in the audience?
function A.Includes(a, name)
    if not ns.Roster.IsMember(name) then return false end
    if not a then return true end
    if a.lo or a.hi then
        local level = ns.Roster.Get(name).level
        if level < (a.lo or 0) or level > (a.hi or 1000) then return false end
    end
    if a.c and not HasClass(a.c, ns.Roster.Get(name).classFile) then return false end
    if a.gs then
        local score = ns.GS.Get(name)
        if score and score > 0 and score < a.gs then return false end
    end
    if a.k == "all" then return true end
    if a.k == "rank" then
        local r = ns.Roster.RankIndex(name)
        return r ~= nil and r <= a.r
    end
    if a.k == "static" then
        local d = ns.Statics.Get(a.s)
        return d ~= nil and ns.Statics.Find(d, name) ~= nil
    end
    return false
end

-- Why guild member `name` is not in the audience, for that player to read; nil
-- when they are.
function A.WhyNot(a, name)
    if A.Includes(a, name) then return nil end
    local m = ns.Roster.Get(name)
    if not m then return Tr["вы не в гильдии"] end
    local why = {}
    if a.lo and m.level < a.lo then why[#why + 1] = (Tr["ваш уровень %d, нужен от %d"]):format(m.level, a.lo) end
    if a.hi and m.level > a.hi then why[#why + 1] = (Tr["ваш уровень %d, нужен до %d"]):format(m.level, a.hi) end
    if a.gs then
        local score = ns.GS.Get(name)
        if score and score > 0 and score < a.gs then why[#why + 1] = (Tr["ваш ГС %d, нужен от %d"]):format(score, a.gs) end
    end
    if a.c and not HasClass(a.c, m.classFile) then why[#why + 1] = (Tr["нужны классы: %s"]):format(A.ClassText(a.c)) end
    if a.k == "rank" and (ns.Roster.RankIndex(name) or 99) > a.r then
        why[#why + 1] = (Tr["нужен ранг «%s» или выше"]):format(ns.Roster.RankName(a.r))
    end
    if a.k == "static" then
        local d = ns.Statics.Get(a.s)
        if not d then why[#why + 1] = Tr["только для удалённого статика"]
        elseif not ns.Statics.Find(d, name) then why[#why + 1] = (Tr["только для состава статика «%s»"]):format(d.name) end
    end
    return table.concat(why, "; ")
end

local function BaseText(a)
    if not a or a.k == "all" then return Tr["вся гильдия"] end
    if a.k == "rank" then
        return (Tr["ранг «%s» и выше"]):format(ns.Roster.RankName(a.r))
    end
    if a.k == "static" then
        local d = ns.Statics.Get(a.s)
        return d and (Tr["статик «%s»"]):format(d.name) or Tr["удалённый статик"]
    end
    return "?"
end

function A.Text(a)
    local text = BaseText(a)
    if a and a.lo then text = (Tr["%s, от %d ур."]):format(text, a.lo) end
    if a and a.hi then text = (Tr["%s, до %d ур."]):format(text, a.hi) end
    if a and a.gs then text = (Tr["%s, ГС от %d"]):format(text, a.gs) end
    if a and a.c then text = (Tr["%s, классы: %s"]):format(text, A.ClassText(a.c)) end
    return text
end

-- "от 60 ур., ГС от 300": what a player must have, or nil.
function A.NeedText(a)
    local parts = {}
    if a and a.lo then parts[#parts + 1] = (Tr["от %d ур."]):format(a.lo) end
    if a and a.hi then parts[#parts + 1] = (Tr["до %d ур."]):format(a.hi) end
    if a and a.gs then parts[#parts + 1] = (Tr["ГС от %d"]):format(a.gs) end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

-- Roster members in the audience.
function A.Members(a)
    local list = {}
    for _, m in ipairs(ns.Roster.list) do
        if A.Includes(a, m.name) then list[#list + 1] = m end
    end
    return list
end

-- Drop-down items: the value is a string, see A.FromValue.
function A.Items()
    local items = { { value = "all", text = Tr["Вся гильдия"] } }
    local n = math.min(10, ns.Roster.NumRanks())
    for r = 0, n - 2 do
        items[#items + 1] = { value = "rank:" .. r, text = (Tr["Ранг «%s» и выше"]):format(ns.Roster.RankName(r)) }
    end
    for _, s in ipairs(ns.Statics.List()) do
        items[#items + 1] = { value = "static:" .. s.id, text = (Tr["Статик «%s»"]):format(s.d.name) }
    end
    return items
end

function A.ToValue(a)
    if not a or a.k == "all" then return "all" end
    if a.k == "rank" then return "rank:" .. a.r end
    return "static:" .. a.s
end

function A.FromValue(v)
    if type(v) ~= "string" or v == "all" then return { k = "all" } end
    local r = v:match("^rank:(%d+)$")
    if r then return { k = "rank", r = tonumber(r) } end
    local s = v:match("^static:(.+)$")
    if s then return { k = "static", s = s } end
    return { k = "all" }
end

function A.Copy(a)
    return a and { k = a.k, r = a.r, s = a.s, lo = a.lo, hi = a.hi, gs = a.gs, c = a.c } or { k = "all" }
end
