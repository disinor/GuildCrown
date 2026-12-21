-- GuildCrown: access to the generated game data (data/*.lua, built by
-- dev/datagen/build.py from the WoW Forever client tables). Rows are packed
-- strings; each is unpacked on first use and cached.
--   ns.Data.Enchant(enchantID)  -> { id, name, slots = { head = true, ... }, temp, skill, spells, items, effects }
--   ns.Data.Consumable(itemID)  -> { id, name, kind, level, buffs }
--   ns.Data.ConsumablesForBuff(spellID) -> { itemID, ... }
--   ns.Data.Raid(mapID)         -> { id, name, size, live, bosses = { { id, name } } }
--   ns.Data.BuffName(spellID), ns.Data.ClientNewer()

local _, ns = ...
local D = ns.Data or {}
ns.Data = D
D.Enchants, D.Consumables, D.Buffs, D.Raids = D.Enchants or {}, D.Consumables or {}, D.Buffs or {}, D.Raids or {}

local function Split(text, sep)
    local out = {}
    if text == nil or text == "" then return out end
    for part in (text .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
    return out
end

local function Ids(text)
    local out = {}
    for _, v in ipairs(Split(text, ",")) do out[#out + 1] = tonumber(v) end
    return out
end

local cache = { enchant = {}, consumable = {} }

function D.Enchant(id)
    local hit = cache.enchant[id]
    if hit ~= nil then return hit or nil end
    local row = D.Enchants[id]
    if not row then
        cache.enchant[id] = false
        return nil
    end
    local f = Split(row, "|")
    local e = { id = id, name = f[1], slots = {}, temp = f[3] == "1", skill = tonumber(f[4]),
        spells = Ids(f[5]), items = Ids(f[6]), effects = {} }
    for slot in (f[2] or ""):gmatch("%S+") do e.slots[slot] = true end
    for _, eff in ipairs(Split(f[7], ";")) do
        local kind, points, arg = eff:match("^(%-?%d+):(%-?%d+):(%-?%d+)$")
        if kind then e.effects[#e.effects + 1] = { tonumber(kind), tonumber(points), tonumber(arg) } end
    end
    cache.enchant[id] = e
    return e
end

function D.Consumable(id)
    local hit = cache.consumable[id]
    if hit ~= nil then return hit or nil end
    local row = D.Consumables[id]
    if not row then
        cache.consumable[id] = false
        return nil
    end
    local f = Split(row, "|")
    local c = { id = id, name = f[1], kind = f[2], level = tonumber(f[3]) or 0, buffs = Ids(f[4]) }
    cache.consumable[id] = c
    return c
end

local byBuff
function D.ConsumablesForBuff(spellID)
    if not byBuff then
        byBuff = {}
        for id in pairs(D.Consumables) do
            for _, s in ipairs(D.Consumable(id).buffs) do
                byBuff[s] = byBuff[s] or {}
                table.insert(byBuff[s], id)
            end
        end
    end
    return byBuff[spellID] or {}
end

function D.Raid(mapID)
    local r = D.Raids[mapID]
    if not r then return nil end
    local bosses = {}
    for i, b in ipairs(r[4]) do bosses[i] = { id = b[1], name = b[2] } end
    return { id = mapID, name = r[1], size = r[2], live = r[3], bosses = bosses }
end

-- Raids open in WoW Forever, by name.
function D.LiveRaids()
    local list = {}
    for id, r in pairs(D.Raids) do
        if r[3] then list[#list + 1] = D.Raid(id) end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function D.BuffName(spellID)
    return D.Buffs[spellID]
end

-- True when the game client is a newer build than the one the data was made from.
function D.ClientNewer()
    local meta = D.META
    if not (meta and GetBuildInfo) then return false end
    local version, build = GetBuildInfo()
    local client = (version or "") .. "." .. (build or "")
    local function Parts(v)
        local t = {}
        for n in v:gmatch("%d+") do t[#t + 1] = tonumber(n) end
        return t
    end
    local a, b = Parts(client), Parts(meta.build or "")
    for i = 1, math.max(#a, #b) do
        if (a[i] or 0) ~= (b[i] or 0) then return (a[i] or 0) > (b[i] or 0) end
    end
    return false
end
