-- GuildCrown: "Гильдия" > "Профессии": who has which profession, which recipes, and
-- the game's window of that player's profession.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local P = ns.Professions

local V = { skill = 0, online = false, sort = "name", desc = false, opened = {} }
ns.GuildProfessions = V

local TOP = 104
local LEFT_W = 480
local ROW_H, RECIPE_H = 24, 26
local REAGENTS = 8

local function Needle(box)
    return (ns.Lower(box:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The recipes of the row that fit the search; nil: the recipes are not known.
local function Hits(row, needle)
    if not row.ids or needle == "" then return row.ids end
    local hits = {}
    for _, id in ipairs(row.ids) do
        if P.Matches(id, needle) then hits[#hits + 1] = id end
    end
    return hits
end

local function Key(row) return row.name .. "|" .. row.skill.id end

local function Status(text, bad)
    V.status:SetText(text or "")
    V.status:SetTextColor(UI.Unpack(bad and C.red or C.dim))
end

local function UpdateDetail()
    local row = V.current
    V.detail:SetShown(row ~= nil)
    V.pick:SetShown(row == nil)
    if not row then return end
    V.icon:SetTexture(row.skill.icon)
    V.title:SetText(row.name)
    V.title:SetTextColor(UI.Unpack(UI.MemberColor(row.m)))
    V.sub:SetText(("%s %d%s"):format(row.skill.name, row.r, row.max and "/" .. row.max or "")
        .. (row.ids and "   " .. (Tr["рецептов: %d"]):format(#row.ids) or ""))
    V.open:SetActive((P.CanOpen(row)))
    V.whisper:SetActive(row.m.online and not ns.IsMe(row.name))
    local needle, groups, order = Needle(V.find), {}, {}
    for _, id in ipairs(row.shown or {}) do
        if needle == "" or P.Matches(id, needle) then
            local key, name, at = P.Group(id)
            local g = groups[key]
            if not g then
                g = { key = row.skill.id .. "|" .. key, header = name, order = at }
                groups[key] = g
                order[#order + 1] = g
            end
            g[#g + 1] = { id = id, name = P.RecipeName(id) }
        end
    end
    table.sort(order, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if a.header ~= b.header then return a.header < b.header end
        return a.key < b.key
    end)
    local list = {}
    for _, g in ipairs(order) do
        list[#list + 1] = g
        -- Closed until clicked; what a search has found is shown at once.
        g.open = needle ~= "" or row.found ~= nil or V.opened[g.key] == true
        if g.open then
            table.sort(g, function(a, b)
                if a.name ~= b.name then return a.name < b.name end
                return a.id < b.id
            end)
            for _, item in ipairs(g) do list[#list + 1] = item end
        end
    end
    V.auction = P.CanSearch()
    V.recipes:SetItems(list)
    V.none:SetShown(#list == 0)
    V.none:SetText(row.shown and #row.shown > 0 and Tr["Таких рецептов у игрока нет."] or not row.skill.craft and Tr["У этой профессии нет рецептов."]
        or ns.IsMe(row.name) and Tr["Аддон ещё не прочитал ваши рецепты. Откройте окно этой профессии один раз любым способом, и вся гильдия их увидит."]
        or Tr["Рецепты пока не известны: игроку нужен свежий GuildCrown. Если они не появились сами, пусть один раз откроет окно этой профессии любым способом."]
            .. (P.CanOpen(row) and Tr[" Можно попробовать «Окно профессии»."] or ""))
end

local SORT = {
    name = function(row) return row.name end,
    skill = function(row) return row.skill.order end,
    r = function(row) return row.r end,
    recipes = function(row) return row.found or row.ids and #row.ids or -1 end,
}

function V.Update()
    if not V.list then return end
    local needle = Needle(V.search)
    local items = {}
    for _, row in ipairs(P.List()) do
        if (V.skill == 0 or row.skill.id == V.skill) and (row.m.online or not V.online) then
            local byName = needle == "" or ns.Lower(row.name):find(needle, 1, true) ~= nil
            local hits = Hits(row, needle)
            if byName or (hits and #hits > 0) then
                row.found = needle ~= "" and hits and #hits > 0 and #hits or nil
                row.shown = row.found and hits or row.ids
                items[#items + 1] = row
            end
        end
    end
    local value = SORT[V.sort]
    table.sort(items, function(a, b)
        local va, vb = value(a), value(b)
        if va ~= vb then
            if V.desc then return va > vb end
            return va < vb
        end
        if a.name ~= b.name then return a.name < b.name end
        return a.skill.order < b.skill.order
    end)
    for key, h in pairs(V.headers) do
        h.text:SetTextColor(UI.Unpack(key == V.sort and C.text or C.gold))
        h.arrow:SetShown(key == V.sort)
        if V.desc then h.arrow:SetTexCoord(0, 1, 0, 1) else h.arrow:SetTexCoord(0, 1, 1, 0) end
    end
    V.current = nil
    for _, row in ipairs(items) do
        if Key(row) == V.selected then V.current = row end
    end
    V.list:SetItems(items)
    V.count:SetText((Tr["Показано: %d"]):format(#items))
    V.empty:SetShown(#items == 0)
    UpdateDetail()
end

local function MakeRow(row)
    row.selected = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.14, 1)
    row.selected:SetAllPoints()
    local function Cell(x, w, color)
        local t = Text(row, 12, color)
        t:SetPoint("LEFT", x, 0)
        t:SetWidth(w)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        return t
    end
    row.name = Cell(6, 156, C.text)
    row.icon = UI.GameIcon(row, nil, 18)
    row.icon:SetPoint("LEFT", 168, 0)
    row.skill = Cell(192, 130, C.text)
    row.rank = Cell(326, 60, C.dim)
    row.recipes = Cell(390, 70, C.dim)
    row:SetScript("OnClick", function(self)
        if not self.item then return end
        if V.selected ~= Key(self.item) then V.find:SetText("") end
        V.selected = Key(self.item)
        V.recipes.offset = 0
        Status()
        V.Update()
    end)
end

local function FillRow(row, item)
    local alpha = item.m.online and 1 or 0.6
    row.name:SetText(item.name)
    row.name:SetTextColor(UI.Unpack(UI.MemberColor(item.m)))
    row.icon:SetTexture(item.skill.icon)
    row.skill:SetText(item.skill.name)
    row.skill:SetTextColor(UI.Unpack(C.text, alpha))
    row.rank:SetText(item.max and ("%d/%d"):format(item.r, item.max) or item.r)
    row.recipes:SetText(not item.skill.craft and "" or item.found and ("|cff59eb4d%d|r / %d"):format(item.found, #item.ids)
        or item.ids and #item.ids or "?")
    row.selected:SetShown(Key(item) == V.selected)
end

---------------------------------------------------------------------------
-- Shift: links from here go to the chat or the auction house (its own search and
-- Auctionator's both take what is linked), links from elsewhere into our search.
---------------------------------------------------------------------------

local linking = false -- the link being put in is ours

local function GiveLink(link)
    if not link then return Status(Tr["Предмет ещё загружается, попробуйте ещё раз."], true) end
    V.search:ClearFocus()
    V.find:ClearFocus()
    local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
    linking = true
    local ok, taken = pcall(insert, link)
    linking = false
    if (ok and taken) or P.AuctionOpen() then return Status() end
    Status(Tr["Некуда вставить: откройте строку чата или аукцион."], true)
end

-- What to search for by a link of an item, a recipe scroll or a recipe.
local function LinkedName(link)
    local name = type(link) == "string" and link:match("|h%[(.-)%]|h")
    if not name then return nil end
    name = name:gsub("|A.-|a", ""):gsub("|T.-|t", ""):gsub("^%s+", ""):gsub("%s+$", "")
    local item = tonumber(link:match("|Hitem:(%d+)"))
    local recipe = link:find("|Henchant:") ~= nil
    if item then
        local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        local ok, _, _, _, _, _, class = pcall(get, item)
        recipe = ok and class == 9 -- "Pattern: ..."
    end
    return recipe and name:match(":%s*(.+)$") or name
end

local function TakeLink(link)
    if linking or not V.frame or not V.frame:IsVisible() then return end
    local box = V.find:HasFocus() and V.find:IsVisible() and V.find or V.search
    if not box:HasFocus() then
        -- Nobody is typing: ours, unless the auction house is there to take it.
        if P.AuctionOpen() or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then return end
    end
    local name = LinkedName(link)
    if not name then return end
    box:SetText(name)
    box:SetCursorPosition(0)
    -- The bag offers to split the stack when nobody took the link.
    C_Timer.After(0, function() if StackSplitFrame then StackSplitFrame:Hide() end end)
end
V.TakeLink = TakeLink

if hooksecurefunc then
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", TakeLink)
    elseif ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", TakeLink)
    end
end

local function IsLinkClick()
    if IsModifiedClick then return IsModifiedClick("CHATLINK") end
    return IsShiftKeyDown()
end

---------------------------------------------------------------------------
-- The recipes
---------------------------------------------------------------------------

local LINK_HINT = Tr["Shift+клик — вставить в чат или в поиск аукциона"]

local function SearchAuction(id, times)
    Status(Tr["Ищем реагенты..."])
    P.SearchReagents(id, times, function(ok, err) Status(ok and "" or err, not ok) end)
end

local function RecipeTooltip(self)
    if not self.item or self.item.header then return end
    local d = P.Recipe(self.item.id)
    GameTooltip:SetOwner(self, UI.TipAnchor(self))
    if d.item and GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(d.item)
    elseif GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(self.item.id)
    else
        GameTooltip:SetText(self.item.name)
    end
    if #d.reagents > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(Tr["Нужно:"], 1, 0.82, 0.2)
        for _, r in ipairs(d.reagents) do GameTooltip:AddLine(("%s x%d"):format(P.Item(r[1]) or Tr["загружается..."], r[2]), 1, 1, 1) end
    end
    GameTooltip:AddLine(LINK_HINT, 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function Money(copper)
    copper = math.floor(copper + 0.5)
    return GetMoneyString and GetMoneyString(copper, true) or ("%.2f"):format(copper / 10000)
end

local function CostTooltip(self)
    local item = self:GetParent().item
    if not item or item.header then return end
    local cost = P.Cost(item.id)
    GameTooltip:SetOwner(self, UI.TipAnchor(self))
    GameTooltip:SetText(Tr["Стоимость реагентов"], 1, 0.82, 0.2)
    for _, l in ipairs(cost.lines) do
        local name = ("%s x%d"):format(P.Item(l[1]) or Tr["загружается..."], l[2])
        if l[4] then name = name .. " |cff999999" .. Tr["(у торговца)"] .. "|r" end
        if l[3] then
            GameTooltip:AddDoubleLine(name, Money(l[3]), 1, 1, 1, 1, 1, 1)
        else
            GameTooltip:AddDoubleLine(name, Tr["нет цены"], 1, 1, 1, 0.6, 0.6, 0.6)
        end
    end
    if cost.missing < #cost.lines then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine(cost.missing > 0 and Tr["Итого без реагентов, у которых нет цены"] or Tr["Итого"],
            Money(cost.total), 1, 0.82, 0.2, 1, 1, 1)
    end
    if cost.old then
        GameTooltip:AddLine(Tr["Есть цены Auctionator старше 3 недель."], 1, 0.5, 0.25)
    elseif cost.age then
        GameTooltip:AddLine(cost.age < 1 and Tr["Цены Auctionator: сегодня"]
            or (Tr["Цены Auctionator: самой старой %d дн."]):format(cost.age), 0.6, 0.6, 0.6)
    end
    if cost.missing > 0 then
        GameTooltip:AddLine(Tr["Цены появятся после сканирования аукциона в Auctionator."], 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

local function MakeRecipe(row)
    row.icon = UI.GameIcon(row, nil, 20)
    row.icon:SetPoint("LEFT", 4, 0)
    row.name = Text(row, 13, C.text)
    row.name:SetPoint("LEFT", 30, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.reagents = {}
    for i = 1, REAGENTS do
        local t = CreateFrame("Button", nil, row)
        t:SetSize(18, 18)
        t.icon = UI.GameIcon(t, nil, 18)
        t.icon:SetAllPoints()
        t.count = Text(t, 10, C.text, nil, "OUTLINE", "OVERLAY")
        t.count:SetPoint("BOTTOMRIGHT", 2, -2)
        t:SetScript("OnEnter", function(self)
            if not self.reagent then return end
            GameTooltip:SetOwner(self, UI.TipAnchor(self))
            if GameTooltip.SetItemByID then
                GameTooltip:SetItemByID(self.reagent[1])
            else
                GameTooltip:SetText(P.Item(self.reagent[1]) or Tr["загружается..."])
            end
            GameTooltip:AddLine((Tr["Нужно: %d"]):format(self.reagent[2]), 1, 0.82, 0.2)
            GameTooltip:AddLine(LINK_HINT, 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        t:SetScript("OnLeave", function() GameTooltip:Hide() end)
        t:SetScript("OnClick", function(self)
            if self.reagent and IsLinkClick() then GiveLink((select(2, P.Item(self.reagent[1])))) end
        end)
        row.reagents[i] = t
    end
    row.arrow = UI.Glyph(row, "arrow_down", 12, C.gold)
    row.arrow:SetPoint("LEFT", 6, 0)
    row.find = UI.Button(row, 22, 20, nil, "dark", "search", C.gold)
    row.find:SetPoint("RIGHT", -2, 0)
    row.find:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.find:SetScript("OnClick", function(_, button)
        local item = row.item
        if not item or item.header then return end
        if button ~= "RightButton" then return SearchAuction(item.id, 1) end
        local items = {}
        for i, times in ipairs({ 1, 5, 10, 20 }) do
            items[i] = { text = (Tr["Реагенты на %d шт."]):format(times), func = function() SearchAuction(item.id, times) end }
        end
        UI.ContextMenu(item.name, items)
    end)
    UI.Tooltip(row.find, Tr["Найти реагенты на аукционе"],
        Tr["Поиск через Auctionator. Правый клик — сразу на несколько штук."])
    row.cost = CreateFrame("Button", nil, row)
    row.cost:SetSize(18, 18)
    row.cost.icon = row.cost:CreateTexture(nil, "ARTWORK")
    row.cost.icon:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
    row.cost.icon:SetSize(14, 14)
    row.cost.icon:SetPoint("CENTER")
    row.cost:SetScript("OnEnter", CostTooltip)
    row.cost:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self)
        local item = self.item
        if not item then return end
        if item.header then
            V.opened[item.key] = not item.open or nil
            UpdateDetail()
        elseif IsLinkClick() then
            GiveLink(P.RecipeLink(item.id))
        end
    end)
    row:HookScript("OnEnter", RecipeTooltip)
    row:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function FillRecipe(row, item)
    local header = item.header ~= nil
    row.icon:SetShown(not header)
    row.arrow:SetShown(header)
    row.find:SetShown(not header and V.auction)
    row.name:SetTextColor(UI.Unpack(header and C.gold or C.text))
    if header then
        row.name:SetText(("%s (%d)"):format(item.header, #item))
        row.name:SetWidth(V.recipeW - 48)
        if item.open then row.arrow:SetTexCoord(0, 1, 0, 1) else row.arrow:SetTexCoord(0, 1, 1, 0) end
        for _, t in ipairs(row.reagents) do t:Hide() end
        row.cost:Hide()
        return
    end
    local edge = V.auction and 30 or 4 -- the button of the auction search
    local d = P.Recipe(item.id)
    local priced = #d.reagents > 0 and P.HasPrices()
    row.cost:SetShown(priced)
    if priced then
        row.cost:ClearAllPoints()
        row.cost:SetPoint("RIGHT", -edge, 0)
        edge = edge + 24
    end
    row.icon:SetTexture(d.icon)
    row.name:SetText(item.name)
    local n = math.min(#d.reagents, REAGENTS)
    row.name:SetWidth(V.recipeW - 44 - edge - n * 24)
    for i, t in ipairs(row.reagents) do
        local r = i <= n and d.reagents[n + 1 - i] or nil
        t.reagent = r
        t:SetShown(r ~= nil)
        if r then
            t:ClearAllPoints()
            t:SetPoint("RIGHT", -edge - (i - 1) * 24, 0)
            t.icon:SetTexture(P.ItemIcon(r[1]))
            t.count:SetText(r[2] > 1 and r[2] or "")
        end
    end
end

function V.Build(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, 0)
    f:SetSize(w, h)
    V.frame = f
    local function Refilter()
        V.list.offset, V.recipes.offset = 0, 0
        V.Update()
    end

    V.search = UI.EditBox(f, 280, 26, Tr["Поиск: игрок или рецепт"])
    V.search:SetPoint("TOPLEFT", 0, -38)
    UI.Tooltip(V.search, Tr["Поиск: игрок или рецепт"], Tr["Shift+клик по предмету или рецепту (в сумке, в чате) вставит сюда его название."])
    V.search:HookScript("OnTextChanged", function() if V.list then Refilter() end end)
    V.skills = UI.Dropdown(f, 190, 26, function(v)
        V.skill = v
        Refilter()
    end)
    V.skills:SetPoint("LEFT", V.search, "RIGHT", 10, 0)
    local items = { { value = 0, text = Tr["Все профессии"] } }
    for _, s in ipairs(P.SKILLS) do items[#items + 1] = { value = s.id, text = s.name } end
    V.skills:SetItems(items)
    V.skills:SetValue(0)
    V.toggle = UI.Toggle(f, V.online, function(on)
        V.online = on
        Refilter()
    end)
    V.toggle:SetPoint("LEFT", V.skills, "RIGHT", 16, 0)
    local label = Text(f, 13, C.text)
    label:SetPoint("LEFT", V.toggle, "RIGHT", 8, 0)
    label:SetText(Tr["Только онлайн"])
    V.count = Text(f, 12, C.dim)
    V.count:SetPoint("TOPRIGHT", -4, -12)
    local hint = Text(f, 11, C.faint)
    hint:SetPoint("TOPLEFT", 4, -78)
    hint:SetPoint("RIGHT", -4, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    hint:SetText(Tr["Рецепты видны у игроков с GuildCrown. «?» — рецепты не известны."])

    local panelH = h - TOP
    local left = UI.Panel(f, LEFT_W, panelH)
    left:SetPoint("TOPLEFT", 0, -TOP)
    V.headers = {}
    for _, c in ipairs({ { "name", Tr["Игрок"], 10, 150 }, { "skill", Tr["Профессия"], 172, 140 },
        { "r", Tr["Навык"], 330, 60 }, { "recipes", Tr["Рецепты"], 394, 76 } }) do
        local h = CreateFrame("Button", nil, left)
        h:SetSize(c[4], 22)
        h:SetPoint("TOPLEFT", c[3], -7)
        h.text = Text(h, 12, C.gold)
        h.text:SetPoint("LEFT", 4, 0)
        h.text:SetText(c[2])
        h.arrow = UI.Glyph(h, "arrow_down", 12, C.text)
        h.arrow:SetPoint("LEFT", h.text, "RIGHT", 2, 0)
        h:SetScript("OnClick", function()
            if V.sort == c[1] then
                V.desc = not V.desc
            else
                V.sort, V.desc = c[1], c[1] == "r" or c[1] == "recipes"
            end
            V.Update()
        end)
        V.headers[c[1]] = h
    end
    UI.Separator(left, -32, 8, 8)
    V.list = UI.ScrollList(left, math.floor((panelH - 44) / ROW_H), ROW_H, MakeRow, FillRow)
    V.list:SetPoint("TOPLEFT", 8, -36)
    V.list:SetPoint("TOPRIGHT", -8, -36)
    V.empty = UI.EmptyText(left, Tr["Никого не найдено."], -50)

    local rightW = w - LEFT_W - 8
    V.recipeW = rightW - 16
    local right = UI.Panel(f, rightW, panelH)
    right:SetPoint("TOPLEFT", LEFT_W + 8, -TOP)
    V.pick = UI.EmptyText(right, Tr["Выберите игрока слева, чтобы посмотреть, что он умеет делать."], -16)
    local d = CreateFrame("Frame", nil, right)
    d:SetAllPoints()
    V.detail = d
    V.icon = UI.GameIcon(d, nil, 34)
    V.icon:SetPoint("TOPLEFT", 12, -12)
    V.title = Text(d, 16, C.text)
    V.title:SetPoint("TOPLEFT", 54, -12)
    V.sub = Text(d, 12, C.dim)
    V.sub:SetPoint("TOPLEFT", 54, -32)
    V.open = UI.Button(d, 170, 26, Tr["Окно профессии"], "gold", "search", C.gold)
    V.open:SetPoint("TOPLEFT", 12, -56)
    V.open:SetScript("OnClick", function()
        local row = V.current
        if not row then return end
        local asked = Key(row)
        local ok, err = P.OpenWindow(row, function()
            if V.selected == asked then Status(Tr["Игра не открыла окно: возможно, игрок не в сети."], true) end
        end)
        Status(not ok and err or nil, true)
    end)
    V.open:SetMotionScriptsWhileDisabled(true) -- the tooltip says why it is off
    UI.Tooltip(V.open, Tr["Окно профессии"], function()
        local can, why
        if V.current then can, why = P.CanOpen(V.current) end
        return not can and why or Tr["Открыть окно профессии этого игрока, как по ссылке в чате."]
    end)
    V.whisper = UI.Button(d, 150, 26, Tr["Написать в ЛС"], "dark", "mail", C.gold)
    V.whisper:SetPoint("LEFT", V.open, "RIGHT", 6, 0)
    V.whisper:SetScript("OnClick", function() if V.current then ns.GuildActions.Whisper(V.current.m) end end)
    V.status = Text(d, 11, C.dim)
    V.find = UI.EditBox(d, 200, 26, Tr["Поиск рецепта у игрока"])
    V.find:SetPoint("TOPLEFT", 12, -88)
    V.find:HookScript("OnTextChanged", function()
        if not V.recipes then return end
        V.recipes.offset = 0
        UpdateDetail()
    end)
    V.status:SetPoint("LEFT", V.find, "RIGHT", 10, 0)
    V.status:SetPoint("RIGHT", -12, 0)
    V.status:SetJustifyH("LEFT")
    V.status:SetWordWrap(false)
    UI.Separator(d, -120, 8, 8)
    V.recipes = UI.ScrollList(d, math.floor((panelH - 132) / RECIPE_H), RECIPE_H, MakeRecipe, FillRecipe)
    V.recipes:SetPoint("TOPLEFT", 8, -124)
    V.recipes:SetPoint("TOPRIGHT", -8, -124)
    V.none = UI.EmptyText(d, "", -134)
    f:Hide()
end

local function Changed()
    if ns.IsPageShown("guild") and V.frame and V.frame:IsShown() then V.Update() end
end
ns.Listen("ROSTER", Changed)
ns.Listen("RECIPE_GROUPS", Changed)
-- The buttons of the auction search come and go with the auction house.
local function Auction() C_Timer.After(0.2, Changed) end
ns.On("AUCTION_HOUSE_SHOW", Auction)
ns.On("AUCTION_HOUSE_CLOSED", Auction)
ns.Listen("SYNC_CHANGED", function(coll) if coll == P.COLL then Changed() end end)
