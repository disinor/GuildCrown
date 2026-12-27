_G.GetInstanceInfo = _G.GetInstanceInfo or function() return "", "none", 0, "", 0, 0, false, 0 end
EVENTS = {}
-- Minimal WoW API stub: permissive frames, fake guild roster.
local unpack = table.unpack or unpack
_G.unpack = unpack
function _G.loadstring(s) return load(s) end
_G.strmatch = string.match; _G.strsub=string.sub; _G.strbyte=string.byte; _G.strchar=string.char; _G.strfind=string.find
_G.gsub=string.gsub; _G.strlen=string.len; _G.format=string.format; _G.tinsert=table.insert; _G.tremove=table.remove
_G.wipe=function(t) for k in pairs(t) do t[k]=nil end return t end
_G.max=math.max; _G.min=math.min; _G.floor=math.floor; _G.mod=math.fmod
_G.date = os.date
_G.debugstack = function() return "" end
_G.geterrorhandler = function() return function(e) print("ERROR HANDLER: "..tostring(e)); _G.ERRORS=(_G.ERRORS or 0)+1 end end
_G.securecallfunction = function(f,...) return f(...) end
_G.issecurevariable=function() return true end
_G.hooksecurefunc = function() end
_G.GetTime = os.clock
_G.GetServerTime = function() return os.time() end
_G.time = os.time
_G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
_G.UISpecialFrames = {}
_G.SOUNDKIT = {}
_G.PlaySound = function() end
_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) print("CHAT: "..m) end }
_G.RAID_CLASS_COLORS = setmetatable({}, {__index=function() return {r=1,g=1,b=1} end})
_G.CLASS_ICON_TCOORDS = setmetatable({}, {__index=function() return {0,1,0,1} end})
_G.SlashCmdList = {}
_G.Enum = { ClubType = { Character = 1, BattleNet = 0 } }
local scripts = {}
local function newObj(kind, name)
  local o = { __kind = kind, __shown = true, __scripts = {}, __w = 100, __h = 20, __text = "" }
  local mt = {}
  mt.__index = function(t, k)
    if type(k) == "string" and k:match("^[%l_]") then return nil end
    local f = function(self, ...) return nil end
    if k == "SetScript" then return function(self, n, fn) self.__scripts[n] = fn end end
    if k == "GetScript" then return function(self, n) return self.__scripts[n] end end
    if k == "HookScript" then return function(self, n, fn) local old = self.__scripts[n]; self.__scripts[n] = function(...) if old then old(...) end fn(...) end end end
    if k == "Show" then return function(self) self.__shown = true; if self.__scripts.OnShow then self.__scripts.OnShow(self) end end end
    if k == "Hide" then return function(self) self.__shown = false; if self.__scripts.OnHide then self.__scripts.OnHide(self) end end end
    if k == "SetShown" then return function(self, v) if v then self:Show() else self:Hide() end end end
    if k == "IsShown" or k == "IsVisible" then return function(self) return self.__shown end end
    if k == "SetSize" then return function(self, w, h) self.__w, self.__h = w, h end end
    if k == "SetWidth" then return function(self, w) self.__w = w end end
    if k == "SetHeight" then return function(self, h) self.__h = h end end
    if k == "GetWidth" then return function(self) return self.__w end end
    if k == "GetHeight" then return function(self) return self.__h end end
    if k == "GetSize" then return function(self) return self.__w, self.__h end end
    if k == "GetScale" then return function() return 1 end end
    if k == "GetEffectiveScale" then return function() return 1 end end
    if k == "SetText" then return function(self, v) self.__text = v end end
    if k == "GetText" then return function(self) return self.__text end end
    if k == "GetStringWidth" then return function(self) return #tostring(self.__text) * 6 end end
    if k == "GetFont" then return function() return "font", 12, "" end end
    if k == "GetTexture" then return function() return "tex" end end
    if k == "GetVertexColor" then return function() return 1,1,1,1 end end
    if k == "GetFrameLevel" then return function() return 1 end end
    if k == "GetParent" then return function(self) return self.__parent end end
    if k == "IsEnabled" then return function() return true end end
    if k == "HasFocus" then return function() return false end end
    if k == "GetCenter" then return function() return 0,0 end end
    if k == "GetLineHeight" then return function() return 12 end end
    if k == "RegisterEvent" then return function(self, e) EVENTS[e] = EVENTS[e] or {}; for _, o in ipairs(EVENTS[e]) do if o == self then return end end table.insert(EVENTS[e], self) end end
    if k == "CreateTexture" or k == "CreateFontString" then
      return function(self) local c = newObj("Region"); c.__parent = self; return c end
    end
    if k == "SetFont" then return function() return true end end
    return f
  end
  return setmetatable(o, mt)
