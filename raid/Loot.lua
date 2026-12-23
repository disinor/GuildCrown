-- GuildCrown loot: the master looter puts an item up, players answer
-- (BiS / MS / upgrade / OS / pass), the looter picks the winner, the game hands
-- the item over and only then GP is charged — once per item.
--
-- Answers come three ways:
--   * players with the addon: a window with buttons (addon message to the looter);
--   * players without it: a digit in a whisper to the looter (1 BiS, 2 MS,
--     3 upgrade, 4 OS, 0 pass) — the newest open item;
--   * /roll: the roll is noted for the newest open item.
-- Order: answer, then PR (EPGP), then the roll. The looter may give the item
-- to someone else, with a reason.
--
-- Loot records ("loot" collection) keep what was given to whom, for how
-- much and from which boss. They are written by the looter.
--
-- Messages (prefix GuildCrownL, raid or party):
--   S { id, lk, gp, c = { bis, ms, up, os }, to }   looter: item is up
--   R { id, r, eq = { links } }                     player -> looter (whisper)
--   E { id, w }                                     looter: decided / given
--   X { id }                                        looter: cancelled

local _, ns = ...
local Tr = ns.Tr

local L = {}
ns.Loot = L

local P = ns.LootPrice
local PREFIX = "GuildCrownL"
L.COLL = "loot"

L.rolls = {}    -- on the looter: [id] = roll
L.incoming = {} -- on players: [id] = { id, lk, gp, c, ends, ml, answer }

local function SameName(a, b)
    if not a or not b then return false end
    return a == b or a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end
L.SameName = SameName

---------------------------------------------------------------------------
-- Loot records
---------------------------------------------------------------------------

local function CanLoot(name)
    return ns.Roster.RankIndex(name) == 0 or ns.Perms.Can(name, "epgp") or ns.Perms.Can(name, "raids")
end
L.CanLoot = CanLoot

local function Str(v, max, optional)
    if v == nil then return optional end
    return type(v) == "string" and #v <= max
end

function L.Valid(d)
    return type(d) == "table" and type(d.it) == "number" and Str(d.lk, 400) and Str(d.w, 60)
        and Str(d.by, 60) and type(d.t) == "number" and (d.st == "pending" or d.st == "given")
        and (d.r == nil or P.RESPONSE[d.r] ~= nil or d.r == "roll" or d.r == "none")
        and (d.gp == nil or (type(d.gp) == "number" and d.gp >= 0 and d.gp <= 100000))
        and Str(d.why, 120, true) and Str(d.s, 64, true) and (d.e == nil or type(d.e) == "number")
        and (d.rv == nil or type(d.rv) == "number") and Str(d.en, 60, true) and Str(d.pool, 64, true)
end

ns.Sync.Register(L.COLL, {
    retry = true,
    canWrite = function(author, data, old)
        if not CanLoot(author) then return false end
        if old and old.d and old.d.by ~= author and ns.Roster.RankIndex(author) ~= 0 then return false end
        if data == nil then return true end
        return data.by == author and L.Valid(data)
    end,
})

