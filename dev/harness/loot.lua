-- Loot: prices, roll start, answers (addon / whisper / /roll), order, award with reason,
-- GP only after the slot empties and only once, by hand, failed hand-over, forged messages, UI.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local L, P, E, bad = ns.Loot, ns.LootPrice, ns.EPGP, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local GM, OF = "Гм Фамилия", "Офицер Второй"
-- raid: me, officer, a stranger
RAID = { { n = "Гм", g = 1, on = true, guid = "Player-1-GM" }, { n = "Офицер", g = 1, on = true, guid = "Player-1-OF" },
         { n = "Чужак", g = 2, on = true, guid = "Player-9-XX" } }
IN_RAID, GROUP_N = true, 3
_G.GetRaidRosterInfo = function(i) local r = RAID[i]; return r.n, 0, r.g, 60, "Воин", "WARRIOR", "", r.on end
_G.UnitGUID = function(u) local i = tonumber((u or ""):match("^raid(%d+)$")); if i then return RAID[i] and RAID[i].guid end return GUIDS[PLAYER] end
_G.GetUnitName = function(u) local i = tonumber((u or ""):match("^raid(%d+)$")); if i then return RAID[i] and RAID[i].n end return PLAYER end
_G.UnitExists = function() return true end
local MLIDX = 1
C_PartyInfo.GetLootMethod = function() return 2, nil, MLIDX end
-- items: 1001 epic chest 66, 1002 rare ring 70, 1003 token (no slot)
local DB = { [1001] = { "Нагрудник", 4, 66, "INVTYPE_CHEST" }, [1002] = { "Кольцо", 3, 70, "INVTYPE_FINGER" }, [1003] = { "Знак", 4, 70, "" } }
local function Link(id) return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[" .. DB[id][1] .. "]|h|r" end
C_Item.GetItemInfo = function(item)
  local id = tonumber(tostring(item):match("item:(%d+)")) or tonumber(item)
  local d = id and DB[id]; if not d then return nil end
  return d[1], Link(id), d[2], d[3], 60, "", "", 1, d[4], "icon" .. id
