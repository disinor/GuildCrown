local root = arg[1]
local H = (arg[0]:match("^(.*/)") or "./")
dofile(H .. "stub.lua")
FILTERS = {}
_G.ChatFrame_AddMessageEventFilter = function(e, fn) FILTERS[e] = FILTERS[e] or {}; table.insert(FILTERS[e], fn) end
WHISPERS = {}
_G.C_ChatInfo.SendChatMessage = function(text, kind, _, target) table.insert(WHISPERS, { text = text, kind = kind, to = target }) end
_G.SendChatMessage = _G.C_ChatInfo.SendChatMessage
NOW = os.time()
_G.GetServerTime = function() return NOW end
-- For tests where the login exchange is not the point (dev/harness/settle.lua tests it).
function SETTLED(ns)
  ns.Sync.Settled = function() return true end
  ns.Events.AnswersFresh = function() return true end
end
local ns = {}
for line in io.lines(root .. "/GuildCrown.toc") do
  if not line:match("^##") and line:match("%S") then
    local f = line:gsub("\\", "/")
    local chunk = assert(loadfile(root .. "/" .. f))
    local ok, err = pcall(chunk, "GuildCrown", ns)
    if not ok then print("LOAD FAIL " .. f .. ": " .. tostring(err)) os.exit(1) end
  end
end
return ns
