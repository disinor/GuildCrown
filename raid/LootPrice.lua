-- GuildCrown GP prices of items.
--
-- The game client does not know what drops where, so there is no price list
-- to ship. A price comes from the item itself (item level, quality, slot) by
-- one formula, and the guild can set its own price for any item; 0 means
-- "free", not for GP. Item data comes from the client: nothing is made up.
--
--   GP = scale * 2^((ilvl - 66) / 13) * slot * quality
--   quality: epic 1, rare 0.5, legendary 2
--
-- Settings: record "rcfg"/"loot". Own prices: collection "gpitem", id = item id.

local _, ns = ...
local Tr = ns.Tr

local P = {}
ns.LootPrice = P

P.ITEMS = "gpitem"
P.CFG_ID = "loot"

-- Slot weights, as in the usual EPGP price lists.
P.SLOT = {
    INVTYPE_2HWEAPON = 2, INVTYPE_WEAPONMAINHAND = 1.5, INVTYPE_WEAPON = 1.5,
    INVTYPE_HEAD = 1, INVTYPE_CHEST = 1, INVTYPE_ROBE = 1, INVTYPE_LEGS = 1,
    INVTYPE_SHOULDER = 0.75, INVTYPE_HAND = 0.75, INVTYPE_WAIST = 0.75, INVTYPE_FEET = 0.75,
    INVTYPE_TRINKET = 0.75, INVTYPE_RANGED = 0.75, INVTYPE_RANGEDRIGHT = 0.75,
    INVTYPE_NECK = 0.5, INVTYPE_CLOAK = 0.5, INVTYPE_WRIST = 0.5, INVTYPE_FINGER = 0.5,
    INVTYPE_WEAPONOFFHAND = 0.5, INVTYPE_SHIELD = 0.5, INVTYPE_HOLDABLE = 0.5,
    INVTYPE_THROWN = 0.5, INVTYPE_RELIC = 0.5, INVTYPE_WAND = 0.5,
}
P.SLOT_TEXT = {
    INVTYPE_2HWEAPON = Tr["двуручное"], INVTYPE_WEAPONMAINHAND = Tr["правая рука"], INVTYPE_WEAPON = Tr["одноручное"],
    INVTYPE_HEAD = Tr["голова"], INVTYPE_CHEST = Tr["грудь"], INVTYPE_ROBE = Tr["грудь"], INVTYPE_LEGS = Tr["ноги"],
    INVTYPE_SHOULDER = Tr["плечи"], INVTYPE_HAND = Tr["кисти рук"], INVTYPE_WAIST = Tr["пояс"], INVTYPE_FEET = Tr["ступни"],
    INVTYPE_TRINKET = Tr["аксессуар"], INVTYPE_RANGED = Tr["дальний бой"], INVTYPE_RANGEDRIGHT = Tr["дальний бой"],
    INVTYPE_NECK = Tr["шея"], INVTYPE_CLOAK = Tr["спина"], INVTYPE_WRIST = Tr["запястья"], INVTYPE_FINGER = Tr["палец"],
    INVTYPE_WEAPONOFFHAND = Tr["левая рука"], INVTYPE_SHIELD = Tr["щит"], INVTYPE_HOLDABLE = Tr["левая рука"],
    INVTYPE_THROWN = Tr["метательное"], INVTYPE_RELIC = Tr["реликвия"], INVTYPE_WAND = Tr["жезл"],
}
-- Equipment slots an item of that kind goes to (for "what do you wear there").
P.INV_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 }, INVTYPE_WAND = { 18 },
}
local QUALITY = { [3] = 0.5, [4] = 1, [5] = 2 }

-- Answers a player can give, in priority order, and their share of the price.
P.RESPONSES = {
    { key = "bis", text = "BiS", long = Tr["Лучший предмет для меня (BiS)"], digit = 1 },
    { key = "ms", text = "MS", long = Tr["Основная роль (MS)"], digit = 2 },
    { key = "up", text = Tr["Ап"], long = Tr["Небольшое улучшение"], digit = 3 },
    { key = "os", text = "OS", long = Tr["Вторая роль (OS)"], digit = 4 },
    { key = "pass", text = Tr["Пас"], long = Tr["Не нужно"], digit = 0 },
}
P.RESPONSE = {}
for i, r in ipairs(P.RESPONSES) do
    r.order = i
    P.RESPONSE[r.key] = r
end

P.DEFAULTS = {
    scale = 100, -- GP of an epic chest of item level 66
    bis = 100, ms = 100, up = 50, os = 25, -- % of the price for each answer
    timer = 40,  -- seconds to answer
    announce = true, -- announce in the raid chat for players without the addon
}

function P.Config()
    local d = ns.Sync.Get(ns.Attendance.CFG, P.CFG_ID) or {}
    local c = {}
    for k, v in pairs(P.DEFAULTS) do
        if d[k] ~= nil then c[k] = d[k] else c[k] = v end
    end
    return c
