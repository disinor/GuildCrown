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
-- first eight read their line unchanged. A third one, [GuildCrown@:time.count],
-- says when the table was saved and how many rights that version knew.
--
-- Every copy also keeps the last table it saw (GuildCrownSync.rights), so the
-- rights survive updates and a guild info that somebody cleared or the game did
-- not save. The guild master's copy hands its table straight to other copies;
-- it is taken only from the guild master, never relayed. The newest one counts,
-- the guild info when they are equally old.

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
local META_PATTERN = "%[GuildCrown@:(%x+)%.(%d+)%]"
local LEGACY_PATTERN = "%[GuildPilot:(%x*)%]"

-- Before the guild master saves a table: ranks 0 and 1 (usually officers) get
-- everything, the rest nothing.
local function DefaultMask(rankIndex)
    return rankIndex <= 1 and ALL or 0
end

local masks, source, loadedKey = {}, nil, false -- source: "info" | "kept" | nil (defaults)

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

-- A table: { h = first line, e = second line or "", t = saved at, n = rights known then }
local function ValidTable(d)
    return type(d) == "table" and type(d.h) == "string" and #d.h <= 2 * MAX_RANKS and d.h:find("^%x+$") ~= nil
        and type(d.e) == "string" and #d.e <= 2 * MAX_RANKS and d.e:find("^%x*$") ~= nil
        and type(d.t) == "number" and d.t >= 0 and type(d.n) == "number"
end

local function InfoTable()
    local text = GuildInfoText()
    local hex = text:match(PATTERN) or text:match(LEGACY_PATTERN)
    if not hex or hex == "" then return nil end
    local t, n = text:match(META_PATTERN)
    -- Saved by an older version: it cannot tell "added later" from "switched
    -- off", so what is missing stays off.
    local d = { h = hex, e = text:match(EXT_PATTERN) or "", t = tonumber(t or "0", 16) or 0, n = tonumber(n or "99") }
    return ValidTable(d) and d or nil
end

local function KeptStore()
    if type(GuildCrownSync) ~= "table" then GuildCrownSync = {} end
    if type(GuildCrownSync.rights) ~= "table" then GuildCrownSync.rights = {} end
    return GuildCrownSync.rights
end

local function Kept()
    local key = ns.GuildKey()
    local d = key and KeptStore()[key]
    return ValidTable(d) and d or nil
end

local function Keep(d)
    local key = ns.GuildKey()
    if key then KeptStore()[key] = { h = d.h, e = d.e, t = d.t, n = d.n } end
end

local function Same(a, b)
    return a ~= nil and b ~= nil and a.h == b.h and a.e == b.e
end

function Perms.Load()
    local info, kept = InfoTable(), Kept()
    local master = Perms.CanEditTable()
    local d = info
    if kept and (not info or kept.t > info.t) then d = kept end
    if d and d == info and not (Same(info, kept) and kept.t >= info.t) then
        -- The guild master's own copy of an undated table counts as dated, so it
        -- can replace one that got lost.
        Keep({ h = d.h, e = d.e, n = d.n, t = master and math.max(1, d.t) or d.t })
    end
    source = d and (Same(d, info) and "info" or "kept") or nil
    local key = d and (d.h .. "+" .. d.e .. "@" .. d.n .. source) or ""
    if loadedKey == key then return end
    loadedKey = key
    masks = {}
    for r = 0, MAX_RANKS - 1 do
        local default = DefaultMask(r)
        if d then
            local mask = (Byte(d.h, r) or 0) + (Byte(d.e, r) or 0) * 256
            -- Rights added after the table was saved start with their defaults.
            for i = d.n + 1, #Perms.LIST do
                local bit = 2 ^ (i - 1)
                if HasBit(default, bit) and not HasBit(mask, bit) then mask = mask + bit end
            end
            masks[r] = mask
        else
            masks[r] = default
        end
    end
    masks[0] = ALL
    ns.Fire("PERMS")
