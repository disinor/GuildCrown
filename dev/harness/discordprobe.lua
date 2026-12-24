-- /gcrown discord records guild chat with its Discord fields and shows them.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN")
_G.GetBuildInfo = function() return "1.60.1", "71542", "Dec 1 2026", 16001 end
local SECRET = "hidden words"
_G.issecretvalue = function(v) return v == SECRET end
_G.C_Discord = { GetServerName = function() end }
local bad = 0
local function check(name, ok) print(ok and "ok" or "FAIL", name) if not ok then bad = bad + 1 end end
local text, sent
ns.UI.CopyWindow = function(_, t) text = t end
_G.C_ChatInfo = _G.C_ChatInfo or {}
_G.C_ChatInfo.SendChatMessage = function(m, c) sent = c .. ":" .. m end

FireEvent("CHAT_MSG_GUILD", "before")
ns.SlashCommand("discord")
check("first call only starts", text == nil)
ns.SlashCommand("discord")
check("nothing before the start", text and not text:find("before", 1, true))
FireEvent("CHAT_MSG_GUILD", "!go |cff", "", nil, { userID = "42", inner = { name = "Vasya" } })
FireEvent("CHAT_MSG_GUILD", SECRET, "Someone")
ns.SlashCommand("discord")
check("text, pipes escaped", text:find('1 (string): "!go ||cff"', 1, true))
check("nested table after a nil", text:find('4 (table): { inner = { name = "Vasya" }, userID = "42" }', 1, true))
check("secret not read", text:find("<secret>", 1, true) and not text:find(SECRET, 1, true))
check("functions listed", text:find("C_Discord: GetServerName", 1, true))
for i = 1, 60 do FireEvent("CHAT_MSG_GUILD", "line" .. i) end
ns.SlashCommand("discord")
check("old records dropped", not text:find('"line20"', 1, true) and text:find('"line21"', 1, true) and text:find('"line60"', 1, true))
ns.SlashCommand("discord send")
check("test line goes to the guild", sent and sent:find("^GUILD:GuildCrown test"))
ns.SlashCommand("discord stop")
text = nil
FireEvent("CHAT_MSG_GUILD", "after stop")
ns.SlashCommand("discord"); ns.SlashCommand("discord")
check("stop forgets and stops", text and not text:find("after stop", 1, true) and not text:find("line60", 1, true))
print("ERRORS", (ERRORS or 0) + bad)
