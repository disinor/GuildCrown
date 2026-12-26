-- GuildCrown: the "Закупка" tab of the Рейды page — what to buy before a raid for a class
-- and a spec, and what is already in the bags (raid/Supplies.lua); what to enchant and what
-- is enchanted already (raid/EnchantPicks.lua).

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local S, P, E = ns.Supplies, ns.Professions, ns.EnchantPicks

ns.RaidTabs = ns.RaidTabs or {}

local L = ns.Leveling
-- level: 60, a bracket of L.BRACKETS or "own"; nil: by the player.
local v = { hours = 3, mode = "items" }
local ROW_H = 26
local LINK_HINT = Tr["Shift+клик — вставить в чат или в поиск аукциона"]

local COLS = {
    { key = "name", text = Tr["Что взять"], x = 8, w = 214 },
    { key = "why", text = Tr["Зачем"], x = 226, w = 218 },
    { key = "alt", text = Tr["Замена"], x = 450, w = 160 },
    { key = "who", text = Tr["Кто сделает"], x = 614, w = 112 },
    { key = "need", text = Tr["Нужно"], x = 730, w = 46 },
    { key = "have", text = Tr["В сумках"], x = 780, w = 56 },
    { key = "price", text = Tr["Цена за 1 шт."], x = 840, w = 104,
        tip = Tr["Цена с аукциона по последнему сканированию Auctionator. Если у торговца дешевле, показана его цена. Без Auctionator цен нет."] },
}

local ENCHANT_COLS = {
    { key = "slot", text = Tr["Слот"], x = 20, w = 60 },
    { key = "best", text = Tr["Чары"], x = 84, w = 226 },
    { key = "effect", text = Tr["Что дают"], x = 314, w = 130 },
    { key = "alt", text = Tr["Замена"], x = 448, w = 150 },
    { key = "who", text = Tr["Кто сделает"], x = 602, w = 108 },
    { key = "now", text = Tr["Зачаровано сейчас"], x = 714, w = 144,
        tip = Tr["Чары, которые уже стоят на вашей надетой вещи. Зелёные: есть в этом списке. Жёлтые: в списке их нет. Красным: вещь не зачарована."] },
    { key = "price", text = Tr["Цена"], x = 862, w = 84,
        tip = Tr["Сколько стоят реагенты для этих чар на аукционе, без платы мастеру. Для накладок и прицелов: цена самой вещи. Цены из последнего сканирования Auctionator."] },
}

-- Items whose name the game still loads: [id] = how many answers to wait for at most, so that
-- one it has nothing about does not refresh the page for ever.
local waiting = {}
local function Wait(id)
    if id and waiting[id] == nil then waiting[id] = 3 end
end

local function Status(text, good)
    v.status:SetText(text or "")
    v.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

-- id: an item, or a recipe of Enchanting when `spell`.
local function GiveLink(id, spell)
    local link
    if spell then link = P.RecipeLink(id) else link = select(2, P.Item(id)) end
    if not link then return Status(Tr["Предмет ещё загружается, попробуйте ещё раз."]) end
    local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
    local ok, taken = pcall(insert, link)
    if (ok and taken) or P.AuctionOpen() then return Status("") end
    Status(Tr["Некуда вставить: откройте строку чата или аукцион."])
end

-- A cell with an item: its icon and name, the game's tooltip, Shift+click for the link.
local function ItemCell(row, col, iconSize)
    local b = CreateFrame("Button", nil, row)
    b:SetPoint("LEFT", col.x - 4, 0)
    b:SetSize(col.w, ROW_H - 2)
    b.icon = UI.GameIcon(b, nil, iconSize)
    b.icon:SetPoint("LEFT", 0, 0)
    b.text = Text(b, 13, C.text)
    b.text:SetPoint("LEFT", iconSize + 6, 0)
    b.text:SetPoint("RIGHT", 0, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
        if not self.id then return end
        GameTooltip:SetOwner(self, UI.TipAnchor(self))
        if self.spell then
            if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.id) else GameTooltip:SetText(P.RecipeName(self.id)) end
        elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.id)
        else GameTooltip:SetText(P.Item(self.id) or Tr["загружается..."]) end
        if self.more then GameTooltip:AddLine(self.more, 1, 0.82, 0.2, true) end
        GameTooltip:AddLine(LINK_HINT, 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        local shift = IsModifiedClick and IsModifiedClick("CHATLINK") or IsShiftKeyDown()
        if self.id and shift then GiveLink(self.id, self.spell) end
    end)
    function b:Put(id, color, spell, more)
        self.id, self.spell, self.more = id, spell, more
        self:SetShown(id ~= nil)
        if not id then return end
        self.icon:SetTexture(spell and P.Recipe(id).icon or P.ItemIcon(id))
        local name = spell and P.RecipeName(id) or P.Item(id)
        if not name and not spell then Wait(id) end
        self.text:SetText(name or Tr["загружается..."])
        self.text:SetTextColor(UI.Unpack(color))
    end
    return b
