-- GuildCrown announcements: a line shown in large letters in the middle of
-- the screen, with a sound, to everyone in the audience who has the addon.
--
-- Records of the "ann" collection (id = Sync.NewId()):
--   text, aud — audience, by — author, t — sent, e — shown until
-- Players who log in before `e` see it then. Written only by its author,
-- who needs the "announce" right. The guild chat copy is for players without
-- the addon.

local _, ns = ...

local N = {}
ns.Announce = N

N.COLL = "ann"
N.TTL = 12 * 3600
N.MAX = 200
local KEEP_DAYS = 7

ns.Sync.Register(N.COLL, {
    canWrite = function(author, data, old)
        if not ns.Roster.IsMember(author) then return false end
        local od = old and not old.x and old.d or nil
        if od and od.by ~= author then return false end
        if data == nil then return od ~= nil or ns.Perms.Can(author, "announce") end
        return type(data.text) == "string" and data.text ~= "" and #data.text <= N.MAX * 2
            and ns.Audience.Valid(data.aud) and data.by == author and ns.Perms.Can(author, "announce")
            and type(data.t) == "number" and type(data.e) == "number"
    end,
})

function N.CanSend()
    return ns.Perms.ICan("announce")
end

-- Recent announcements, newest first.
function N.List()
    local list = {}
    local limit = ns.Now() - KEEP_DAYS * 86400
    for id, d in ns.Sync.Each(N.COLL) do
        if d.t > limit then list[#list + 1] = { id = id, d = d } end
    end
    table.sort(list, function(a, b) return a.d.t > b.d.t end)
    return list
end

local function Trim(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[\r\n|]", " ")
    local count, cut = 0, #text
    for pos in text:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > N.MAX then
            cut = pos - 1
            break
        end
    end
    return text:sub(1, cut)
end

-- Returns ok, err.
function N.Send(text, aud, toChat)
    if not N.CanSend() then return false, "Нет права «Объявления и автошёпот»." end
    text = Trim(text)
    if text == "" then return false, "Напишите текст объявления." end
    local now = ns.Now()
    local ok, err = ns.Sync.Put(N.COLL, ns.Sync.NewId(),
        { text = text, aud = ns.Audience.Copy(aud), by = ns.PlayerName(), t = now, e = now + N.TTL })
    if not ok then return false, err end
    if toChat then
        local line = "[Объявление] " .. text
        if #line > 255 then line = line:sub(1, 252):gsub("[\192-\255][\128-\191]*$", "") end
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        if not pcall(send, line, "GUILD") then return true, "Объявление отправлено, но в чат гильдии написать не вышло." end
    end
    return true
end

---------------------------------------------------------------------------
-- Showing
---------------------------------------------------------------------------

local function Seen()
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.annSeen = GuildCrownDB.annSeen or {}
    return GuildCrownDB.annSeen
end

-- Shows announcements the player has not seen yet (and that are still on).
function N.ShowNew()
    if not ns.Roster.loaded then return end
    local me, now = ns.PlayerName(), ns.Now()
    local seen = Seen()
    local list = N.List()
    for i = #list, 1, -1 do
        local item = list[i]
        local d = item.d
        if not seen[item.id] and now < d.e and ns.Audience.Includes(d.aud, me) then
            seen[item.id] = d.e
            if not ns.IsMe(d.by) then ns.Fire("ANNOUNCE", d) end
        end
    end
    for id, e in pairs(seen) do
        if type(e) ~= "number" or e < now - KEEP_DAYS * 86400 then seen[id] = nil end
    end
end

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == N.COLL then C_Timer.After(0.5, N.ShowNew) end
end)

local loginChecked = false
ns.Listen("ROSTER", function()
    if loginChecked or not ns.Roster.loaded then return end
    loginChecked = true
    C_Timer.After(15, N.ShowNew)
end)
