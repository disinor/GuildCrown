-- GuildCrown raid notes: tactics and personal tasks.
--
-- A note ("rnote" collection, shared in the guild): { n = title, e = encounter
-- id or nil, x = text, tk = { [name] = task }, by, t }. Tasks are written as
-- lines "Имя: задача" (or "Имя - задача"); a bare first name works.
-- The leader shows a note to the raid: players with the addon get a small
-- window with the text and their own task. A note tied to a boss opens by
-- itself when that fight starts (ENCOUNTER_START).
-- Message (prefix GuildCrownN, raid/party): N { id, n, e, x, tk }.

local _, ns = ...
local Tr = ns.Tr

local N = {}
ns.Notes = N

N.COLL = "rnote"
local PREFIX = "GuildCrownN"

local function CanEdit(name)
    name = name or ns.PlayerName()
    return ns.Roster.RankIndex(name) == 0 or ns.Perms.Can(name, "raids")
end
N.CanEdit = CanEdit

function N.Valid(d)
    if type(d) ~= "table" or type(d.n) ~= "string" or #d.n == 0 or #d.n > 60 then return false end
    if type(d.x) ~= "string" or #d.x > 2000 then return false end
    if d.e ~= nil and type(d.e) ~= "number" then return false end
    if type(d.tk) ~= "table" then return false end
    local n = 0
    for name, task in pairs(d.tk) do
        n = n + 1
        if type(name) ~= "string" or #name > 60 or type(task) ~= "string" or #task > 200 then return false end
    end
    return n <= 40 and type(d.by) == "string" and type(d.t) == "number"
end

ns.Sync.Register(N.COLL, {
    canWrite = function(author, data)
        if not CanEdit(author) then return false end
        return data == nil or (data.by == author and N.Valid(data))
    end,
})

function N.List()
    local list = {}
    for id, d in ns.Sync.Each(N.COLL) do list[#list + 1] = { id = id, d = d } end
    table.sort(list, function(a, b) return a.d.n < b.d.n end)
    return list
end

function N.Get(id) return ns.Sync.Get(N.COLL, id) end

-- "Имя: задача" lines -> { [name] = task }, list of lines not understood.
function N.ParseTasks(text)
    local tasks, bad = {}, {}
    local i = 0
    for raw in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        i = i + 1
        local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" then
            local name, task = line:match("^([^:]-)%s*:%s*(.+)$")
            if not name then name, task = line:match("^(.-)%s+%-%s+(.+)$") end
            if name and name ~= "" and task then
                tasks[name] = task:sub(1, 200)
            else
                bad[#bad + 1] = i
            end
        end
    end
    return tasks, bad
end

function N.TasksText(tk)
    local names = {}
    for name in pairs(tk or {}) do names[#names + 1] = name end
    table.sort(names)
    local lines = {}
    for _, name in ipairs(names) do lines[#lines + 1] = name .. ": " .. tk[name] end
    return table.concat(lines, "\n")
end

-- fields: title, encounter, text, tasks (text). Returns ok, err, id.
function N.Save(id, fields)
    if not CanEdit() then return false, Tr["Заметки пишут глава и те, кто проводит рейды."] end
    local title = (fields.title or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if title == "" then return false, Tr["Нужно название."] end
    local tk, bad = N.ParseTasks(fields.tasks)
    if #bad > 0 then
        return false, (Tr["Не понял строки задач: %s. Пишите «Имя: задача»."]):format(table.concat(bad, ", "))
    end
    local d = { n = title:sub(1, 60), e = tonumber(fields.encounter), x = (fields.text or ""):sub(1, 2000), tk = tk,
        by = ns.PlayerName(), t = ns.Now() }
    if d.e == 0 then d.e = nil end
    if not N.Valid(d) then return false, Tr["Слишком длинно: текст до 2000 знаков, задач до 40."] end
    id = id or ns.Sync.NewId()
    local ok, err = ns.Sync.Put(N.COLL, id, d)
    return ok, err, id
end

function N.Delete(id)
    if not CanEdit() then return false, Tr["Заметки удаляют глава и те, кто проводит рейды."] end
    return ns.Sync.Delete(N.COLL, id)
end

-- The task for `name` in a task table: exact, or by first name either way.
function N.TaskFor(tk, name)
    if not tk or not name then return nil end
    if tk[name] then return tk[name] end
    for who, task in pairs(tk) do
        if ns.Loot.SameName(who, name) then return task end
    end
    return nil
end

---------------------------------------------------------------------------
-- Showing to the raid
---------------------------------------------------------------------------

local AceComm = LibStub("AceComm-3.0")
local Serializer = LibStub("AceSerializer-3.0")
local comm = {}
AceComm:Embed(comm)

function N.Send(msg) -- replaced in tests
    if not IsInGroup() then return end
    local ok, payload = pcall(Serializer.Serialize, Serializer, msg)
    if ok then comm:SendCommMessage(PREFIX, payload, IsInRaid() and "RAID" or "PARTY", nil, "NORMAL") end
end

-- Notes shown to us in this session: [id] = { n, e, x, tk, from }.
N.received = {}

function N.ShowToRaid(id)
    local d = N.Get(id)
    if not d then return false, Tr["Заметка не найдена."] end
    if not IsInGroup() then return false, Tr["Вы не в группе."] end
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") or ns.Loot.IAmLooter()) then
        return false, Tr["Показывать заметки рейду может лидер или помощник."]
    end
    N.Send({ t = "N", id = id, n = d.n, e = d.e, x = d.x, tk = d.tk })
    N.received[id] = { n = d.n, e = d.e, x = d.x, tk = d.tk, from = ns.PlayerName() }
    ns.Fire("NOTE_SHOW", id)
    return true
end

-- Leader or assistant of our group.
local function IsGroupLead(sender)
    for name, unit in pairs(ns.Loot.GroupNames()) do
        if ns.Loot.SameName(name, sender) then
            return UnitIsGroupLeader(unit) or UnitIsGroupAssistant(unit)
        end
    end
    return false
end

N.IsGroupLead = IsGroupLead

function N.Receive(msg, sender)
    sender = ns.ShortName(sender)
    if type(msg) ~= "table" or msg.t ~= "N" or not sender or ns.IsMe(sender) then return end
    if not IsGroupLead(sender) then return end
    if type(msg.id) ~= "string" or #msg.id > 64 then return end
    local d = { n = msg.n, x = msg.x, e = msg.e, tk = msg.tk, by = sender, t = ns.Now() }
    if not N.Valid(d) then return end
    N.received[msg.id] = { n = d.n, e = d.e, x = d.x, tk = d.tk, from = sender }
    ns.Fire("NOTE_SHOW", msg.id)
end

comm:RegisterComm(PREFIX, function(_, payload, distribution, sender)
    if distribution ~= "RAID" and distribution ~= "PARTY" then return end
    local ok, msg = Serializer:Deserialize(payload)
    if ok then N.Receive(msg, sender) end
end)

-- A boss fight starts: open the note shown for that boss.
ns.On("ENCOUNTER_START", function(encounterID)
    for id, r in pairs(N.received) do
        if r.e and r.e == encounterID then ns.Fire("NOTE_SHOW", id) end
    end
end)
