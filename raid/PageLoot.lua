-- GuildCrown: the "Лут" tab of the Рейды page — who got what, GP prices,
-- loot settings.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local L = ns.Loot
local P = ns.LootPrice

ns.RaidTabs = ns.RaidTabs or {}

local v = {}

local function Colored(text, color)
    return ("|c%s%s|r"):format(UI.Hex(color), text)
end

local function Status(text, good)
    v.status:SetText(text or "")
    v.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

-- Shift-click on an item puts its link into the focused link box. Clients
-- route it through ChatEdit_InsertLink or ChatFrameUtil.InsertLink: both
-- are hooked. Dragging an item onto the box works too.
local linkBoxes = {}

local function InsertLink(link)
    if type(link) ~= "string" or not link:find("item:") then return end
    for _, box in ipairs(linkBoxes) do
        if box:IsVisible() and box:HasFocus() then
            box:SetText(link)
            box:SetCursorPosition(0)
            return
        end
    end
end

if hooksecurefunc then
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", InsertLink) end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", InsertLink) end
end

-- A link box: takes shift-clicked and dragged items.
local function LinkBox(box)
    linkBoxes[#linkBoxes + 1] = box
    local function Drop(self)
        if not GetCursorInfo then return end
        local kind, _, link = GetCursorInfo()
        if kind == "item" and type(link) == "string" then
            self:SetText(link)
            self:SetCursorPosition(0)
            ClearCursor()
        end
    end
    box:SetScript("OnReceiveDrag", Drop)
    box:HookScript("OnMouseDown", Drop)
    return box
end
L.LinkBox = LinkBox

local function ItemName(id, link)
    local info = P.Info(link or id)
    return info and info.link or (Tr["предмет #"] .. id)
end

---------------------------------------------------------------------------
-- History
---------------------------------------------------------------------------

local function FillLoot(row, item)
    row.item = item
    local d = item.d
    row.when:SetText(date("%d.%m %H:%M", d.t))
    row.link:SetText(d.lk)
    local m = ns.Roster.Get(d.w)
    row.who:SetText(d.w)
    row.who:SetTextColor(UI.Unpack(m and UI.ClassColor(m.classFile) or C.text))
    row.answer:SetText(d.rv and tostring(d.rv) or L.ANSWER_TEXT[d.r] or "")
    local gpText = (d.gp or 0) > 0 and (d.gp .. " GP") or Tr["бесплатно"]
    if d.st == "pending" then gpText = Colored(Tr["не выдан"], C.red) end
    local charged = ns.EPGP.Charged(item.id)
    if d.st == "given" and (d.gp or 0) > 0 and not charged then gpText = Colored(d.gp .. " GP?", C.yellow) end
    row.gp:SetText(gpText)
end

function v.Refresh()
    if not v.list then return end
    local all = L.History()
    local filter = v.filter and ns.Lower(v.filter) or ""
    local items = {}
    for _, item in ipairs(all) do
        local d = item.d
        if filter == "" or ns.Lower(d.w):find(filter, 1, true) or ns.Lower(d.lk):find(filter, 1, true)
            or (d.en and ns.Lower(d.en):find(filter, 1, true)) then
            items[#items + 1] = item
        end
    end
    v.items = items
    v.list:SetItems(items)
    v.empty:SetShown(#items == 0)
    local prices = P.OwnPrices()
    v.prices:SetItems(prices)
    v.noPrices:SetShown(#prices == 0)
    local can = ns.EPGP.ICan()
    for _, w in ipairs(v.editOnly) do w:SetShown(can) end
    v.looter:SetShown(L.CanLoot(ns.PlayerName()))
    v.rollBtn:SetShown(L.CanLoot(ns.PlayerName()))
    local c = P.Config()
    v.formula:SetText((Tr["Формула: %d x 2^((ур. предмета - 66) / 13) x слот x качество. BiS %d%%, MS %d%%, ап %d%%, OS %d%%."])
        :format(c.scale, c.bis, c.ms, c.up, c.os))
end

---------------------------------------------------------------------------
-- Settings and import
---------------------------------------------------------------------------

local SETTINGS = {
    { key = "scale", text = Tr["GP эпической груди 66 ур."], tip = Tr["Основа формулы: остальные предметы считаются от неё по уровню, слоту и качеству."] },
    { key = "bis", text = Tr["BiS, % цены"] },
    { key = "ms", text = Tr["MS, % цены"] },
    { key = "up", text = Tr["Небольшое улучшение, %"] },
    { key = "os", text = Tr["OS, % цены"] },
    { key = "timer", text = Tr["Время на ответ, сек"] },
}

local function BuildSettings(parent)
    local f = UI.Panel(parent, 440, 340)
    f:SetPoint("TOP", 0, -50)
    f:SetFrameLevel(parent:GetFrameLevel() + 40)
    f:EnableMouse(true)
    UI.PanelHeader(f, "gear", Tr["Настройки лута"])
    local c = {}
    f.boxes = {}
    for i, s in ipairs(SETTINGS) do
        local y = -48 - (i - 1) * 32
        local t = Text(f, 13, C.dim)
        t:SetPoint("TOPLEFT", 16, y - 5)
        t:SetText(s.text)
        if s.tip then
            local hit = CreateFrame("Frame", nil, f)
            hit:SetAllPoints(t)
            UI.Tooltip(hit, s.text, s.tip)
        end
        local box = UI.EditBox(f, 90, 26, "")
        box:SetPoint("TOPRIGHT", -16, y)
        box:SetMaxLetters(6)
        f.boxes[s.key] = box
    end
    local y = -48 - #SETTINGS * 32
    f.announce = UI.Check(f, 20, function(on) c.announce = on end)
    f.announce:SetPoint("TOPLEFT", 16, y)
    local at = Text(f, 13, C.text)
    at:SetPoint("LEFT", f.announce, "RIGHT", 8, 0)
    at:SetText(Tr["Писать о розыгрыше в чат рейда (для тех, у кого нет аддона)"])
    f.status = Text(f, 12, C.red)
    f.status:SetPoint("BOTTOMLEFT", 16, 50)
    f.status:SetPoint("RIGHT", -16, 0)
    local save = UI.Button(f, 150, 28, Tr["Сохранить"], "green", "check")
    save:SetPoint("BOTTOMLEFT", 16, 14)
    save:SetScript("OnClick", function()
        for _, s in ipairs(SETTINGS) do c[s.key] = tonumber(f.boxes[s.key]:GetText()) end
        local ok, err = P.SaveConfig(c)
        if not ok then f.status:SetText(err or Tr["Не получилось."]) return end
        f:Hide()
        Status(Tr["Настройки лута сохранены и разосланы гильдии."], true)
        v.Refresh()
    end)
    local close = UI.Button(f, 120, 28, Tr["Закрыть"], "dark", "close")
    close:SetPoint("BOTTOMRIGHT", -16, 14)
    close:SetScript("OnClick", function() f:Hide() end)
    function f:Open()
        c = P.Config()
        f.status:SetText("")
        for _, s in ipairs(SETTINGS) do f.boxes[s.key]:SetText(tostring(c[s.key])) end
        f.announce:SetChecked(c.announce)
        save:SetShown(ns.EPGP.ICan())
        f:Show()
    end
    f:Hide()
    return f
end

local function BuildImport(parent)
    local f = UI.Panel(parent, 480, 330)
    f:SetPoint("TOP", 0, -50)
    f:SetFrameLevel(parent:GetFrameLevel() + 40)
    f:EnableMouse(true)
    UI.PanelHeader(f, "plus", Tr["Импорт цен"])
    local hint = Text(f, 12, C.dim)
    hint:SetPoint("TOPLEFT", 16, -46)
    hint:SetPoint("RIGHT", -16, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    hint:SetText(Tr["Вставьте строки вида «19019=500 комментарий»: номер предмета, знак =, GP. Строки с # пропускаются."])
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -84)
    scroll:SetPoint("BOTTOMRIGHT", -36, 56)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFont(UI.BODY_FONT, 12, "")
    box:SetWidth(420)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(box)
    UI.Solid(f, "BACKGROUND", 0, 0, 0, 0.35, 2):SetAllPoints(scroll)
    f.status = Text(f, 12, C.red)
    f.status:SetPoint("BOTTOMLEFT", 160, 22)
    f.status:SetPoint("RIGHT", -140, 0)
    local go = UI.Button(f, 130, 28, Tr["Загрузить"], "green", "check")
    go:SetPoint("BOTTOMLEFT", 16, 14)
    go:SetScript("OnClick", function()
        local n, bad, err = P.Import(box:GetText())
        if err then f.status:SetText(err) return end
        if #bad > 0 then
            f.status:SetText((Tr["Загружено %d, не понял строки: %s"]):format(n, table.concat(bad, ", ")))
        else
            f:Hide()
            Status((Tr["Загружено цен: %d."]):format(n), true)
        end
        v.Refresh()
    end)
    local close = UI.Button(f, 120, 28, Tr["Закрыть"], "dark", "close")
    close:SetPoint("BOTTOMRIGHT", -16, 14)
    close:SetScript("OnClick", function() f:Hide() end)
    function f:Open()
        box:SetText("")
        f.status:SetText("")
        f:Show()
        box:SetFocus()
    end
    f.box = box
    f:Hide()
    return f
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

ns.RaidTabs.loot = {
    Build = function(page)
        local w, h = page:GetWidth(), page:GetHeight()
        local lw = 440
        local left = UI.Panel(page, lw, h - 38)
        left:SetPoint("TOPLEFT", 0, -38)
        UI.PanelHeader(left, "crown", Tr["Кому что досталось"])
        v.search = UI.EditBox(left, 150, 22, Tr["поиск"])
        v.search:SetPoint("TOPRIGHT", -10, -8)
        v.search:SetScript("OnTextChanged", function(self)
            v.filter = self:GetText()
            v.Refresh()
        end)
        local cols = { { Tr["Дата"], 6 }, { Tr["Предмет"], 78 }, { Tr["Кому"], 250 }, { Tr["Ответ"], 342, "ANSWER" }, { "GP", 382, "COST" } }
        for _, c in ipairs(cols) do
            local t = Text(left, 11, C.gold)
            t:SetPoint("TOPLEFT", 4 + c[2], -44)
            t:SetText(c[1])
            if c[3] then UI.HelpText(t, c[3]) end
        end
        local rows = math.max(5, math.floor((h - 38 - 100) / 22))
        v.list = UI.ScrollList(left, rows, 22, function(row)
            local function Cell(x, width, size, color)
                local t = Text(row, size or 12, color or C.text)
                t:SetPoint("LEFT", x, 0)
                t:SetWidth(width)
                t:SetJustifyH("LEFT")
                t:SetWordWrap(false)
                return t
            end
            row.when = Cell(4, 70, 11, C.dim)
            row.link = Cell(76, 168)
            row.who = Cell(248, 92)
            row.answer = Cell(340, 40, 11, C.dim)
            row.gp = Cell(380, 50)
            row:HookScript("OnEnter", function(self)
                local d = self.item and self.item.d
                if not d then return end
                GameTooltip:SetOwner(self, UI.TipAnchor(self))
                pcall(GameTooltip.SetHyperlink, GameTooltip, d.lk)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine((Tr["Получил: %s (%s)"]):format(d.w, (L.ANSWER_TEXT[d.r] or "-") .. (d.rv and (" " .. d.rv) or "")), 1, 1, 1)
                if d.en then GameTooltip:AddLine(Tr["Босс: "] .. d.en, 1, 1, 1) end
                if d.why then GameTooltip:AddLine(Tr["Причина: "] .. d.why, 1, 0.8, 0.2, true) end
                GameTooltip:AddLine((Tr["Раздал: %s, %s"]):format(d.by, date("%d.%m.%Y %H:%M", d.t)), 0.7, 0.7, 0.7)
                if d.st == "given" and (d.gp or 0) > 0 and not ns.EPGP.Charged(self.item.id) then
                    GameTooltip:AddLine(Tr["GP за этот предмет не начислен или отменён в журнале EPGP."], 1, 0.8, 0.2, true)
                end
                GameTooltip:Show()
            end)
            row:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end, FillLoot)
        v.list:SetPoint("TOPLEFT", 4, -62)
        v.list:SetPoint("RIGHT", -4, 0)
        v.empty = UI.EmptyText(left, Tr["Лут ещё не раздавали."], -90)
        v.export = UI.Button(left, 100, 22, Tr["Экспорт"], "dark")
        v.export:SetPoint("BOTTOMRIGHT", -10, 10)
        v.export:SetScript("OnClick", function()
            local lines = { Tr["Лут"], "" }
            for _, item in ipairs(v.items or {}) do
                local d = item.d
                lines[#lines + 1] = ("%s | %s | %s | %s | %s%s"):format(date("%d.%m.%Y %H:%M", d.t),
                    P.Info(d.lk) and P.Info(d.lk).name or ("#" .. d.it), d.w, (L.ANSWER_TEXT[d.r] or "-") .. (d.rv and (" " .. d.rv) or ""),
                    (d.gp or 0) > 0 and (d.gp .. " GP") or Tr["бесплатно"], d.why and (" | " .. d.why) or "")
            end
            UI.CopyWindow(Tr["Лут"], table.concat(lines, "\n"))
        end)

        -- Prices
        local right = UI.Panel(page, w - lw - 8, h - 38)
        right:SetPoint("TOPLEFT", lw + 8, -38)
        local rw = w - lw - 8
        UI.PanelHeader(right, "chart", Tr["Цены GP"])
        local gear = UI.Button(right, 30, 24, "", "dark", "gear")
        gear:SetPoint("TOPRIGHT", -10, -8)
        gear:SetScript("OnClick", function() v.settings:Open() end)
        UI.Tooltip(gear, Tr["Настройки лута"], Tr["Формула цены, доли за BiS / MS / OS, время на ответ, сообщение в чат."])
        v.formula = Text(right, 11, C.dim)
        v.formula:SetPoint("TOPLEFT", 12, -44)
        v.formula:SetPoint("RIGHT", -12, 0)
        v.formula:SetJustifyH("LEFT")
        v.formula:SetWordWrap(true)
        UI.HelpText(v.formula, "PRICE")

        v.editOnly = {}
        local own = Text(right, 12, C.gold)
        own:SetPoint("TOPLEFT", 12, -88)
        own:SetText(Tr["Свои цены гильдии"])
        v.itemBox = UI.EditBox(right, rw - 148, 24, Tr["предмет"])
        v.itemBox:SetPoint("TOPLEFT", 12, -108)
        LinkBox(v.itemBox)
        UI.Tooltip(v.itemBox, Tr["Предмет"], Tr["Щёлкните в поле и сделайте Shift+клик по предмету в сумке или в чате. "]
            .. Tr["Или перетащите предмет мышкой на поле. Можно вписать номер предмета."])
        v.gpBox = UI.EditBox(right, 56, 24, "GP")
        v.gpBox:SetPoint("LEFT", v.itemBox, "RIGHT", 6, 0)
        v.gpBox:SetMaxLetters(6)
        v.setBtn = UI.Button(right, 50, 24, "OK", "green")
        v.setBtn:SetPoint("LEFT", v.gpBox, "RIGHT", 6, 0)
        v.setBtn:SetScript("OnClick", function()
            local ok, err = P.SetPrice(v.itemBox:GetText(), v.gpBox:GetText())
            if ok then
                v.itemBox:SetText("")
                v.gpBox:SetText("")
                Status(Tr["Цена сохранена."], true)
            else
                Status(err or Tr["Не получилось."])
            end
            v.Refresh()
        end)
        UI.Tooltip(v.setBtn, Tr["Задать цену"], Tr["0 - предмет бесплатный (без GP)."])
        for _, x in ipairs({ v.itemBox, v.gpBox, v.setBtn }) do v.editOnly[#v.editOnly + 1] = x end

        local prow = math.max(4, math.floor((h - 38 - 250) / 22))
        v.prices = UI.ScrollList(right, prow, 22, function(row)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row.name = Text(row, 12, C.text)
            row.name:SetPoint("LEFT", 6, 0)
            row.name:SetPoint("RIGHT", -60, 0)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.gp = Text(row, 12, C.gold)
            row.gp:SetPoint("RIGHT", -6, 0)
            row:SetScript("OnClick", function(self, button)
                if button ~= "RightButton" or not self.p or not ns.EPGP.ICan() then return end
                local id = self.p.id
                UI.ContextMenu(ItemName(id), { { text = Tr["Убрать свою цену (будет по формуле)"], func = function()
                    P.SetPrice(id, nil)
                    v.Refresh()
                end } })
            end)
            row:HookScript("OnEnter", function(self)
                if not self.p then return end
                GameTooltip:SetOwner(self, UI.TipAnchor(self))
                pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.p.id)
                local f = P.FormulaPrice(P.Info(self.p.id))
                GameTooltip:AddLine((Tr["Своя цена: %d GP%s"]):format(self.p.gp, f and (Tr[", по формуле было бы "] .. f) or ""), 1, 0.8, 0.2)
                if self.p.n then GameTooltip:AddLine(self.p.n, 1, 1, 1, true) end
                GameTooltip:Show()
            end)
            row:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end, function(row, p)
            row.p = p
            row.name:SetText(ItemName(p.id) .. (p.n and Colored("  " .. p.n, C.dim) or ""))
            row.gp:SetText(p.gp > 0 and (p.gp .. " GP") or Tr["бесплатно"])
        end)
        v.prices:SetPoint("TOPLEFT", 4, -140)
        v.prices:SetPoint("RIGHT", -4, 0)
        v.noPrices = UI.EmptyText(right, Tr["Своих цен нет: все по формуле."], -160)

        local imp = UI.Button(right, 100, 24, Tr["Импорт"], "dark")
        imp:SetPoint("BOTTOMLEFT", 10, 36)
        imp:SetScript("OnClick", function() v.import:Open() end)
        v.editOnly[#v.editOnly + 1] = imp
        local exp = UI.Button(right, 100, 24, Tr["Экспорт"], "dark")
        exp:SetPoint("LEFT", imp, "RIGHT", 6, 0)
        exp:SetScript("OnClick", function() UI.CopyWindow(Tr["Цены GP"], P.ExportText()) end)
        local plain = UI.Button(right, 100, 24, Tr["Ролл"], "gold")
        plain:SetPoint("LEFT", exp, "RIGHT", 6, 0)
        plain:SetScript("OnClick", function() ns.Roll.OpenWindow() end)
        UI.Tooltip(plain, Tr["Ролл на предмет"], Tr["Простой /roll без EP/GP: побеждает большее число."]
            .. Tr["\n\nБыстро открыть: /gcrown roll"])
        v.looter = UI.Button(right, 160, 24, Tr["Окно розыгрыша"], "gold", "crown")
        v.looter:SetPoint("BOTTOMLEFT", 10, 66)
        v.looter:SetScript("OnClick", function() L.OpenLooter() end)
        UI.Tooltip(v.looter, Tr["Окно розыгрыша"], Tr["Открывается само, когда вы мастер-лутер и открыли добычу. "]
            .. Tr["Предмет из сумок можно разыграть так: вставьте ссылку в поле выше и нажмите «Разыграть»."])
        v.rollBtn = UI.Button(right, 110, 24, Tr["Разыграть"], "dark")
        v.rollBtn:SetPoint("LEFT", v.looter, "RIGHT", 6, 0)
        v.rollBtn:SetScript("OnClick", function()
            local link = v.itemBox:GetText()
            if not link:find("item:") then
                Status(Tr["Вставьте в поле ссылку на предмет: Shift+клик по нему в сумке."])
                return
            end
            local ok, err = L.Start(link, nil)
            if ok then
                v.itemBox:SetText("")
                L.OpenLooter()
            else
                Status(err)
            end
        end)
        UI.Tooltip(v.rollBtn, Tr["Разыграть предмет из сумок"], Tr["Ссылка из поля выше. Выдать такой предмет можно только "]
            .. Tr["обменом: потом нажмите «Передал сам»."])
        v.status = Text(right, 12, C.green)
        v.status:SetPoint("BOTTOMLEFT", 12, 12)
        v.status:SetPoint("RIGHT", -12, 0)
        v.status:SetJustifyH("LEFT")

        v.settings = BuildSettings(page)
        v.import = BuildImport(page)
    end,
    Refresh = function()
        Status("")
        v.Refresh()
    end,
}

ns.Listen("SYNC_CHANGED", function(coll)
    if (coll == L.COLL or coll == P.ITEMS) and v.list and v.list:IsVisible() then v.Refresh() end
end)

ns.RaidLootView = v -- for debugging
