-- GuildCrown permissions: what each guild rank may do.
--
-- The guild master's copy keeps the table (GuildCrownSync.rights) and hands it
-- straight to the other copies, which keep it too. It is taken only from the
-- guild master and never relayed, so nobody else can forge it.
--
-- The game does not let addons write the guild info ("action blocked"), but the
-- guild master may paste the table there by hand: then every member's copy reads
-- it, also while the guild master is offline. It is one line of three parts:
--   [GuildCrown:7f7f0100...]  two hex digits per rank, one bit per right (1-8)
--   [GuildCrown+:...]         rights 9-16 in the same format
--   [GuildCrown@:time.count]  when it was saved, how many rights were known then
-- The newest table counts, the guild info when they are equally old.
-- The guild master (rank 0) always has every right.

local _, ns = ...
local Tr = ns.Tr

local Perms = {}
ns.Perms = Perms

Perms.LIST = {
    { key = "statics_manage", label = Tr["Создавать и удалять статики"] },
    { key = "statics_any", label = Tr["Управлять любым статиком"] },
    { key = "events", label = Tr["Создавать события"] },
    { key = "polls", label = Tr["Создавать опросы"] },
    { key = "announce", label = Tr["Объявления и автошёпот"] },
    { key = "recruit", label = Tr["Набор в гильдию"] },
    { key = "stats", label = Tr["Видеть статистику гильдии"] },
    { key = "raids", label = Tr["Проводить рейды"] },
    { key = "epgp", label = Tr["Начислять EP/GP"] },
    { key = "roles", label = Tr["Назначать роли и время игры"] },
    { key = "officer", label = Tr["Избранные и офицерские заметки"] },
    { key = "info", label = Tr["Информация о гильдии и ссылки"] },
    { key = "allies", label = Tr["Союзы с гильдиями"] },
}
Perms.BIT = {}
for i, p in ipairs(Perms.LIST) do Perms.BIT[p.key] = 2 ^ (i - 1) end

local ALL = 2 ^ #Perms.LIST - 1
local MAX_RANKS = 10
local PATTERN = "%[GuildCrown:(%x*)%]"
local EXT_PATTERN = "%[GuildCrown%+:(%x*)%]"
-- Line written before the addon was renamed from GuildPilot; read, then
-- replaced by the next save.
local META_PATTERN = "%[GuildCrown@:(%x+)%.(%d+)%]"
local LEGACY_PATTERN = "%[GuildPilot:(%x*)%]"

-- Before the guild master saves a table: ranks 0 and 1 (usually officers) get
-- everything but alliances (they speak for the whole guild, so the guild master gives
-- that right by hand), the rest nothing.
local function DefaultMask(rankIndex)
    return rankIndex == 0 and ALL or rankIndex == 1 and ALL - Perms.BIT.allies or 0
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

-- In combat the game blocks even reading it: the last text is used then.
local lastInfo = ""
local function GuildInfoText()
    if InCombatLockdown and InCombatLockdown() then return lastInfo end
    local text = GetGuildInfoText and GetGuildInfoText()
    lastInfo = type(text) == "string" and text or ""
    return lastInfo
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

-- Saves a new table (masks[rankIndex] = number) in this copy and hands it to the
-- players online. Returns true, or false and a reason to show.
function Perms.Save(newMasks)
    if not Perms.CanEditTable() then
        return false, Tr["Изменять права может только глава гильдии."]
    end
    if not ns.GuildKey() then return false, Tr["Название гильдии пока недоступно. Повторите через минуту."] end
    local numRanks = math.min(MAX_RANKS, ns.Roster.NumRanks())
    local hex, ext = {}, {}
    for r = 0, numRanks - 1 do
        local mask = r == 0 and ALL or (newMasks[r] or 0)
        hex[#hex + 1] = ("%02x"):format(mask % 256)
        ext[#ext + 1] = ("%02x"):format(math.floor(mask / 256) % 256)
    end
    local old = Kept()
    local t = math.max(ns.Now(), old and old.t + 1 or 0) -- always newer than the one before
    Keep({ h = table.concat(hex), e = table.concat(ext), t = t, n = #Perms.LIST })
    Perms.Load()
    Perms.Share()
    Perms.Broadcast()
    ns.Roster.Request(true)
    return true
end

-- The line for the guild info, to be pasted there by hand; nil without a table.
function Perms.InfoLine()
    local d = Kept()
    return d and ("[GuildCrown:%s][GuildCrown+:%s][GuildCrown@:%x.%d]"):format(d.h, d.e, d.t, d.n) or nil
end

-- Is the table in use also in the guild info?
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

-- To everyone online at once: this copy may not know yet who has the addon, and a
-- copy that is still loading drops the message, so it is repeated now and then.
function Perms.Broadcast()
    if not ns.Roster.loaded or not Perms.CanEditTable() then return end
    local d = Kept()
    if d and d.t > 0 then ns.Sync.SendGuild("rights", { h = d.h, e = d.e, t = d.t, n = d.n }) end
end
C_Timer.NewTicker(120, function() Perms.Broadcast() end)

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
ns.On("PLAYER_REGEN_ENABLED", Perms.Load)

-- The guild master learns at once that the guild lives by the defaults.
local reminded = false
ns.Listen("ROSTER", function()
    if reminded or not ns.Roster.loaded then return end
    reminded = true
    C_Timer.After(30, function()
        if Perms.CanEditTable() and not Perms.Source() then
            ns.Print(Tr["права по рангам ещё не сохранены, действуют права по умолчанию. Откройте Настройки > Права GuildCrown и нажмите «Сохранить права»."])
        end
    end)
end)
