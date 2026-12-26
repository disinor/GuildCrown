-- The shopping list of the raid page, the links on the home page and the voice button in the guild chat.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local BAGS = {}
_G.GetNumGuildMembers = function() return 1, 1 end
_G.GetGuildRosterInfo = function() return "Гм Фамилия-Realm", "Глава", 0, 60, "Воин", "", "", "", true, 0, "WARRIOR", 0, 0, false, false, 0, "Player-1-GM" end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
_G.C_Item = setmetatable({ GetItemCount = function(id) return BAGS[id] or 0 end,
  GetItemInfo = function(id) return "Предмет " .. id, "|Hitem:" .. id .. "|h[x]|h" end }, { __index = _G.C_Item })
local S, D = ns.Supplies, ns.Data
local function count(list) local n = 0 for _, r in ipairs(list.items) do if not r.header then n = n + 1 end end return n end
local function click(b) b:GetScript("OnClick")(b) end

-- every class and spec has a list without doubles and with real consumables
local seen = 0
for _, class in ipairs(ns.Audience.CLASSES) do
  for _, s in ipairs(S.Specs(class)) do
    seen = seen + 1
    local list, flask, food, ids = S.List(s.id, 3), 0, 0, {}
    for _, r in ipairs(list) do
      if ids[r.id] then check("no doubles: " .. class .. " " .. s.name, false, r.id) end
      ids[r.id] = true
      local c = D.Consumable(r.id)
      if c and c.kind == "flask" and not r.opt then flask = flask + 1 end
      if c and c.kind == "food" then food = food + 1 end
      if r.alt and c and D.Consumable(r.alt) and c.kind ~= D.Consumable(r.alt).kind then check("a substitute of the same kind", false, r.alt) end
    end
    check(class .. " " .. tostring(s.name) .. ": one flask, one food", S.ClassOf(s.id) == class and flask == 1 and food == 1, flask .. "/" .. food)
  end
