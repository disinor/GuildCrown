-- "Гильдия" > "Профессии": skills and recipes of the guild, the game's window.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local ME, OF, RY = "Гм Фамилия", "Офицер Второй", "Рядовой"
local R = {
  {ME.."-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {OF.."-Realm","Офицер",1,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {RY.."-Realm","Рядовой",4,42,"Жрец","","","",false,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
}
_G.GetNumGuildMembers = function() return #R, 2 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
-- the game: tailoring 251 and skinning, three recipes, one not learned
local SK = { [197] = { rank = 251, maxRank = 300 }, [393] = { rank = 300, maxRank = 300 } }
_G.C_SkillInfo = { GetSkillLineInfoByID = function(id) return SK[id] end }
local NAMES = { [3849] = "Усиленные шерстяные наплечники", [2963] = "Рулон льняной ткани", [1229517] = "Новая сумка", [18416] = "Жилет из призрачной ткани", [2259] = "Зелье" }
local KNOWN = { [3849] = true, [2963] = true, [1229517] = true, [2259] = true }
local LINKED, CALLS = false, {}
local OPENED = false -- before a window the game tells nothing (ownrecipes.lua: when it does)
_G.C_Spell = { GetSpellName = function(id) return NAMES[id] end, GetSpellTexture = function() return 1 end }
_G.C_TradeSkillUI = {
  GetAllRecipeIDs = function() return { 3849, 2963, 1229517, 18416, 2259 } end,
  GetRecipeInfo = function(id) return { name = NAMES[id], learned = OPENED and KNOWN[id] } end,
  IsTradeSkillLinked = function() return LINKED end, IsTradeSkillReady = function() return true end,
  GetBaseProfessionInfo = function() return { professionID = 197 } end,
  GetProfessionInfoByRecipeID = function(id) return { professionID = id == 2259 and 171 or 197 } end,
  GetTradeSkillListLink = function() return "|cffffd000|Htrade:Player-1-GM:3908:197|h[Портняжное дело]|h|r" end,
  GetRecipeSchematic = function(id) return { outputItemID = id == 2963 and 2996 or nil, reagentSlotSchematics = { { reagents = { { itemID = 2589 } }, quantityRequired = 2 } } } end,
  OpenTradeSkill = function(s) CALLS[#CALLS + 1] = "own " .. s end,
}
_G.SetItemRef = function(l) CALLS[#CALLS + 1] = l end
_G.C_GuildInfo.QueryGuildMemberRecipes = function(g, s) CALLS[#CALLS + 1] = g .. " " .. s end
_G.C_Club = { GetGuildClubId = function() return 5 end, GetClubMembers = function() return { 1, 2 } end,
  GetMemberInfo = function(_, i) return i == 1 and { guid = "Player-1-RY", profession1ID = 171, profession1Rank = 120, profession2ID = 182, profession2Rank = 90 }
    or { guid = "Player-1-GM", profession1ID = 197, profession1Rank = 1 } end }
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _ = 1, 3 do RunTimers() end
local P, S = ns.Professions, ns.Sync
ns.Data.RecipeGroups = {} -- as if all recipes were newer than the data; with it: ownrecipes.lua
local set = { [2963] = true, [3849] = true, [1229517] = true }
local ids = P.Decode(P.Encode(set))
check("the list goes there and back", #ids == 3 and ids[1] == 2963 and ids[2] == 3849 and ids[3] == 1229517)
local rec = function(skill) return S.Get("prof", ME .. "|" .. skill) end
check("skills told, recipes not known yet", rec(197).r == 251 and rec(197).l == nil and rec(393).r == 300)
FireEvent("NEW_RECIPE_LEARNED", 18416); check("one recipe is not the list", rec(197).l == nil)

LINKED = true; FireEvent("TRADE_SKILL_SHOW"); RunTimers(); check("somebody's window is not mine", rec(197).l == nil)
LINKED, OPENED = false, true; FireEvent("TRADE_SKILL_SHOW"); RunTimers()
check("own window read: learned ones of this profession", #P.Decode(rec(197).l) == 3 and rec(197).k == "trade:Player-1-GM:3908:197")
FireEvent("NEW_RECIPE_LEARNED", 18416); check("a new recipe is added", #P.Decode(rec(197).l) == 4)
SK[197].rank = 252; P.ReadOwn(); check("a skill point waits", rec(197).r == 251)
NOW = NOW + 1000; P.ReadOwn(); check("and is told later, recipes kept", rec(197).r == 252 and #P.Decode(rec(197).l) == 4)
SK[393] = nil; P.ReadOwn(); check("a missing profession is not dropped at once", rec(393) ~= nil)
NOW = NOW + 61; P.ReadOwn(); check("then it is", rec(393) == nil)
SK[197].rank = 1; P.ReadOwn(); check("learned anew: the old recipes are gone", rec(197).l == nil)
SK[197].rank = 252; FireEvent("TRADE_SKILL_LIST_UPDATE"); RunTimers()

-- what others send
local function recv(id, d, author, from) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "prof", i = id, r = { v = NOW * 1000, a = author, d = d } }), "GUILD", from or author) end
local good = { r = 300, m = 300, l = P.Encode({ [2259] = true, [18416] = true }), k = "trade:Player-1-OF:2259:171" }
recv(OF .. "|171", good, OF); check("taken from its owner", S.Get("prof", OF .. "|171") ~= nil)
recv(ME .. "|171", good, OF); check("not about somebody else", S.Get("prof", ME .. "|171") == nil)
recv(OF .. "|197", { r = 1, m = 1, k = "item:1|h|r" }, OF); check("a strange link refused", S.Get("prof", OF .. "|197") == nil)

-- the page
ns.OpenMain("guild"); local V = ns.GuildProfessions
check("the roster first", ns.GuildView.content:IsShown() and not V.frame:IsShown())
ns.GuildView.tabs.prof:GetScript("OnClick")(ns.GuildView.tabs.prof)
check("the tab", V.frame:IsShown() and not ns.GuildView.content:IsShown())
local function find(name, skill) for _, r in ipairs(V.list.items) do if r.name == name and r.skill.id == skill then return r end end end
check("mine, theirs and those from the game's list", #V.list.items == 4 and find(RY, 171).r == 120 and find(RY, 171).ids == nil and find(ME, 197).r == 252)
local function click(name, skill) for _, row in ipairs(V.list.rows) do if row.item and row.item.name == name and row.item.skill.id == skill then row:GetScript("OnClick")(row) end end end
click(OF, 171)
check("the recipes", V.detail:IsShown() and #V.recipes.items == 1 and V.recipes.items[1].header and V.sub:GetText():find("рецептов: 2", 1, true))
V.recipes.rows[1]:GetScript("OnEnter")(V.recipes.rows[1])
V.search:SetText("ПРИЗРАЧ"); V.search:GetScript("OnTextChanged")(V.search)
check("search by recipe", find(OF, 171).found == 1 and find(RY, 171) == nil and #V.recipes.items == 2)
V.search:SetText(""); V.search:GetScript("OnTextChanged")(V.search)

local function open() V.open:GetScript("OnClick")(V.open) end
CALLS = {}; open(); check("the link first", CALLS[1] == good.k)
RunTimers(); check("then the guild's list", CALLS[2] == "Player-1-OF 171")
RunTimers(); check("then it says so", V.status:GetText():find("не открыла", 1, true))
CALLS = {}; open(); check("said no more", V.status:GetText() == ""); LINKED = true; FireEvent("TRADE_SKILL_SHOW"); RunTimers(); RunTimers()
check("opened: nothing else is asked", #CALLS == 1 and V.status:GetText() == ""); LINKED = false
click(RY, 171); CALLS = {}; open(); check("offline: nothing asked, the reason told", #CALLS == 0 and not P.CanOpen(V.current) and V.status:GetText():find("не в сети", 1, true)
  and not V.none:GetText():find("Можно попробовать", 1, true))
V.current.m.online = true; open(); check("a player without the addon", CALLS[1] == "Player-1-RY 171"); RunTimers(); RunTimers(); V.current.m.online = false
click(ME, 197); CALLS = {}; open(); check("my own", CALLS[1] == "own 197")
click(RY, 182); check("nothing to open for herbs", V.none:IsShown() and not P.CanOpen(V.current))
recv(OF .. "|171", { r = 300, m = 300, l = good.l, k = "trade:Player-1-XX:2259:171" }, OF)

-- sorting
local function sort(k) V.headers[k]:GetScript("OnClick")(V.headers[k]) end
sort("r"); check("by skill, best first", V.list.items[1].name == OF and V.list.items[4].r == 90)
sort("r"); check("the other way", V.list.items[1].r == 90)
sort("recipes"); check("by recipes", V.list.items[1].name == ME and V.list.items[4].ids == nil)

-- groups of the profession window
click(ME, 197)
check("no window yet: by the item", V.recipes.items[1].header == "Прочее")
C_TradeSkillUI.GetCategoryInfo = function(id) return ({ [1] = { name = "Плечи", uiOrder = 2 }, [2] = { name = "Материалы", uiOrder = 1 } })[id] end
C_TradeSkillUI.GetRecipeInfo = function(id) return { name = NAMES[id], learned = KNOWN[id], categoryID = id == 3849 and 1 or id == 2963 and 2 or nil } end
LINKED = true; FireEvent("TRADE_SKILL_SHOW"); RunTimers(); LINKED = false
check("closed at first", #V.recipes.items == 3 and V.recipes.items[2].header == "Плечи")
for i = 3, 1, -1 do V.recipes.rows[i]:GetScript("OnClick")(V.recipes.rows[i]) end
local I = V.recipes.items
check("as in the window", I[1].header == "Материалы" and I[2].id == 2963 and I[3].header == "Плечи" and I[4].id == 3849 and I[5].header == "Прочее")
V.recipes.rows[1]:GetScript("OnClick")(V.recipes.rows[1]); check("a closed group", V.recipes.items[2].header == "Плечи")
V.find:SetText("рулон"); V.find:GetScript("OnTextChanged")(V.find)
check("the search looks into it", #V.recipes.items == 2 and V.recipes.items[2].id == 2963)

-- Shift
local INS = {}
_G.C_Item = { GetItemInfo = function(i) return "Предмет" .. i, "|cffffffff|Hitem:" .. i .. "::|h[Предмет" .. i .. "]|h|r", 1, 1, 1, "", "", 1, "", 1, 1, 1, 1, i == 9 and 1 or 0 end,
  GetItemInfoInstant = function(i) return i, "", "", "", 1, i == 777 and 9 or 0 end }
_G.GetItemInfo = _G.C_Item.GetItemInfo
_G.ChatFrameUtil.InsertLink = function(l) INS[#INS + 1] = l V.TakeLink(l) return TAKEN end
_G.IsShiftKeyDown = function() return true end
local reagent = V.recipes.rows[2].reagents[1]
reagent:GetScript("OnEnter")(reagent); reagent:GetScript("OnClick")(reagent)
check("nowhere to put", INS[1] and INS[1]:find("item:2589", 1, true) and V.status:GetText():find("Некуда", 1, true) and V.search:GetText() == "")
TAKEN = true; V.recipes.rows[2]:GetScript("OnClick")(V.recipes.rows[2]); check("the recipe's item", INS[2]:find("item:2996", 1, true) and V.status:GetText() == "")
V.TakeLink("|cffffffff|Hitem:5::|h[Сумка]|h|r"); check("a link from the bags", V.search:GetText() == "Сумка")
V.TakeLink("|cffffffff|Hitem:777::|h[Выкройка: Новая сумка]|h|r"); check("a pattern", V.search:GetText() == "Новая сумка")
V.search:SetText(""); V.find:SetText(""); V.Update()

-- the auction house
check("closed: no buttons", not V.recipes.rows[3].find:IsShown())
_G.AuctionHouseFrame = CreateFrame("Frame"); local TERMS
_G.Auctionator = { API = { v1 = { MultiSearchAdvanced = function(who, t) TERMS = t end } } }
FireEvent("AUCTION_HOUSE_SHOW"); RunTimers()
V.TakeLink("|cffffffff|Hitem:5::|h[Сумка]|h|r"); check("now links are for the auction", V.search:GetText() == "")
local r; for _, row in ipairs(V.recipes.rows) do if row.item and row.item.id == 3849 then r = row end end
check("open: buttons", r.find:IsShown())
r.find:GetScript("OnClick")(r.find, "LeftButton")
check("Auctionator asked", TERMS and #TERMS == 1 and TERMS[1].searchString == "Предмет2589" and TERMS[1].isExact and TERMS[1].quantity == 2)
P.SearchReagents(3849, 10, function() end); check("for ten", TERMS[1].quantity == 20)
Auctionator.API.v1.MultiSearchAdvanced = function() error("x") end
r.find:GetScript("OnClick")(r.find, "LeftButton"); check("its error is told", V.status:GetText():find("не смог", 1, true))

-- the cost of the reagents
check("no prices in Auctionator: no coin", not r.cost:IsShown())
local AH, VENDOR, AGE = { [2589] = 150 }, {}, 3
local v1 = Auctionator.API.v1
v1.GetAuctionPriceByItemID = function(_, i) return AH[i] end
v1.GetVendorPriceByItemID = function(_, i) return VENDOR[i] end
v1.GetAuctionAgeByItemID = function() return AGE end
AuctionHouseFrame:Hide(); V.Update()
for _, row in ipairs(V.recipes.rows) do if row.item and row.item.id == 3849 then r = row end end
check("a coin with the auction closed", r.cost:IsShown() and not r.find:IsShown())
local c = P.Cost(3849); check("price times count, age", c.total == 300 and c.missing == 0 and c.age == 3)
AGE = nil; check("an old price is marked", P.Cost(3849).old == true); AGE = 3
local LINES = {}
GameTooltip.AddDoubleLine = function(_, a, b) LINES[#LINES + 1] = a .. "=" .. b end
_G.GetMoneyString = function(n) return n .. "c" end
r.cost:GetScript("OnEnter")(r.cost); check("told in the tooltip", LINES[1] == "Предмет2589 x2=300c" and LINES[2] == "Итого=300c")
VENDOR[2589] = 100; c = P.Cost(3849); check("a cheaper vendor", c.total == 200 and c.lines[1][4] and c.age == nil and not c.old)
VENDOR[2589] = 200; check("a dearer vendor", P.Cost(3849).total == 300)
AH, VENDOR, LINES = {}, {}, {}; c = P.Cost(3849); check("no price", c.missing == 1 and c.total == 0)
r.cost:GetScript("OnEnter")(r.cost); check("no total then", #LINES == 1 and LINES[1]:find("нет цены", 1, true))
v1.GetAuctionPriceByItemID = function() error("x") end; check("its error is no price", P.Cost(3849).missing == 1)
print("ERRORS", ERRORS)
