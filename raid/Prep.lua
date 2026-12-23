-- GuildCrown raid preparation: enchants, flasks, elixirs, food, world buffs.
--
-- Where the facts come from:
--   * buffs — read from the raid unit (C_UnitAuras), for everyone in sight;
--   * gear and enchants — players with the addon report their own on request,
--     others are inspected one at a time (never while the Inspect window is
--     open or in combat; a timeout and a few retries; results cached);
--   * bags — only players with the addon, by their own report;
--   * durability — the game tells it only to the owner, so by the player's own report:
--     from GuildCrown, or from LibDurability, which DBM and others bring along (it
--     answers "R" on its prefix with "percent,broken", and speaks at a ready check).
-- What is not known is "unknown" (grey) and never counted as missing. A
-- player's own report is marked as such: the leader can inspect to check it.
--
-- Requirements: record "rcfg"/"prep" (slots that must be enchanted, flask,
-- number of elixirs, food). Kinds of consumables come from the client data
-- (data/Consumables.lua): the buff a consumable gives tells what it is.

local _, ns = ...
local Tr = ns.Tr

local Prep = {}
ns.Prep = Prep

local D = ns.Data
local PREFIX = "GuildCrownP"
local DURABILITY_PREFIX = "LibDRBLT"
Prep.CFG_ID = "prep"

Prep.SLOTS = {
    { id = 1, name = Tr["Голова"] }, { id = 3, name = Tr["Плечи"] }, { id = 15, name = Tr["Спина"] }, { id = 5, name = Tr["Грудь"] },
    { id = 9, name = Tr["Запястья"] }, { id = 10, name = Tr["Кисти рук"] }, { id = 7, name = Tr["Ноги"] }, { id = 8, name = Tr["Ступни"] },
    { id = 16, name = Tr["Правая рука"] }, { id = 17, name = Tr["Левая рука"] }, { id = 18, name = Tr["Дальний бой"] },
}
Prep.SLOT_NAME = {}
for _, s in ipairs(Prep.SLOTS) do Prep.SLOT_NAME[s.id] = s.name end
local DURABLE = { [6] = Tr["Пояс"] } -- slots whose items wear out; the rest are named above
for _, id in ipairs({ 1, 3, 5, 7, 8, 9, 10, 16, 17, 18 }) do DURABLE[id] = Prep.SLOT_NAME[id] end
Prep.DURABLE = DURABLE
-- Items in these slots that cannot be enchanted (off-hand frills, relics...).
local NO_ENCHANT = { INVTYPE_HOLDABLE = true, INVTYPE_RELIC = true, INVTYPE_THROWN = true, INVTYPE_WAND = true }

Prep.DEFAULTS = {
    slots = { 3, 15, 5, 9, 10, 8, 16 }, -- shoulders, back, chest, wrists, hands, feet, main hand
    flask = false,
    elixirs = 0,
    food = false,
    dur = 30, -- lowest durability, %; 0: not checked
}

function Prep.Config()
    local d = ns.Sync.Get(ns.Attendance.CFG, Prep.CFG_ID) or {}
    local c = {}
    for k, v in pairs(Prep.DEFAULTS) do
        if d[k] ~= nil then c[k] = d[k] else c[k] = v end
    end
    return c
end

function Prep.ValidConfig(d)
    if type(d) ~= "table" or type(d.slots) ~= "table" or #d.slots > 19 then return false end
    for _, s in ipairs(d.slots) do
        if not Prep.SLOT_NAME[s] then return false end
    end
    return type(d.flask) == "boolean" and type(d.food) == "boolean" and type(d.elixirs) == "number"
        and d.elixirs >= 0 and d.elixirs <= 10 and d.elixirs == math.floor(d.elixirs)
        and (d.dur == nil or (type(d.dur) == "number" and d.dur >= 0 and d.dur <= 100 and d.dur % 1 == 0))
end

