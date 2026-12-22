-- The number on the minimap button and the menu; no "player not found" spam
-- when someone logs out while records are being sent to them.
_G.ERR_CHAT_PLAYER_NOT_FOUND_S = 'Персонаж по имени "%s" в игре не найден.'
_G.ERR_FRIEND_OFFLINE_S = "%s выходит из игрового мира."
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local ME, OF = "Гм Фамилия", "Паша Фсб"
local R = {
  {ME.."-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {OF.."-Realm","Офицер",1,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
}
_G.GetNumGuildMembers = function() return #R, 2 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.UnitLevel = function() return 60 end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE"); RunTimers()
local function recv(msg, kind) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), kind or "WHISPER", OF) end
local function put(coll, id, d) recv({ t = "PUT", c = coll, i = id, r = { v = NOW * 1000 + 5, a = OF, d = d } }, "GUILD") end
local badge; local set = ns.SetMinimapBadge
check("minimap button has a counter", set ~= nil)
ns.SetMinimapBadge = function(n) badge = n; set(n) end
ns.Alerts.Update(); check("nothing waits", badge == 0)
ns.Groups.Post({ m = "L", d = "strat", r = "THD", x = "" })
recv({ t = "D", k = "lfg_want", p = { r = "H" } }); RunTimers()
check("a group request counts", badge == 1 and ns.Alerts.List()[1].key == "groups")
put("events", "e1", { title = "УБРС", kind = "raid", at = NOW + 7200, note = "", aud = { k = "all" }, by = OF, t = NOW })
put("polls", "p1", { q = "Когда?", o = { "А", "Б" }, aud = { k = "all" }, by = OF, t = NOW, e = NOW + 3600 }); RunTimers()
check("an event and a poll count", badge == 3)
ns.Notice.CheckQuestions(); ns.Alerts.Update(); check("still counted after the window was shown", badge == 3)
local button = _G.GuildCrownMinimapButton
if button then
  button:GetScript("OnClick")(button, "LeftButton"); check("a click opens the requests", ns.IsPageShown("groups"))
  button:GetScript("OnEnter")(button)
end
ns.Events.Answer("e1", ME, "Y"); ns.Polls.Vote("p1", ME, { 1 }); ns.Groups.Accept(OF); RunTimers()
check("answered: nothing waits", badge == 0)

-- sending records to a player who leaves
local sent = {}
local comm = LibStub("AceComm-3.0")
local CTL = ChatThrottleLib
CTL.SendAddonMessage = function(_, _, prefix, text, kind, target, _, cb, arg)
  if kind ~= "WHISPER" then return end
  sent[#sent + 1] = { target = target, done = function() if cb then cb(arg, true) end end }
end
local ids = {}
for i = 1, 45 do
  local id = "t" .. i
  ns.Sync.Put("test", id, { text = "x" }); ids[i] = id
end
sent = {}
ns.Sync.PushTo(OF, "test", ids)
local first = #sent
check("only the first portion goes at once", first > 0)
for i = 1, first do sent[i].done() end
check("the next one after it", #sent > first)
local before = #sent
FireEvent("CHAT_MSG_SYSTEM", OF .. " выходит из игрового мира.")
for i = first + 1, before do sent[i].done() end
check("nothing more once they left", #sent == before)
ns.Sync.PushTo(OF, "test", ids); check("nor a new batch", #sent == before)
recv({ t = "HI", ver = "1.43.0" }); ns.Sync.PushTo(OF, "test", ids)
check("sent again when they are back", #sent > before)
before = #sent
for _ = 1, 400 do local s = table.remove(sent, before + 1) if not s then break end s.done() end
check("everything arrives", #sent == before)

local function hidden(text)
  for _, f in ipairs(FILTERS.CHAT_MSG_SYSTEM or {}) do if f(nil, "CHAT_MSG_SYSTEM", text) then return true end end
  return false
end
local line = 'Персонаж по имени "Паша Фсб" в игре не найден.'
check("shown when we sent nothing", not hidden(line))
ns.Sync.NoteAddonMessage("GuildCrown1", "x", "WHISPER", "Паша Фсб-Realm")
check("hidden after our addon message", hidden(line))
check("other lines stay", not hidden("Паша Фсб выходит из игрового мира."))
ns.Sync.NoteChatMessage("привет", "WHISPER", nil, "Паша Фсб")
check("shown after the player's own whisper", not hidden(line))
NOW = NOW + 60; ns.Sync.NoteAddonMessage("DBM", "x", "WHISPER", OF)
check("other addons are left alone", not hidden(line))
print("ERRORS", ERRORS)
