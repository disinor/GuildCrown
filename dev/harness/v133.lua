-- 1.33.0: rights handed over by the guild master's copy, the newer version notice.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local GM, OF, RY = "Гм Фамилия", "Офицер Второй", "Рядовой"
local R = {
  {GM.."-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {OF.."-Realm","Офицер",1,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {RY.."-Realm","Рядовой",4,24,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
}
_G.GetNumGuildMembers = function() return #R, 3 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.InCombatLockdown = function() return COMBAT end
ns.VERSION = "1.33.0"
PLAYER = "Офицер" -- this copy is the officer's
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE"); RunTimers()
local P = ns.Perms
local function recv(msg, sender) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), "WHISPER", sender) end
local function rights(sender, h, t) recv({ t = "D", k = "rights", p = { h = h, e = "", t = t, n = 12 } }, sender) end
check("defaults first", P.Source() == nil and P.RankHas(1, "polls"))
rights(RY, "ffffffffff", NOW); check("a member cannot hand out rights", P.Source() == nil)
rights(GM, "ff01000004", NOW); check("the guild master can", P.Mask(1) == 1 and P.Mask(4) == 4 and P.Source() == "kept")
rights(GM, "ffffffffff", NOW - 50); check("older table ignored", P.Mask(4) == 4)
rights(GM, "zz", NOW + 5); check("broken table ignored", P.Mask(4) == 4)

-- the notice
local banners = {}
local real = ns.Notice.Banner
ns.Notice.Banner = function(title, text, sticky, action) banners[#banners + 1] = { text = text, action = action } return real(title, text, sticky, action) end
ns.OpenMain("home")
recv({ t = "HI", ver = "1.33.0" }, GM); RunTimers(); check("same version: silent", #banners == 0)
recv({ t = "HI", ver = "1.20.5" }, GM); RunTimers(); check("older version: silent", #banners == 0)
COMBAT = true
recv({ t = "HI", ver = "1.34.0" }, RY); RunTimers(); check("not in combat", #banners == 0)
COMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); RunTimers()
check("told after combat", #banners == 1 and banners[1].text:find("1.34.0", 1, true) and banners[1].text:find(RY, 1, true))
print(banners[1] and banners[1].text)
recv({ t = "HI", ver = "1.34.0" }, GM); RunTimers(); check("once per version", #banners == 1)
NOW = NOW + 86401; ns.Updates.Check(); check("again after a day", #banners == 2)
recv({ t = "RECS", recs = { { c = "addonu", i = GM, r = { v = NOW * 1000, a = GM, d = { ver = "1.35.0", at = NOW } } } } }, GM); RunTimers()
check("from the shared list, a newer one at once", #banners == 3 and banners[3].text:find("1.35.0", 1, true))
check("nonsense ignored", (function() recv({ t = "HI", ver = "9999" }, RY); RunTimers(); return #banners == 3 end)())
check("ours is newest", (function() ns.VERSION = "1.35.0" return ns.Updates.Newest() == nil end)())

-- the guild master's side: sends to a copy that shows up, once
PLAYER = "Гм"
GuildCrownSync.rights = nil; ns.Sync.peers = {}
local sent = {}
ns.Sync.SendTo = function(name, kind, p) if kind == "rights" then sent[#sent + 1] = { name, p } end end
GUILD_INFO = "Привет"; P.Load()
check("master saves", P.Save({ [1] = 7, [4] = 8 }) and P.Source() == "kept" and GUILD_INFO == "Привет")
recv({ t = "HI", ver = "1.33.0" }, RY); recv({ t = "HI", ver = "1.33.0" }, RY)
check("handed over once", #sent == 1 and sent[1][1] == RY and sent[1][2].h:sub(1, 4) == "ff07")
NOW = NOW + 5; P.Save({ [1] = 3 }); check("a new table is handed over at once", #sent == 2 and sent[2][2].h:sub(1, 4) == "ff03")
GUILD_INFO = "Кто-то стёр"; P.Load(); ns.OpenMain("settings")
check("cleared info: rights stay", P.Mask(1) == 3 and not P.InfoIsCurrent())
local copied; ns.UI.CopyWindow = function(_, text) copied = text end
local real = ns.PageSettingsView; if real then real.copy:GetScript("OnClick")(real.copy); check("line to paste", copied == P.InfoLine()) end
GuildCrownSync.rights = nil; P.Load(); ns.OpenMain("settings")
if real then check("the defaults can be saved as they are", P.Source() == nil and real.status:GetText():find("закрепить", 1, true)); real.save:GetScript("OnClick")(real.save); check("saved", P.Source() == "kept" and P.Mask(1) == 4095) end
print("ERRORS", ERRORS)
