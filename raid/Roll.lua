-- GuildCrown rolls: an item is put up, everyone who wants it rolls /roll 1-100,
-- the highest roll gets it. No EP/GP here: that is raid/Loot.lua.
--
-- The roll itself is the game's: the button of the addon does the same as /roll,
-- and the result is read from the game's own line, so nobody can make it up.
-- One item at a time, because that line does not say what the roll is for.
--
-- Handing over: from the loot window when the player is the master looter, otherwise
-- by a trade from the bags. The item is put into the trade when the winner is the
-- other side; both still press "Trade" themselves.
--
-- Messages (prefix GuildCrownL, see raid/Loot.lua; older versions ignore them):
--   RS { id, lk, to, o = { names } }   item is up; o: only these may roll (a tie)
--   RA { id, sp, p }                   player -> starter (whisper): spec, p = pass
--   RE { id, w }                       winner chosen
--   RX { id }                          cancelled

local _, ns = ...
local Tr = ns.Tr
local L = ns.Loot
local P = ns.LootPrice

local R = {}
ns.Roll = R

R.rolls = {}    -- of the starter: [id] = { id, link, item, ends, st, resp = { [name] = { value, pass, at } }, winner, ... }
R.incoming = {} -- of the players: [id] = { id, lk, ends, from, value, pass, winner }
-- st: open -> closed -> giving -> given, or cancel

local function Changed() ns.Fire("ROLL_CHANGED") end

local function Say(text)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    pcall(send, ns.FitChat(text), IsInRaid() and "RAID" or "PARTY")
end

---------------------------------------------------------------------------
-- Who
---------------------------------------------------------------------------

-- A name from the chat as a group member's: name, unit. Nil when two members fit.
local function Find(sender)
    sender = ns.ShortName(sender)
    if not sender then return nil end
    local names = L.GroupNames()
    if names[sender] then return sender, names[sender] end
    local found, unit
    for name, u in pairs(names) do
        if L.SameName(name, sender) then
            if found then return nil, nil, true end
            found, unit = name, u
        end
    end
    return found, unit
end

-- In a raid the leader, the assistants and the master looter; in a party anyone.
function R.MayStart(name)
    if not IsInGroup() then return false end
    if not IsInRaid() then return true end
    local ml = L.MasterLooter()
    if ml and L.SameName(ml, name) then return true end
    local _, unit = Find(name)
    if not unit then return false end
    return (UnitIsGroupLeader(unit) or UnitIsGroupAssistant(unit)) and true or false
end

---------------------------------------------------------------------------
-- The starter's side
---------------------------------------------------------------------------

function R.Open()
    for _, roll in pairs(R.rolls) do if roll.st == "open" then return roll end end
end

-- Puts an item up. only: names who may roll, nil = everyone.
function R.Start(link, only)
    local id = P.ItemID(link)
    if not id or not tostring(link):find("item:") then return false, Tr["Вставьте предмет: перетащите его в поле или сделайте Shift+клик."] end
    if not IsInGroup() then return false, Tr["Вы не в группе: разыгрывать не с кем."] end
    if not R.MayStart(ns.PlayerName()) then
        return false, Tr["В рейде ролл объявляют лидер, помощники и мастер-лутер."]
    end
    if R.Open() then return false, Tr["Уже идёт другой ролл: дождитесь конца или нажмите «Стоп»."] end
    if not tostring(link):find("|H") then
        local info = P.Info(id)
        if not info or not info.link then return false, Tr["Игра ещё не загрузила предмет, попробуйте ещё раз."] end
        link = info.link
    end
    local to = P.Config().timer
    local roll = {
        id = ("r%x%04x"):format(ns.Now(), math.random(0, 0xffff)), link = link, item = id,
        started = ns.Now(), ends = ns.Now() + to, st = "open", resp = {}, only = only,
    }
    R.count = (R.count or 0) + 1
    roll.n = R.count
    R.rolls[roll.id] = roll
    L.Send({ t = "RS", id = roll.id, lk = link, to = to, o = only })
    if only then
        Say((Tr["[GuildCrown] Переролл на %s: %s. Напишите /roll, %d сек."]):format(link, table.concat(only, ", "), to))
    else
        Say((Tr["[GuildCrown] Ролл на %s! Кому нужно, напишите /roll, %d сек."]):format(link, to))
    end
    Changed()
    return true, nil, roll.id
