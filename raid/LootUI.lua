-- GuildCrown loot windows: the master looter's table and the players' answer window.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local L = ns.Loot
local P = ns.LootPrice

local function Colored(text, color)
    return ("|c%s%s|r"):format(UI.Hex(color), text)
end

local function ItemIcon(link)
    local info = P.Info(link)
    if info and info.icon then return info.icon end
    local id = P.ItemID(link)
    if id and C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function LinkTooltip(owner, getLink)
    owner:HookScript("OnEnter", function(self)
        local link = getLink(self)
        if not link then return end
        GameTooltip:SetOwner(self, UI.TipAnchor(self))
        pcall(GameTooltip.SetHyperlink, GameTooltip, link)
        GameTooltip:Show()
    end)
    owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Movable(f)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
end

-- Also for raid/RollUI.lua.
L.ItemIcon, L.LinkTooltip, L.Movable = ItemIcon, LinkTooltip, Movable

L.ANSWER_TEXT = { roll = Tr["ролл"], none = Tr["без ответа"] }
for _, r in ipairs(P.RESPONSES) do L.ANSWER_TEXT[r.key] = r.text end

---------------------------------------------------------------------------
-- Master looter window
---------------------------------------------------------------------------

local ml = {}
local W, H = 620, 470

local STATE_TEXT = {
    open = Tr["идёт"], closed = Tr["время вышло"], giving = Tr["выдаётся..."], given = Tr["выдан"], cancel = Tr["отменён"],
}

