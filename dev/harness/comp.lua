-- Composition: roles (leader > static > game > class), counts, template warnings, moving between
-- groups, templates sync rights. Notes: task parsing, save, rights, show to raid, receive, boss auto-open, UI.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local Comp, N, bad = ns.Comp, ns.Notes, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local GM, OF = "Гм Фамилия", "Офицер Второй"
local CLS = { "WARRIOR", "MAGE", "PRIEST" }
RAID = { { n = "Гм", g = 1, guid = "Player-1-GM" }, { n = "Офицер", g = 1, guid = "Player-1-OF" },
         { n = "Чужак", g = 2, guid = "Player-9-XX" } }
IN_RAID, GROUP_N = true, 3
local function Idx(u) return tonumber((u or ""):match("^raid(%d+)$")) end
_G.GetRaidRosterInfo = function(i) local r = RAID[i]; return r.n, 0, r.g, 60, "", CLS[i], "", true end
_G.UnitGUID = function(u) local i = Idx(u); if i then return RAID[i] and RAID[i].guid end return GUIDS[PLAYER] end
_G.GetUnitName = function(u) local i = Idx(u); if i then return RAID[i] and RAID[i].n end return PLAYER end
_G.UnitExists = function() return true end
local GAMEROLE = { raid3 = "TANK" }
_G.UnitGroupRolesAssigned = function(u) return GAMEROLE[u] or "NONE" end
LOCALIZED_CLASS_NAMES_MALE.PRIEST = "Жрец"; LOCALIZED_CLASS_NAMES_MALE.MAGE = "Маг"

-- roles: GM warrior -> D by class, officer mage -> D, stranger: game says tank
local m = Comp.Members()
local by = {}; for _, x in ipairs(m) do by[x.name] = x end
check(#m == 3 and by[GM] and by[OF] and by["Чужак"], "members with full names")
check(by["Чужак"].role == "T" and by["Чужак"].roleFrom == "игра", "game role")
check(by[GM].role == "D" and by[GM].roleFrom == "класс", "class role")
Comp.SetRole(OF, "H")
check(Comp.RoleOf(OF) == "H", "leader's role wins")
local c = Comp.Counts(Comp.Members())
check(c.roles.T == 1 and c.roles.H == 1 and c.roles.D == 1 and c.classes.MAGE == 1, "counts")
-- template
local ok, err, tid = Comp.SaveTemplate(nil, { n = "Обитель 10", size = 10, need = { T = 2, H = 3 }, cls = { PRIEST = 2, MAGE = 1 } })
check(ok, "template saved " .. tostring(err))
check(not Comp.SaveTemplate(nil, { n = "", size = 10, need = { T = 0, H = 0 }, cls = {} }), "empty name refused")
local w = Comp.Warnings(Comp.Members(), ns.Sync.Get(Comp.COLL, tid))
for _, l in ipairs(w) do print("  warn:", l) end
check(#w == 4, "players, tanks, heals, priest missing")
-- forged template from a plain member
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "rcomp", i = "x", r = { v = ns.Now() * 1000 + 5, a = "Рядовой",
  d = { n = "Ложный", size = 10, need = { T = 0, H = 0 }, cls = {} } } }), "GUILD", "Рядовой")
check(ns.Sync.Get(Comp.COLL, "x") == nil, "member cannot write templates")
-- moving: group 2 has room -> set
ACTIONS = {}
check(Comp.Move(1, 2), "move")
check(RAID[1].g == 2 and ACTIONS[1] == "set Гм 2", "set subgroup")
-- full group: swap
RAID = { }
for i = 1, 6 do RAID[i] = { n = "И" .. i, g = i <= 5 and 1 or 2 } end
ACTIONS = {}
Comp.Move(6, 1, 3)
check(ACTIONS[1] == "swap И6 И3" and RAID[6].g == 1 and RAID[3].g == 2, "swap into a full group")
_G.InCombatLockdown = function() return true end
check(not Comp.Move(1, 3), "no moves in combat")
_G.InCombatLockdown = function() return false end
RAID = { { n = "Гм", g = 1, guid = "Player-1-GM" }, { n = "Офицер", g = 1, guid = "Player-1-OF" }, { n = "Чужак", g = 2, guid = "Player-9-XX" } }

