-- GuildCrown announcements: a line shown in large letters in the middle of
-- the screen, with a sound, to everyone in the audience who has the addon.
--
-- Records of the "ann" collection (id = Sync.NewId()):
--   text, aud — audience, by — author, t — sent, e — shown until
-- Players who log in before `e` see it then. Written only by its author,
-- who needs the "announce" right.
--   f  — nil: everyone | "with" / "without": only players with / without the
--        addon.  ch — "guild" | "pm" | nil: also written to guild chat / in
--        whispers.
-- Players without the addon get only the chat line. A "without" record has
-- e = t, so no copy (older versions included) opens a window for it; it is
-- kept for the list of last announcements. Guild chat cannot be filtered: the
-- whole guild sees that line. Whispers go to members who are online, one at a
-- time, except those who told the auto-whisper never to write.

local _, ns = ...
local Tr = ns.Tr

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

-- Who gets a whisper: names, and how many were left out for opting out.
function N.Recipients(aud, filter)
    local list, out = {}, 0
    for _, m in ipairs(ns.Audience.Members(aud)) do
        if m.online and not ns.IsMe(m.name) then
            local has = ns.AddonUsers.Uses(m.name)
            if not filter or (filter == "with") == has then
                local log = ns.Whisper.Log(m.name)
                if log and log.out then out = out + 1 else list[#list + 1] = m.name end
            end
        end
    end
    return list, out
end

local WHISPER_GAP = 2 -- seconds between whispers, so the game does not take them for spam
local queue, sentTo = {}, 0

function N.Waiting()
    return #queue
end

-- Sends the next whisper of the queue.
function N.Tick()
    local item = table.remove(queue, 1)
    if not item then return end
    if ns.Roster.IsOnline(item.to) then
        if not ns.Whisper.SendWhisper(item.to, item.text) then
            queue = {}
            ns.Print((Tr["рассылка объявления остановлена: игра не дала отправить ЛС. Успели получить: %d."]):format(sentTo))
            sentTo = 0
            ns.Fire("ANNOUNCE_QUEUE")
            return
        end
        if item.last then sentTo = sentTo + 1 end
    end
    if #queue == 0 then
        ns.Print((Tr["объявление разослано в ЛС, игроков: %d."]):format(sentTo))
        sentTo = 0
    end
    ns.Fire("ANNOUNCE_QUEUE")
end
C_Timer.NewTicker(WHISPER_GAP, function() N.Tick() end)

-- channel: "guild" | "pm" | nil (only the window);  filter: "with" | "without" | nil.
-- Returns ok, err.
function N.Send(text, aud, channel, filter)
    if not N.CanSend() then return false, Tr["Нет права «Объявления и автошёпот»."] end
    text = Trim(text)
    if text == "" then return false, Tr["Напишите текст объявления."] end
    if filter == "without" and not channel then
        return false, Tr["У игроков без GuildCrown окна нет: выберите чат гильдии или ЛС."]
    end
    local names = channel == "pm" and N.Recipients(aud, filter) or {}
    if channel == "pm" and #names == 0 and filter == "without" then
        return false, Tr["Сейчас в сети нет подходящих игроков без GuildCrown."]
    end
    local now = ns.Now()
    local ok, err = ns.Sync.Put(N.COLL, ns.Sync.NewId(),
        { text = text, aud = ns.Audience.Copy(aud), by = ns.PlayerName(), t = now,
            e = filter == "without" and now or now + N.TTL, f = filter, ch = channel })
    if not ok then return false, err end
    if channel == "pm" then
        local lines = ns.SplitChat(("[%s] %s"):format(ns.GuildName() or Tr["Гильдия"], text), 3)
        for _, name in ipairs(names) do
            for i, line in ipairs(lines) do
                queue[#queue + 1] = { to = name, text = line, last = i == #lines }
            end
        end
        ns.Fire("ANNOUNCE_QUEUE")
    elseif channel == "guild" then
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        for _, line in ipairs(ns.SplitChat(Tr["[Объявление] "] .. text, 3)) do
            if not pcall(send, line, "GUILD") then return true, Tr["Объявление отправлено, но в чат гильдии написать не вышло."] end
        end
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
            ns.Fire("ANNOUNCE", d) -- the author too: so they see what the guild sees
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