-- Records newest first: { id, d }.
function L.History(from, to)
    local list = {}
    for id, d in ns.Sync.Each(L.COLL) do
        if d.t >= (from or 0) and d.t <= (to or math.huge) then list[#list + 1] = { id = id, d = d } end
    end
    table.sort(list, function(a, b) return a.d.t > b.d.t end)
    return list
end

---------------------------------------------------------------------------
-- The master looter
---------------------------------------------------------------------------

-- The looter's name (full when a guild member), or nil without master loot.
function L.MasterLooter()
    local method, partyID, raidID
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        method, partyID, raidID = C_PartyInfo.GetLootMethod()
    elseif GetLootMethod then
        method, partyID, raidID = GetLootMethod()
    end
    if method ~= 2 and method ~= "master" then return nil end
    local unit
    if IsInRaid() and raidID then
        unit = "raid" .. raidID
    elseif partyID == 0 then
        return ns.PlayerName()
    elseif partyID then
        unit = "party" .. partyID
    end
    if not unit then return nil end
    local m = ns.Roster.FindUnit(unit)
    if m then return m.name end
    return ns.ShortName(GetUnitName and GetUnitName(unit, true) or UnitName(unit))
end

function L.IAmLooter()
    local ml = L.MasterLooter()
    return ml ~= nil and SameName(ml, ns.PlayerName())
end

function L.CanRun()
    return L.IAmLooter() and CanLoot(ns.PlayerName())
end

-- The group's members: { [name] = unit }, names full for guild members.
function L.GroupNames()
    local out = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local unit = "raid" .. i
            local m = ns.Roster.FindUnit(unit)
            local name = m and m.name or ns.ShortName(GetUnitName and GetUnitName(unit, true) or UnitName(unit))
            if name then out[name] = unit end
        end
    else
        out[ns.PlayerName()] = "player"
        for i = 1, 4 do
            local unit = "party" .. i
            if UnitExists(unit) then
                local m = ns.Roster.FindUnit(unit)
                local name = m and m.name or ns.ShortName(GetUnitName and GetUnitName(unit, true) or UnitName(unit))
                if name then out[name] = unit end
            end
        end
    end
    return out
end

-- A chat or addon sender as a group member's name.
function L.GroupName(sender)
    sender = ns.ShortName(sender)
    if not sender then return nil end
    for name in pairs(L.GroupNames()) do
        if SameName(name, sender) then return name end
    end
    return nil
end

---------------------------------------------------------------------------
-- Messages
---------------------------------------------------------------------------

local AceComm = LibStub("AceComm-3.0")
local Serializer = LibStub("AceSerializer-3.0")
local comm = {}
AceComm:Embed(comm)

-- Replaced in tests.
function L.Send(msg, target)
    local dist = target and "WHISPER" or (IsInRaid() and "RAID" or "PARTY")
    if not target and not IsInGroup() then return end
    local ok, payload = pcall(Serializer.Serialize, Serializer, msg)
    if ok then comm:SendCommMessage(PREFIX, payload, dist, target, "ALERT") end
end

local function Say(text)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    pcall(send, ns.FitChat(text), IsInRaid() and "RAID" or "PARTY")
end

local function Whisper(text, to)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    pcall(send, ns.FitChat(text), "WHISPER", nil, to)
end

---------------------------------------------------------------------------
-- Looter side
---------------------------------------------------------------------------

local function NewRollId()
    return ("%x%04x"):format(ns.Now(), math.random(0, 0xffff))
end

local function Costs(gp, c)
    local out = {}
    for _, r in ipairs(P.RESPONSES) do out[r.key] = P.Cost(gp, r.key, c) end
    return out
end

-- Items in the open loot window worth a roll: { slot, link, quality, info }.
function L.LootItems()
    local list = {}
    if not GetNumLootItems then return list end
    local threshold = GetLootThreshold and GetLootThreshold() or 4
    for slot = 1, GetNumLootItems() do
        local link = GetLootSlotLink(slot)
        if link then
            local _, _, _, _, quality = GetLootSlotInfo(slot)
            local info = P.Info(link)
            quality = quality or (info and info.quality) or 0
            if quality >= threshold then
                list[#list + 1] = { slot = slot, link = link, quality = quality, info = info }
            end
        end
    end
    return list
end

-- Boss of the newest kill in the running raid (within 20 minutes).
local function RecentBoss()
    local id = ns.Raids.MyActive()
    local d = id and ns.Raids.Get(id)
    if not d or not d.t0 then return nil, nil, id end
    for i = #d.k, 1, -1 do
        local k = d.k[i]
        if k[3] == 1 and ns.Now() - (d.t0 + k[2]) < 1200 then return k[1], k[4], id end
    end
    return nil, nil, id
end

L.RecentBoss = RecentBoss

-- Puts an item up. `slot` is its loot-window slot (nil: no window, given by hand).
function L.Start(link, slot, gp)
    if not CanLoot(ns.PlayerName()) then return false, Tr["Разыгрывать лут могут глава и те, у кого есть право «Проводить рейды» или «Начислять EP/GP»."] end
    local itemID = P.ItemID(link)
    if not itemID then return false, Tr["Это не предмет."] end
    for _, roll in pairs(L.rolls) do
        if roll.slot and slot and roll.slot == slot and roll.st ~= "given" and roll.st ~= "cancel" then
            return false, Tr["Этот предмет уже разыгрывается."]
        end
    end
    local c = P.Config()
    local price, src = P.Price(link)
    if gp ~= nil then price, src = tonumber(gp), "manual" end
    local id = NewRollId()
    local roll = {
        id = id, link = link, item = itemID, slot = slot, gp = price, src = src, costs = Costs(price, c),
        started = ns.Now(), ends = ns.Now() + c.timer, st = "open", resp = {}, n = 0,
    }
    roll.boss, roll.bossName, roll.session = RecentBoss()
    L.rolls[id] = roll
    L.last = id
    L.Send({ t = "S", id = id, lk = link, gp = price, c = roll.costs, to = c.timer })
    if c.announce then
        local cost = price and ("%d GP"):format(price) or Tr["цена не задана"]
        Say((Tr["[GuildCrown] Разыгрывается %s (%s), %d сек."]):format(link, cost, c.timer))
        Say(Tr["Шепните мне цифру: 1 BiS, 2 MS, 3 небольшое улучшение, 4 OS, 0 пас. Или /roll."])
    end
    ns.Fire("LOOT_CHANGED")
    return true, nil, id
end

-- Changes the price of an item that is up (the looter fixes a missing one).
function L.SetRollPrice(id, gp)
    local roll = L.rolls[id]
    gp = tonumber(gp)
    if not roll or not gp or gp < 0 then return false, Tr["Цена - число от 0."] end
    roll.gp, roll.src = math.floor(gp + 0.5), "manual"
    roll.costs = Costs(roll.gp)
    L.Send({ t = "S", id = id, lk = roll.link, gp = roll.gp, c = roll.costs, to = math.max(5, roll.ends - ns.Now()) })
    ns.Fire("LOOT_CHANGED")
    return true
end

local function Answer(id, name, r, eq)
    local roll = L.rolls[id]
    if not roll or roll.st == "given" or roll.st == "cancel" then return false end
    if not (P.RESPONSE[r] or r == "roll") then return false end
    local e = roll.resp[name]
    if not e then
        e = {}
        roll.resp[name] = e
        roll.n = roll.n + 1
    end
    if r ~= "roll" or not e.r or e.r == "roll" then e.r = r end
    if type(eq) == "table" then
        e.eq = {}
        for i = 1, math.min(2, #eq) do
            if type(eq[i]) == "string" and #eq[i] <= 400 then e.eq[#e.eq + 1] = eq[i] end
        end
    end
    e.at = ns.Now()
    ns.Fire("LOOT_CHANGED")
    return true
end
L.Answer = Answer

-- Candidates of a roll, best first: { name, r, pr, below, roll, eq, cost }.
function L.Candidates(id)
    local roll = L.rolls[id]
    if not roll then return {} end
    local pool = ns.EPGP.PoolOf(roll.session and ns.Raids.Get(roll.session))
    local minEP = ns.EPGP.Config().minEP
    local list = {}
    for name, e in pairs(roll.resp) do
        local ep, _, pr = ns.EPGP.Points(name, pool)
        list[#list + 1] = { name = name, r = e.r, pr = pr, ep = ep, below = ep < minEP, roll = e.roll, eq = e.eq,
            cost = e.r == "roll" and roll.costs.ms or roll.costs[e.r] or 0 }
    end
    local function Order(r)
        if r == "roll" then return 4.5 end
        return P.RESPONSE[r] and P.RESPONSE[r].order or 9
    end
    table.sort(list, function(a, b)
        local oa, ob = Order(a.r), Order(b.r)
        if oa ~= ob then return oa < ob end
        if a.below ~= b.below then return not a.below end
        if math.abs(a.pr - b.pr) > 1e-9 then return a.pr > b.pr end
        if (a.roll or 0) ~= (b.roll or 0) then return (a.roll or 0) > (b.roll or 0) end
        return a.name < b.name
    end)
    return list
end

-- The candidate the rules put first (nobody when all passed).
function L.Top(id)
    local c = L.Candidates(id)[1]
    if c and c.r ~= "pass" then return c.name end
    return nil
end

local function CandidateIndex(slot, name)
    if not GetMasterLootCandidate then return nil end
    for i = 1, 40 do
        local cand = GetMasterLootCandidate(slot, i)
        if cand and SameName(ns.ShortName(cand), name) then return i end
    end
    return nil
end

local function SaveRecord(roll)
    local d = {
        it = roll.item, lk = roll.link, w = roll.winner, r = roll.winR, gp = roll.charge, st = roll.st == "given" and "given" or "pending",
        by = ns.PlayerName(), t = roll.recordT or ns.Now(), why = roll.why, s = roll.session, e = roll.boss, en = roll.bossName,
        pool = roll.pool,
    }
    roll.recordT = d.t
    roll.record = roll.record or ns.Sync.NewId()
    return ns.Sync.Put(L.COLL, roll.record, d)
end

-- Confirmed: the item is the winner's. Now (and only now) GP is charged.
function L.Delivered(id)
    local roll = L.rolls[id]
    if not roll or roll.st == "given" then return false, Tr["Предмет уже выдан."] end
    if roll.st ~= "giving" then return false, Tr["Сначала выберите, кому отдать."] end
    roll.st = "given"
    local ok, err = SaveRecord(roll)
    if not ok then return false, err end
    local charged, cerr = true, nil
    if (roll.charge or 0) > 0 then
        if ns.EPGP.ICan() then
            charged, cerr = ns.EPGP.ChargeLoot(roll.record, roll.winner, roll.charge, roll.item,
                Tr["Лут: "] .. (P.Info(roll.link) and P.Info(roll.link).name or ("#" .. roll.item)), roll.pool, roll.session)
        else
            charged, cerr = false, Tr["GP не начислен: нет права «Начислять EP/GP»."]
        end
    end
    L.Send({ t = "E", id = id, w = roll.winner })
    ns.Fire("LOOT_CHANGED")
    if not charged then return false, cerr end
    return true
end

-- Gives the item to `name`. Someone other than the first in the queue needs
-- a reason. With the loot window open the game hands it over and GP follows
-- once the slot is empty; `byHand` records an item passed some other way
-- (trade) — the looter confirms it was given.
function L.Award(id, name, reason, byHand)
    local roll = L.rolls[id]
    if not roll or roll.st == "given" or roll.st == "cancel" then return false, Tr["Розыгрыш уже закрыт."] end
    if not name then return false, Tr["Выберите игрока."] end
    reason = (reason or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local top = L.Top(id)
    if top ~= name and reason == "" then
        return false, Tr["Это не первый в очереди: укажите причину, она попадёт в историю лута."]
    end
    local e = roll.resp[name]
    roll.winner, roll.winR = name, e and e.r or "none"
    roll.charge = (e and e.r ~= "pass") and (e.r == "roll" and roll.costs.ms or roll.costs[e.r]) or (roll.costs.ms or 0)
    roll.why = reason ~= "" and reason or nil
    roll.pool = ns.EPGP.PoolOf(roll.session and ns.Raids.Get(roll.session))
    if byHand then
        roll.st = "giving"
        return L.Delivered(id)
    end
    if not roll.slot then
        return false, Tr["Окно добычи закрыто: откройте добычу снова или отметьте, что передали предмет сами."]
    end
    roll.st = "giving"
    local index = CandidateIndex(roll.slot, name)
    if not index then
        roll.st = "closed"
        return false, name .. Tr[" не может получить этот предмет из окна добычи (нет в списке получателей)."]
    end
    local link = GetLootSlotLink(roll.slot)
    if link ~= roll.link then
        roll.st = "closed"
        return false, Tr["Окно добычи изменилось: откройте добычу снова."]
    end
    SaveRecord(roll)
    roll.giving = ns.Now()
    GiveMasterLoot(roll.slot, index)
    ns.Fire("LOOT_CHANGED")
    return true
end

function L.Cancel(id)
    local roll = L.rolls[id]
    if not roll or roll.st == "given" then return false, Tr["Розыгрыш уже закрыт."] end
    roll.st = "cancel"
    -- A hand-over that never happened leaves no trace in the history.
    local rec = roll.record and ns.Sync.Get(L.COLL, roll.record)
    if rec and rec.st == "pending" then ns.Sync.Delete(L.COLL, roll.record) end
    L.Send({ t = "X", id = id })
    ns.Fire("LOOT_CHANGED")
    return true
end

-- Closes rolls whose time is up; forgets old finished ones.
function L.Tick()
    local changed = false
    for id, roll in pairs(L.rolls) do
        if roll.st == "open" and ns.Now() >= roll.ends then
            roll.st = "closed"
            changed = true
        end
        if (roll.st == "given" or roll.st == "cancel") and ns.Now() - roll.started > 3600 then
            L.rolls[id] = nil
            changed = true
        end
        if roll.st == "giving" and roll.giving and ns.Now() - roll.giving > 15 then
            -- The game did not hand it over (bags full, out of range...).
            roll.st, roll.giving = "closed", nil
            roll.failed = true
            changed = true
        end
    end
    for id, inc in pairs(L.incoming) do
        if ns.Now() > inc.ends + 5 then
            L.incoming[id] = nil
            changed = true
        end
    end
    if changed then ns.Fire("LOOT_CHANGED") end
end

-- Rolls in the order they were started.
function L.Rolls()
    local list = {}
    for _, roll in pairs(L.rolls) do list[#list + 1] = roll end
    table.sort(list, function(a, b) return a.started < b.started or (a.started == b.started and a.id < b.id) end)
    return list
end

local function NewestOpen()
    local best
    for _, roll in pairs(L.rolls) do
        if (roll.st == "open" or roll.st == "closed") and (not best or roll.started > best.started) then best = roll end
    end
    return best
end

---------------------------------------------------------------------------
-- Player side
---------------------------------------------------------------------------

function L.MyEquipped(link)
    local info = P.Info(link)
    local out = {}
    for _, slot in ipairs(info and P.INV_SLOTS[info.equipLoc] or {}) do
        local l = GetInventoryItemLink("player", slot)
        if l then out[#out + 1] = l end
    end
    return out
end

function L.Respond(id, r)
    local inc = L.incoming[id]
    if not inc then return false, Tr["Розыгрыш уже закончился."] end
    if not P.RESPONSE[r] then return false end
    inc.answer = r
    L.Send({ t = "R", id = id, r = r, eq = L.MyEquipped(inc.lk) }, inc.ml)
    ns.Fire("LOOT_CHANGED")
    return true
end

function L.Incoming()
    local list = {}
    for _, inc in pairs(L.incoming) do list[#list + 1] = inc end
    table.sort(list, function(a, b) return a.ends < b.ends end)
    return list
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

local handlers = {}
L.handlers = handlers -- raid/Roll.lua adds its own

function handlers.S(msg, sender)
    local ml = L.MasterLooter()
    if not ml or not SameName(ml, sender) then return end
    if type(msg.id) ~= "string" or #msg.id > 20 or type(msg.lk) ~= "string" or #msg.lk > 400 then return end
    local to = tonumber(msg.to) or 40
    local c = {}
    for _, r in ipairs(P.RESPONSES) do c[r.key] = tonumber(type(msg.c) == "table" and msg.c[r.key]) or 0 end
    local inc = L.incoming[msg.id] or {}
    inc.id, inc.lk, inc.gp, inc.c, inc.ml = msg.id, msg.lk, tonumber(msg.gp), c, sender
    inc.ends = ns.Now() + math.max(5, math.min(300, to))
    L.incoming[msg.id] = inc
    ns.Fire("LOOT_CHANGED")
    ns.Fire("LOOT_INCOMING", msg.id)
end

function handlers.R(msg, sender)
    local roll = type(msg.id) == "string" and L.rolls[msg.id]
    if not roll then return end
    local name = L.GroupName(sender)
    if not name then return end
    Answer(msg.id, name, msg.r, msg.eq)
end

function handlers.E(msg, sender)
    local inc = type(msg.id) == "string" and L.incoming[msg.id]
    if not inc or not SameName(inc.ml, sender) then return end
    inc.winner = type(msg.w) == "string" and msg.w or nil
    inc.ends = math.min(inc.ends, ns.Now())
    ns.Fire("LOOT_CHANGED")
end

function handlers.X(msg, sender)
    local inc = type(msg.id) == "string" and L.incoming[msg.id]
    if not inc or not SameName(inc.ml, sender) then return end
    L.incoming[msg.id] = nil
    ns.Fire("LOOT_CHANGED")
end

function L.Receive(msg, sender)
    sender = ns.ShortName(sender)
    if type(msg) ~= "table" or not sender or ns.IsMe(sender) then return end
    local h = handlers[msg.t]
    if h then h(msg, sender) end
end

comm:RegisterComm(PREFIX, function(_, payload, distribution, sender)
    if distribution ~= "RAID" and distribution ~= "PARTY" and distribution ~= "WHISPER" then return end
    local ok, msg = Serializer:Deserialize(payload)
    if ok then L.Receive(msg, sender) end
end)

-- Whispered answers from players without the addon.
local WORDS = {
    ["1"] = "bis", ["2"] = "ms", ["3"] = "up", ["4"] = "os", ["0"] = "pass",
    bis = "bis", ["бис"] = "bis", ms = "ms", ["мс"] = "ms", up = "up", ["ап"] = "up",
    os = "os", ["ос"] = "os", pass = "pass", ["пас"] = "pass",
}

function L.OnWhisper(text, sender, lineID, guid)
    local roll = NewestOpen()
    if not roll or type(text) ~= "string" then return false end
    local word = ns.Lower(text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("[%.!%)]$", ""))
    local r = WORDS[word]
    if not r then return false end
    if ns.Whisper and ns.Whisper.Check(text, sender, lineID, guid) then return false end
    local name = L.GroupName(sender)
    if not name then return false end
    if Answer(roll.id, name, r) then
        Whisper((Tr["Принято: %s на %s."]):format(P.RESPONSE[r].long, roll.link), sender)
        return true
    end
    return false
end

ns.On("CHAT_MSG_WHISPER", function(text, sender, _, _, _, _, _, _, _, _, lineID, guid)
    L.OnWhisper(text, sender, lineID, guid)
end)

-- "%s выбрасывает %d (%d-%d)" from the client's own text.
local function RollPattern()
    local s = RANDOM_ROLL_RESULT or Tr["%s выбрасывает %d (%d-%d)"]
    s = s:gsub("%%%d%$", "%%")
    s = s:gsub("([%(%)%.%-%+%[%]%?%*%^%$])", "%%%1")
    s = s:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    return "^" .. s .. "$"
end
L.RollPattern = RollPattern

function L.OnSystem(text)
    if ns.Roll.Open() then return end -- a plain roll is on: raid/Roll.lua counts it
    local roll = NewestOpen()
    if not roll or type(text) ~= "string" then return end
    local who, value, lo, hi = text:match(RollPattern())
    value, lo, hi = tonumber(value), tonumber(lo), tonumber(hi)
    if not who or not value or lo ~= 1 or hi ~= 100 then return end
    local name = L.GroupName(who)
    if not name then return end
    local e = roll.resp[name]
    if e and e.roll then return end -- the first roll counts
    Answer(roll.id, name, "roll")
    roll.resp[name].roll = value
    ns.Fire("LOOT_CHANGED")
end

ns.On("CHAT_MSG_SYSTEM", function(text) L.OnSystem(text) end)

-- The game emptied a loot slot: the item went to the winner.
ns.On("LOOT_SLOT_CLEARED", function(slot)
    for id, roll in pairs(L.rolls) do
        if roll.st == "giving" and roll.slot == slot then
            local ok, err = L.Delivered(id)
            if not ok and err then ns.Print(err) end
        end
    end
end)

-- The window opened again: items still up find their slots by link.
ns.On("LOOT_OPENED", function()
    local used = {}
    for _, roll in pairs(L.rolls) do if roll.slot then used[roll.slot] = true end end
    for _, roll in pairs(L.rolls) do
        if not roll.slot and roll.st ~= "given" and roll.st ~= "cancel" then
            for _, item in ipairs(L.LootItems()) do
                if item.link == roll.link and not used[item.slot] then
                    roll.slot, used[item.slot] = item.slot, true
                    break
                end
            end
        end
    end
    ns.Fire("LOOT_CHANGED")
    ns.Fire("LOOT_WINDOW")
end)

-- Slots are numbered per window: a closed window ends "giving" that never happened.
ns.On("LOOT_CLOSED", function()
    for _, roll in pairs(L.rolls) do
        if roll.st == "giving" then
            roll.st, roll.giving, roll.failed = "closed", nil, true
        end
        if roll.st ~= "given" and roll.st ~= "cancel" then roll.slot = nil end
    end
    ns.Fire("LOOT_CHANGED")
end)

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(1, function() L.Tick() end)
end