-- notes
local tk, badl = N.ParseTasks("Офицер: дамажить адда\nЧужак - танковать босса\n\nкакая-то строка")
check(tk["Офицер"] == "дамажить адда" and tk["Чужак"] == "танковать босса" and badl[1] == 4, "parse tasks")
check(not N.Save(nil, { title = "Т", tasks = "кто-то без двоеточия" }), "bad task line refused")
local ok2, err2, nid = N.Save(nil, { title = "Хладовой", encounter = 3491, text = "Стоим кучей.", tasks = "Офицер: прерывать\nГм: танк" })
check(ok2, "note saved " .. tostring(err2))
check(N.TaskFor(N.Get(nid).tk, OF) == "прерывать", "task by first name")
-- forged note by a member
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "rnote", i = "y", r = { v = ns.Now() * 1000 + 6, a = "Рядовой",
  d = { n = "x", x = "", tk = {}, by = "Рядовой", t = 1 } } }), "GUILD", "Рядовой")
check(N.Get("y") == nil, "member cannot write notes")
-- show to raid
local SENT = {}
N.Send = function(msg) SENT[#SENT + 1] = msg end
local shown = {}
ns.Listen("NOTE_SHOW", function(id) shown[#shown + 1] = id end)
check(N.ShowToRaid(nid) and SENT[1].t == "N" and SENT[1].x == "Стоим кучей.", "sent to raid")
-- receive from the officer (not leader) is ignored, from a leader accepted
_G.UnitIsGroupLeader = function(u) return u == "raid3" end
N.received = {}
N.Receive({ t = "N", id = "z1", n = "Ложь", x = "", tk = {} }, "Офицер")
check(N.received.z1 == nil, "note from a non-leader ignored")
N.Receive({ t = "N", id = "z2", n = "Тактика", e = 3491, x = "текст", tk = { ["Гм"] = "стоять у колонны" } }, "Чужак")
check(N.received.z2 and N.TaskFor(N.received.z2.tk, GM) == "стоять у колонны", "note from the leader")
local f = _G.GuildCrownNoteFrame
check(f and f:IsShown() and f.task:GetText():find("стоять у колонны"), "note window with my task")
f:Hide()
FireEvent("ENCOUNTER_START", 3491, "Хладовой", 1, 10)
check(f:IsShown(), "opens again when the boss fight starts")
_G.UnitIsGroupLeader = function() return true end

-- UI
ns.OpenMain("raids")
ns.RaidsView.ShowTab("comp")
local cv = ns.RaidCompView
cv.tplDrop:SetValue(tid); cv.template = tid; cv.Refresh()
print("roles:", cv.roles:GetText()); print("warn:", cv.warn:GetText())
check(cv.groups[1].slots[1].m ~= nil and cv.groups[2].slots[1].m.name == "Чужак", "groups grid")
-- click Чужак, then click group 1 header -> moved
ACTIONS = {}
cv.groups[2].slots[1]:GetScript("OnClick")(cv.groups[2].slots[1], "LeftButton")
check(cv.selected and cv.selected.name == "Чужак", "selected")
cv.groups[3].slots[1]:GetScript("OnClick")(cv.groups[3].slots[1], "LeftButton") -- empty slot: nothing
local head = cv.groups[1].head
head:GetScript("OnClick")(head)
check(RAID[3].g == 1 and ACTIONS[1] == "set Чужак 1", "moved by clicking the group header")
local total = 0
for _, b in pairs(ns.RaidsView.tabButtons) do total = total + b:GetWidth() + 3 end
print("tabs width", total)
ns.RaidsView.ShowTab("comp")
cv.tplFrame:Open(tid); check(cv.tplFrame.name:GetText() == "Обитель 10" and cv.tplFrame.cls.PRIEST:GetText() == "2", "template editor loads")
cv.tplFrame.tanks:SetText("1"); cv.tplFrame.save:GetScript("OnClick")(cv.tplFrame.save)
check(ns.Sync.Get(Comp.COLL, tid).need.T == 1, "template edited")
ns.RaidsView.ShowTab("notes")
local nv = ns.RaidNotesView
check(#nv.list.items == 1, "notes list")
nv.list.rows[1]:GetScript("OnClick")(nv.list.rows[1])
check(nv.title:GetText() == "Хладовой" and nv.bossDrop.value == 3491 and nv.raidDrop.value == 3052, "note loads into editor")
nv.tasks.box:SetText("Офицер: кидать щит"); nv.save:GetScript("OnClick")(nv.save)
check(N.Get(nid).tk["Офицер"] == "кидать щит" and nv.status:GetText():find("сохранена"), "note edited from UI")
print("ERRORS", bad + (ERRORS or 0))