end
_G.CreateFrame = function(kind, name, parent)
  local o = newObj(kind, name); o.__parent = parent
  if name then _G[name] = o end
  return o
end
_G.UIParent = CreateFrame("Frame", "UIParent"); UIParent.__h = 768; UIParent.__w = 1366
_G.Minimap = CreateFrame("Frame", "Minimap")
_G.GameTooltip = CreateFrame("GameTooltip", "GameTooltip")
_G.BackdropTemplateMixin = {}
_G.CreateColor = function(...) return {...} end
_G.C_Timer = { After = function(s, fn) _G.TIMERS = _G.TIMERS or {}; table.insert(_G.TIMERS, fn) end, NewTicker = function() return {} end }
_G.C_AddOns = { GetAddOnMetadata = function() return "1.2.0" end }
_G.C_CreatureInfo = { GetClassInfo = function(id) return { className = "Класс"..id, classFile = "WARRIOR" } end }
_G.LOCALIZED_CLASS_NAMES_MALE = {}
_G.LOCALIZED_CLASS_NAMES_FEMALE = {}
-- Guild
local roster = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","Оргриммар","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Офицер Второй-Realm","Офицер",1,60,"Маг","Оргриммар","note","on",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {"Рядовой-Realm","Рядовой",4,42,"Жрец","","","",false,0,"PRIEST"},
}
_G.PLAYER = "Гм"
_G.UnitName = function() return PLAYER end
_G.UnitGUID = function() return GUIDS[PLAYER] end
GUIDS = { ["Гм"] = "Player-1-GM", ["Офицер"] = "Player-1-OF" }
_G.GetUnitName = function() return PLAYER end
_G.IsInGuild = function() return true end
_G.GetGuildInfo = function() return "Тестовая гильдия", "Глава", 0 end
_G.GetNumGuildMembers = function() return #roster, 2 end
_G.GetGuildRosterInfo = function(i) return unpack(roster[i]) end
_G.GetGuildRosterLastOnline = function() return 0,0,3,2 end
_G.GuildControlGetNumRanks = function() return 5 end
_G.GuildControlGetRankName = function(i) return ({"Глава","Офицер","Ветеран","Член","Новичок"})[i] end
_G.GUILD_INFO = "Привет гильдия"
_G.GetGuildInfoText = function() return GUILD_INFO end
_G.SetGuildInfoText = function(t) GUILD_INFO = t end
_G.CanEditGuildInfo = function() return true end
_G.IsGuildLeader = function() return PLAYER == "Гм" end
_G.CanGuildInvite = function() return true end
_G.GetRealmName = function() return "" end
_G.GetNormalizedRealmName = function() return nil end
_G.UnitFactionGroup = function() return "Horde" end
_G.C_GuildInfo = { GuildRoster = function() end, GetGuildTabardInfo = function() return nil end }
_G.IsControlKeyDown = function() return false end
_G.IsShiftKeyDown = function() return false end
_G.InCombatLockdown = function() return false end
_G.GetLocale = function() return os.getenv("GC_LOCALE") or "ruRU" end
_G.C_FriendList = { SendWho = function() end, SetWhoToUi = function() end, GetNumWhoResults = function() return 0,0 end }
_G.C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end, SendAddonMessage = function(...) _G.SENT = (_G.SENT or 0) + 1 end, IsAddonMessagePrefixRegistered=function() return true end, InChatMessagingLockdown = function() return false end, GetGeneralChannelLocalID = function() return 1 end, SendChatMessage = function() end }
_G.SendAddonMessage = C_ChatInfo.SendAddonMessage
_G.GetFramerate = function() return 60 end
_G.ChatFrameUtil = {}
_G.GetMinimapShape = function() return "ROUND" end
_G.GetCursorPosition = function() return 0,0 end
_G.ERR_GUILD_INVITE_S = "Вы пригласили %s"
_G.ERR_GUILD_DECLINE_S = "%s отказался"
_G.ERR_GUILD_DECLINE_AUTO_S = "%s auto"
_G.ERR_ALREADY_INVITED_TO_GUILD_S = "%s уже"
_G.ERR_GUILD_JOIN_S = "%s вступил"
_G.MenuResponse = {}

