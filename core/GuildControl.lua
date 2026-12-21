-- GuildCrown: overview of the game's own guild rank rights.
--
-- Read-only on purpose: the game forbids addons to call GuildControlSetRank,
-- which every rank change and every guild bank setting goes through. Ranks and
-- bank access can only be edited in the game's own guild window.

local _, ns = ...

local G = {}
ns.GuildControl = G

G.MAX_RANKS = 10
G.ranks = {}     -- [rankOrder] = { name, flags = {bool...} }
G.flagCount = 0

local function Fn(name)
    return type(_G[name]) == "function" and _G[name] or nil
end

function G.Available()
    return C_GuildInfo and type(C_GuildInfo.GuildControlGetRankFlags) == "function" and Fn("GuildControlGetRankName")
        and true or false
end

function G.NumRanks()
    local n = Fn("GuildControlGetNumRanks") and GuildControlGetNumRanks()
    if type(n) == "number" and n > 0 then return math.min(n, G.MAX_RANKS) end
    return 0
end

-- The game's names for the rights (localized GUILDCONTROL_OPTIONn strings).
function G.FlagList(count)
    local list = {}
    for i = 1, count or 0 do
        local label = _G["GUILDCONTROL_OPTION" .. i]
        if type(label) == "string" and label ~= "" then
            list[#list + 1] = { index = i, label = label }
        end
    end
    return list
end

-- Re-reads every rank. Returns false if the game has not sent the data yet.
function G.Load()
    G.ranks, G.flagCount = {}, 0
    if not IsInGuild() or not G.Available() then return false end
    for order = 1, G.NumRanks() do
        local r = { name = GuildControlGetRankName(order) or "", flags = {} }
        local ok, raw = pcall(C_GuildInfo.GuildControlGetRankFlags, order)
        if ok and type(raw) == "table" then
            for i, v in ipairs(raw) do r.flags[i] = v and true or false end
        end
        G.ranks[order] = r
        G.flagCount = math.max(G.flagCount, #r.flags)
    end
    return G.NumRanks() > 0 and G.flagCount > 0
end

function G.Rank(order)
    return G.ranks[order]
end

-- Opens the game's guild window, where the guild master edits ranks and bank
-- access. Returns false if no known way exists on this client.
function G.OpenGameWindow()
    if Fn("ToggleGuildFrame") then
        ToggleGuildFrame()
        return true
    end
    if Fn("ToggleFriendsFrame") then
        ToggleFriendsFrame(3)
        return true
    end
    return false
end

ns.On("GUILD_RANKS_UPDATE", function() ns.Fire("GUILD_RANKS") end)