end

-- "info": the table in the guild info; "kept": the one this copy remembers,
-- because the guild info has none or an older one; nil: nobody saved a table.
function Perms.Source()
    return source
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
-- Returns true, or false and a reason to show. true with a text: saved here and
-- for the players online, but not in the guild info.
function Perms.Save(newMasks)
    if not Perms.CanEditTable() then
        return false, "Изменять права может только глава гильдии."
    end
    local numRanks = math.min(MAX_RANKS, ns.Roster.NumRanks())
    local hex, ext = {}, {}
    for r = 0, numRanks - 1 do
        local mask = r == 0 and ALL or (newMasks[r] or 0)
        hex[#hex + 1] = ("%02x"):format(mask % 256)
        ext[#ext + 1] = ("%02x"):format(math.floor(mask / 256) % 256)
    end
    local saved = { h = table.concat(hex), e = table.concat(ext), t = ns.Now(), n = #Perms.LIST }
    Keep(saved)
    local problem = Perms.WriteInfo(saved)
    Perms.Load()
    Perms.Share()
    ns.Roster.Request(true)
    return true, problem
end

-- Puts the table into the guild info. Returns nil, or why it did not work.
function Perms.WriteInfo(d)
    if CanEditGuildInfo and not CanEditGuildInfo() then
        return "Игра не разрешает изменять информацию о гильдии."
    end
    local line = "[GuildCrown:" .. d.h .. "]"
    local extLine = "[GuildCrown+:" .. d.e .. "]"
    local metaLine = ("[GuildCrown@:%x.%d]"):format(d.t, d.n)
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
    if newText:find(META_PATTERN) then
        newText = newText:gsub(META_PATTERN, metaLine, 1)
    else
        local _, b = newText:find(line, 1, true)
        newText = newText:sub(1, b) .. metaLine .. newText:sub(b + 1)
    end
    if #newText > INFO_LIMIT then
        return ("В информации о гильдии не хватает места: сократите её на %d символов."):format(#newText - INFO_LIMIT)
    end
    if not SetGuildInfoText then return "Игра не даёт аддонам изменять информацию о гильдии." end
    if not pcall(SetGuildInfoText, newText) then return "Игра отклонила изменение информации о гильдии." end
end

-- For the guild master: is the table in use also in the guild info?
function Perms.InfoIsCurrent()
    local kept = Kept()
    return kept == nil or Same(InfoTable(), kept)
end

---------------------------------------------------------------------------
-- The guild master's copy hands the table to other copies
---------------------------------------------------------------------------

local sharedWith = {} -- [name] = time of the table they got

function Perms.Share()
    if not ns.Roster.loaded or not Perms.CanEditTable() then return end
    local d = Kept()
    if not d or d.t <= 0 then return end
    for name in pairs(ns.Sync.peers) do
        if sharedWith[name] ~= d.t then
            sharedWith[name] = d.t
            ns.Sync.SendTo(name, "rights", { h = d.h, e = d.e, t = d.t, n = d.n })
        end
    end
end

ns.On("PLAYER_LOGIN", function()
    ns.Sync.OnDirect("rights", function(sender, d)
        if ns.Roster.RankIndex(sender) ~= 0 or not ValidTable(d) or d.t > ns.Now() + 600 then return end
        local kept = Kept()
        if kept and kept.t >= d.t then return end
        Keep(d)
        Perms.Load()
    end)
end)
ns.Listen("PEERS", function()
    -- A player who left the game may have lost the table with their copy.
    for name in pairs(sharedWith) do if not ns.Sync.peers[name] then sharedWith[name] = nil end end
    Perms.Share()
end)
ns.Listen("ROSTER", function() Perms.Load() end) -- the guild name may come later than the guild info

ns.On("GUILD_ROSTER_UPDATE", Perms.Load)
ns.On("PLAYER_GUILD_UPDATE", Perms.Load)
ns.On("PLAYER_LOGIN", Perms.Load)