end
_G.GetInventoryItemLink = function(_, slot) if slot == 5 then return Link(1003) end end
-- loot window
local LOOT = { Link(1001), Link(1002) }
_G.GetNumLootItems = function() return #LOOT end
_G.GetLootSlotLink = function(s) return LOOT[s] end
_G.GetLootSlotInfo = function(s) local id = tonumber(LOOT[s]:match("item:(%d+)")); return "icon", DB[id][1], 1, nil, DB[id][2] end
_G.GetLootThreshold = function() return 3 end
_G.GetMasterLootCandidate = function(s, i) local r = RAID[i]; return r and r.n end
local GIVEN = {}
_G.GiveMasterLoot = function(s, i) GIVEN[#GIVEN + 1] = { s, i } end
local SENT = {}
L.Send = function(msg, target) SENT[#SENT + 1] = { msg = msg, to = target } end
local CHAT = {}
_G.C_ChatInfo.SendChatMessage = function(text, kind, _, to) CHAT[#CHAT + 1] = { text = text, kind = kind, to = to } end

-- prices
check(P.FormulaPrice(P.Info(1001)) == 100, "chest 66 epic = 100 " .. tostring(P.FormulaPrice(P.Info(1001))))
check(P.FormulaPrice(P.Info(1002)) == math.floor(100 * 2 ^ (4 / 13) * 0.5 * 0.5 + 0.5), "ring 70 rare")
check(P.Price(1003) == nil, "token: no formula price")
check(P.SetPrice(1003, 300, "токен"), "own price")
check(P.Price(Link(1003)) == 300, "own price used")
check(P.Cost(100, "os") == 25 and P.Cost(100, "pass") == 0, "costs")
local n, badl = P.Import("# x\n1002=40 кольцо\nмусор\n1001 = 120")
check(n == 2 and #badl == 1 and badl[1] == 3, "import " .. n)
check(P.Price(1001) == 120, "imported price")
P.SetPrice(1001, nil); P.SetPrice(1002, nil)
check(P.Price(1001) == 100, "own price removed")

-- I am the looter
check(L.MasterLooter() == GM and L.IAmLooter() and L.CanRun(), "looter")
check(#L.LootItems() == 2, "loot items")
E.Award("ep", { OF }, 50, "старт")
local ok, err, id = L.Start(LOOT[1], 1)
check(ok, "start " .. tostring(err))
check(SENT[#SENT].msg.t == "S" and SENT[#SENT].msg.gp == 100 and SENT[#SENT].msg.c.os == 25, "S sent")
check(CHAT[#CHAT] and CHAT[#CHAT].kind == "RAID" and CHAT[#CHAT].text:find("Шепните"), "raid chat announce")
check(not L.Start(LOOT[1], 1), "same slot twice refused")
-- answers: officer via addon, stranger via whisper, me via /roll
L.Receive({ t = "R", id = id, r = "ms", eq = { Link(1003) } }, "Офицер Второй")
check(L.OnWhisper("1", "Чужак", 77, "Player-9-XX") == true, "whisper answer")
check(CHAT[#CHAT].kind == "WHISPER" and CHAT[#CHAT].text:find("Принято"), "whisper ack")
check(L.OnWhisper("привет", "Чужак", 78) == false, "other whisper ignored")
L.OnSystem("Гм выбрасывает 42 (1-100)")
L.OnSystem("Гм выбрасывает 99 (1-100)")
L.OnSystem("Чужак выбрасывает 5 (1-50)")
local c = L.Candidates(id)
for _, x in ipairs(c) do print("  cand", x.name, x.r, ("%.2f"):format(x.pr), x.roll, x.cost) end
check(c[1].name == "Чужак" and c[1].r == "bis", "bis first")
check(c[2].name == OF and c[2].r == "ms" and c[2].eq[1] == Link(1003), "ms second, equipped sent")
check(c[3].name == GM and c[3].r == "roll" and c[3].roll == 42, "roll third, first roll counts")
check(L.Top(id) == "Чужак", "top")
-- give to the officer: needs a reason
local ok2, err2 = L.Award(id, OF, "")
check(not ok2 and err2:find("причину"), "reason required")
check(L.Award(id, OF, "чужак не из гильдии"), "award")
check(GIVEN[1][1] == 1 and GIVEN[1][2] == 2, "GiveMasterLoot slot 1 candidate 2")
local _, gp0 = E.Points(OF)
check(gp0 == 0, "no GP before the item left")
FireEvent("LOOT_SLOT_CLEARED", 1)
local _, gp1 = E.Points(OF)
check(gp1 == 100, "GP after delivery " .. gp1)
local roll = L.rolls[id]
check(roll.st == "given" and ns.Sync.Get(L.COLL, roll.record).st == "given", "record given")
check(ns.Sync.Get(L.COLL, roll.record).why == "чужак не из гильдии", "reason stored")
FireEvent("LOOT_SLOT_CLEARED", 1)
check(not L.Delivered(id), "not twice")
check(select(2, E.Points(OF)) == 100, "GP once")
check(SENT[#SENT].msg.t == "E" and SENT[#SENT].msg.w == OF, "E sent")
-- second item: OS answer, given by hand (no slot)
local _, _, id2 = L.Start(Link(1003), nil)
L.Receive({ t = "R", id = id2, r = "os" }, "Офицер Второй")
check(not L.Award(id2, OF, ""), "by-hand item needs the byHand mark")
check(L.Award(id2, OF, "", true), "by hand")
check(select(2, E.Points(OF)) == 100 + 75, "OS = 25% of 300 " .. select(2, E.Points(OF)))
-- third: the game does not hand over -> failed after 15 s, no GP
local _, _, id3 = L.Start(LOOT[2], 2)
L.Receive({ t = "R", id = id3, r = "bis" }, "Офицер Второй")
check(L.Award(id3, OF, ""), "award 3")
NOW = NOW + 20; L.Tick()
check(L.rolls[id3].st == "closed" and L.rolls[id3].failed, "failed hand-over")
check(select(2, E.Points(OF)) == 175, "no GP for failed")
-- closed window: slot dropped, reopened: slot back
FireEvent("LOOT_CLOSED")
check(L.rolls[id3].slot == nil, "slot dropped on close")
FireEvent("LOOT_OPENED")
check(L.rolls[id3].slot == 2, "slot back on open")
-- undo the GP in the ledger, then the history shows "GP?"
-- timer closes rolls
local _, _, id4 = L.Start(LOOT[2], nil)
NOW = NOW + 100; L.Tick(); check(L.rolls[id4].st == "closed", "timer closes")
check(L.Cancel(id4) and L.rolls[id4].st == "cancel", "cancel")

-- player side: the officer is the looter now
MLIDX = 2
check(L.MasterLooter() == OF and not L.IAmLooter(), "officer looter")
L.Receive({ t = "S", id = "abc", lk = Link(1001), gp = 100, c = { bis = 100, ms = 100, up = 50, os = 25, pass = 0 }, to = 30 }, "Офицер Второй")
check(L.incoming.abc and L.incoming.abc.ml == "Офицер Второй", "incoming")
L.Receive({ t = "S", id = "forged", lk = Link(1001), gp = 1, c = {}, to = 30 }, "Чужак")
check(L.incoming.forged == nil, "S from a non-looter ignored")
check(L.Respond("abc", "bis"), "respond")
check(SENT[#SENT].to == "Офицер Второй" and SENT[#SENT].msg.r == "bis", "R whispered to the looter")
-- popup
local pop = L.PopupView
ns.Fire("LOOT_INCOMING", "abc")
check(pop.frame:IsShown() and pop.rows[1].link:GetText() == Link(1001), "popup shown")
print("popup:", pop.rows[1].info:GetText(), pop.rows[1].buttons.os.text:GetText())
L.Receive({ t = "E", id = "abc", w = GM }, "Офицер Второй")
pop.Refresh(); print("popup after:", pop.rows[1].info:GetText())
NOW = NOW + 60; L.Tick(); pop.Refresh()
check(not pop.frame:IsShown(), "popup hidden when done")
-- forged loot record
local Ser = LibStub("AceSerializer-3.0")
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "loot", i = "f1", r = { v = NOW * 1000 + 3, a = "Рядовой", d = { it = 1, lk = "x", w = "Рядовой", by = "Рядовой", t = NOW, st = "given", gp = 0 } } }), "GUILD", "Рядовой")
check(ns.Sync.Get("loot", "f1") == nil, "forged loot record refused")
-- looter window
MLIDX = 1
L.OpenLooter()
local ml = L.LooterView
print("ml items:", #ml.items.items, "selected", ml.selected and L.rolls[ml.selected].link)
for _, r in ipairs(ml.items.rows) do if r:IsShown() and r.item then print("  ", r.link:GetText(), r.state:GetText(), r.gp:GetText(), r.start:IsShown()) end end
-- Лут tab
ns.OpenMain("raids"); ns.RaidsView.ShowTab("loot")
local v = ns.RaidLootView
print("loot tab:", #v.list.items, "rows;", v.formula:GetText())
for _, r in ipairs(v.list.rows) do if r:IsShown() and r.item then print("  ", r.when:GetText(), r.link:GetText(), r.who:GetText(), r.answer:GetText(), r.gp:GetText()) end end
check(#v.list.items == 3, "three records (two given, one pending)")
L.Cancel(id3); v.Refresh()
check(#v.list.items == 2, "cancelled failed hand-over leaves no record")
_G.GetCursorInfo = function() return "item", 1002, Link(1002) end
local cleared = false; _G.ClearCursor = function() cleared = true end
v.itemBox:GetScript("OnReceiveDrag")(v.itemBox)
check(v.itemBox:GetText() == Link(1002) and cleared, "dragged item into the box")
v.gpBox:SetText("33"); v.setBtn:GetScript("OnClick")(v.setBtn)
check(P.Price(1002) == 33, "price from the tab")
-- settings
check(P.SaveConfig({ scale = 50, bis = 100, ms = 90, up = 50, os = 20, timer = 30, announce = false }), "loot settings")
check(P.Config().ms == 90 and not P.SaveConfig({ scale = 50, bis = 100, ms = 90, up = 50, os = 20, timer = 5, announce = false }), "settings validation")
print("ERRORS", bad + (ERRORS or 0))
