-- Auto-inspect: who gets inspected, when it gives way, what is stored.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local OF = "Офицер Второй"
local CLOCK, UNIT, ASKED, NEAR, COMBAT = 1000, {}, {}, true, false
_G.GetTime = function() return CLOCK end
_G.UnitGUID = function(u) if u == "player" then return "Player-1-GM" end return UNIT[u] end
_G.CanInspect = function() return true end
_G.CheckInteractDistance = function() return NEAR end
_G.InCombatLockdown = function() return COMBAT end
_G.NotifyInspect = function(u) ASKED[#ASKED + 1] = u end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local A = ns.AutoInspect
local function later(s) CLOCK = CLOCK + s; NOW = NOW + s end
local function scan() local n = #ASKED; A.Scan(); return #ASKED - n end

check("nobody near", scan() == 0)
UNIT.target = "Player-1-GM"; check("not myself", scan() == 0)
UNIT.target = "Player-9-XX"; check("not a stranger", scan() == 0)
UNIT.target = nil; UNIT.nameplate7 = "Player-1-OF"
NEAR = false; check("not from afar", scan() == 0); NEAR = true
COMBAT = true; check("not in combat", scan() == 0); COMBAT = false
_G.InspectFrame = CreateFrame("Frame"); check("not over the inspect window", scan() == 0); InspectFrame:Hide()
A.SetOn(false); check("switched off", scan() == 0); A.SetOn(true)
ns.Prep.Enqueue(OF); check("raid preparation goes first", scan() == 0)
ns.Prep.QueueState = function() return { queued = 0 } end
check("nameplate inspected", scan() == 1 and ASKED[#ASKED] == "nameplate7")
later(10); check("no repeat without an answer", scan() == 0)
later(60); check("retry after a minute", scan() == 1)
local full = GetInventoryItemLink -- an item without a link is not loaded yet
_G.GetInventoryItemLink = function(u, slot) if slot ~= 1 then return full(u, slot) end end
FireEvent("INSPECT_READY", "Player-1-OF"); for _ = 1, 5 do RunTimers() end
local part = ns.GS.Get(OF)
later(61); check("a partial score is taken again", part and scan() == 1)
_G.GetInventoryItemLink = full
FireEvent("INSPECT_READY", "Player-1-OF")
local score, _, source = ns.GS.Get(OF)
check("score stored", score and score > part and source == "inspect")
later(3600); check("fresh: left alone", scan() == 0)
_G.GetInventoryItemLink = function(u, slot) if slot ~= 1 then return full(u, slot) end end
FireEvent("INSPECT_READY", "Player-1-OF"); for _ = 1, 5 do RunTimers() end
check("partial does not replace full", ns.GS.Get(OF) == score); _G.GetInventoryItemLink = full
later(3 * 3600); UNIT.nameplate7 = nil; UNIT.mouseover = "Player-1-OF"
local n = #ASKED; FireEvent("UPDATE_MOUSEOVER_UNIT"); check("old: mouse-over inspects", #ASKED == n + 1)
later(3 * 3600)
ns.AddonUsers.Uses = function() return true end
local get = ns.Sync.Get
ns.Sync.Get = function(c, id) if c == "gs" then return { s = 5, i = 5 }, { v = 0 } end return get(c, id) end
check("addon users share their own", scan() == 0)
ns.Sync.Get = get; ns.AddonUsers.Uses = function() return false end

-- sharing with the guild
local Ser = LibStub("AceSerializer-3.0")
local GS, GM = ns.GS, "Гм Фамилия"
local function recv(msg, sender) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), "GUILD", sender) end
local function put(who, id, d) recv({ t = "PUT", c = "gsi", i = id, r = { v = NOW * 1000, a = who, d = d } }, who) end
local puts, realPut = 0, ns.Sync.Put
ns.Sync.Put = function(...) puts = puts + 1 return realPut(...) end
UNIT = { target = "Player-1-OF" }
FireEvent("INSPECT_READY", "Player-1-OF"); GS.ShareNext()
local d = ns.Sync.Get("gsi", OF)
check("inspected score goes to the guild", puts == 1 and d and d.s == score and d.t == NOW)
later(100); FireEvent("INSPECT_READY", "Player-1-OF"); GS.ShareNext()
check("the same score is not sent again", puts == 1)
later(3 * 3600); FireEvent("INSPECT_READY", "Player-1-OF"); GS.ShareNext()
check("sent again once stale", puts == 2)
_G.GetInventoryItemLink = function(u, slot) if slot ~= 1 then return full(u, slot) end end
later(10); FireEvent("INSPECT_READY", "Player-1-OF"); for _ = 1, 5 do RunTimers() end; GS.ShareNext()
check("a partial score is not sent", puts == 2)
_G.GetInventoryItemLink = full
local RY, changed = "Рядовой", nil
ns.Listen("GS_CHANGED", function(name) changed = name end)
put(OF, RY, { s = 700, i = 50, t = NOW })
check("somebody else's inspect is shown", GS.Get(RY) == 700 and select(3, GS.Get(RY)) == "inspect" and changed == RY)
check("and nobody inspects again", not A.Needs(RY))
GS.ShareNext(); check("nor sends it again", puts == 2)
later(5); put(OF, RY, { s = -5, i = 50, t = NOW }); put(OF, RY, { s = 900, i = 50, t = NOW + 9999 }); put("Чужой", RY, { s = 901, i = 50, t = NOW })
put(OF, "Чужой", { s = 900, i = 50, t = NOW })
check("nonsense and strangers refused", GS.Get(RY) == 700 and not ns.Sync.Get("gsi", "Чужой"))
recv({ t = "PUT", c = "gs", i = RY, r = { v = (NOW - 5000) * 1000, a = RY, d = { s = 800, i = 55 } } }, RY)
check("older own score, addon gone: the inspect wins", GS.Get(RY) == 700)
ns.AddonUsers.Uses = function() return true end
check("addon in use: own score wins", GS.Get(RY) == 800)
print("ERRORS", ERRORS)