-- Loot-window items not up yet, then rolls: { link, slot, roll }.
local function Items()
    local list = {}
    local taken = {}
    for _, roll in ipairs(L.Rolls()) do
        list[#list + 1] = { link = roll.link, slot = roll.slot, roll = roll }
        if roll.slot then taken[roll.slot] = true end
    end
    for _, item in ipairs(L.LootItems()) do
        if not taken[item.slot] then table.insert(list, 1, { link = item.link, slot = item.slot }) end
    end
    return list
end

local function FillItem(row, item)
    row.item = item
    row.icon:SetTexture(ItemIcon(item.link))
    row.link:SetText(item.link)
    local roll = item.roll
    row.sel:SetShown(roll ~= nil and roll.id == ml.selected)
    row.start:SetShown(roll == nil)
    row.plain:SetShown(roll == nil)
    row.gp:ClearAllPoints()
    row.gp:SetPoint("RIGHT", roll == nil and -190 or -120, 0)
    if roll then
        local left = roll.st == "open" and (" " .. math.max(0, roll.ends - ns.Now()) .. Tr[" с"]) or ""
        local state = STATE_TEXT[roll.st] .. left
        if roll.st == "given" then state = state .. ": " .. (roll.winner or "") end
        if roll.failed and roll.st == "closed" then state = Colored(Tr["не выдан, повторите"], C.red) end
        row.state:SetText((Tr["%s  |  ответов %d"]):format(state, roll.n))
        row.gp:SetText(roll.gp and (roll.gp .. " GP") or Colored(Tr["цена?"], C.red))
    else
        local gp, src = P.Price(item.link)
        row.state:SetText(Colored(Tr["ещё не разыгрывался"], C.dim))
        row.gp:SetText(gp and (gp .. " GP" .. (src == "own" and "" or "")) or Colored(Tr["цена?"], C.faint))
    end
end

local function Status(text, good)
    ml.status:SetText(text or "")
    ml.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

local function FillCand(row, c)
    row.c = c
    local m = ns.Roster.Get(c.name)
    row.name:SetText(c.name)
    row.name:SetTextColor(UI.Unpack(m and UI.ClassColor(m.classFile) or C.text))
    row.answer:SetText(L.ANSWER_TEXT[c.r] or c.r)
    row.answer:SetTextColor(UI.Unpack(c.r == "pass" and C.faint or (c.r == "bis" or c.r == "ms") and C.green or C.text))
    row.pr:SetText(c.below and Colored(("%.2f"):format(c.pr), C.faint) or ("%.2f"):format(c.pr))
    row.roll:SetText(c.roll and tostring(c.roll) or "")
    row.cost:SetText(c.r == "pass" and "" or (c.cost .. " GP"))
    row.sel:SetShown(ml.pick == c.name)
end

function ml.Refresh()
    if not ml.frame or not ml.frame:IsShown() then return end
    local items = Items()
    ml.items:SetItems(items)
    ml.empty:SetShown(#items == 0)
    local roll = ml.selected and L.rolls[ml.selected]
    if not roll then
        for _, item in ipairs(items) do
            if item.roll and item.roll.st ~= "given" and item.roll.st ~= "cancel" then
                roll = item.roll
                ml.selected = roll.id
                break
            end
        end
    end
    ml.detail:SetShown(roll ~= nil)
    if not roll then return end
    local cands = L.Candidates(roll.id)
    if ml.pick and not roll.resp[ml.pick] and not ml.pickOther then ml.pick = nil end
    ml.cands:SetItems(cands)
    ml.noCands:SetShown(#cands == 0)
    local top = L.Top(roll.id)
    local pick = ml.pick or top
    local active = roll.st ~= "given" and roll.st ~= "cancel" and roll.st ~= "giving"
    ml.give:SetShown(active)
    ml.byHand:SetShown(active)
    ml.cancel:SetShown(active)
    ml.reason:SetShown(active and pick ~= nil and pick ~= top)
    ml.reasonLabel:SetShown(ml.reason:IsShown())
    ml.give:SetLabel(pick and (Tr["Отдать: "] .. pick) or Tr["Отдать"])
    ml.give:SetActive(pick ~= nil and roll.slot ~= nil)
    ml.byHand:SetActive(pick ~= nil)
    ml.price:SetShown(active)
    ml.priceSet:SetShown(active)
    if not ml.price:HasFocus() then ml.price:SetText(roll.gp and tostring(roll.gp) or "") end
    local src = roll.src == "own" and Tr["своя цена гильдии"] or roll.src == "formula" and Tr["по формуле"]
        or roll.src == "manual" and Tr["задана вручную"] or Colored(Tr["цена не известна: задайте её"], C.red)
    ml.priceNote:SetText(src)
    local boss = roll.bossName and (Tr["  |  босс: "] .. roll.bossName) or ""
    ml.title:SetText(roll.link .. boss)
end

local function Pick(name)
    ml.pick = name
    ml.Refresh()
end

local function GiveTo(byHand)
    local roll = ml.selected and L.rolls[ml.selected]
    if not roll then return end
    local name = ml.pick or L.Top(roll.id)
    if not name then
        Status(Tr["Никто не захотел предмет: отмените розыгрыш или отдайте его в окне добычи сами."])
        return
    end
    local text = byHand and (Tr["Отметить, что %s уже получил %s? Будет начислен GP."]):format(name, roll.link)
        or (Tr["Отдать %s игроку %s?"]):format(roll.link, name)
    UI.Confirm(text, byHand and Tr["Получил"] or Tr["Отдать"], function()
        local ok, err = L.Award(roll.id, name, ml.reason:GetText(), byHand)
        if ok then
            ml.reason:SetText("")
            ml.pick = nil
            Status(byHand and Tr["Записано, GP начислен."] or Tr["Отдаю. GP будет начислен, когда игра передаст предмет."], true)
        else
            Status(err or Tr["Не получилось."])
        end
        ml.Refresh()
    end)
end

local function BuildML()
    local f = UI.Panel(UIParent, W, H)
    f:SetPoint("CENTER", 0, 60)
    Movable(f)
    ml.frame = f
    UI.PanelHeader(f, "crown", Tr["Розыгрыш лута"])
    local close = UI.Button(f, 24, 24, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() f:Hide() end)
    tinsert(UISpecialFrames, "GuildCrownLootFrame")
    _G.GuildCrownLootFrame = f

    ml.items = UI.ScrollList(f, 4, 40, function(row)
        row.sel = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.16, 1)
        row.sel:SetAllPoints()
        row.icon = UI.GameIcon(row, nil, 32)
        row.icon:SetPoint("LEFT", 4, 0)
        row.link = Text(row, 13, C.text)
        row.link:SetPoint("TOPLEFT", 42, -4)
        row.link:SetPoint("RIGHT", -260, 0)
        row.link:SetWordWrap(false)
        row.link:SetJustifyH("LEFT")
        row.state = Text(row, 11, C.dim)
        row.state:SetPoint("BOTTOMLEFT", 42, 5)
        row.gp = Text(row, 12, C.gold)
        row.gp:SetPoint("RIGHT", -120, 0)
        row.start = UI.Button(row, 106, 24, Tr["Разыграть"], "gold")
        row.start:SetPoint("RIGHT", -6, 0)
        row.start:SetScript("OnClick", function()
            local item = row.item
            if not item then return end
            local ok, err, id = L.Start(item.link, item.slot)
            if ok then
                ml.selected, ml.pick = id, nil
                Status(Tr["Розыгрыш начат."], true)
            else
                Status(err)
            end
            ml.Refresh()
        end)
        row.plain = UI.Button(row, 66, 24, Tr["Ролл"], "dark")
        row.plain:SetPoint("RIGHT", row.start, "LEFT", -6, 0)
        row.plain:SetScript("OnClick", function() if row.item then ns.Roll.OpenWindow(row.item.link) end end)
        UI.Tooltip(row.plain, Tr["Ролл на предмет"], Tr["Простой /roll без EP/GP: побеждает большее число."])
        row:SetScript("OnClick", function(self)
            if self.item and self.item.roll then
                ml.selected, ml.pick = self.item.roll.id, nil
                ml.Refresh()
            end
        end)
        LinkTooltip(row, function(self) return self.item and self.item.link end)
    end, FillItem)
    ml.items:SetPoint("TOPLEFT", 6, -44)
    ml.items:SetPoint("RIGHT", -6, 0)
    ml.empty = UI.EmptyText(f, Tr["Откройте добычу с босса: здесь появятся предметы для розыгрыша."], -80)

    local d = CreateFrame("Frame", nil, f)
    d:SetPoint("TOPLEFT", 0, -208)
    d:SetPoint("BOTTOMRIGHT", 0, 0)
    ml.detail = d
    UI.Separator(f, -206, 8, 8)
    ml.title = Text(d, 13, C.gold)
    ml.title:SetPoint("TOPLEFT", 12, -6)
    ml.title:SetPoint("RIGHT", -12, 0)
    ml.title:SetWordWrap(false)
    ml.title:SetJustifyH("LEFT")
    local pl = Text(d, 12, C.dim)
    pl:SetPoint("TOPLEFT", 12, -32)
    pl:SetText(Tr["Цена GP"])
    ml.price = UI.EditBox(d, 70, 22, "")
    ml.price:SetPoint("TOPLEFT", 80, -28)
    ml.price:SetMaxLetters(6)
    ml.priceSet = UI.Button(d, 80, 22, Tr["Задать"], "dark")
    ml.priceSet:SetPoint("LEFT", ml.price, "RIGHT", 6, 0)
    ml.priceSet:SetScript("OnClick", function()
        local ok, err = L.SetRollPrice(ml.selected, ml.price:GetText())
        ml.price:ClearFocus()
        if ok then Status(Tr["Цена обновлена, игроки увидят новую."], true) else Status(err) end
        ml.Refresh()
    end)
    ml.priceNote = Text(d, 11, C.dim)
    ml.priceNote:SetPoint("LEFT", ml.priceSet, "RIGHT", 8, 0)

    local cols = { { Tr["Игрок"], 8 }, { Tr["Ответ"], 200, "ANSWER" }, { "PR", 270, "PR" }, { Tr["Ролл"], 330, "ROLL" }, { "GP", 380, "COST" } }
    for _, c in ipairs(cols) do
        local t = Text(d, 11, C.gold)
        t:SetPoint("TOPLEFT", 6 + c[2], -58)
        t:SetText(c[1])
        if c[3] then UI.HelpText(t, c[3]) end
    end
    UI.HelpText(pl, "PRICE")
    ml.cands = UI.ScrollList(d, 5, 22, function(row)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.sel = UI.Solid(row, "BACKGROUND", 0.4, 1, 0.4, 0.14, 1)
        row.sel:SetAllPoints()
        row.name = Text(row, 13, C.text)
        row.name:SetPoint("LEFT", 6, 0)
        row.name:SetWidth(190)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        for key, x in pairs({ answer = 198, pr = 268, roll = 328, cost = 378 }) do
            local t = Text(row, 12, C.text)
            t:SetPoint("LEFT", x, 0)
            row[key] = t
        end
        row:SetScript("OnClick", function(self)
            if self.c then Pick(self.c.name) end
        end)
        UI.Tooltip(row, function(self) return self.c and self.c.name end, function(self)
            local c = self.c
            if not c then return nil end
            local lines = { (Tr["Ответ: %s, PR %.3f, EP %s"]):format(L.ANSWER_TEXT[c.r] or c.r, c.pr, ns.EPGP.Num(c.ep)) }
            if c.below then lines[#lines + 1] = Tr["EP ниже минимума."] end
            if c.eq and #c.eq > 0 then lines[#lines + 1] = Tr["Сейчас носит: "] .. table.concat(c.eq, ", ") end
            lines[#lines + 1] = Tr["Клик: выбрать этого игрока."]
            return table.concat(lines, "\n")
        end)
    end, FillCand)
    ml.cands:SetPoint("TOPLEFT", 4, -76)
    ml.cands:SetPoint("RIGHT", -4, 0)
    ml.noCands = UI.EmptyText(d, Tr["Ответов пока нет."], -100)

    ml.reasonLabel = Text(d, 12, C.dim)
    ml.reasonLabel:SetPoint("BOTTOMLEFT", 12, 82)
    ml.reasonLabel:SetText(Tr["Причина"])
    ml.reason = UI.EditBox(d, 300, 22, Tr["почему не первому в очереди"])
    ml.reason:SetPoint("LEFT", ml.reasonLabel, "RIGHT", 8, 0)
    ml.reason:SetMaxLetters(120)
    ml.give = UI.Button(d, 230, 28, Tr["Отдать"], "green", "check")
    ml.give:SetPoint("BOTTOMLEFT", 12, 44)
    ml.give:SetScript("OnClick", function() GiveTo(false) end)
    UI.Tooltip(ml.give, Tr["Отдать"], Tr["Игра передаст предмет из окна добычи. GP начислится, когда предмет уйдёт."])
    ml.byHand = UI.Button(d, 150, 28, Tr["Передал сам"], "dark")
    ml.byHand:SetPoint("LEFT", ml.give, "RIGHT", 6, 0)
    ml.byHand:SetScript("OnClick", function() GiveTo(true) end)
    UI.Tooltip(ml.byHand, Tr["Передал сам"], Tr["Предмет уже у игрока (обменом или ещё как-то): записать и начислить GP."])
    ml.cancel = UI.Button(d, 120, 28, Tr["Отменить"], "danger", "close")
    ml.cancel:SetPoint("LEFT", ml.byHand, "RIGHT", 6, 0)
    ml.cancel:SetScript("OnClick", function()
        local ok, err = L.Cancel(ml.selected)
        if ok then Status(Tr["Розыгрыш отменён."], true) else Status(err) end
        ml.selected = nil
        ml.Refresh()
    end)
    ml.status = Text(f, 12, C.green)
    ml.status:SetPoint("BOTTOMLEFT", 12, 14)
    ml.status:SetPoint("RIGHT", -12, 0)
    ml.status:SetJustifyH("LEFT")
    f:SetScript("OnShow", function() ml.Refresh() end)
    f:Hide()
end

function L.OpenLooter()
    if not ml.frame then BuildML() end
    ml.frame:Show()
    ml.Refresh()
end
L.LooterView = ml

---------------------------------------------------------------------------
-- Answer window for players
---------------------------------------------------------------------------

local pop = { rows = {} }
local ROW_H = 74
local MAX_ROWS = 4

local function BuildRow(i)
    local row = CreateFrame("Frame", nil, pop.frame)
    row:SetSize(440, ROW_H)
    row:SetPoint("TOPLEFT", 6, -40 - (i - 1) * ROW_H)
    UI.StripeRow(row, i)
    row.iconHolder = CreateFrame("Button", nil, row)
    row.iconHolder:SetSize(36, 36)
    row.iconHolder:SetPoint("TOPLEFT", 6, -6)
    row.icon = UI.GameIcon(row.iconHolder, nil, 36)
    row.icon:SetAllPoints()
    LinkTooltip(row.iconHolder, function() return row.inc and row.inc.lk end)
    row.link = Text(row, 13, C.text)
    row.link:SetPoint("TOPLEFT", 50, -6)
    row.link:SetPoint("RIGHT", -60, 0)
    row.link:SetJustifyH("LEFT")
    row.link:SetWordWrap(false)
    row.time = Text(row, 12, C.dim)
    row.time:SetPoint("TOPRIGHT", -8, -6)
    row.info = Text(row, 11, C.dim)
    row.info:SetPoint("TOPLEFT", 50, -24)
    row.buttons = {}
    local x = 50
    for _, r in ipairs(P.RESPONSES) do
        local b = UI.Button(row, 74, 26, r.text, r.key == "pass" and "dark" or "gold")
        b:SetPoint("BOTTOMLEFT", x, 6)
        x = x + 78
        b:SetScript("OnClick", function()
            if not row.inc then return end
            local ok, err = L.Respond(row.inc.id, r.key)
            if not ok and err then ns.Print(err) end
        end)
        UI.Tooltip(b, r.long, function()
            local cost = row.inc and row.inc.c[r.key] or 0
            local what = UI.Explain(r.key:upper())
            if r.key == "pass" then return what end
            return what .. (Tr["\n\nЕсли отдадут вам: %d GP."]):format(cost)
        end)
        row.buttons[r.key] = b
    end
    return row
end

function pop.Refresh()
    local list = L.Incoming()
    if #list == 0 then
        if pop.frame then pop.frame:Hide() end
        return
    end
    if not pop.frame then
        local f = UI.Panel(UIParent, 452, 40)
        f:SetPoint("TOP", 0, -160)
        Movable(f)
        pop.frame = f
        local icon = UI.Glyph(f, "crown", 18, C.gold)
        icon:SetPoint("TOPLEFT", 12, -10)
        local title = Text(f, 15, C.gold, UI.TITLE_FONT)
        title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
        title:SetText(Tr["Розыгрыш лута"])
        UI.HelpText(title, Tr["Розыгрыш лута"],
            Tr["Мастер-лутер разыгрывает предмет. Выберите, насколько он вам нужен: от ответа зависит место в очереди и сколько GP вы получите. Наведите на кнопку, чтобы увидеть, что она значит."])
        local close = UI.Button(f, 24, 24, nil, "dark", "close")
        close:SetPoint("TOPRIGHT", -8, -8)
        close:SetScript("OnClick", function() f:Hide() end)
        UI.Tooltip(close, Tr["Скрыть"], Tr["Не ответили - значит пас. Окно появится снова со следующим предметом."])
    end
    local n = math.min(#list, MAX_ROWS)
    for i = 1, MAX_ROWS do
        local row = pop.rows[i] or BuildRow(i)
        pop.rows[i] = row
        local inc = list[i]
        row:SetShown(i <= n)
        if i <= n then
            row.inc = inc
            row.icon:SetTexture(ItemIcon(inc.lk))
            row.link:SetText(inc.lk)
            local left = math.max(0, inc.ends - ns.Now())
            row.time:SetText(inc.winner and "" or (left .. Tr[" с"]))
            if inc.winner then
                row.info:SetText(Colored(Tr["Достался: "] .. inc.winner, ns.IsMe(inc.winner) and C.green or C.text))
            else
                row.info:SetText(inc.gp and (Tr["Цена %d GP. Ваш ответ: %s"]):format(inc.gp,
                    inc.answer and P.RESPONSE[inc.answer].long or Tr["ещё нет"]) or Tr["Цена не задана."])
            end
            for key, b in pairs(row.buttons) do
                b:SetLabel(P.RESPONSE[key].text .. ((key ~= "pass" and inc.c[key] > 0) and (" " .. inc.c[key]) or ""))
                b:SetShown(not inc.winner)
                b:SetAlpha((inc.answer == nil or inc.answer == key) and 1 or 0.45)
            end
        end
    end
    pop.frame:SetHeight(46 + n * ROW_H)
end

ns.Listen("LOOT_INCOMING", function()
    pop.Refresh()
    if pop.frame then pop.frame:Show() end
    PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
end)
ns.Listen("LOOT_CHANGED", function()
    if pop.frame and pop.frame:IsShown() then pop.Refresh() end
    ml.Refresh()
end)
-- The looter's window opens with the loot when there is something to roll.
ns.Listen("LOOT_WINDOW", function()
    if L.CanRun() and #L.LootItems() > 0 then L.OpenLooter() end
end)
L.PopupView = pop

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(1, function()
        if pop.frame and pop.frame:IsShown() then pop.Refresh() end
        if ml.frame and ml.frame:IsShown() then ml.Refresh() end
    end)
end