end

-- Who in the guild can make it: the first of them, the others in the tooltip; a click offers to write.
local function WhoCell(row, col)
    local b = CreateFrame("Button", nil, row)
    b:SetPoint("LEFT", col.x - 4, 0)
    b:SetSize(col.w, ROW_H - 2)
    b.text = Text(b, 12, C.dim)
    b.text:SetPoint("LEFT", 0, 0)
    b.text:SetPoint("RIGHT", 0, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    UI.Tooltip(b, function(self) return self.what end, function(self)
        if not self.what then return nil end
        local lines = {}
        for i, set in ipairs(self.sets) do
            if #self.sets > 1 then lines[#lines + 1] = i == 1 and Tr["Основное:"] or Tr["Замена:"] end
            local on, off = {}, {}
            for _, r in ipairs(set.list) do table.insert(r.m.online and on or off, r.name) end
            if #on > 0 then lines[#lines + 1] = Tr["В сети: "] .. UI.PlayerList(on, 10) end
            if #off > 0 then lines[#lines + 1] = Tr["Не в сети: "] .. UI.PlayerList(off, 10) end
            if #set.list == 0 then lines[#lines + 1] = Tr["Среди известных рецептов гильдии этого нет."] end
            if set.unknown > 0 then lines[#lines + 1] = (Tr["Профессия есть, но рецепты не известны: %d."]):format(set.unknown) end
        end
        lines[#lines + 1] = Tr["Клик — написать игроку."]
        return table.concat(lines, "\n")
    end)
    b:SetScript("OnClick", function(self)
        local items, had = {}, {}
        for _, set in ipairs(self.sets or {}) do
            for _, r in ipairs(set.list) do
                if #items < 15 and not had[r.name] and not ns.IsMe(r.name) then
                    had[r.name] = true
                    items[#items + 1] = { text = r.name .. (r.m.online and "" or Tr[" (не в сети)"]), func = function()
                        if r.m.online then ns.GuildActions.Whisper(r.m) else ns.OpenMessages(r.name) end
                    end }
                end
            end
        end
        if #items > 0 then UI.ContextMenu(self.what, items) end
    end)
    -- pairs of recipe and skill: of the thing itself and of its substitute
    function b:Put(what, recipe, skill, altRecipe, altSkill)
        self.what, self.sets = nil, {}
        if not IsInGuild() then return self.text:SetText("") end
        if not recipe and not altRecipe then
            self.text:SetText("-")
            self.text:SetTextColor(UI.Unpack(C.faint))
            return
        end
        self.what = what
        for _, r in ipairs({ { recipe or altRecipe, recipe and skill or altSkill }, recipe and altRecipe and { altRecipe, altSkill } or nil }) do
            local list, unknown = v.makers:Of(r[1], r[2])
            self.sets[#self.sets + 1] = { list = list, unknown = unknown }
        end
        local list = self.sets[1].list
        local first = list[1]
        if first then
            local name = ns.IsMe(first.name) and Tr["вы"] or first.name
            self.text:SetText(name .. (#list > 1 and " +" .. #list - 1 or ""))
            self.text:SetTextColor(UI.Unpack(UI.MemberColor(first.m)))
        else
            local alt = self.sets[2] and #self.sets[2].list > 0
            self.text:SetText(alt and Tr["только замену"] or self.sets[1].unknown > 0 and Tr["не известно"] or Tr["никто"])
            self.text:SetTextColor(UI.Unpack(C.faint))
        end
    end
    return b
end

---------------------------------------------------------------------------
-- The auction house: prices and the search of Auctionator
---------------------------------------------------------------------------

local function Money(copper)
    copper = math.floor(copper + 0.5)
    if copper >= 10000 then copper = copper - copper % 100 end -- no copper next to gold
    return GetMoneyString and GetMoneyString(copper, true) or ("%.2f"):format(copper / 10000)
end

local function Find(list)
    Status(Tr["Ищу на аукционе..."], true)
    P.SearchItems(list, Tr["На аукционе этого не бывает."], function(ok, err) Status(ok and "" or err, false) end)
end

-- Of an item or, with `spell`, of the reagents of a recipe.
local function PriceCell(row, col)
    local b = CreateFrame("Button", nil, row)
    b:SetPoint("LEFT", col.x - 4, 0)
    b:SetSize(col.w, ROW_H - 2)
    b.text = Text(b, 12, C.text)
    b.text:SetPoint("LEFT", 0, 0)
    b.text:SetPoint("RIGHT", 0, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b.find = UI.Button(b, 24, 22, nil, "dark", "search", C.gold)
    b.find:SetPoint("LEFT", b, "RIGHT", 2, 0)
    UI.Tooltip(b.find, Tr["Найти на аукционе"], function() return b.spell and Tr["Поиск реагентов через Auctionator."] or Tr["Поиск через Auctionator."] end)
    b.find:SetScript("OnClick", function()
        if not b.id then return end
        if not b.spell then return Find({ { b.id, b.count } }) end
        Status(Tr["Ищу на аукционе..."], true)
        P.SearchReagents(b.id, 1, function(ok, err) Status(ok and "" or err, false) end)
    end)
    UI.Tooltip(b, Tr["Цена"], function(self)
        if not self.id then return nil end
        if not P.HasPrices() then return Tr["Цены берутся из аддона Auctionator, он не установлен или выключен."] end
        local lines, age, old = {}, nil, false
        if self.spell then
            local cost = P.Cost(self.id)
            for _, l in ipairs(cost.lines) do
                lines[#lines + 1] = ("%s x%d: %s"):format(P.Item(l[1]) or Tr["загружается..."], l[2], l[3] and Money(l[3]) or Tr["нет цены"])
            end
            age, old = cost.age, cost.old
        else
            local price, vendor, days = P.Price(self.id)
            if price then
                if self.count > 1 then lines[#lines + 1] = (Tr["Докупить %d шт.: %s"]):format(self.count, Money(price * self.count)) end
                if vendor then lines[#lines + 1] = Tr["Продаёт торговец."] else age, old = days, days == nil end
            end
        end
        if old then lines[#lines + 1] = Tr["Есть цены Auctionator старше 3 недель."]
        elseif age then lines[#lines + 1] = age < 1 and Tr["Цены Auctionator: сегодня"] or (Tr["Цены Auctionator: самой старой %d дн."]):format(age) end
        if #lines == 0 then lines[1] = Tr["Цены появятся после сканирования аукциона в Auctionator."] end
        return table.concat(lines, "\n")
    end)
    -- count: how many to look for
    function b:Put(id, spell, count)
        self.id, self.spell, self.count = id, spell, math.max(1, count or 1)
        local price, more
        if id and P.HasPrices() then
            if spell then
                local cost = P.Cost(id)
                price, more = cost.total > 0 and cost.total or nil, cost.missing > 0
            else price = P.Price(id) end
        end
        self.text:SetText(price and (more and Tr["от "] or "") .. Money(price) or "-")
        self.text:SetTextColor(UI.Unpack(price and C.text or C.faint))
        self.find:SetShown(id ~= nil and P.CanSearch() and (spell or P.IsBound(id) ~= true) and true or false)
    end
    return b
end

-- A row can be the title of a section: { header = true, name = ... }.
local function AddTitle(row)
    row.band = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.12, 1)
    row.band:SetAllPoints()
    row.title = Text(row, 13, C.gold)
    row.title:SetPoint("LEFT", 6, 0)
end
local function FillTitle(row, item)
    local header = item.header or false
    row.band:SetShown(header)
    row.title:SetText(header and item.name .. (item.note and "   |c" .. UI.Hex(C.dim) .. item.note .. "|r" or "") or "")
    for _, cell in pairs(row.cells) do cell:SetShown(not header) end
    return header
end

local function MakeRow(row)
    AddTitle(row)
    row.cells = {}
    for _, col in ipairs(COLS) do
        if col.key == "name" or col.key == "alt" then
            row.cells[col.key] = ItemCell(row, col, col.key == "name" and 20 or 16)
        elseif col.key == "price" then
            row.cells.price = PriceCell(row, col)
        elseif col.key == "who" then
            row.cells.who = WhoCell(row, col)
        else
            local t = Text(row, 12, C.dim)
            t:SetPoint("LEFT", col.x - 4, 0)
            t:SetWidth(col.w)
            t:SetJustifyH("LEFT")
            t:SetWordWrap(false)
            row.cells[col.key] = t
        end
    end
    -- The whole reason, when it does not fit.
    UI.Tooltip(row, function(self) return self.item and self.item.why end,
        function(self) return self.item and self.item.opt and Tr["По желанию: можно обойтись без этого."] or nil end)
end

local function FillRow(row, item)
    local c = row.cells
    if FillTitle(row, item) then return end
    c.name:Put(item.id, item.opt and C.dim or C.text)
    c.alt:Put(item.alt, C.dim)
    local recipe, skill = S.Recipe(item.id)
    local altRecipe, altSkill = S.Recipe(item.alt)
    c.who:Put(P.Item(item.id) or Tr["Кто сделает"], recipe, skill, altRecipe, altSkill)
    c.why:SetText((item.since and (Tr["С %d ур. "]):format(item.since) or "") .. (item.opt and Tr["По желанию. "] or "") .. item.why)
    c.need:SetText(item.need or "-")
    c.price:Put(item.id, false, item.need and item.need - (item.total or 0))
    local have = item.total
    c.have:SetText(have or "?")
    local color = C.dim
    if have and item.need then color = have >= item.need and C.green or not item.opt and C.red or C.dim end
    c.have:SetTextColor(UI.Unpack(color))
end

---------------------------------------------------------------------------
-- Enchants
---------------------------------------------------------------------------

-- What the player wears against the list: the word in the column (nil: the enchant itself), its
-- colour, what it means.
local NOW = {
    best = { nil, C.green, Tr["Это рекомендованные чары, менять не нужно."] },
    also = { nil, C.green, Tr["Это один из вариантов «или» для этого слота, он тоже хорош."] },
    alt = { nil, C.green, Tr["Это чары из столбца «Замена». Можно оставить или поставить лучшие."] },
    other = { nil, C.gold, Tr["Таких чар в списке нет. Сравните с рекомендованными: ваши могут быть и слабее, и сильнее."] },
    none = { Tr["не зачаровано"], C.red, Tr["Вещь надета, но чар на ней нет."] },
    empty = { Tr["слот пуст"], C.dim, Tr["В этом слоте ничего не надето."] },
    na = { Tr["другая вещь"], C.faint, Tr["У вас в этой руке оружие другого вида, эти чары не для него."] },
    unknown = { Tr["загружается..."], C.faint, Tr["Игра ещё загружает вещь."] },
}

local function MakeEnchantRow(row)
    AddTitle(row)
    row.cells = {}
    for _, col in ipairs(ENCHANT_COLS) do
        if col.key == "best" or col.key == "alt" then
            row.cells[col.key] = ItemCell(row, col, col.key == "best" and 20 or 16)
        elseif col.key == "price" then
            row.cells.price = PriceCell(row, col)
        elseif col.key == "who" then
            row.cells.who = WhoCell(row, col)
        else
            local t = Text(row, 12, C.dim)
            t:SetPoint("LEFT", col.x - 4, 0)
            t:SetWidth(col.w)
            t:SetJustifyH("LEFT")
            t:SetWordWrap(false)
            row.cells[col.key] = t
        end
    end
    UI.Tooltip(row, function(self) return self.item and self.item.name end, function(self)
        local item = self.item
        if not item then return nil end
        if item.header then
            if not item.now then return nil end
            return Tr["Зачаровано сейчас: "] .. ((item.enchant or 0) > 0 and E.Effect({ ench = item.enchant }) .. ". " or "") .. NOW[item.now][3]
        end
        local text = E.Effect(item.best)
        if item.note then text = text .. "\n" .. Tr["Лучше, "] .. item.note end
        if item.by then text = text .. "\n" .. Tr["Советуют: "] .. item.by end
        if item.alt then text = text .. "\n" .. Tr["Замена: "] .. E.Effect(item.alt) end
        if item.opt then text = text .. "\n" .. Tr["По желанию: можно обойтись без этого."] end
        return text
    end)
end

local function PutPick(cell, pick, color)
    if not pick then return cell:Put(nil) end
    local more = E.Effect(pick)
    if pick.rare then more = more .. "\n" .. Tr["Рецепт может быть ещё недоступен: он известен только из рейдов, которые пока закрыты."] end
    cell:Put(pick.spell or E.Item(pick), color, pick.spell ~= nil, more)
end

local function FillEnchantRow(row, item)
    local c = row.cells
    if FillTitle(row, item) then
        -- what is on the item belongs to the slot, not to one of the picks
        local now = NOW[item.now]
        c.now:SetShown(now ~= nil)
        if now then
            c.now:SetText(now[1] or E.Effect({ ench = item.enchant }))
            c.now:SetTextColor(UI.Unpack(item.opt and item.now == "none" and C.dim or now[2]))
        end
        return
    end
    c.slot:SetText(item.also and Tr["или"] or Tr["лучшие"])
    c.slot:SetTextColor(UI.Unpack((item.opt or item.also) and C.dim or C.text))
    local recipe, skill = E.Recipe(item.best)
    local altRecipe, altSkill
    if item.alt then altRecipe, altSkill = E.Recipe(item.alt) end
    c.who:Put(E.Effect(item.best), recipe, skill, altRecipe, altSkill)
    PutPick(c.best, item.best, item.opt and C.dim or C.text)
    PutPick(c.alt, item.alt, C.dim)
    c.effect:SetText(E.Effect(item.best))
    c.price:Put(item.best.spell or E.Item(item.best), item.best.spell ~= nil)
    c.now:SetText(item.now == "best" and Tr["стоят эти"] or item.now == "alt" and Tr["стоит замена"] or "")
    c.now:SetTextColor(UI.Unpack(C.green))
end

local function RefreshEnchants()
    local from, to = L.Range(v.level)
    local items, missing, own = E.List(v.spec, from, to), 0, false
    v.enchantNote:SetText(from and Tr["До 60-го чары не обязательны. Здесь недорогие рецепты по таблицам игры, гайды пишут только про 60-й. Дорогие чары берегите для вещей 60-го."]
        or Tr["«Или»: гайды за декабрь 2026 расходятся. Наведите на строку, чтобы увидеть, кто что советует."])
    for _, item in ipairs(items) do
        own = own or item.now ~= nil
        if item.now == "unknown" and GetInventoryItemID then Wait(GetInventoryItemID("player", item.slot)) end
        if item.now == "none" and not item.opt then missing = missing + 1 end
    end
    local rows = {}
    for _, item in ipairs(items) do
        if not item.also then
            rows[#rows + 1] = { header = true, name = item.name .. (item.opt and Tr[" (по желанию)"] or ""), slot = item.slot,
                now = item.now, enchant = item.enchant, opt = item.opt }
        end
        rows[#rows + 1] = item
    end
    v.enchants:SetItems(rows)
    v.heads.now:SetShown(own)
    v.summary:SetText(not own and "" or missing == 0 and Tr["Все вещи зачарованы."] or (Tr["Не зачаровано вещей: %d"]):format(missing))
    v.summary:SetTextColor(UI.Unpack(missing == 0 and C.green or C.gold))
end

function v.SetMode(mode)
    v.mode = mode
    v.Refresh()
end

function v.Refresh()
    if not v.list then return end
    local enchants = v.mode == "enchants"
    for key, b in pairs(v.modes) do
        b.sel:SetShown(key == v.mode)
        b.text:SetTextColor(UI.Unpack(key == v.mode and C.gold or C.text))
    end
    v.itemPart:SetShown(not enchants)
    v.enchantPart:SetShown(enchants)
    v.hoursPick:SetShown(not enchants)
    for _, t in ipairs(v.whoHeads) do t:SetShown(IsInGuild() and true or false) end
    if not v.picked or not v.spec then -- follows the talents until another one is picked
        v.class, v.spec = S.Own()
        if not v.class then v.class, v.spec = "WARRIOR", S.Specs("WARRIOR")[1].id end
    end
    local specs = {}
    for i, s in ipairs(S.Specs(v.class)) do specs[i] = { value = s.id, text = s.name } end
    v.classPick:SetValue(v.class)
    v.specPick:SetItems(specs)
    v.specPick:SetValue(v.spec)
    v.hoursPick:SetValue(v.hours)
    local mine = L.Own()
    if not v.level or (v.level == "own" and not mine) then v.level = mine and "own" or 60 end
    local levels = {}
    if mine then levels[1] = { value = "own", text = (Tr["Мой уровень: %d"]):format(mine) } end
    levels[#levels + 1] = { value = 60, text = Tr["60 уровень"] }
    for i = #L.BRACKETS, 1, -1 do
        local n = L.BRACKETS[i]
        levels[#levels + 1] = { value = n, text = (Tr["%d-%d уровень"]):format(n, n + 9) }
    end
    v.levelPick:SetItems(levels)
    v.levelPick:SetValue(v.level)
    v.makers = P.MakersIndex()
    local shown = table.concat({ v.mode, tostring(v.spec), tostring(v.level) }, "|")
    if shown ~= v.shown then v.list.offset, v.enchants.offset, v.shown = 0, 0, shown end -- another list: from its top
    v.buy:Hide()
    if enchants then return RefreshEnchants() end
    local from, to = L.Range(v.level)
    local items, missing = S.List(v.spec, v.hours, from, to), 0
    v.itemNote:SetText(from and Tr["Для подземелий. Гайды пишут только про 60-й, поэтому до него список собран по таблицам игры. Замена подходит уже с начала этих уровней или дешевле."]
        or Tr["Настой действует только один. Эликсиры на один и тот же показатель не складываются. Список по гайдам за декабрь 2026, рейд-лидер может просить другое."])
    local sum, unpriced = 0, false
    v.missing = {}
    for _, item in ipairs(items) do
        if not item.opt and item.need and item.total and item.total < item.need then
            missing = missing + 1
            v.missing[missing] = { item.id, item.need - item.total }
            local price = P.HasPrices() and P.Price(item.id)
            if price then sum = sum + price * (item.need - item.total) else unpriced = true end
        end
    end
    v.buy:SetShown(missing > 0 and P.CanSearch())
    local rows = {}
    for _, g in ipairs(S.GROUPS) do
        local titled = false
        for _, item in ipairs(items) do
            if item.group == g[1] then
                if not titled then rows[#rows + 1] = { header = true, name = g[2], note = g[3] } end
                titled = true
                rows[#rows + 1] = item
            end
        end
    end
    v.list:SetItems(rows)
    v.summary:SetText(missing == 0 and Tr["Всё нужное в сумках."] or sum == 0 and (Tr["Не хватает: %d. Банк не считается."]):format(missing)
        or (Tr["Не хватает: %d, докупить %s%s. Банк не считается."]):format(missing, unpriced and Tr["от "] or "~", Money(sum)))
    v.summary:SetTextColor(UI.Unpack(missing == 0 and C.green or C.gold))
end

ns.RaidTabs.supplies = {
    Build = function(page)
        local w, h = page:GetWidth(), page:GetHeight()
        local panel = UI.Panel(page, w, h - 38)
        panel:SetPoint("TOPLEFT", 0, -38)
        v.modes, v.whoHeads, v.heads = {}, {}, {}
        for i, m in ipairs({ { "items", Tr["Расходники"] }, { "enchants", Tr["Чары"] } }) do
            local b = UI.Button(panel, 110, 26, m[2], "dark")
            b:SetPoint("TOPLEFT", 10 + (i - 1) * 114, -8)
            b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.22)
            b.sel:SetPoint("TOPLEFT", 2, -2)
            b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
            b:SetScript("OnClick", function() v.SetMode(m[1]) end)
            v.modes[m[1]] = b
        end
        v.classPick = UI.Dropdown(panel, 140, 26, function(class)
            v.class, v.picked = class, true
            local own, spec = S.Own()
            v.spec = own == class and spec or S.Specs(class)[1].id
            v.Refresh()
        end)
        v.classPick:SetPoint("TOPLEFT", 250, -8)
        local classes = {}
        for i, class in ipairs(ns.Audience.CLASSES) do classes[i] = { value = class, text = ns.Audience.ClassName(class) } end
        v.classPick:SetItems(classes)
        v.specPick = UI.Dropdown(panel, 180, 26, function(spec)
            v.spec, v.picked = spec, true
            v.Refresh()
        end)
        v.specPick:SetPoint("LEFT", v.classPick, "RIGHT", 6, 0)
        v.mine = UI.Button(panel, 28, 26, nil, "dark", "person", C.gold)
        v.mine:SetPoint("LEFT", v.specPick, "RIGHT", 6, 0)
        UI.Tooltip(v.mine, Tr["Мой персонаж"], Tr["Вернуться к своему классу, специализации и уровню."])
        v.hoursPick = UI.Dropdown(panel, 90, 26, function(hours)
            v.hours = hours
            v.Refresh()
        end)
        v.levelPick = UI.Dropdown(panel, 150, 26, function(level)
            v.level = level
            v.Refresh()
        end)
        v.levelPick:SetPoint("LEFT", v.mine, "RIGHT", 6, 0)
        v.hoursPick:SetPoint("LEFT", v.levelPick, "RIGHT", 6, 0)
        local hours = {}
        for i, n in ipairs(S.HOURS) do hours[i] = { value = n, text = (Tr["На %d ч."]):format(n) } end
        v.hoursPick:SetItems(hours)
        v.mine:SetScript("OnClick", function()
            v.spec, v.level, v.picked = nil, nil, nil
            v.Refresh()
        end)
        v.buy = UI.Button(panel, 116, 26, Tr["Найти всё"], "gold", "search", C.gold)
        v.buy:SetPoint("TOPRIGHT", -8, -8)
        v.buy:SetScript("OnClick", function() Find(v.missing) end)
        UI.Tooltip(v.buy, Tr["Найти всё, чего не хватает"], Tr["Ищет на аукционе через Auctionator сразу всё, чего не хватает в сумках. Необязательное не ищет."])
        v.buy:Hide()
        v.summary = Text(panel, 13, C.gold)
        v.summary:SetPoint("BOTTOMRIGHT", -12, 7)
        v.summary:SetJustifyH("RIGHT")

        -- One of the two is shown: headers, a list and a note under it.
        local function Part(cols, make, fill)
            local f = CreateFrame("Frame", nil, panel)
            f:SetAllPoints()
            for _, col in ipairs(cols) do
                local t = Text(f, 11, C.gold)
                t:SetPoint("TOPLEFT", col.x, -46)
                t:SetText(col.text)
                if col.tip then
                    local tip = CreateFrame("Frame", nil, f)
                    tip:SetPoint("TOPLEFT", col.x - 4, -42)
                    tip:SetSize(col.w, 18)
                    tip:EnableMouse(true)
                    UI.Tooltip(tip, col.text, col.tip)
                    t:SetParent(tip)
                    v.heads[col.key] = tip
                end
                if col.key == "who" then v.whoHeads[#v.whoHeads + 1] = t end
            end
            local list = UI.ScrollList(f, math.floor((h - 38 - 62 - 50) / ROW_H), ROW_H, make, fill)
            list:SetPoint("TOPLEFT", 4, -62)
            list:SetPoint("RIGHT", -4, 0)
            local note = Text(f, 11, C.dim)
            note:SetPoint("BOTTOMLEFT", 12, 26)
            note:SetPoint("RIGHT", -12, 0)
            note:SetJustifyH("LEFT")
            note:SetWordWrap(false)
            return f, list, note
        end
        v.enchantPart, v.enchants, v.enchantNote = Part(ENCHANT_COLS, MakeEnchantRow, FillEnchantRow)
        v.itemPart, v.list, v.itemNote = Part(COLS, MakeRow, FillRow)
        v.status = Text(panel, 12, C.red)
        v.status:SetPoint("BOTTOMLEFT", 12, 8)
        v.status:SetText("")
    end,
    Refresh = function()
        Status("")
        v.Refresh()
    end,
}

-- Names of items come later than asked for, bags change: one refresh for many events.
local pending = false
local function Changed()
    local function Seen() return v.list and (v.list:IsVisible() or v.enchants:IsVisible()) end
    if pending or not Seen() then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        if Seen() then v.Refresh() end
    end)
end
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP",
    "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED" }) do
    pcall(ns.On, event, Changed)
end

local function Loaded(id, ok)
    if not ok or (waiting[id] or 0) <= 0 then return end
    waiting[id] = waiting[id] - 1
    Changed()
end
for _, event in ipairs({ "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do pcall(ns.On, event, Loaded) end

ns.Listen("SYNC_CHANGED", function(coll) if coll == P.COLL then Changed() end end)
ns.Listen("ROSTER", Changed)

ns.SuppliesView = v -- for tests