end

-- Everyone who answered, the highest roll first, those who passed last:
-- { name, unit, value, pass, class, spec, tie }
function R.Candidates(id)
    local roll = R.rolls[id]
    if not roll then return {} end
    local units, list = L.GroupNames(), {}
    for name, e in pairs(roll.resp) do
        local unit = units[name]
        local m = ns.Roster.Get(name)
        local class = unit and select(2, UnitClass(unit)) or m and m.classFile or e.class
        e.class = class
        e.spec = ns.Spec.Of(name, unit) or e.spec
        list[#list + 1] = { name = name, unit = unit, value = e.value, pass = e.value == nil, class = class, spec = e.spec, at = e.at }
    end
    table.sort(list, function(a, b)
        if a.pass ~= b.pass then return b.pass end
        if (a.value or 0) ~= (b.value or 0) then return (a.value or 0) > (b.value or 0) end
        return a.name < b.name
    end)
    for _, c in ipairs(list) do c.tie = not c.pass and list[2] and c.value == list[1].value and list[2].value == c.value or false end
    return list
end

-- The highest roll: name, or nil and the names of a tie.
function R.Top(id)
    local list = R.Candidates(id)
    if not list[1] or list[1].pass then return nil end
    if not list[1].tie then return list[1].name end
    local names = {}
    for _, c in ipairs(list) do if c.tie then names[#names + 1] = c.name end end
    return nil, names
end

-- No more rolls; the result goes to the chat.
function R.Stop(id)
    local roll = R.rolls[id]
    if not roll or roll.st ~= "open" then return false end
    roll.st = "closed"
    roll.ends = math.min(roll.ends, ns.Now())
    local best = {}
    for _, c in ipairs(R.Candidates(id)) do
        if not c.pass and #best < 3 then best[#best + 1] = c.name .. " " .. c.value end
    end
    if #best == 0 then
        Say((Tr["[GuildCrown] Ролл на %s окончен: никто не бросил."]):format(roll.link))
    else
        local _, tie = R.Top(id)
        Say((Tr["[GuildCrown] Ролл на %s окончен: %s"]):format(roll.link, table.concat(best, ", ")) .. (tie and Tr[" (ничья)"] or ""))
    end
    Changed()
    return true
end

function R.Cancel(id)
    local roll = R.rolls[id]
    if not roll or roll.st == "given" or roll.st == "cancel" then return false, Tr["Розыгрыш уже закрыт."] end
    if roll.st == "open" then Say((Tr["[GuildCrown] Ролл на %s отменён."]):format(roll.link)) end
    roll.st = "cancel"
    L.Send({ t = "RX", id = id })
    Changed()
    return true
end

-- The same item again: among the tied ones, or everyone when there was no tie.
function R.Again(id)
    local roll = R.rolls[id]
    if not roll or roll.st ~= "closed" then return false, Tr["Сначала закончите ролл."] end
    local _, tie = R.Top(id)
    local ok, err, new = R.Start(roll.link, tie)
    if not ok then return false, err end
    roll.st = "cancel"
    L.Send({ t = "RX", id = id })
    Changed()
    return true, nil, new
end

-- The rolls, the newest first; cancelled ones are not shown.
function R.List()
    local list = {}
    for _, roll in pairs(R.rolls) do if roll.st ~= "cancel" then list[#list + 1] = roll end end
    table.sort(list, function(a, b) return a.n > b.n end)
    return list
end

---------------------------------------------------------------------------
-- Handing over
---------------------------------------------------------------------------

local function LootSlot(link)
    if not GetNumLootItems or not L.IAmLooter() then return nil end
    for slot = 1, GetNumLootItems() do
        if GetLootSlotLink(slot) == link then return slot end
    end
end

-- The item in the bags: bag, slot. The very same link first, then the same item.
-- used: places already taken, { ["bag:slot"] = true }.
local function BagSlot(roll, used)
    local C = C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return nil end
    local bag2, slot2
    for bag = 0, 4 do
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do
            local info = C.GetContainerItemInfo(bag, slot)
            if info and info.itemID == roll.item and not info.isLocked and not (used and used[bag .. ":" .. slot]) then
                if info.hyperlink == roll.link then return bag, slot end
                bag2, slot2 = bag2 or bag, slot2 or slot
            end
        end
    end
    return bag2, slot2
end

local function Record(roll)
    if not ns.Roster.IsMember(roll.winner) or not L.CanLoot(ns.PlayerName()) then return end
    local e = roll.resp[roll.winner]
    local boss, bossName, session = L.RecentBoss()
    ns.Sync.Put(L.COLL, ns.Sync.NewId(), {
        it = roll.item, lk = roll.link, w = roll.winner, r = "roll", rv = e and e.value, gp = 0, st = "given",
        by = ns.PlayerName(), t = ns.Now(), s = session, e = boss, en = bossName,
    })
end

local function Given(roll)
    if roll.st == "given" then return end
    roll.st, roll.how, roll.since = "given", nil, nil
    Record(roll)
    Changed()
end

local function Choose(roll, name)
    if roll.winner == name then return end
    roll.winner = name
    local e = roll.resp[name]
    Say((Tr["[GuildCrown] %s получает %s (ролл %d)."]):format(name, roll.link, e and e.value or 0))
    L.Send({ t = "RE", id = roll.id, w = name })
end

local function CandidateIndex(slot, name)
    for i = 1, 40 do
        local cand = GetMasterLootCandidate and GetMasterLootCandidate(slot, i)
        if cand and L.SameName(ns.ShortName(cand), name) then return i end
    end
end

-- Gives the item to `name`. Must run in a click: the game opens a trade only then.
-- Returns ok, text (an error, or what to do next).
function R.Give(id, name)
    local roll = R.rolls[id]
    if not roll or roll.st == "given" or roll.st == "cancel" then return false, Tr["Розыгрыш уже закрыт."] end
    if roll.st == "open" then return false, Tr["Ролл ещё идёт: дождитесь конца или нажмите «Стоп»."] end
    if roll.how == "loot" then return false, Tr["Предмет уже передаётся."] end
    local e = roll.resp[name]
    if not e or not e.value then return false, Tr["Этот игрок не бросал ролл."] end

    local slot = LootSlot(roll.link)
    if slot then
        local index = CandidateIndex(slot, name)
        if not index then
            return false, name .. Tr[" не может получить этот предмет из окна добычи (нет в списке получателей)."]
        end
        Choose(roll, name)
        roll.st, roll.how, roll.slot, roll.since = "giving", "loot", slot, ns.Now()
        GiveMasterLoot(slot, index)
        Changed()
        return true, Tr["Отдаю из окна добычи."]
    end

    if not BagSlot(roll) then
        return false, Tr["Предмета нет ни в ваших сумках, ни в окне добычи. Если он уже у игрока, нажмите «Уже передал»."]
    end
    if ns.IsMe(name) then
        Choose(roll, name)
        Given(roll)
        return true, Tr["Предмет остаётся у вас."]
    end
    Choose(roll, name)
    roll.st, roll.how = "giving", "trade"
    Changed()
    local unit = L.GroupNames()[name]
    local near = unit and (not CheckInteractDistance or CheckInteractDistance(unit, 2))
    if not near or not InitiateTrade then
        return true, (Tr["%s далеко. Подойдите и нажмите «Передать» ещё раз или откройте обмен сами: предмет ляжет в него."]):format(name)
    end
    pcall(InitiateTrade, unit)
    return true, Tr["Открываю обмен: предмет ляжет в него сам, останется подтвердить."]
end

-- The item got to the player some other way.
function R.MarkGiven(id, name)
    local roll = R.rolls[id]
    if not roll or roll.st ~= "closed" and roll.st ~= "giving" then return false, Tr["Розыгрыш уже закрыт."] end
    if not name or not roll.resp[name] or not roll.resp[name].value then return false, Tr["Выберите игрока."] end
    Choose(roll, name)
    Given(roll)
    return true
end

-- Trade ---------------------------------------------------------------------

local trade -- { who, items = { [itemID] = count } } of the trade that is open or has just closed

-- Rolls whose winner waits for a trade.
local function Waiting(name)
    local list = {}
    for _, roll in pairs(R.rolls) do
        if roll.st == "giving" and roll.how == "trade" and roll.winner == name then list[#list + 1] = roll end
    end
    table.sort(list, function(a, b) return a.n < b.n end)
    return list
end

local function Partner()
    local guid = UnitGUID and UnitGUID("npc")
    if type(guid) == "string" and not (issecretvalue and issecretvalue(guid)) then
        for name, unit in pairs(L.GroupNames()) do
            if UnitGUID(unit) == guid then return name end
        end
    end
    local who = GetUnitName and GetUnitName("npc", true) or UnitName("npc")
    if type(who) ~= "string" or (issecretvalue and issecretvalue(who)) then return nil end
    return (Find(who))
end

local function InTrade()
    local items = {}
    for i = 1, 6 do
        local id = P.ItemID(GetTradePlayerItemLink and GetTradePlayerItemLink(i))
        if id then items[id] = (items[id] or 0) + 1 end
    end
    return items
end

ns.On("TRADE_SHOW", function()
    trade = nil
    local who = Partner()
    local list = who and Waiting(who) or {}
    if #list == 0 then return end
    trade = { who = who, items = {} }
    if InCombatLockdown and InCombatLockdown() then return end
    local C, used = C_Container, {}
    for i = 1, math.min(6, #list) do
        local bag, slot = BagSlot(list[i], used)
        if bag and C.PickupContainerItem and ClickTradeButton then
            used[bag .. ":" .. slot] = true
            ClearCursor()
            C.PickupContainerItem(bag, slot)
            ClickTradeButton(i)
            ClearCursor()
        end
    end
    C_Timer.After(1.5, function()
        if trade and trade.who == who and not trade.closed and next(InTrade()) == nil then
            ns.Print((Tr["Положите предмет в обмен сами: %s"]):format(list[1].link))
        end
    end)
end)

-- What lies in the trade once a side has agreed is what will change hands.
ns.On("TRADE_ACCEPT_UPDATE", function(mine, theirs)
    if trade and (mine == 1 or theirs == 1) then trade.items = InTrade() end
end)

ns.On("TRADE_CLOSED", function()
    if trade then trade.closed = true end
end)

-- The game says "Trade complete" before or after the window closes.
ns.On("UI_INFO_MESSAGE", function(kind, text)
    if not trade or type(text or kind) ~= "string" or (issecretvalue and issecretvalue(text or kind)) then return end
    if not ERR_TRADE_COMPLETE or (text or kind) ~= ERR_TRADE_COMPLETE then return end
    local done = trade
    trade = nil
    for _, roll in ipairs(Waiting(done.who)) do
        if (done.items[roll.item] or 0) > 0 then
            done.items[roll.item] = done.items[roll.item] - 1
            Given(roll)
        end
    end
end)

-- Master loot ---------------------------------------------------------------

local function LootFailed(roll)
    roll.st, roll.how, roll.slot, roll.since = "closed", nil, nil, nil
    roll.failed = true
end

ns.On("LOOT_SLOT_CLEARED", function(slot)
    for _, roll in pairs(R.rolls) do
        if roll.how == "loot" and roll.slot == slot then
            roll.failed = nil
            Given(roll)
        end
    end
end)

ns.On("LOOT_CLOSED", function()
    for _, roll in pairs(R.rolls) do if roll.how == "loot" then LootFailed(roll) end end
    Changed()
end)

---------------------------------------------------------------------------
-- The players' side
---------------------------------------------------------------------------

function R.Incoming()
    local best
    for _, inc in pairs(R.incoming) do if not best or inc.at > best.at then best = inc end end
    return best
end

local function Tell(inc, pass)
    L.Send({ t = "RA", id = inc.id, sp = ns.Spec.Own(), p = pass }, inc.from)
end

-- The same as typing /roll.
function R.DoRoll()
    if RandomRoll then RandomRoll(1, 100) end
end

function R.Pass(id)
    local inc = R.incoming[id]
    if not inc or inc.value then return end
    inc.pass = true
    Tell(inc, true)
    Changed()
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

local H = L.handlers

function H.RS(msg, sender)
    if type(msg.id) ~= "string" or #msg.id > 20 or type(msg.lk) ~= "string" or #msg.lk > 400 or not P.ItemID(msg.lk) then return end
    if not Find(sender) or not R.MayStart(sender) then return end
    if type(msg.o) == "table" then
        local mine = false
        for _, name in ipairs(msg.o) do mine = mine or type(name) == "string" and ns.IsMe(name) end
        if not mine then return end
    end
    R.incoming[msg.id] = { id = msg.id, lk = msg.lk, from = sender, at = GetTime(),
        ends = ns.Now() + math.max(5, math.min(300, tonumber(msg.to) or 40)) }
    Changed()
    ns.Fire("ROLL_INCOMING", msg.id)
end

function H.RA(msg, sender)
    local roll = type(msg.id) == "string" and R.rolls[msg.id]
    local name = roll and Find(sender)
    if not name then return end
    ns.Spec.Tell(sender, msg.sp)
    if msg.p and roll.st == "open" and not roll.resp[name] then roll.resp[name] = { pass = true, at = ns.Now() } end
    Changed()
end

function H.RE(msg, sender)
    local inc = type(msg.id) == "string" and R.incoming[msg.id]
    if not inc or not L.SameName(inc.from, sender) or type(msg.w) ~= "string" then return end
    inc.winner = msg.w:sub(1, 60)
    inc.gone = ns.Now() + 10
    Changed()
end

function H.RX(msg, sender)
    local inc = type(msg.id) == "string" and R.incoming[msg.id]
    if not inc or not L.SameName(inc.from, sender) then return end
    R.incoming[msg.id] = nil
    Changed()
end

function R.OnSystem(text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return end
    local roll, inc = R.Open(), R.Incoming()
    if not roll and not inc then return end
    local who, value, lo, hi = text:match(L.RollPattern())
    value = tonumber(value)
    if not who or not value or tonumber(lo) ~= 1 or tonumber(hi) ~= 100 then return end
    local name, _, two = Find(who)
    if two and roll then
        ns.Print((Tr["Бросок %s (%d) не засчитан: в группе два игрока с таким именем."]):format(who, value))
    end
    if not name then return end
    if inc and ns.IsMe(name) and not inc.value and not inc.winner and ns.Now() <= inc.ends then
        inc.value, inc.pass = value, nil
        Tell(inc)
        Changed()
    end
    if not roll then return end
    if roll.only then
        local may = false
        for _, n in ipairs(roll.only) do may = may or n == name end
        if not may then return end
    end
    local e = roll.resp[name]
    if e and e.value then return end -- the first roll counts
    roll.resp[name] = { value = value, at = ns.Now() }
    Changed()
end
ns.On("CHAT_MSG_SYSTEM", function(text) R.OnSystem(text) end)

function R.Tick()
    local now, changed = ns.Now(), false
    for id, roll in pairs(R.rolls) do
        -- A second for the last rolls on their way.
        if roll.st == "open" and now > roll.ends then R.Stop(id) end
        if roll.how == "loot" and now - roll.since > 15 then
            LootFailed(roll) -- bags full, out of range...
            changed = true
        end
        if (roll.st == "given" or roll.st == "cancel") and now - roll.started > 7200 then R.rolls[id] = nil end
    end
    for id, inc in pairs(R.incoming) do
        -- The winner is often chosen a little after the time is up.
        if now > (inc.gone or inc.ends + 60) then
            R.incoming[id] = nil
            changed = true
        end
    end
    -- Specs nobody told: look at the players who rolled, one at a time.
    local roll = R.List()[1]
    if roll and (roll.st == "open" or roll.st == "closed") then
        for _, c in ipairs(R.Candidates(roll.id)) do
            if not c.pass and not c.spec and c.unit and ns.AutoInspect.Look(c.unit) then break end
        end
    end
    if changed then Changed() end
end
C_Timer.NewTicker(1, function() R.Tick() end)

ns.Listen("SPEC_CHANGED", function() if next(R.rolls) then Changed() end end)
