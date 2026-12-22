-- GuildCrown guild actions: whisper, group invite; officer-note visibility. Rank changes and
-- removal are protected by the game (addons may not call them): those stay in
-- the game's own guild window.
-- The game decides what the player may do (their rank's guild rights); these
-- checks only grey out buttons the server would refuse anyway.

local _, ns = ...
local Tr = ns.Tr

local A = {}
ns.GuildActions = A


-- Newer clients moved some of these checks into C_GuildInfo.
local function Allowed(name)
    local fn = (C_GuildInfo and type(C_GuildInfo[name]) == "function" and C_GuildInfo[name])
        or (type(_G[name]) == "function" and _G[name])
    if not fn then return false end
    local ok, result = pcall(fn)
    return ok and result and true or false
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return false, Tr["Игра не поддерживает это действие."] end
    local ok = pcall(fn, ...)
    if not ok then return false, Tr["Игра отклонила действие."] end
    return true
end

function A.CanViewOfficerNote()
    return Allowed("CanViewOfficerNote") or (IsGuildLeader and IsGuildLeader() and true or false)
end




function A.Whisper(m)
    if ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(m.fullName)
    elseif ChatFrame_SendTell then
        ChatFrame_SendTell(m.fullName)
    end
end

function A.InviteToGroup(m)
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    return Call(invite, m.fullName)
end