end
for id in pairs(ns.Spec.TREES) do check("a list for tree " .. id, #S.List(id, 3) > 5) end
check("27 trees and the bear", seen == 28, seen)
local function need(spec, id, hours) for _, r in ipairs(S.List(spec, hours)) do if r.id == id then return r.need, r end end end
check("by the length of the raid", need(11650, 13510, 3) == 2 and need(11650, 250351, 3) == 3 and need(11650, 20452, 2) == 8 and need(11650, 13446, 5) == 5)

-- the tab
ns.Spec.Own = function() return 11670 end
ns.OpenMain("raids"); ns.RaidsView.ShowTab("supplies")
local v = ns.SuppliesView
check("opens on the own spec", v.class == "WARRIOR" and v.spec == 11670 and count(v.list) == #S.List(11670, 3))
local function row(id) for i, r in ipairs(v.list.items) do if r.id == id then v.list.offset = i - 1; v.list:Update() end end for _, r in ipairs(v.list.rows) do if r:IsShown() and r.item and r.item.id == id then return r end end end
local at, prev, sections = {}, nil, {}
for i, g in ipairs(S.GROUPS) do at[g[2]] = i end
for i, r in ipairs(v.list.items) do
  if r.header then
    if not at[r.name] or prev and at[r.name] <= prev or not v.list.items[i + 1] or v.list.items[i + 1].header then check("sections in order, none empty", false, r.name) end
    prev = at[r.name]; sections[r.name] = true
  elseif i == 1 or not prev or S.GROUPS[prev][1] ~= r.group then check("in its section", false, r.id) end
end
check("sections of the list", sections[ns.Tr["Настои"]] and sections[ns.Tr["Эликсиры"]] and sections[ns.Tr["Еда"]] and v.list.rows[1].title:GetText():find(ns.Tr["Настои"], 1, true) == 1 and v.list.rows[1].title:GetText():find("только один", 1, true) and not v.list.rows[1].cells.why:IsShown() and v.list.rows[2].cells.why:IsShown())
BAGS[13446] = 2; v.Refresh(); check("counts the bags", row(13446).cells.have:GetText() == 2, row(13446).cells.have:GetText())
BAGS[250329], BAGS[13445] = 1, 2; v.Refresh(); check("a substitute counts too", row(250329).cells.have:GetText() == 3)
local before = v.summary:GetText()
for _, r in ipairs(v.list.items) do if r.id then BAGS[r.id] = 100 end end
v.Refresh(); check("everything is there", v.summary:GetText() ~= before and v.summary:GetText() == ns.Tr["Всё нужное в сумках."])
v.picked, v.class, v.spec = true, "HUNTER", 11371; v.Refresh(); check("another class", row(274387) ~= nil and row(274387).cells.need:GetText() == "-")
click(v.mine); check("back to the own", v.spec == 11670)
ns.Spec.Own = function() return nil end
_G.UnitClass = function() return "Друид", "DRUID" end
local me = ns.Roster.Get(ns.PlayerName()); me.classFile = "DRUID"
ns.Roles.Set(me.name, "T"); check("no talents: by the role", select(2, S.Own()) == S.BEAR)
ns.Spec.Own = function() return 11347 end; check("a feral tank is a bear", select(2, S.Own()) == S.BEAR)
ns.Roles.Set(me.name, "D"); check("a feral fighter is a cat", select(2, S.Own()) == 11347)

-- enchants: each is in the client's data for that slot, the recipe or the item is known
local E, rows = ns.EnchantPicks, 0
for _, class in ipairs(ns.Audience.CLASSES) do
  for _, s in ipairs(S.Specs(class)) do
    local list, places = E.List(s.id), {}
    if #list < 10 then check("enchants of " .. s.name, false, #list) end
    for _, r in ipairs(list) do
      rows = rows + 1
      if places[r.name] and not r.also or r.also and not r.by then check("a slot once", false, s.name .. r.name) end
      local double = s.name .. r.name .. r.best.ench
      if places[double] then check("a pick once", false, double) end
      places[double] = true
      if r.alt then for _, o in ipairs(list) do if o.also and o.name == r.name and o.best.ench == r.alt.ench then check("a substitute is not a pick too", false, double) end end end
      places[r.name] = true
      for _, p in ipairs({ r.best, r.alt }) do
        local e, known = D.Enchant(p.ench), false
        for _, sp in ipairs(e and e.spells or {}) do known = known or sp == p.spell end
        if not e or e.temp or not e.slots[r.kind] or p.spell and not known or not p.spell and not E.Item(p) then
          check("enchant " .. p.ench .. " for " .. r.kind, false, s.name)
        end
      end
    end
  end
end
check("all enchants are checked", rows > 300, rows)
_G.UnitClass = function() return "Воин", "WARRIOR" end
local GEAR = { [5] = "item:5:1891", [9] = "item:9:927:0", [10] = "item:10:0", [8] = "item:8:15", [16] = "item:16:1900" }
local LOC = { [16] = "INVTYPE_2HWEAPON" }
_G.GetInventoryItemLink = function(_, slot) return GEAR[slot] end
_G.GetInventoryItemID = function(_, slot) return GEAR[slot] and slot end
ns.LootPrice.Info = function(link) return { equipLoc = LOC[tonumber(link:match("item:(%d+)"))] } end
ns.OpenMain("raids"); ns.RaidsView.ShowTab("supplies"); v.picked, v.class, v.spec = true, "WARRIOR", 11657
click(v.modes.enchants)
local function now(name) for _, r in ipairs(v.enchants.items) do if r.name == name then return r.now end end end
local P = E.PLACES
check("the enchants part", v.enchantPart:IsShown() and not v.itemPart:IsShown() and not v.hoursPick:IsShown())
check("what is worn", now(P.chest[2]) == "best" and now(P.wrist[2]) == "alt" and now(P.hands[2]) == "none" and now(P.feet[2]) == "other"
  and now(P.head[2]) == "empty" and now(P["2h"][2]) == "best" and now(P["1h"][2]) == "na")
local function cell(name) for _, r in ipairs(v.enchants.rows) do if r.item and r.item.name == name and not r.item.also then return r.cells.now:GetText() end end end
check("the column names the enchant itself", cell(P.chest[2]) == D.Enchant(1891).name and cell(P.wrist[2]) == D.Enchant(927).name and cell(P.hands[2]) == ns.Tr["не зачаровано"], cell(P.chest[2]))
check("one is missing", v.summary:GetText() == (ns.Tr["Не зачаровано вещей: %d"]):format(1), v.summary:GetText())
v.picked, v.class, v.spec = true, "MAGE", 11594; v.Refresh(); check("another class: nothing about the gear", now(P.chest[2]) == nil and v.summary:GetText() == "")
-- picks that guides disagree on, and who can make them
local heads = 0
for i, r in ipairs(v.enchants.items) do
  if r.header then heads = heads + 1 end
  if r.header and (not v.enchants.items[i + 1] or v.enchants.items[i + 1].header) or i == 1 and not r.header then check("a title over every slot", false, r.name) end
end
check("titles of slots", heads >= 10, heads)
check("a group for every item", (function()
  for _, class in ipairs(ns.Audience.CLASSES) do for _, s in ipairs(S.Specs(class)) do for _, l in ipairs({ 0, 20, 30, 40, 50 }) do
    for _, r in ipairs(l == 0 and S.List(s.id, 3) or S.List(s.id, 3, l, l + 9)) do if r.group == "other" and not r.why:find("Бинты", 1, true) then return false end end
  end end end
  return true end)())
local function also(ench) for _, r in ipairs(v.enchants.items) do if r.also and r.best.ench == ench then return r end end end
v.picked, v.class, v.spec = true, "WARRIOR", 11657; GEAR[16] = "item:16:34"; v.Refresh()
check("another guide's pick has its line", also(34) and also(34).by == "HardcoreHelper" and also(34).now == "best" and now(P["2h"][2]) == "also")
local Prof, ME = ns.Professions, ns.PlayerName()
local OF = { name = "Чародей Второй", online = false }
Prof.List = function() return {
  { name = OF.name, m = OF, skill = Prof.BY_ID[333], ids = { 20034, 20025 } },
  { name = "Алый Чародей", m = { name = "Алый Чародей", online = true }, skill = Prof.BY_ID[333], ids = { 20034 } },
  { name = "Новичок", m = { name = "Новичок", online = true }, skill = Prof.BY_ID[333] },
  { name = ME, m = { name = ME, online = true }, skill = Prof.BY_ID[171], ids = { 17635 } } } end
v.Refresh()
local function erow(name) for _, r in ipairs(v.enchants.rows) do if r.item and not r.item.header and not r.item.also and r.item.name == name then return r.cells.who end end end
v.enchants.offset = 0; v.enchants:Update()
check("an offline one", erow(P.chest[2]).text:GetText() == OF.name, erow(P.chest[2]).text:GetText())
check("nobody among the known, one is not known", erow(P.wrist[2]).text:GetText() == ns.Tr["не известно"] and erow(P.wrist[2]).sets[1].unknown == 1)
check("an arcanum is not made", erow(P.head[2]).text:GetText() == "-" and erow(P.head[2]).what == nil)
v.enchants.offset = 99; v.enchants:Update()
check("who is online goes first", erow(P["2h"][2]).text:GetText() == "Алый Чародей +1", erow(P["2h"][2]).text:GetText())
local MENU; local menu = ns.UI.ContextMenu; ns.UI.ContextMenu = function(_, items) MENU = items end
click(erow(P["2h"][2])); check("a click offers both", MENU and #MENU == 2); ns.UI.ContextMenu = menu
erow(P["2h"][2]):GetScript("OnEnter")(erow(P["2h"][2]))
click(v.modes.items); check("own recipe", row(13510).cells.who.text:GetText() == ns.Tr["вы"])
check("and back", v.itemPart:IsShown() and v.hoursPick:IsShown() and #v.list.items > 0)

-- below 60: every spec at every level has both lists, right for the slot, nothing twice
local L = ns.Leveling
local ranges, tried = {}, 0
for level = 20, 59 do ranges[#ranges + 1] = { level, level } end
for _, n in ipairs(L.BRACKETS) do ranges[#ranges + 1] = { L.Range(n) } end
for _, class in ipairs(ns.Audience.CLASSES) do
  for _, s in ipairs(S.Specs(class)) do
    for _, r in ipairs(ranges) do
      tried = tried + 1
      local where = s.name .. " " .. r[1] .. "-" .. r[2]
      local items, ids, food = S.List(s.id, 2, r[1], r[2]), {}, 0
      for _, i in ipairs(items) do
        if ids[i.id] or i.alt == i.id then check("no doubles below 60", false, where .. " " .. i.id) end
        ids[i.id] = true
        local c = D.Consumable(i.id)
        if c and c.kind == "flask" then check("no flasks below 60", false, where) end
        if i.why:find("Еда", 1, true) or i.why:find("Чай", 1, true) then food = food + 1 end
        if i.since and (i.since <= r[1] or i.since > r[2]) then check("since what level", false, where) end
      end
      if #items < 5 or food ~= 1 then check("a list below 60", false, where .. " " .. #items .. "/" .. food) end
      local had, picks = {}, E.List(s.id, r[1], r[2])
      if #picks < 6 then check("enchants below 60", false, where .. " " .. #picks) end
      for _, e in ipairs(picks) do
        if had[e.name] or e.alt and e.alt.ench == e.best.ench then check("a slot once below 60", false, where .. e.name) end
        had[e.name] = true
        for _, p in ipairs({ e.best, e.alt }) do
          local d, known = D.Enchant(p.ench), false
          for _, sp in ipairs(d and d.spells or {}) do known = known or sp == p.spell end
          if not d or not d.slots[e.kind] or p.spell and not known or not p.spell and not E.Item(p) then check("enchant " .. p.ench .. " for " .. e.kind, false, where) end
        end
      end
    end
  end
end
check("every level is checked", tried == 28 * 44, tried)
local function low(spec, a, b, id) for _, i in ipairs(S.List(spec, 3, a, b)) do if i.id == id then return i end end end
check("the best by the end, the substitute from the start", low(11573, 40, 49, 13452) and low(11573, 40, 49, 13452).alt == 9187 and low(11573, 40, 49, 13452).since == 46)
check("by the exact level", low(11573, 45, 45, 9187) and low(11573, 45, 45, 9187).alt == 8949 and not low(11573, 45, 45, 13452) and not low(11573, 45, 45, 9187).since)
_G.UnitLevel = function() return 47 end
_G.UnitClass = function() return "Воин", "WARRIOR" end; ns.Spec.Own = function() return 11657 end
click(v.modes.items); click(v.mine)
check("opens on the own level", v.level == "own" and count(v.list) == #S.List(11657, v.hours, 47, 47) and v.itemNote:GetText():find("подземелий", 1, true))
GEAR[5] = "item:5:928"; click(v.modes.enchants)
check("the own level's enchants", now(P.chest[2]) == "best")
v.level = 60; v.Refresh(); check("level 60 on request", now(P.chest[2]) == "alt")
_G.UnitLevel = function() return 60 end; v.level = "own"; v.Refresh(); check("grown up", v.level == 60)
click(v.modes.items); v.level = 20; v.Refresh(); check("a bracket", count(v.list) == #S.List(11657, v.hours, 20, 29))
v.level = 60; v.Refresh()

-- oils go by charges, five in one
v.picked = nil; ns.Spec.Own = function() return 11594 end; _G.UnitClass = function() return "Маг", "MAGE" end
local function oil() for _, r in ipairs(S.List(11594, 3)) do if r.id == 20749 then return r end end end
BAGS[20749], BAGS[20750] = 6, 0; check("three hours are six uses: two oils, one begun is enough", oil().need == 2 and oil().total == 2, oil().need .. "/" .. tostring(oil().total))
BAGS[20749] = 5; check("five uses are not", oil().total == 1)
-- follows the talents until a spec is picked by hand
v.Refresh(); check("the spec of now", v.spec == 11594)
ns.Spec.Own = function() return 11601 end; v.Refresh(); check("after a respec", v.spec == 11601)
v.picked, v.spec = true, 11582; v.Refresh(); check("a picked one stays", v.spec == 11582)
click(v.mine); check("until the own is asked for", v.spec == 11601)
-- names that load later; one that never does must not refresh without end
local loads, info = 0, _G.C_Item.GetItemInfo
_G.C_Item.GetItemInfo = function(id) if id == 13512 then return nil end return info(id) end
v.Refresh(); RunTimers() -- what was asked for before
local refresh = v.Refresh; v.Refresh = function() loads = loads + 1 refresh() end
for _ = 1, 10 do FireEvent("ITEM_DATA_LOAD_RESULT", 13512, false); RunTimers() end
check("a failed load: nothing", loads == 0, loads)
FireEvent("ITEM_DATA_LOAD_RESULT", 999, true); RunTimers(); check("an item of others: nothing", loads == 0, loads)
for _ = 1, 10 do FireEvent("ITEM_DATA_LOAD_RESULT", 13512, true); RunTimers() end
check("loaded: refreshed, but not for ever", loads == 3, loads)
v.Refresh, _G.C_Item.GetItemInfo = refresh, info

-- the auction house
_G.UnitLevel = function() return 60 end
v.level, v.picked, v.class, v.spec = 60, true, "WARRIOR", 11650
click(v.modes.items)
for k in pairs(BAGS) do BAGS[k] = 0 end
v.Refresh(); check("no Auctionator: no prices, no buttons", row(13510).cells.price.text:GetText() == "-" and not row(13510).cells.price.find:IsShown() and not v.buy:IsShown())
local TERMS
_G.GetMoneyString = nil
_G.Auctionator = { API = { v1 = { MultiSearchAdvanced = function(_, t) TERMS = t end,
  GetAuctionPriceByItemID = function(_, id) return id == 13510 and 50000 or id == 13446 and 900 or nil end,
  GetVendorPriceByItemID = function(_, id) return id == 13446 and 300 or nil end, GetAuctionAgeByItemID = function() return 0 end } } }
v.Refresh(); check("a price", row(13510).cells.price.text:GetText() == "5.00", row(13510).cells.price.text:GetText())
check("the vendor is cheaper", row(13446).cells.price.text:GetText() == "0.03")
check("closed: no buttons", not row(13510).cells.price.find:IsShown() and not v.buy:IsShown())
_G.AuctionHouseFrame = CreateFrame("Frame"); FireEvent("AUCTION_HOUSE_SHOW"); RunTimers()
check("open: buttons", row(13510).cells.price.find:IsShown() and v.buy:IsShown())
check("the sum of what is missing", v.summary:GetText():find("10.15", 1, true) and v.summary:GetText():find(ns.Tr["от "], 1, true), v.summary:GetText())
click(row(13510).cells.price.find)
check("looks for as many as are missing", TERMS and #TERMS == 1 and TERMS[1].searchString == "Предмет 13510" and TERMS[1].quantity == 2 and TERMS[1].isExact)
BAGS[13510] = 1; v.Refresh(); click(v.buy)
local all = 0; for _, r in ipairs(v.list.items) do if r.need and not r.opt and r.total < r.need then all = all + 1 end end
check("everything missing at once", #TERMS == all and all > 3 and TERMS[1].quantity == 1, #TERMS .. "/" .. all)
row(13510).cells.price:GetScript("OnEnter")(row(13510).cells.price)
click(v.modes.enchants)
local recipe = Prof.Recipe
Prof.Recipe = function(id) local r = recipe(id) return { name = r.name, icon = r.icon, item = r.item, reagents = { { 13510, 2 }, { 777, 3 } } } end
v.enchants.offset = 0; v.Refresh()
local price
for i, r in ipairs(v.enchants.items) do if r.best and r.best.spell then v.enchants.offset = i - 1; v.enchants:Update(); for _, w in ipairs(v.enchants.rows) do if w.item == r then price = w.cells.price end end break end end
check("reagents of an enchant, one without a price", price.text:GetText() == ns.Tr["от "] .. "10.00", price.text:GetText())
price:GetScript("OnEnter")(price); click(price.find); check("looks for the reagents", #TERMS == 2 and TERMS[2].quantity == 3)
Prof.Recipe = recipe; check("not in the enchants", not v.buy:IsShown()); click(v.modes.items)
_G.Auctionator, _G.AuctionHouseFrame = nil, nil

-- the links at home
ns.OpenMain("home"); local home, I = ns.HomeView, ns.GuildInfo
check("no links: the master is told to add", home.links:IsShown() and home.links.empty:IsShown() and not home.links.fields[1]:IsShown())
local can = I.CanEdit
I.CanEdit = function() return false end; home.Update()
check("no links: nothing for a member", not home.links:IsShown() and home.events.count == 10, home.events.count)
I.CanEdit = can
NOW = NOW + 1; I.SaveLink(nil, "Сайт", "https://guild.example"); NOW = NOW + 1; I.SaveLink(nil, "Общение", "https://discord.gg/abc")
I.CanEdit = function() return false end; home.Update()
local f = home.links.fields
check("Discord is first", home.links:IsShown() and f[1]:GetText() == "https://discord.gg/abc" and f[2].label:GetText() == "Сайт" and not f[3]:IsShown())
check("the lists give way", home.events.count == 8 and home.ann.count == 3 and home.polls.count == 3, home.events.count .. home.ann.count .. home.polls.count)
f[1]:SetText("x"); f[1]:GetScript("OnTextChanged")(f[1], true); check("cannot be changed", f[1]:GetText() == "https://discord.gg/abc")
click(home.links.all); check("all links are in the guild info", ns.GuildInfoTab.frame:IsShown())
I.CanEdit = can

-- the voice button
ns.OpenMain("messages"); local mv = ns.MessagesView
local g, a = mv.chats.guild.voice, mv.chats.allies.voice
check("in the guild chat only", g ~= nil and a == nil)
local joined = 0
ns.Voice.State = function() return joined > 0 and "on" or "off", 2 end
ns.Voice.Join = function() joined = joined + 1; ns.Fire("VOICE") return true end
click(g); check("joins, both buttons show it", joined == 1 and g.on:IsShown() and ns.GuildView.voice.on:IsShown())
print("ERRORS", ERRORS)
