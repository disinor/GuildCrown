-- GuildCrown permissions: what each guild rank may do.
--
-- The table lives in the guild's info text (the "Guild Information" the game
-- stores on its server) as one line: [GuildCrown:7f7f0100...], two hex digits
-- per rank, one bit per right. Only players the game lets edit the guild info
-- can change it, everyone in the guild can read it, and it stays when the
-- guild master is offline, so no addon copy can forge it.
-- The guild master (rank 0) always has every right.
-- Rights 1-8 are in that line; rights 9-16 are in a second one,
-- [GuildCrown+:...], in the same format, so versions that know only the
-- first eight read their line unchanged.

local _, ns = ...

local Perms = {}
ns.Perms = Perms

Perms.LIST = {
    { key = "statics_manage", label = "Создавать и удалять статики" },
    { key = "statics_any", label = "Управлять любым статиком" },
    { key = "events", label = "Создавать события" },
    { key = "polls", label = "Создавать опросы" },
    { key = "announce", label = "Объявления и автошёпот" },
    { key = "recruit", label = "Набор в гильдию" },
    { key = "stats", label = "Видеть статистику гильдии" },
    { key = "raids", label = "Проводить рейды" },
    { key = "epgp", label = "Начислять EP/GP" },
}
Perms.BIT = {}
for i, p in ipairs(Perms.LIST) do Perms.BIT[p.key] = 2 ^ (i - 1) end

local ALL = 2 ^ #Perms.LIST - 1
local MAX_RANKS = 10
local INFO_LIMIT = 500
local PATTERN = "%[GuildCrown:(%x*)%]"
local EXT_PATTERN = "%[GuildCrown%+:(%x*)%]"
-- Line written before the addon was renamed from GuildPilot; read, then
-- replaced by the next save.
local LEGACY_PATTERN = "%[GuildPilot:(%x*)%]"

-- Before the guild master saves a table: ranks 0 and 1 (usually officers) get
-- everything, the rest nothing.
local function DefaultMask(rankIndex)
    return rankIndex <= 1 and ALL or 0
end

local masks, fromGuildInfo, loadedHex = {}, false, false

local function HasBit(mask, bit)
    return math.floor(mask / bit) % 2 == 1
end

-- Two hex digits per rank -> the byte of rank r, or nil.
local function Byte(hex, r)
    local pair = hex and hex:sub(r * 2 + 1, r * 2 + 2)
    return pair and #pair == 2 and tonumber(pair, 16) or nil
end

local function GuildInfoText()
    local text = GetGuildInfoText and GetGuildInfoText()
    return type(text) == "string" and text or ""
end

function Perms.Load()
    local text = GuildInfoText()
    local hex = text:match(PATTERN) or text:match(LEGACY_PATTERN)
    local ext = text:match(EXT_PATTERN)
    local key = (hex or "") .. "+" .. (ext or "")
    if loadedHex ~= false and loadedHex == key then return end
    loadedHex = key
    masks = {}
    fromGuildInfo = hex ~= nil
    for r = 0, MAX_RANKS - 1 do
        local default = DefaultMask(r)
        -- A right missing from a saved table is off until the guild master turns it on:
        -- the table cannot tell "added later" from "switched off".
        local low = Byte(hex, r) or (hex and 0 or default % 256)
        local high = Byte(ext, r) or (hex and 0 or math.floor(default / 256))
        masks[r] = low + high * 256
    end
    masks[0] = ALL
    ns.Fire("PERMS")
end

function Perms.IsFromGuildInfo()
    return fromGuildInfo
end

function Perms.Mask(rankIndex)
    if rankIndex == 0 then return ALL end
    return masks[rankIndex] or 0
end

function Perms.RankHas(rankIndex, key)
    if rankIndex == nil then return false end
    if rankIndex == 0 then return true end
    return HasBit(Perms.Mask(rankIndex), Perms.BIT[key])
end

-- Does this guild member have the right? Unknown players have none.
function Perms.Can(name, key)
    return Perms.RankHas(ns.Roster.RankIndex(name), key)
end

function Perms.ICan(key)
    return Perms.Can(ns.PlayerName(), key)
end

function Perms.CanEditTable()
    return IsGuildLeader and IsGuildLeader() or false
end

-- Writes a new table (masks[rankIndex] = number) into the guild info text.
-- Returns true, or false and a reason to show.
function Perms.Save(newMasks)
    if not Perms.CanEditTable() then
        return false, "Изменять права может только глава гильдии."
    end
    if CanEditGuildInfo and not CanEditGuildInfo() then
        return false, "Игра не разрешает изменять информацию о гильдии."
    end
    local numRanks = math.min(MAX_RANKS, ns.Roster.NumRanks())
    local hex, ext = {}, {}
    for r = 0, numRanks - 1 do
        local mask = r == 0 and ALL or (newMasks[r] or 0)
        hex[#hex + 1] = ("%02x"):format(mask % 256)
        ext[#ext + 1] = ("%02x"):format(math.floor(mask / 256) % 256)
    end
    local line = "[GuildCrown:" .. table.concat(hex) .. "]"
    local extLine = "[GuildCrown+:" .. table.concat(ext) .. "]"
    local text = GuildInfoText()
    local newText
    if text:find(PATTERN) then
        newText = text:gsub(PATTERN, line, 1)
    elseif text:find(LEGACY_PATTERN) then
        newText = text:gsub(LEGACY_PATTERN, line, 1)
    elseif text == "" then
        newText = line
    else
        newText = text .. "\n" .. line
    end
    if #Perms.LIST > 8 then
        if newText:find(EXT_PATTERN) then
            newText = newText:gsub(EXT_PATTERN, extLine, 1)
        else
            -- Right after the first line, on the same line.
            local a, b = newText:find(line, 1, true)
            newText = newText:sub(1, b) .. extLine .. newText:sub(b + 1)
        end
    end
    if #newText > INFO_LIMIT then
        return false, ("В информации о гильдии не хватает места: сократите её на %d символов.")
            :format(#newText - INFO_LIMIT)
    end
    if not SetGuildInfoText then
        return false, "Игра не даёт аддонам изменять информацию о гильдии."
    end
    local ok = pcall(SetGuildInfoText, newText)
    if not ok then
        return false, "Игра отклонила изменение информации о гильдии."
    end
    -- Show the new table right away; the server confirms with the next roster.
    for r = 0, MAX_RANKS - 1 do masks[r] = r < numRanks and (r == 0 and ALL or (newMasks[r] or 0)) or masks[r] end
    fromGuildInfo = true
    loadedHex = table.concat(hex) .. "+" .. (#Perms.LIST > 8 and table.concat(ext) or "")
    ns.Fire("PERMS")
    ns.Roster.Request(true)
    return true
end

ns.On("GUILD_ROSTER_UPDATE", Perms.Load)
ns.On("PLAYER_GUILD_UPDATE", Perms.Load)
ns.On("PLAYER_LOGIN", Perms.Load)
