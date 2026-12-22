-- GuildCrown: tells the player that somebody in the guild has a newer version.
--
-- Versions come from the copies online (Sync.peers) and from the shared list of
-- users (AddonUsers), so a newer one is noticed when its owner is offline too.
-- The window appears once per version and again after a day, never in combat.

local _, ns = ...
local Tr = ns.Tr

local U = {}
ns.Updates = U

local AGAIN = 86400

-- Newest version known in the guild and who has it; nil when ours is the newest.
function U.Newest()
    local best, who, number = nil, nil, ns.Sync.VersionNumber(ns.VERSION)
    local function Look(name, ver)
        if type(ver) ~= "string" or not ver:find("^%d+%.%d+%.?%d*$") or not ns.Roster.IsMember(name) then return end
        local n = ns.Sync.VersionNumber(ver)
        -- Of several players the first by name, so the text does not jump.
        if n > number or (n == number and who and name < who) then best, who, number = ver, name, n end
    end
    for name, p in pairs(ns.Sync.peers) do Look(name, p.ver) end
    for name, d in ns.Sync.Each(ns.AddonUsers.USERS) do Look(name, d.ver) end
    return best, who
end

function U.Check()
    if not ns.Roster.loaded then return end
    local ver, who = U.Newest()
    ns.Fire("UPDATE_KNOWN", ver)
    if not ver or (InCombatLockdown and InCombatLockdown()) then return end
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    local told = GuildCrownDB.updateTold
    if type(told) == "table" and told.ver == ver and ns.Now() - (told.at or 0) < AGAIN then return end
    GuildCrownDB.updateTold = { ver = ver, at = ns.Now() }
    local cfg = ns.AddonUsers.Config()
    local link = cfg.url ~= ""
    ns.Notice.Banner(Tr["Вышла новая версия GuildCrown"],
        (Tr["У игрока %s версия %s, у вас %s. Обновите аддон.%s"]):format(who, ver, ns.VERSION,
            link and "" or Tr[" Архив спросите у согильдийцев."]), true,
        link and { label = Tr["Ссылка"], func = function()
            ns.UI.CopyWindow(Tr["Обновление GuildCrown"], cfg.url .. "\n\n" .. cfg.text)
        end } or nil)
end

-- Versions come in bunches at login: look once, a little later.
local waiting = false
local function Later()
    if waiting then return end
    waiting = true
    C_Timer.After(5, function()
        waiting = false
        U.Check()
    end)
end
ns.Listen("PEERS", Later)
ns.Listen("SYNC_CHANGED", function(coll) if coll == ns.AddonUsers.USERS then Later() end end)
ns.On("PLAYER_REGEN_ENABLED", Later)