function FireEvent(e, ...)
  for _, f in ipairs(EVENTS[e] or {}) do
    local fn = f.__scripts.OnEvent
    if fn then local ok, err = pcall(fn, f, e, ...) if not ok then print("EVENT ERR "..e..": "..err); ERRORS=(ERRORS or 0)+1 end end
  end
end
function RunTimers()
  local t = TIMERS or {}; TIMERS = {}
  for _, fn in ipairs(t) do local ok, err = pcall(fn) if not ok then print("TIMER ERR: "..err); ERRORS=(ERRORS or 0)+1 end end
end
_G.Ambiguate = function(n) return (n:match("^[^-]+")) end
_G.CanGuildPromote = function() return true end
_G.CanGuildDemote = function() return true end
_G.CanGuildRemove = function() return true end
_G.CanEditPublicNote = function() return true end
_G.CanViewOfficerNote = function() return true end
_G.CanEditOfficerNote = function() return PLAYER == "Гм" end
ACTIONS = {}
_G.GuildPromote = function(n) table.insert(ACTIONS, "promote "..n) end
_G.GuildDemote = function(n) table.insert(ACTIONS, "demote "..n) end
_G.GuildUninvite = function(n) table.insert(ACTIONS, "uninvite "..n) end
_G.GuildRosterSetPublicNote = function(i, t) table.insert(ACTIONS, "note "..i.." "..t) end
_G.GuildRosterSetOfficerNote = function(i, t) table.insert(ACTIONS, "onote "..i.." "..t) end
_G.C_PartyInfo = { InviteUnit = function(n) table.insert(ACTIONS, "invite "..n) end }
_G.StaticPopupDialogs = {}
_G.StaticPopup_Show = function(which, a, b, data) table.insert(ACTIONS, "popup "..which.." "..a); StaticPopupDialogs[which].OnAccept(nil, data) end
-- guild control
_G.IsGuildLeader = function() return PLAYER == "Гм" end
RANKS = { {name="Глава"}, {name="Офицер"}, {name="Ветеран"}, {name="Рядовой"}, {name="Новичок"} }
for i, r in ipairs(RANKS) do r.flags = {}; for f = 1, 18 do r.flags[f] = i <= 2 or f <= 2 end; r.gold = i == 1 and 0 or 100; r.tabs = {{true,true,false,5},{true,false,false,0}} end
CUR = 1
_G.GuildControlGetNumRanks = function() return #RANKS end
_G.GuildControlGetRankName = function(o) return RANKS[o] and RANKS[o].name end
_G.GuildControlSetRank = function(o) CUR = o; PENDING = { flags = {}, tabs = {} } end
_G.C_GuildInfo = _G.C_GuildInfo or {}
_G.C_GuildInfo.GuildControlGetRankFlags = function(o) local t = {} for i, v in ipairs(RANKS[o].flags) do t[i] = v end return t end
_G.GuildControlSetRankFlag = function(i, v) PENDING.flags[i] = v end
_G.GuildControlSaveRank = function(name) local r = RANKS[CUR]; r.name = name; for i, v in pairs(PENDING.flags) do r.flags[i] = v end; if PENDING.gold then r.gold = PENDING.gold end; for t, p in pairs(PENDING.tabs) do for k, v in pairs(p) do r.tabs[t][k] = v end end; table.insert(ACTIONS, "save "..CUR.." "..name) end
_G.GuildControlAddRank = function(n) table.insert(RANKS, {name=n, flags={}, gold=0, tabs={{false,false,false,0},{false,false,false,0}}}) end
_G.GuildControlDelRank = function(n) table.remove(RANKS) end
for i = 1, 18 do _G["GUILDCONTROL_OPTION"..i] = "Право "..i end
_G.GetNumGuildBankTabs = function() return 2 end
_G.GetGuildBankTabInfo = function(t) return "Вкладка-"..t end
_G.GetGuildBankWithdrawGoldLimit = function() return RANKS[CUR].gold end
_G.SetGuildBankWithdrawGoldLimit = function(g) PENDING.gold = g end
_G.GetGuildBankTabPermissions = function(t) return unpack(RANKS[CUR].tabs[t]) end
_G.SetGuildBankTabPermissions = function(t, i, v) PENDING.tabs[t] = PENDING.tabs[t] or {}; PENDING.tabs[t][i] = v end
_G.SetGuildBankTabItemWithdraw = function(t, n) PENDING.tabs[t] = PENDING.tabs[t] or {}; PENDING.tabs[t][4] = n end
_G.IsInGroup = function() return GROUP_N and GROUP_N > 0 end
_G.IsInRaid = function() return IN_RAID end
_G.UnitIsGroupLeader = function() return true end
_G.UnitInParty = function() return false end
_G.UnitInRaid = function() return false end
_G.UnitExists = _G.UnitExists or function(u) return u == "player" end
_G.C_PartyInfo.ConvertToRaid = function() IN_RAID = true; table.insert(ACTIONS, "convert") end
_G.GetCursorPosition = function() return 100, 100 end
-- gear: epic ilvl 76 items (rarity 4) in main slots
ITEMS = { [1]="INVTYPE_HEAD",[2]="INVTYPE_NECK",[3]="INVTYPE_SHOULDER",[5]="INVTYPE_CHEST",[6]="INVTYPE_WAIST",[7]="INVTYPE_LEGS",[8]="INVTYPE_FEET",[9]="INVTYPE_WRIST",[10]="INVTYPE_HAND",[11]="INVTYPE_FINGER",[12]="INVTYPE_FINGER",[13]="INVTYPE_TRINKET",[14]="INVTYPE_TRINKET",[15]="INVTYPE_CLOAK",[16]="INVTYPE_2HWEAPON",[18]="INVTYPE_RANGED" }
_G.GetInventoryItemLink = function(unit, slot) if ITEMS[slot] then return "item:" .. slot end end
_G.GetInventoryItemID = function(unit, slot) if ITEMS[slot] then return slot end end
_G.GetItemInfo = function(link) local slot = tonumber(link:match("item:(%d+)")); return "x", link, 4, 76, 60, "", "", 1, ITEMS[slot] end
_G.C_Item = { GetItemInfo = _G.GetItemInfo }
_G.UnitClass = function() return "Воин", "WARRIOR" end
RAID = nil
_G.GetNumGroupMembers = function() return RAID and #RAID or 0 end
_G.GetRaidRosterInfo = function(i) local r = RAID[i]; return r.n, 0, r.g end
_G.SetRaidSubgroup = function(i, g) table.insert(ACTIONS, "set "..RAID[i].n.." "..g); RAID[i].g = g end
_G.SwapRaidSubgroup = function(i, j) table.insert(ACTIONS, "swap "..RAID[i].n.." "..RAID[j].n); RAID[i].g, RAID[j].g = RAID[j].g, RAID[i].g end
_G.UnitIsGroupAssistant = function() return false end
_G.SendChatMessage = function(msg, chan) table.insert(ACTIONS, "chat "..chan..": "..msg) end
