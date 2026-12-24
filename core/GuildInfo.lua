-- GuildCrown guild info: a long text about the guild and a list of links to copy.
--
-- Collection "ginfo", written by the ranks with the right "info", read by everyone:
--   id "about"         { text }                  the text, lines are kept
--   id Sync.NewId()    { n = name, u = address, t = created }   one link
-- A link is a record of its own, so two officers adding links do not undo each other.

local _, ns = ...
local Tr = ns.Tr

local I = { COLL = "ginfo", RIGHT = "info", TEXT_MAX = 2000, NAME_MAX = 60, URL_MAX = 250, LINKS_MAX = 40 }
ns.GuildInfo = I

local ABOUT = "about"

local function ValidUrl(u)
    return type(u) == "string" and #u >= 4 and #u <= I.URL_MAX
        and u:find("%.") ~= nil and not u:find("[%s%c|]")
end

local function ValidName(n)
    return type(n) == "string" and n ~= "" and #n <= I.NAME_MAX * 4 and not n:find("[%c|]")
end

local function Valid(id, d)
    if type(d) ~= "table" then return false end
    if id == ABOUT then
        return type(d.text) == "string" and #d.text <= I.TEXT_MAX * 4 and not d.text:find("|", 1, true)
    end
    return ValidName(d.n) and ValidUrl(d.u) and type(d.t) == "number"
end

-- openRelay: see core/Events.lua — newcomers need it most.
ns.Sync.Register(I.COLL, {
    retry = true,
    openRelay = true,
    canWrite = function(author, data, _, id)
        return ns.Roster.IsMember(author) and ns.Perms.Can(author, I.RIGHT) and (data == nil or Valid(id, data))
    end,
})

function I.CanEdit()
    return ns.Perms.ICan(I.RIGHT)
end

-- The text ("" when there is none), who changed it and when, its version.
function I.About()
    local d, rec = ns.Sync.Get(I.COLL, ABOUT)
    if not d then return "" end
    return d.text, rec.a, math.floor(rec.v / 1000), rec.v
end

-- { { id, n, u, t, by } }, the oldest first.
function I.Links()
    local list = {}
    for id, d, rec in ns.Sync.Each(I.COLL) do
        if id ~= ABOUT then list[#list + 1] = { id = id, n = d.n, u = d.u, t = d.t, by = rec.a } end
    end
    table.sort(list, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.id < b.id
    end)
    return list
end

local function Trim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function Letters(text)
    local n = 0
    for _ in text:gmatch("[^\128-\191]") do n = n + 1 end
    return n
end

local NO_RIGHT = Tr["Нет права «Информация о гильдии и ссылки»."]

function I.SetAbout(text)
    if not I.CanEdit() then return false, NO_RIGHT end
    text = Trim(tostring(text or ""):gsub("\r", ""):gsub("|", " "))
    if text == I.About() then return true end
    if Letters(text) > I.TEXT_MAX then return false, (Tr["Сократите текст до %d букв."]):format(I.TEXT_MAX) end
    return ns.Sync.Put(I.COLL, ABOUT, { text = text })
end

-- id = nil adds a link. Returns ok, err.
function I.SaveLink(id, name, url)
    if not I.CanEdit() then return false, NO_RIGHT end
    name, url = Trim(tostring(name or ""):gsub("[%c|]", " ")), Trim(url)
    if name == "" then return false, Tr["Напишите название ссылки."] end
    if Letters(name) > I.NAME_MAX then return false, (Tr["Сократите название до %d букв."]):format(I.NAME_MAX) end
    if #url > I.URL_MAX then return false, Tr["Ссылка слишком длинная."] end
    if not ValidUrl(url) then return false, Tr["Проверьте ссылку: нужен адрес с точкой, без пробелов."] end
    local old = id and ns.Sync.Get(I.COLL, id)
    if id and not old then return false, Tr["Эту ссылку уже удалили."] end
    if old and old.n == name and old.u == url then return true end
    if not id and #I.Links() >= I.LINKS_MAX then return false, (Tr["Ссылок может быть не больше %d."]):format(I.LINKS_MAX) end
    return ns.Sync.Put(I.COLL, id or ns.Sync.NewId(), { n = name, u = url, t = old and old.t or ns.Now() })
end

function I.DeleteLink(id)
    if not I.CanEdit() then return false, NO_RIGHT end
    return ns.Sync.Delete(I.COLL, id)
end
