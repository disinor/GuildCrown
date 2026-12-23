-- Rolls: who may start, /roll and pass, order, tie and reroll, class and spec, handing over
-- by master loot and by trade, the players' window, forged messages, history.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local L, R, S, bad = ns.Loot, ns.Roll, ns.Spec, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local GM, OF = "Гм Фамилия", "Офицер Второй"
RAID = { { n = "Гм", c = "WARRIOR", guid = "Player-1-GM" }, { n = "Офицер", c = "MAGE", guid = "Player-1-OF" },
         { n = "Чужак", c = "PRIEST", guid = "Player-9-XX" }, { n = "Иван Первый", c = "ROGUE", guid = "Player-9-I1" },
         { n = "Иван Второй", c = "ROGUE", guid = "Player-9-I2" } }
IN_RAID, GROUP_N = true, #RAID
local LEAD, NPC = 1, nil
local function U(u) local i = tonumber((u or ""):match("^raid(%d+)$")); return i and RAID[i] end
_G.UnitGUID = function(u) if u == "npc" then return NPC and RAID[NPC].guid end local r = U(u); if r then return r.guid end return GUIDS[PLAYER] end
_G.GetUnitName = function(u) if u == "npc" then return NPC and RAID[NPC].n end local r = U(u); return r and r.n or PLAYER end
_G.UnitClass = function(u) local r = U(u) or RAID[1]; return r.c, r.c end
_G.UnitExists = function() return true end
_G.UnitIsGroupLeader = function(u) return u == "raid" .. LEAD end
_G.ERR_TRADE_COMPLETE = "Обмен завершен."
local METHOD = 0
C_PartyInfo.GetLootMethod = function() return METHOD, nil, 1 end
local function Link(id) return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[Вещь " .. id .. "]|h|r" end
C_Item.GetItemInfo = function(item) local id = tostring(item):match("item:(%d+)") or tostring(item); return "Вещь " .. id, Link(id), 4, 66, 60, "", "", 1, "INVTYPE_CHEST", "icon" end
local SENT, CHAT = {}, {}
L.Send = function(msg, target) SENT[#SENT + 1] = { msg = msg, to = target } end
_G.C_ChatInfo.SendChatMessage = function(text, kind) CHAT[#CHAT + 1] = text end
-- bags and trade
local BAGS, CURSOR, TRADE, ASKED, NEAR = { Link(1), Link(2) }, nil, {}, nil, true
_G.C_Container = { GetContainerNumSlots = function(b) return b == 0 and 4 or 0 end,
  GetContainerItemInfo = function(_, s) return BAGS[s] and { itemID = ns.LootPrice.ItemID(BAGS[s]), hyperlink = BAGS[s], stackCount = 1 } end,
  PickupContainerItem = function(_, s) CURSOR = BAGS[s] end }
_G.ClearCursor = function() CURSOR = nil end
_G.ClickTradeButton = function(i) TRADE[i] = CURSOR; CURSOR = nil end
_G.GetTradePlayerItemLink = function(i) return TRADE[i] end
_G.InitiateTrade = function(u) ASKED = u end
_G.CheckInteractDistance = function() return NEAR end
_G.RandomRoll = function() FireEvent("CHAT_MSG_SYSTEM", "Гм выбрасывает 50 (1-100)") end
local function Sys(who, n, hi) FireEvent("CHAT_MSG_SYSTEM", ("%s выбрасывает %d (1-%d)"):format(who, n, hi or 100)) end

-- rights and bad input
check(not R.Start("просто текст"), "text is not an item")
LEAD = 2
check(not R.Start(Link(1)), "a plain raider may not start")
METHOD = 2; check(R.MayStart(GM), "the master looter may"); METHOD = 0
LEAD = 1
GROUP_N = 0; check(not R.Start(Link(1)), "no group"); GROUP_N = #RAID

-- a roll
local ok, err, id = R.Start(Link(1)); check(ok, "start " .. tostring(err))
check(SENT[#SENT].msg.t == "RS" and CHAT[#CHAT]:find("/roll"), "announced")
check(not R.Start(Link(2)), "one at a time")
Sys("Офицер", 42); Sys("Офицер", 99); Sys("Чужак", 77); Sys("Гм", 5, 50); Sys("Прохожий", 100); Sys("Иван", 100)
L.Receive({ t = "RA", id = id, sp = 11615 }, "Чужак")
L.Receive({ t = "RA", id = id, p = true, sp = 11580 }, "Иван Первый")
FireEvent("CHAT_MSG_ADDON", "LibSpec", "11594,abcdef", "RAID", "Офицер Второй-Realm")
local c = R.Candidates(id)
check(#c == 3 and c[1].name == "Чужак" and c[1].value == 77 and c[2].name == OF and c[2].value == 42, "order, the first roll counts, 1-50 and strangers do not")
check(c[3].name == "Иван Первый" and c[3].pass, "pass last; a roll of one of two Ivans is not guessed")
check(c[1].class == "PRIEST" and S.Name(c[1].spec) == "Свет" and S.Name(c[2].spec) == "Огонь", "class and spec")
S.Tell("Чужак", 11650); check(S.Of("Чужак", "raid3") == nil, "a warrior's spec on a priest is refused"); S.Tell("Чужак", 11622)
check(S.Name(S.Of("Чужак", "raid3")) == "Тьма", "a newer spec wins")
check(#L.Candidates(id) == 0, "EPGP does not take the rolls")
check(not R.Give(id, "Чужак"), "not while the roll is on")
R.OpenWindow(); local w = R.View
check(w.cands.rows[1].name:GetText() == "Чужак" and w.cands.rows[1].spec:GetText() == "Тьма" and w.cands.rows[1].roll:GetText() == "77" and w.cands.rows[1].class:GetText() == "PRIEST", "the row")
NOW = NOW + 60; R.Tick()
check(R.rolls[id].st == "closed" and CHAT[#CHAT]:find("Чужак 77, Офицер Второй 42"), "time is up, result in the chat")
Sys("Гм", 100); check(#R.Candidates(id) == 3, "a late roll does not count")

-- trade: far away, then opened by the winner; somebody else's trade is left alone
NEAR = false; ok = R.Give(id, "Чужак"); check(ok and not ASKED and R.rolls[id].st == "giving", "far: waits")
NEAR = true; w.cands.rows[1].give:GetScript("OnClick")(); check(ASKED == "raid3", "trade asked from the button")
NPC = 2; FireEvent("TRADE_SHOW"); check(next(TRADE) == nil, "not into another player's trade"); FireEvent("TRADE_CLOSED")
NPC = 3; FireEvent("TRADE_SHOW"); check(TRADE[1] == Link(1) and not TRADE[2], "the item is put in")
FireEvent("TRADE_CLOSED"); check(R.rolls[id].st == "giving", "a cancelled trade gives nothing")
TRADE = {}; FireEvent("TRADE_SHOW"); FireEvent("TRADE_ACCEPT_UPDATE", 1, 0); TRADE = {}; FireEvent("TRADE_CLOSED")
FireEvent("UI_INFO_MESSAGE", 7, ERR_TRADE_COMPLETE)
check(R.rolls[id].st == "given", "given after the trade")
check(#L.History() == 0, "a stranger's loot is not in the guild's history")

-- tie and reroll, master loot
METHOD = 2
_G.GetNumLootItems = function() return 1 end
_G.GetLootSlotLink = function() return Link(3) end
_G.GetLootSlotInfo = function() return "i", "Вещь", 1, nil, 4 end
_G.GetMasterLootCandidate = function(_, i) return RAID[i] and RAID[i].n end
local GIVEN; _G.GiveMasterLoot = function(s, i) GIVEN = s .. ":" .. i end
local _, _, t = R.Start(Link(3)); Sys("Офицер", 60); Sys("Чужак", 60); Sys("Гм", 10); R.Stop(t)
local top, tie = R.Top(t); check(top == nil and #tie == 2 and CHAT[#CHAT]:find("ничья"), "tie")
local _, _, t2 = R.Again(t); check(R.rolls[t].st == "cancel" and #R.rolls[t2].only == 2, "reroll of two")
Sys("Гм", 99); Sys("Офицер", 80); Sys("Чужак", 3); check(#R.Candidates(t2) == 2 and R.Top(t2) == OF, "only the tied roll")
R.Stop(t2); check(R.Give(t2, OF) and GIVEN == "1:2", "master loot")
FireEvent("LOOT_CLOSED"); check(R.rolls[t2].st == "closed" and R.rolls[t2].failed, "the window closed: not given")
R.Give(t2, OF); FireEvent("LOOT_SLOT_CLEARED", 1); check(R.rolls[t2].st == "given", "given")
local h = L.History(); check(#h == 1 and h[1].d.w == OF and h[1].d.rv == 80 and h[1].d.gp == 0, "history")
check(select(2, ns.EPGP.Points(OF)) == 0, "no GP")
_G.GetNumLootItems = function() return 0 end; METHOD = 0
-- not in the bags; marked by hand; my own item
local _, _, n = R.Start(Link(9)); Sys("Офицер", 5); R.Stop(n)
check(not R.Give(n, OF) and R.rolls[n].winner == nil, "nothing to hand over"); check(R.MarkGiven(n, OF), "marked")
local _, _, m = R.Start(Link(2)); R.DoRoll(); R.Stop(m); check(R.Give(m, GM) and R.rolls[m].st == "given", "kept")
-- two items for one winner in one trade
local _, _, a = R.Start(Link(1)); Sys("Чужак", 9); R.Stop(a); local _, _, b = R.Start(Link(2)); Sys("Чужак", 9); R.Stop(b)
R.Give(a, "Чужак"); R.Give(b, "Чужак"); TRADE = {}; NPC = 3; FireEvent("TRADE_SHOW"); check(TRADE[1] and TRADE[2] and TRADE[1] ~= TRADE[2], "both items")
FireEvent("TRADE_ACCEPT_UPDATE", 1, 1); FireEvent("UI_INFO_MESSAGE", 7, ERR_TRADE_COMPLETE)
check(R.rolls[a].st == "given" and R.rolls[b].st == "given", "both given")
RunTimers()

-- the player's side
LEAD = 2
L.Receive({ t = "RS", id = "x", lk = Link(1), to = 30 }, "Чужак"); check(not R.Incoming(), "forged start")
L.Receive({ t = "RS", id = "y", lk = Link(1), to = 30, o = { OF } }, "Офицер Второй"); check(not R.Incoming(), "a reroll of others")
L.Receive({ t = "RS", id = "z", lk = Link(1), to = 30 }, "Офицер Второй")
local pop = R.PopupView; check(pop.frame:IsShown() and pop.roll:IsShown(), "popup")
pop.roll:GetScript("OnClick")(); check(R.incoming.z.value == 50 and SENT[#SENT].msg.t == "RA" and SENT[#SENT].to == OF, "rolled, spec sent")
L.Receive({ t = "RE", id = "z", w = GM }, "Чужак"); check(not R.incoming.z.winner, "forged winner")
L.Receive({ t = "RE", id = "z", w = GM }, "Офицер Второй"); check(pop.info:GetText():find(GM), "winner shown")
NOW = NOW + 20; R.Tick(); check(not pop.frame:IsShown(), "popup gone")
L.Receive({ t = "RS", id = "q", lk = Link(1), to = 30 }, "Офицер Второй"); R.Pass("q")
check(SENT[#SENT].msg.p and not pop.frame:IsShown(), "pass")

-- talents: totals of the groups, then talent by talent, an inspect of the right class
local TOTAL = true
_G.C_ClassTalents = { GetActiveConfigID = function() return 5 end }
_G.C_Traits = { GetConfigInfo = function() return { treeIDs = { 1 } } end,
  GetGroupDisplayInfoByTreeID = function() return { { groupID = 11650 }, { groupID = 11670 } } end,
  GetGroupCurrencyInfo = function() return TOTAL and { { traitNodeGroupID = 11650, currencyInfos = { { spent = 5 } } }, { traitNodeGroupID = 11670, currencyInfos = { { spent = 31 } } } } or {} end,
  GetTreeNodes = function() return { 1, 2 } end,
  GetNodeInfo = function(_, i) return { groupIDs = { i == 1 and 11650 or 11670 }, ranksPurchased = i == 1 and 3 or 0 } end }
check(S.Name(S.Own()) == "Защита", "own spec"); TOTAL = false; check(S.Name(S.Own()) == "Оружие", "talent by talent")
_G.GetPlayerInfoByGUID = function(g) return "x", g == "Player-9-W" and "WARRIOR" or "ROGUE" end
RAID[6] = { n = "Воин", c = "WARRIOR", guid = "Player-9-W" }
FireEvent("INSPECT_READY", "Player-9-W"); FireEvent("INSPECT_READY", "Player-9-I1")
check(S.Of("Воин", "raid6") == 11650 and S.Of("Иван Второй", "raid5") == nil, "inspect")
-- slash command and the loot tab
ns.SlashCommand("roll " .. Link(2)); check(w.item:GetText() == Link(2), "slash command with a link")
ns.OpenMain("raids"); ns.RaidsView.ShowTab("loot"); check(#ns.RaidLootView.list.items == 3, "loot tab " .. #ns.RaidLootView.list.items)
print("ERRORS", bad + (ERRORS or 0))