function Prep.CanEdit(name)
    name = name or ns.PlayerName()
    return ns.Roster.RankIndex(name) == 0 or ns.Perms.Can(name, "raids") or ns.Perms.Can(name, "epgp")
end

function Prep.SaveConfig(c)
    if not Prep.CanEdit() then return false, Tr["Требования меняют глава и те, кто проводит рейды."] end
    local d = { slots = {}, flask = c.flask and true or false, food = c.food and true or false, elixirs = tonumber(c.elixirs) or 0,
        dur = tonumber(c.dur) or Prep.DEFAULTS.dur }
    for _, s in ipairs(c.slots or {}) do d.slots[#d.slots + 1] = s end
    if not Prep.ValidConfig(d) then return false, Tr["Неверные требования."] end
    return ns.Sync.Put(ns.Attendance.CFG, Prep.CFG_ID, d)
end

---------------------------------------------------------------------------
-- Reading gear, buffs, bags
---------------------------------------------------------------------------

-- Enchant id from an item link ("item:ID:enchant:...").
function Prep.EnchantOf(link)
    if type(link) ~= "string" then return nil end
    local e = link:match("item:%-?%d+:(%-?%d*)")
    return tonumber(e) or 0
end

-- { [slot] = link } of a unit; `complete` false when some item is not loaded yet.
function Prep.ReadGear(unit)
    local gear, complete = {}, true
    for _, s in ipairs(Prep.SLOTS) do
        local link = GetInventoryItemLink(unit, s.id)
        if link then
            gear[s.id] = link
        elseif GetInventoryItemID and GetInventoryItemID(unit, s.id) then
            complete = false
        end
    end
    return gear, complete
end

-- Buff spell ids on a unit, or nil when they cannot be seen.
function Prep.ReadBuffs(unit)
    if UnitIsVisible and not UnitIsVisible(unit) then return nil end
    if UnitIsConnected and not UnitIsConnected(unit) then return nil end
    local list = {}
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local a = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
            if not a then break end
            if a.spellId then list[#list + 1] = a.spellId end
        end
    else
        return nil
    end
    return list
end

local KINDS = { flask = true, elixir = true, food = true, potion = true, scroll = true }

-- Counts of raid consumables in the player's own bags: { flask = n, ... }.
function Prep.ReadBags()
    local counts = { flask = 0, elixir = 0, food = 0, potion = 0, scroll = 0 }
    local C = C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return nil end
    for bag = 0, 4 do
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do
            local info = C.GetContainerItemInfo(bag, slot)
            local c = info and info.itemID and D.Consumable(info.itemID)
            if c and KINDS[c.kind] then counts[c.kind] = counts[c.kind] + (info.stackCount or 1) end
        end
    end
    return counts
end

-- Durability of the player's own items: { p = % of all, b = broken items,
-- s = { [slot] = % } of those below a half }, or nil when nothing worn has any.
function Prep.ReadDurability()
    if not GetInventoryItemDurability then return nil end
    local have, most = 0, 0
    local out = { b = 0, s = {} }
    for slot in pairs(DURABLE) do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and max > 0 then
            have, most = have + cur, most + max
            if cur == 0 then out.b = out.b + 1 end
            if cur * 2 < max then out.s[slot] = math.floor(cur / max * 100) end
        end
    end
    if most == 0 then return nil end
    out.p = math.floor(have / most * 100)
    return out
end

-- What the buffs say: { flask = name, elixirs = { names }, food = name, scroll = n, world = { names } }.
function Prep.BuffKinds(buffs)
    local out = { elixirs = {}, world = {}, scrolls = {} }
    local worldSet = {}
    for _, w in ipairs(D.Profiles and D.Profiles.worldBuffs or {}) do worldSet[w.spell] = w end
    for _, spell in ipairs(buffs or {}) do
        local kinds = {}
        for _, itemID in ipairs(D.ConsumablesForBuff(spell)) do
            local c = D.Consumable(itemID)
            if c then kinds[c.kind] = c.name end
        end
        local name = D.BuffName(spell)
        if kinds.flask then out.flask = name or kinds.flask
        elseif kinds.elixir then out.elixirs[#out.elixirs + 1] = name or kinds.elixir
        elseif kinds.food then out.food = name or kinds.food
        elseif kinds.scroll then out.scrolls[#out.scrolls + 1] = name or kinds.scroll end
        if worldSet[spell] then
            local wname = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell)) or worldSet[spell].note
            out.world[#out.world + 1] = wname
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Per-player facts
---------------------------------------------------------------------------

-- [name] = { gear = { [slot] = link }, gearAt, gearFrom = "self"|"inspect", complete,
--            bags = {...}, bagsAt, dur = ReadDurability(), durAt, buffs = {...}|nil, buffsAt, inspect = { tries, last, err } }
Prep.facts = {}

local function Facts(name)
    local f = Prep.facts[name]
    if not f then
        f = { inspect = { tries = 0 } }
        Prep.facts[name] = f
    end
    return f
end
Prep.Facts = Facts

local function Changed() ns.Fire("PREP_CHANGED") end

function Prep.UpdateBuffs()
    for name, unit in pairs(ns.Loot.GroupNames()) do
        local buffs = Prep.ReadBuffs(unit)
        local f = Facts(name)
        f.buffs, f.buffsAt = buffs, buffs and ns.Now() or f.buffsAt
        if not buffs then f.buffs = nil end
    end
    Changed()
end

function Prep.ReadSelf()
    local f = Facts(ns.PlayerName())
    f.gear, f.complete = Prep.ReadGear("player")
    f.gearAt, f.gearFrom = ns.Now(), "inspect" -- the client reads its own gear directly
    f.bags, f.bagsAt = Prep.ReadBags(), ns.Now()
    f.dur, f.durAt = Prep.ReadDurability(), ns.Now()
end

---------------------------------------------------------------------------
-- Check against the requirements
---------------------------------------------------------------------------

-- Status of each requirement for a player:
-- { enchants = { { slot, state = "ok"|"missing"|"unknown"|"empty"|"na", link, name } },
--   ench = { ok, need, unknown }, flask, elixirs, food = "ok"|"missing"|"unknown"|nil (nil: not required),
--   dur = "ok"|"missing"|nil (nobody reported it, or not required), wear = the report,
--   kinds = BuffKinds, bags, from }
-- Unknown durability does not keep a player from being ready: without an addon that
-- reports it, it can never be known.
function Prep.Check(name)
    local c = Prep.Config()
    local f = Prep.facts[name] or { inspect = {} }
    local out = { enchants = {}, ench = { ok = 0, need = 0, unknown = 0 }, bags = f.bags, from = f.gearFrom }
    for _, slot in ipairs(c.slots) do
        local e = { slot = slot }
        local link = f.gear and f.gear[slot]
        if not f.gear then
            e.state = "unknown"
        elseif not link then
            e.state = f.complete == false and "unknown" or "empty"
        else
            e.link = link
            local info = ns.LootPrice.Info(link)
            if info and NO_ENCHANT[info.equipLoc] then
                e.state = "na"
            else
                local id = Prep.EnchantOf(link)
                if id and id > 0 then
                    e.state = "ok"
                    local ench = D.Enchant(id)
                    e.name = ench and ench.name or (Tr["чара #"] .. id)
                else
                    e.state = "missing"
                end
            end
        end
        if e.state == "ok" or e.state == "missing" or e.state == "unknown" then out.ench.need = out.ench.need + 1 end
        if e.state == "ok" then out.ench.ok = out.ench.ok + 1 end
        if e.state == "unknown" then out.ench.unknown = out.ench.unknown + 1 end
        out.enchants[#out.enchants + 1] = e
    end
    local kinds = f.buffs and Prep.BuffKinds(f.buffs)
    out.kinds = kinds
    local function State(have) if not kinds then return "unknown" end return have and "ok" or "missing" end
    if c.flask then out.flask = State(kinds and kinds.flask) end
    if c.elixirs > 0 then
        out.elixirs = State(kinds and (#kinds.elixirs >= c.elixirs or (c.flask and kinds.flask)))
    end
    if c.food then out.food = State(kinds and kinds.food) end
    out.wear, out.wearAt = f.dur, f.durAt
    if f.dur and c.dur > 0 then out.dur = (f.dur.b > 0 or f.dur.p < c.dur) and "missing" or "ok" end
    out.ready = out.dur ~= "missing" and out.ench.ok == out.ench.need and out.flask ~= "missing" and out.elixirs ~= "missing"
        and out.food ~= "missing" and out.ench.unknown == 0 and out.flask ~= "unknown"
        and out.elixirs ~= "unknown" and out.food ~= "unknown"
    out.problems = (out.ench.need - out.ench.ok - out.ench.unknown) + (out.flask == "missing" and 1 or 0)
        + (out.elixirs == "missing" and 1 or 0) + (out.food == "missing" and 1 or 0)
        + (out.dur == "missing" and 1 or 0)
    return out
end

---------------------------------------------------------------------------
-- Inspect queue
---------------------------------------------------------------------------

local queue = {}   -- names
local pending      -- { name, unit, guid, at }
local lastNotify = 0
Prep.INSPECT_GAP = 1.5
Prep.INSPECT_TIMEOUT = 5
Prep.MAX_TRIES = 3
Prep.CACHE = 600

local function InspectBusy()
    if InCombatLockdown and InCombatLockdown() then return Tr["бой"] end
    if InspectFrame and InspectFrame:IsShown() then return Tr["открыто окно осмотра"] end
    return nil
end

function Prep.IsQueued(name)
    if pending and pending.name == name then return true end
    for _, n in ipairs(queue) do if n == name then return true end end
    return false
end

function Prep.QueueState()
    return { queued = #queue, pending = pending and pending.name, paused = InspectBusy() }
end

function Prep.Enqueue(name, force)
    local f = Facts(name)
    if not force and f.gearFrom == "inspect" and f.gearAt and ns.Now() - f.gearAt < Prep.CACHE and f.complete ~= false then
        return false
    end
    for _, n in ipairs(queue) do if n == name then return false end end
    if pending and pending.name == name then return false end
    f.inspect.tries = 0
    f.inspect.err = nil
    queue[#queue + 1] = name
    return true
end

local function Finish(name, err)
    local f = Facts(name)
    f.inspect.err = err
    pending = nil
    Changed()
end

function Prep.InspectTick()
    local now = ns.Now()
    if pending then
        if now - pending.at < Prep.INSPECT_TIMEOUT then return end
        -- No answer: try again later, give up after a few tries.
        local f = Facts(pending.name)
        f.inspect.tries = f.inspect.tries + 1
        local name = pending.name
        pending = nil
        if f.inspect.tries < Prep.MAX_TRIES then queue[#queue + 1] = name else Finish(name, Tr["не ответил"]) end
        return
    end
    if #queue == 0 or InspectBusy() or now - lastNotify < Prep.INSPECT_GAP then return end
    local units = ns.Loot.GroupNames()
    local name = table.remove(queue, 1)
    local unit = units[name]
    if not unit then return Finish(name, Tr["не в группе"]) end
    if unit == "player" or UnitIsUnit and UnitIsUnit(unit, "player") then
        Prep.ReadSelf()
        return Finish(name, nil)
    end
    if not UnitIsConnected(unit) then return Finish(name, Tr["не в сети"]) end
    if CanInspect and not CanInspect(unit) then return Finish(name, Tr["далеко или нельзя осмотреть"]) end
    if CheckInteractDistance and not CheckInteractDistance(unit, 1) then
        local f = Facts(name)
        f.inspect.tries = f.inspect.tries + 1
        if f.inspect.tries < Prep.MAX_TRIES * 2 then queue[#queue + 1] = name else Finish(name, Tr["слишком далеко"]) end
        Changed()
        return
    end
    pending = { name = name, unit = unit, guid = UnitGUID(unit), at = now }
    lastNotify = now
    NotifyInspect(unit)
end

function Prep.OnInspectReady(guid)
    if not pending or guid ~= pending.guid then return end -- someone else's inspect
    local p = pending
    local gear, complete = Prep.ReadGear(p.unit)
    local f = Facts(p.name)
    f.gear, f.complete, f.gearAt, f.gearFrom = gear, complete, ns.Now(), "inspect"
    if ClearInspectPlayer and not (InspectFrame and InspectFrame:IsShown()) then ClearInspectPlayer() end
    if not complete then
        -- Items not loaded yet: one more go later.
        f.inspect.tries = f.inspect.tries + 1
        pending = nil
        if f.inspect.tries < Prep.MAX_TRIES then queue[#queue + 1] = p.name end
        Changed()
        return
    end
    Finish(p.name, nil)
end

ns.On("INSPECT_READY", function(guid) Prep.OnInspectReady(guid) end)

---------------------------------------------------------------------------
-- Reports from players with the addon
---------------------------------------------------------------------------

local AceComm = LibStub("AceComm-3.0")
local Serializer = LibStub("AceSerializer-3.0")
local comm = {}
AceComm:Embed(comm)

function Prep.Send(msg, target) -- replaced in tests
    if not target and not IsInGroup() then return end
    local dist = target and "WHISPER" or (IsInRaid() and "RAID" or "PARTY")
    local ok, payload = pcall(Serializer.Serialize, Serializer, msg)
    if ok then comm:SendCommMessage(PREFIX, payload, dist, target, "NORMAL") end
end

-- LibDurability of other addons: ask, and take what is said (also at a ready check).
function Prep.AskDurability() -- replaced in tests
    if IsInGroup() and C_ChatInfo and C_ChatInfo.SendAddonMessage then
        pcall(C_ChatInfo.SendAddonMessage, DURABILITY_PREFIX, "R", IsInRaid() and "RAID" or "PARTY")
    end
end
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, DURABILITY_PREFIX)
end

ns.On("CHAT_MSG_ADDON", function(prefix, text, _, sender)
    if issecretvalue and (issecretvalue(prefix) or issecretvalue(text) or issecretvalue(sender)) then return end
    if prefix ~= DURABILITY_PREFIX or type(text) ~= "string" then return end
    local p, b = text:match("^(%d+),(%d+)$")
    p, b = tonumber(p), tonumber(b)
    -- "0,0" is said by those who wear nothing that wears out.
    if not p or p > 100 or b > 18 or (p == 0 and b == 0) then return end
    local name = ns.Loot.GroupName(sender)
    if not name or ns.IsMe(name) then return end
    local f = Facts(name)
    -- GuildCrown's own report says more: which items.
    if f.dur and f.dur.s and ns.Now() - f.durAt < 10 then return end
    f.dur, f.durAt = { p = p, b = b }, ns.Now()
    Changed()
end)

-- Asks everyone with the addon for their gear and bags; inspects the rest.
function Prep.Start()
    Prep.ReadSelf()
    Prep.UpdateBuffs()
    Prep.asked = ns.Now()
    Prep.Send({ t = "Q" })
    Prep.AskDurability()
    -- Players who do not answer within a few seconds are inspected.
    C_Timer.After(4, function()
        for name in pairs(ns.Loot.GroupNames()) do
            local f = Facts(name)
            if not (f.gearFrom == "self" and f.gearAt and f.gearAt >= (Prep.asked or 0)) then Prep.Enqueue(name) end
        end
        Changed()
    end)
    Changed()
    return true
end

local function ValidReport(msg)
    if type(msg.g) ~= "table" then return false end
    for slot, link in pairs(msg.g) do
        if not Prep.SLOT_NAME[slot] or type(link) ~= "string" or #link > 400 or not link:find("item:") then return false end
    end
    if msg.b ~= nil then
        if type(msg.b) ~= "table" then return false end
        for k, v in pairs(msg.b) do
            if not KINDS[k] or type(v) ~= "number" or v < 0 or v > 10000 then return false end
        end
    end
    return true
end

-- The durability from a report, or nil: older versions send none.
local function ReportedDurability(u)
    if type(u) ~= "table" or type(u.p) ~= "number" or type(u.b) ~= "number" or type(u.s) ~= "table" then return nil end
    if u.p < 0 or u.p > 100 or u.b < 0 or u.b > 18 then return nil end
    for slot, v in pairs(u.s) do
        if not DURABLE[slot] or type(v) ~= "number" or v < 0 or v > 100 then return nil end
    end
    return { p = u.p, b = u.b, s = u.s }
end

local handlers = {}

-- Leader asked: answer with our own gear and bags.
function handlers.Q(_, sender)
    if not ns.Loot.GroupName(sender) then return end -- only our group's leader
    local gear = Prep.ReadGear("player")
    Prep.Send({ t = "A", g = gear, b = Prep.ReadBags(), u = Prep.ReadDurability() }, sender)
end

function handlers.A(msg, sender)
    if not Prep.asked or ns.Now() - Prep.asked > 120 then return end -- we did not ask
    local name = ns.Loot.GroupName(sender)
    if not name or not ValidReport(msg) then return end
    local f = Facts(name)
    local dur = ReportedDurability(msg.u)
    if dur then f.dur, f.durAt = dur, ns.Now() end
    -- An inspect is first-hand: a report does not replace a fresh one.
    if f.gearFrom == "inspect" and f.gearAt and ns.Now() - f.gearAt < Prep.CACHE then
        f.bags, f.bagsAt = msg.b, ns.Now()
    else
        f.gear, f.complete, f.gearAt, f.gearFrom = msg.g, true, ns.Now(), "self"
        f.bags, f.bagsAt = msg.b, ns.Now()
    end
    Changed()
end

function Prep.Receive(msg, sender)
    sender = ns.ShortName(sender)
    if type(msg) ~= "table" or not sender or ns.IsMe(sender) then return end
    local h = handlers[msg.t]
    if h then h(msg, sender) end
end

comm:RegisterComm(PREFIX, function(_, payload, distribution, sender)
    if distribution ~= "RAID" and distribution ~= "PARTY" and distribution ~= "WHISPER" then return end
    local ok, msg = Serializer:Deserialize(payload)
    if ok then Prep.Receive(msg, sender) end
end)

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(0.5, function() Prep.InspectTick() end)
end

---------------------------------------------------------------------------
-- Report text
---------------------------------------------------------------------------

-- Short lines about what is missing, for the raid chat (no special symbols).
function Prep.ReportLines()
    local lines = {}
    for name in pairs(ns.Loot.GroupNames()) do
        local r = Prep.Check(name)
        local miss = {}
        for _, e in ipairs(r.enchants) do
            if e.state == "missing" then miss[#miss + 1] = ns.Lower(Prep.SLOT_NAME[e.slot]) end
        end
        local parts = {}
        if #miss > 0 then parts[#parts + 1] = Tr["нет чар: "] .. table.concat(miss, ", ") end
        if r.flask == "missing" then parts[#parts + 1] = Tr["нет фласки"] end
        if r.elixirs == "missing" then parts[#parts + 1] = Tr["мало эликсиров"] end
        if r.food == "missing" then parts[#parts + 1] = Tr["нет еды"] end
        if r.dur == "missing" then
            parts[#parts + 1] = (r.wear.b > 0 and Tr["починить вещи: прочность %d%%, сломано %d"]
                or Tr["починить вещи: прочность %d%%"]):format(r.wear.p, r.wear.b)
        end
        if #parts > 0 then lines[#lines + 1] = name .. ": " .. table.concat(parts, "; ") end
    end
    table.sort(lines)
    return lines
end
