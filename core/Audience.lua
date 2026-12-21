-- GuildCrown audience: who a poll, event or announcement is for.
--   { k = "all" }                 — the whole guild
--   { k = "rank", r = index }     — ranks 0..index (this rank and higher)
--   { k = "static", s = id }      — the players of a static (slots and reserve)

local _, ns = ...

local A = {}
ns.Audience = A

function A.Valid(a)
    if type(a) ~= "table" then return false end
    if a.k == "all" then return true end
    if a.k == "rank" then return type(a.r) == "number" and a.r >= 0 and a.r <= 9 end
    if a.k == "static" then return type(a.s) == "string" and #a.s <= 64 end
    return false
end

-- Is guild member `name` in the audience?
function A.Includes(a, name)
    if not ns.Roster.IsMember(name) then return false end
    if not a or a.k == "all" then return true end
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

function A.Text(a)
    if not a or a.k == "all" then return "вся гильдия" end
    if a.k == "rank" then
        return ("ранг «%s» и выше"):format(ns.Roster.RankName(a.r))
    end
    if a.k == "static" then
        local d = ns.Statics.Get(a.s)
        return d and ("статик «%s»"):format(d.name) or "удалённый статик"
    end
    return "?"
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
    local items = { { value = "all", text = "Вся гильдия" } }
    local n = math.min(10, ns.Roster.NumRanks())
    for r = 0, n - 2 do
        items[#items + 1] = { value = "rank:" .. r, text = ("Ранг «%s» и выше"):format(ns.Roster.RankName(r)) }
    end
    for _, s in ipairs(ns.Statics.List()) do
        items[#items + 1] = { value = "static:" .. s.id, text = ("Статик «%s»"):format(s.d.name) }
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
    return a and { k = a.k, r = a.r, s = a.s } or { k = "all" }
end
