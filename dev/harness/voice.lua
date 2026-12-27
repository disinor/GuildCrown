-- The guild's voice channel: joining with and without a login, leaving, refusals.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local after = {}
_G.C_Timer.After = function(s, fn) after[#after + 1] = { s, fn } end
local said = {}
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
ns.Print = function(t) said[#said + 1] = t end
local V = ns.Voice
_G.C_VoiceChat = nil
local ok, err = V.Join(); check("no voice in this client: says so", not ok and err ~= nil and V.State() == "off")

local ch, active, logged, calls = nil, nil, false, {}
_G.C_Club = _G.C_Club or {}
C_Club.GetGuildClubId = function() return "77" end
C_Club.GetStreams = function() return { { streamId = "1", streamType = 0 }, { streamId = "2", streamType = 1 }, { streamId = "3", streamType = 2 } } end
_G.C_VoiceChat = {
  IsEnabled = function() return true end, CanPlayerUseVoiceChat = function() return true end,
  IsLoggedIn = function() return logged end, Login = function() calls[#calls + 1] = "login" return 1 end,
  GetChannelForCommunityStream = function(c, s) if c == "77" and s == "2" then return ch end end,
  GetActiveChannelID = function() return active end,
  RequestJoinAndActivateCommunityStreamChannel = function(c, s) calls[#calls + 1] = "join " .. c .. "/" .. s end,
  ActivateChannel = function(id) calls[#calls + 1] = "activate" active = id FireEvent("VOICE_CHAT_CHANNEL_ACTIVATED", id) end,
  DeactivateChannel = function(id) calls[#calls + 1] = "deactivate" active = nil FireEvent("VOICE_CHAT_CHANNEL_DEACTIVATED", id) end,
}
ns.OpenMain("guild"); local b = _G.GuildCrownMainFrame.voice
check("in the title bar, on every page", b:IsShown() and (function() ns.OpenMain("stats") return b:IsVisible() end)())
local member = _G.IsInGuild; _G.IsInGuild = function() return false end; FireEvent("PLAYER_GUILD_UPDATE"); check("no guild: no button", not b:IsShown())
_G.IsInGuild = member; FireEvent("PLAYER_GUILD_UPDATE"); check("and back", b:IsShown())
local function click() b:GetScript("OnClick")(b) end
click(); check("logs in first", calls[1] == "login" and #calls == 1 and V.State() == "joining")
logged = true; FireEvent("VOICE_CHAT_LOGIN", 0)
check("then asks for the guild channel, not the officers'", calls[2] == "join 77/2", calls[2])
FireEvent("VOICE_CHAT_CHANNEL_JOINED", 0, 3, 1, nil, nil); check("a party channel is not ours", V.State() == "joining" and #calls == 2)
ch = { channelID = 9, members = { { isActive = true }, { isActive = true }, { isActive = false } } }; active = 9
FireEvent("VOICE_CHAT_CHANNEL_JOINED", 0, 9, 4, "77", "2"); FireEvent("VOICE_CHAT_CHANNEL_ACTIVATED", 9)
local s, n = V.State(); check("connected, two are there", s == "on" and n == 2 and b.on:IsShown(), s)
for _, t in ipairs(after) do if t[1] == 20 then t[2]() end end
check("the timer is silent after success", #said == 0 and V.State() == "on", said[1])
click(); check("a second click leaves", calls[#calls] == "deactivate" and V.State() == "off" and not b.on:IsShown())
click(); check("joined before: only switched on", calls[#calls] == "activate" and V.State() == "on")
click(); ch = nil; after = {}; click(); check("asked again", V.State() == "joining")
for _, t in ipairs(after) do if t[1] == 20 then t[2]() end end
check("no answer: says so and lets go", V.State() == "off" and #said == 1)
C_VoiceChat.RequestJoinAndActivateCommunityStreamChannel = function() error("forbidden") end
click(); check("refused: says so", V.State() == "off" and #said == 2)
C_VoiceChat.IsEnabled = function() return false end
click(); check("switched off in the game: says so", V.State() == "off" and #said == 3)
print("ERRORS", ERRORS)