end

function P.ValidConfig(d)
    local function Pct(v) return type(v) == "number" and v >= 0 and v <= 200 end
    return type(d) == "table" and type(d.scale) == "number" and d.scale >= 0 and d.scale <= 100000
        and Pct(d.bis) and Pct(d.ms) and Pct(d.up) and Pct(d.os)
        and type(d.timer) == "number" and d.timer >= 10 and d.timer <= 300 and type(d.announce) == "boolean"
end

function P.SaveConfig(c)
    if not ns.EPGP.ICan() then return false, Tr["Настройки лута меняют глава и те, кто начисляет EP/GP."] end
    local d = {}
    for k in pairs(P.DEFAULTS) do d[k] = c[k] end
    if not P.ValidConfig(d) then return false, Tr["Проверьте числа: проценты 0-200, таймер 10-300 секунд."] end
    return ns.Sync.Put(ns.Attendance.CFG, P.CFG_ID, d)
end

ns.Sync.Register(P.ITEMS, {
    canWrite = function(author, data, _, id)
        if not ns.EPGP.CanEPGP(author) or not tonumber(id) then return false end
        if data == nil then return true end
        return type(data) == "table" and type(data.gp) == "number" and data.gp >= 0 and data.gp <= 100000
            and (data.n == nil or (type(data.n) == "string" and #data.n <= 120))
    end,
})

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------

function P.ItemID(link)
    if type(link) == "number" then return link end
    return tonumber(tostring(link or ""):match("item:(%d+)"))
end

-- name, link, quality, ilvl, equipLoc, icon; nil while the client has not loaded the item.
function P.Info(item)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local name, link, quality, ilvl, _, _, _, _, equipLoc, icon = get(item)
    if not name then
        local id = P.ItemID(item)
        if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return nil
    end
    return { name = name, link = link, quality = quality or 0, ilvl = ilvl or 0, equipLoc = equipLoc or "", icon = icon }
end

-- Formula price, or nil when the formula does not apply (not equipment).
function P.FormulaPrice(info, c)
    if not info then return nil end
    local slot, q = P.SLOT[info.equipLoc], QUALITY[info.quality]
    if not slot or not q or info.ilvl <= 0 then return nil end
    c = c or P.Config()
    return math.floor(c.scale * 2 ^ ((info.ilvl - 66) / 13) * slot * q + 0.5)
end

-- Price of an item: gp, source ("own" | "formula" | nil when unknown), note.
function P.Price(item)
    local id = P.ItemID(item)
    local own = id and ns.Sync.Get(P.ITEMS, tostring(id))
    if own then return own.gp, "own", own.n end
    local gp = P.FormulaPrice(P.Info(item))
    if gp then return gp, "formula" end
    return nil
end

-- GP for an answer: full price times the answer's share.
function P.Cost(gp, response, c)
    if not gp or response == "pass" then return 0 end
    c = c or P.Config()
    local pct = c[response]
    if not pct then return 0 end
    return math.floor(gp * pct / 100 + 0.5)
end

function P.SetPrice(itemID, gp, note)
    if not ns.EPGP.ICan() then return false, Tr["Цены меняют глава и те, кто начисляет EP/GP."] end
    itemID = P.ItemID(itemID)
    if not itemID then return false, Tr["Нужен номер предмета или ссылка на него."] end
    if gp == nil then return ns.Sync.Delete(P.ITEMS, tostring(itemID)) end
    gp = tonumber(gp)
    if not gp or gp < 0 or gp > 100000 then return false, Tr["Цена - число от 0 до 100000."] end
    return ns.Sync.Put(P.ITEMS, tostring(itemID), { gp = math.floor(gp + 0.5), n = note ~= "" and note or nil })
end

function P.OwnPrices()
    local list = {}
    for id, d in ns.Sync.Each(P.ITEMS) do list[#list + 1] = { id = tonumber(id), gp = d.gp, n = d.n } end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

-- "19019=500 комментарий" per line.
function P.ExportText()
    local lines = { Tr["# GuildCrown: свои цены GP. Строка: номер предмета=GP комментарий"] }
    for _, p in ipairs(P.OwnPrices()) do
        lines[#lines + 1] = ("%d=%d%s"):format(p.id, p.gp, p.n and (" " .. p.n) or "")
    end
    return table.concat(lines, "\n")
end

-- Returns count imported, list of bad line numbers.
function P.Import(text)
    if not ns.EPGP.ICan() then return 0, {}, Tr["Цены меняют глава и те, кто начисляет EP/GP."] end
    local n, bad, i = 0, {}, 0
    for raw in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        i = i + 1
        local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" and not line:match("^#") then
            local id, gp, note = line:match("^(%d+)%s*=%s*(%d+)%s*(.*)$")
            if id and P.SetPrice(tonumber(id), tonumber(gp), note) then n = n + 1 else bad[#bad + 1] = i end
        end
    end
    return n, bad
end
