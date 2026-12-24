-- GuildCrown voice: joins and leaves the game's own voice channel of the guild (the one
-- behind the headset in the guild window). Everything is asked through pcall: the client
-- may lack a function or forbid it, then the player is told where to click by hand.
-- Fires "VOICE" when the state changes.

local _, ns = ...
local Tr = ns.Tr

local V = {}
ns.Voice = V

local WAIT = 20         -- seconds without an answer: the attempt has failed
local GUILD_STREAM = Enum and Enum.ClubStreamType and Enum.ClubStreamType.Guild or 1
local SUCCESS, PENDING, ALREADY = 0, 1, 6 -- VoiceChatStatusCode

local joining           -- a table of this attempt while it lasts
local requested = false -- the channel itself was asked for, not only the login

local function Call(name, ...)
    local fn = C_VoiceChat and C_VoiceChat[name]
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

-- One value, or nil when the call failed.
local function Ask(name, ...)
    local ok, value = Call(name, ...)
    if ok then return value end
end

-- The guild's club and its common chat stream; nil until the game has loaded them.
local function Stream()
    if not IsInGuild() or not C_Club or not C_Club.GetGuildClubId or not C_Club.GetStreams then return nil end
    local ok, club = pcall(C_Club.GetGuildClubId)
    if not ok or not club then return nil end
    local ok2, streams = pcall(C_Club.GetStreams, club)
    for _, s in ipairs(ok2 and type(streams) == "table" and streams or {}) do
        if s.streamType == GUILD_STREAM then return club, s.streamId end
    end
end

local function Channel()
    local club, stream = Stream()
    if not club then return nil end
    local ch = Ask("GetChannelForCommunityStream", club, stream)
    return type(ch) == "table" and ch or nil
end

local function Active(ch)
    return ch ~= nil and ch.channelID ~= nil and Ask("GetActiveChannelID") == ch.channelID
end

-- "on" | "joining" | "off", and how many are talking there (nil when unknown).
function V.State()
    local ch = Channel()
    if Active(ch) then
        local n = 0
        for _, m in pairs(type(ch.members) == "table" and ch.members or {}) do
            if type(m) == "table" and m.isActive then n = n + 1 end
        end
        return "on", n > 0 and n or nil
    end
    return joining and "joining" or "off"
end

local function Changed()
    if joining and Active(Channel()) then joining = nil end
    ns.Fire("VOICE")
end

local BY_HAND = Tr[" Попробуйте вручную: окно гильдии игры, значок наушников у канала «Гильдия»."]

local function Fail(why)
    joining = nil
    ns.Print(Tr["голосовой чат гильдии: "] .. why .. BY_HAND)
    ns.Fire("VOICE")
end

local function Request()
    local ch = Channel()
    local ok
    requested = true
    if ch and ch.channelID then ok = Call("ActivateChannel", ch.channelID) -- joined before, only not switched on
    else ok = Call("RequestJoinAndActivateCommunityStreamChannel", Stream()) end
    if not ok then Fail(Tr["игра не дала подключиться."]) end
end

-- Returns ok, err.
function V.Join()
    if not IsInGuild() then return false, Tr["Персонаж не состоит в гильдии."] end
    if V.State() ~= "off" then return true end
    if not C_VoiceChat or not C_VoiceChat.RequestJoinAndActivateCommunityStreamChannel then
        return false, Tr["В этой версии игры аддон не может подключить голосовой чат."] .. BY_HAND
    end
    if Ask("IsEnabled") == false or Ask("CanPlayerUseVoiceChat") == false then
        return false, Tr["Голосовой чат выключен в настройках игры или недоступен вашей учётной записи."]
    end
    if not Stream() then return false, Tr["Игра ещё не загрузила каналы гильдии. Повторите через минуту."] end
    local mine = {}
    joining, requested = mine, false
    C_Timer.After(WAIT, function()
        if joining == mine then Fail(Tr["игра не ответила."]) end
    end)
    if Ask("IsLoggedIn") == false then
        local status = Ask("Login")
        if status == SUCCESS or status == ALREADY then Request()
        elseif status ~= PENDING then Fail(Tr["не удалось войти в голосовую службу."]) end
        -- pending: VOICE_CHAT_LOGIN comes
    else
        Request()
    end
    ns.Fire("VOICE")
    return true
end

function V.Leave()
    joining = nil
    local ch = Channel()
    if Active(ch) and not Call("DeactivateChannel", ch.channelID) then
        ns.Print(Tr["голосовой чат гильдии: "] .. Tr["игра не дала отключиться."] .. BY_HAND)
    end
    ns.Fire("VOICE")
end

-- An event the client does not know is an error when registered.
local function On(event, fn) pcall(ns.On, event, fn) end

On("VOICE_CHAT_LOGIN", function(status)
    if not joining or requested then return end
    if status == SUCCESS or status == ALREADY then Request()
    else Fail(Tr["не удалось войти в голосовую службу."]) end
end)
On("VOICE_CHAT_CHANNEL_JOINED", function(status, _, _, club)
    if not joining then return Changed() end
    if club == nil or club ~= Stream() then return end -- a party's or a raid's channel
    if status ~= SUCCESS then return Fail(Tr["игра не дала подключиться."]) end
    Changed()
    if joining then Request() end -- joined, but not switched on
end)
for _, event in ipairs({ "VOICE_CHAT_CHANNEL_ACTIVATED", "VOICE_CHAT_CHANNEL_DEACTIVATED", "VOICE_CHAT_CHANNEL_REMOVED",
    "VOICE_CHAT_LOGOUT", "VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED", "VOICE_CHAT_CHANNEL_MEMBER_REMOVED" }) do
    On(event, Changed)
end
