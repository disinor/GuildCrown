-- Regression smoke test: every page, every raid tab and every slash command
-- opens without errors for a guild master, a member without rights and a
-- player outside a guild, with empty data (a fresh install).
local root = arg[1]
local mode = arg[2]
local self = arg[0]
if not mode then
  local fails = 0
  for _, m in ipairs({ "gm", "member", "noguild" }) do
    local p = io.popen(("lua %q %q %s 2>&1"):format(self, root, m))
    local out = p:read("a"); p:close()
    local bad = out:match("ERRORS%s+[1-9]") or out:find("LOAD FAIL") or out:find("^lua:") or out:find("\nlua:")
    print((bad and "FAIL " or "ok   ") .. m)
    if bad then io.write(out) fails = fails + 1 end
  end
  print("ERRORS", fails)
  return
end

local H = (self:match("^(.*/)") or "./")
dofile(H .. "stub.lua")
_G.UnitIsConnected = _G.UnitIsConnected or function() return true end
_G.GetBuildInfo = _G.GetBuildInfo or function() return "1.60.1", "71542", "Dec 1 2026", 16001 end
if mode == "member" then
  PLAYER = "Рядовой"
  GUIDS["Рядовой"] = "Player-1-RD"
  _G.CanEditGuildInfo = function() return false end
  _G.CanGuildInvite = function() return false end
  _G.GetGuildInfo = function() return "Тестовая гильдия", "Новичок", 4 end
elseif mode == "noguild" then
  _G.IsInGuild = function() return false end
  _G.GetGuildInfo = function() return nil end
  _G.GetNumGuildMembers = function() return 0, 0 end
  _G.GetGuildInfoText = function() return "" end
end
local ns = dofile(H .. "run2.lua")
ERRORS = ERRORS or 0
local function try(label, fn)
  local ok, err = pcall(fn)
  if ok then print("ok   " .. label) else print("FAIL " .. label .. ": " .. tostring(err)) ERRORS = ERRORS + 1 end
end
FireEvent("ADDON_LOADED", "GuildCrown")
FireEvent("PLAYER_LOGIN")
FireEvent("PLAYER_ENTERING_WORLD", true, false)
FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
for _, key in ipairs({ "home", "guild", "messages", "announce", "statics", "raids", "groups", "polls", "events", "recruit", "stats", "settings" }) do
  try("page " .. key, function() ns.OpenMain(key) end)
  RunTimers()
end
for _, key in ipairs({ "sessions", "attendance", "epgp", "loot", "prep", "supplies", "comp", "notes", "history" }) do
  try("raid tab " .. key, function() ns.OpenMain("raids"); ns.RaidsView.ShowTab(key) end)
end
for _, cmd in ipairs({ "", "help", "sync", "blocked", "api" }) do
  try("slash '" .. cmd .. "'", function() ns.SlashCommand(cmd) end)
end
try("events again", function()
  FireEvent("GUILD_ROSTER_UPDATE"); FireEvent("GROUP_ROSTER_UPDATE"); RunTimers()
  ns.Fire("ROSTER"); ns.Fire("PEERS"); ns.Fire("PERMS"); ns.Fire("SYNC_CHANGED")
end)
print("ERRORS", ERRORS)
