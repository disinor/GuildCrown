-- GuildCrown roll windows: the starter's (put an item in, see class, spec and roll of
-- everyone, hand the item over) and the small one of the players. Logic: raid/Roll.lua.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local L = ns.Loot
local P = ns.LootPrice
local R = ns.Roll

local function Colored(text, color)
    return ("|c%s%s|r"):format(UI.Hex(color), text)
end

---------------------------------------------------------------------------
-- The starter's window
---------------------------------------------------------------------------

local w = {}
local W, H = 600, 520
local ROWS, OLD_ROWS = 9, 3
local X = { name = 6, class = 176, spec = 300, roll = 436 } -- columns

local STATE = { open = Tr["идёт"], closed = Tr["ролл окончен"], given = Tr["выдан"] }

local function StateText(roll)
    if roll.st == "open" then return STATE.open .. " " .. math.max(0, roll.ends - ns.Now()) .. Tr[" с"] end
    if roll.st == "giving" then
        return roll.how == "loot" and Tr["выдаётся..."] or (Tr["ждёт обмена: %s"]):format(roll.winner)
    end
    if roll.st == "given" then return STATE.given .. ": " .. (roll.winner or "") end
    if roll.failed then return Colored(Tr["не выдан, повторите"], C.red) end
    return STATE[roll.st] or ""
end

local function Status(text, good)
    w.status:SetText(text or "")
    w.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

-- Spec of a candidate; for a guild member without one the role from the guild list.
local function SpecText(c)
    if c.spec then return ns.Spec.Name(c.spec), true end
    local m = ns.Roster.Get(c.name)
    local role = m and ns.Roles.Get(m)
    if role then return ns.Statics.ROLE_NAMES[role], false end
    return "?", false
end

local function Start(link)
    local ok, err, id = R.Start(link)
    if ok then
        w.item:SetText("")
        w.item:ClearFocus()
        w.selected = id
        Status(Tr["Ролл объявлен в чате группы."], true)
    else
        Status(err)
    end
    w.Refresh()
end

local function Give(name)
    local id = w.selected
    local roll = R.rolls[id]
    if not roll then return end
    local function Go()
        local ok, text = R.Give(id, name)
        Status(text, ok)
        w.Refresh()
    end
    local top, tie = R.Top(id)
    local first = top == name
    for _, n in ipairs(tie or {}) do first = first or n == name end
    -- The loot window gives at once and for good; a trade asks both sides by itself.
    if not first then
        UI.Confirm((Tr["%s бросил не больше всех. Всё равно передать %s?"]):format(name, roll.link), Tr["Передать"], Go)
    elseif L.IAmLooter() and GetNumLootItems and GetNumLootItems() > 0 then
        UI.Confirm((Tr["Отдать %s игроку %s?"]):format(roll.link, name), Tr["Передать"], Go)
    else
        Go()
    end
end

local function FillRow(row, c)
    row.c = c
    local color = c.class and UI.ClassColor(c.class) or C.text
    row.name:SetText(c.name)
    row.name:SetTextColor(UI.Unpack(color))
    row.icon:SetClass(c.class)
    row.class:SetText(c.class and ns.Audience.ClassName(c.class) or "?")
    row.class:SetTextColor(UI.Unpack(color))
    local spec, sure = SpecText(c)
    row.spec:SetText(spec)
    row.spec:SetTextColor(UI.Unpack(sure and C.text or C.dim))
    row.roll:SetText(c.pass and Tr["пас"] or tostring(c.value) .. (c.tie and " =" or ""))
    row.roll:SetTextColor(UI.Unpack(c.pass and C.faint or c.top and C.green or C.text))
    local roll = R.rolls[w.selected]
    local winner = roll and roll.winner == c.name
    row.sel:SetShown(winner or false)
    row.give:SetShown(not c.pass and roll ~= nil and roll.st ~= "given")
    row.give:SetActive(roll ~= nil and (roll.st == "closed" or roll.st == "giving" and roll.how == "trade"))
end

function w.Refresh()
    if not w.frame or not w.frame:IsShown() then return end
    local list = R.List()
    local roll = R.rolls[w.selected]
    if not roll or roll.st == "cancel" then
        roll = list[1]
        w.selected = roll and roll.id
    end
    w.empty:SetShown(roll == nil)
    w.detail:SetShown(roll ~= nil)
    w.start:SetActive(R.Open() == nil)
    if not roll then return end
    w.icon:SetTexture(L.ItemIcon(roll.link))
    w.title:SetText(roll.link)
    local cands, rolled = R.Candidates(roll.id), 0
    for _, c in ipairs(cands) do
        if not c.pass then rolled = rolled + 1 end
        c.top = not c.pass and c.value == cands[1].value
    end
    w.state:SetText((Tr["%s  |  бросили: %d"]):format(StateText(roll), rolled))
    w.cands:SetItems(cands)
    w.noCands:SetShown(#cands == 0)
    local _, tie = R.Top(roll.id)
    w.stop:SetShown(roll.st == "open")
    w.again:SetShown(roll.st == "closed")
    w.again:SetLabel(tie and Tr["Переролл равных"] or Tr["Заново"])
    w.byHand:SetShown(roll.st == "closed" or roll.st == "giving" and roll.how == "trade")
    w.cancel:SetShown(roll.st ~= "given" and roll.how ~= "loot")
    w.mine:SetShown(roll.st == "open")
    local old = {}
    for _, r in ipairs(list) do if r ~= roll then old[#old + 1] = r end end
    w.old:SetItems(old)
    w.oldTitle:SetShown(#old > 0)
end

local function Build()
    local f = UI.Panel(UIParent, W, H)
    f:SetPoint("CENTER", 0, 40)
    L.Movable(f)
    w.frame = f
    UI.PanelHeader(f, "crown", Tr["Ролл на предмет"])
    local close = UI.Button(f, 24, 24, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() f:Hide() end)
    tinsert(UISpecialFrames, "GuildCrownRollFrame")
    _G.GuildCrownRollFrame = f

    w.item = L.LinkBox(UI.EditBox(f, W - 142, 28, Tr["перетащите предмет сюда или щёлкните и сделайте Shift+клик по нему"]))
    w.item:SetPoint("TOPLEFT", 12, -46)
    w.item:SetScript("OnEnterPressed", function(self) Start(self:GetText()) end)
    w.start = UI.Button(f, 110, 28, Tr["Ролл"], "gold")
    w.start:SetPoint("LEFT", w.item, "RIGHT", 8, 0)
    w.start:SetScript("OnClick", function() Start(w.item:GetText()) end)
    UI.Tooltip(w.start, Tr["Объявить ролл"],
        Tr["Предмет объявляется в чате группы. У игроков с GuildCrown откроется окошко с кнопкой, остальные пишут /roll."])
    UI.Separator(f, -84, 8, 8)
    w.empty = UI.EmptyText(f, Tr["Вставьте предмет и нажмите «Ролл». Здесь появятся все, кто бросил: класс, специализация и число."], -98)

    local d = CreateFrame("Frame", nil, f)
    d:SetPoint("TOPLEFT", 0, -86)
    d:SetPoint("BOTTOMRIGHT", 0, 0)
    w.detail = d
    local holder = CreateFrame("Button", nil, d)
    holder:SetSize(36, 36)
    holder:SetPoint("TOPLEFT", 12, -8)
    w.icon = UI.GameIcon(holder, nil, 36)
    w.icon:SetAllPoints()
    L.LinkTooltip(holder, function() local r = R.rolls[w.selected] return r and r.link end)
    w.title = Text(d, 14, C.text)
    w.title:SetPoint("TOPLEFT", 56, -10)
    w.title:SetPoint("RIGHT", -12, 0)
    w.state = Text(d, 12, C.dim)
    w.state:SetPoint("TOPLEFT", 56, -29)

    for key, label in pairs({ name = Tr["Игрок"], class = Tr["Класс"], spec = Tr["Специализация"], roll = Tr["Ролл"] }) do
        local t = Text(d, 11, C.gold)
        t:SetPoint("TOPLEFT", 4 + X[key], -52)
        t:SetText(label)
    end
    w.cands = UI.ScrollList(d, ROWS, 26, function(row)
        row.sel = UI.Solid(row, "BACKGROUND", 0.4, 1, 0.4, 0.14, 1)
        row.sel:SetAllPoints()
        local function Cell(x, width, size)
            local t = Text(row, size, C.text)
            t:SetPoint("LEFT", x, 0)
            t:SetWidth(width)
            return t
        end
        row.name = Cell(X.name, 164, 13)
        row.icon = UI.ClassIcon(row, nil, 18)
        row.icon:SetPoint("LEFT", X.class, 0)
        row.class = Cell(X.class + 23, 98, 12)
        row.spec = Cell(X.spec, 132, 12)
        row.roll = Cell(X.roll, 44, 15)
        row.give = UI.Button(row, 88, 22, Tr["Передать"], "green")
        row.give:SetPoint("RIGHT", -4, 0)
        row.give:SetScript("OnClick", function() if row.c then Give(row.c.name) end end)
        UI.Tooltip(row.give, Tr["Передать"],
            Tr["Из окна добычи предмет отдаётся сразу (если вы мастер-лутер). Из сумок открывается обмен, и предмет кладётся в него сам."])
        UI.Tooltip(row, function(self) return self.c and self.c.name end, function(self)
            local c = self.c
            if not c then return nil end
            local lines = {}
            if c.tie then lines[#lines + 1] = Tr["Ничья: такое же число выпало ещё кому-то."] end
            if not c.spec then
                lines[#lines + 1] = Tr["Специализация не известна: у игрока нет GuildCrown или DBM, а осмотреть его не вышло. Если игрок в гильдии, показана роль из списка гильдии."]
            end
            return #lines > 0 and table.concat(lines, "\n") or nil
        end)
    end, FillRow)
    w.cands:SetPoint("TOPLEFT", 4, -68)
    w.cands:SetPoint("RIGHT", -4, 0)
    w.noCands = UI.EmptyText(d, Tr["Пока никто не бросил."], -76)

    local by = -68 - ROWS * 26 - 8
    local function Button(x, width, label, style, fn, title, tip)
        local b = UI.Button(d, width, 26, label, style)
        b:SetPoint("TOPLEFT", x, by)
        b:SetScript("OnClick", fn)
        UI.Tooltip(b, title or label, tip)
        return b
    end
    w.stop = Button(12, 130, Tr["Стоп"], "gold", function()
        R.Stop(w.selected)
        w.Refresh()
    end, nil, Tr["Закончить сейчас и написать результат в чат."])
    w.again = Button(12, 130, Tr["Заново"], "gold", function()
        local ok, err, id = R.Again(w.selected)
        if ok then
            w.selected = id
            Status(Tr["Ролл объявлен в чате группы."], true)
        else
            Status(err)
        end
        w.Refresh()
    end, Tr["Бросить ещё раз"], Tr["При ничьей бросают только те, у кого выпало поровну, иначе все."])
    w.mine = Button(148, 130, Tr["Бросить самому"], "dark", R.DoRoll, nil, Tr["То же, что написать /roll."])
    w.byHand = Button(148, 130, Tr["Уже передал"], "dark", function()
        local roll = R.rolls[w.selected]
        local name = roll and (roll.winner or R.Top(roll.id))
        if not name then
            Status(Tr["Ничья или никто не бросил: сначала решите, кому отдать."])
            return
        end
        UI.Confirm((Tr["Отметить, что %s уже у игрока %s?"]):format(roll.link, name), Tr["Уже передал"], function()
            local ok, err = R.MarkGiven(roll.id, name)
            Status(ok and Tr["Отмечено."] or err, ok)
            w.Refresh()
        end)
    end, nil, Tr["Предмет уже у победителя: просто отметить, ничего не передавая."])
    w.cancel = Button(284, 110, Tr["Отменить"], "danger", function()
        local ok, err = R.Cancel(w.selected)
        Status(ok and Tr["Ролл отменён."] or err, ok)
        w.selected = nil
        w.Refresh()
    end)

    w.oldTitle = Text(d, 11, C.gold)
    w.oldTitle:SetPoint("TOPLEFT", 12, by - 34)
    w.oldTitle:SetText(Tr["Другие роллы"])
    w.old = UI.ScrollList(d, OLD_ROWS, 18, function(row)
        row.link = Text(row, 12, C.text)
        row.link:SetPoint("LEFT", 8, 0)
        row.link:SetWidth(300)
        row.state = Text(row, 11, C.dim)
        row.state:SetPoint("LEFT", 316, 0)
        row.state:SetPoint("RIGHT", -4, 0)
        row:SetScript("OnClick", function(self)
            if not self.item then return end
            w.selected = self.item.id
            Status("")
            w.Refresh()
        end)
        L.LinkTooltip(row, function(self) return self.item and self.item.link end)
    end, function(row, roll)
        row.link:SetText(roll.link)
        row.state:SetText(StateText(roll))
    end)
    w.old:SetPoint("TOPLEFT", 4, by - 48)
    w.old:SetPoint("RIGHT", -4, 0)
    w.status = Text(f, 12, C.green)
    w.status:SetPoint("BOTTOMLEFT", 12, 8)
    w.status:SetPoint("RIGHT", -12, 0)
    f:SetScript("OnShow", function() w.Refresh() end)
    f:Hide()
end

-- link: put it into the box, ready to start.
function R.OpenWindow(link)
    if not w.frame then Build() end
    w.frame:Show()
    if link and link ~= "" then
        w.item:SetText(link)
        w.item:SetCursorPosition(0)
    end
    Status("")
    w.Refresh()
end
R.View = w

---------------------------------------------------------------------------
-- The players' window
---------------------------------------------------------------------------

local pop = {}
local hidden -- id of the roll whose window the player closed

local function BuildPop()
    local f = UI.Panel(UIParent, 380, 92)
    f:SetPoint("TOP", 0, -160)
    L.Movable(f)
    pop.frame = f
    local holder = CreateFrame("Button", nil, f)
    holder:SetSize(40, 40)
    holder:SetPoint("TOPLEFT", 10, -10)
    pop.icon = UI.GameIcon(holder, nil, 40)
    pop.icon:SetAllPoints()
    L.LinkTooltip(holder, function() return pop.inc and pop.inc.lk end)
    pop.link = Text(f, 14, C.text)
    pop.link:SetPoint("TOPLEFT", 58, -12)
    pop.link:SetPoint("RIGHT", -40, 0)
    pop.info = Text(f, 12, C.dim)
    pop.info:SetPoint("TOPLEFT", 58, -32)
    pop.info:SetPoint("RIGHT", -10, 0)
    pop.roll = UI.Button(f, 120, 26, Tr["Ролл"], "gold")
    pop.roll:SetPoint("BOTTOMLEFT", 58, 10)
    pop.roll:SetScript("OnClick", R.DoRoll)
    UI.Tooltip(pop.roll, Tr["Ролл"], Tr["То же, что написать /roll."])
    pop.pass = UI.Button(f, 90, 26, Tr["Пас"], "dark")
    pop.pass:SetPoint("LEFT", pop.roll, "RIGHT", 8, 0)
    pop.pass:SetScript("OnClick", function() if pop.inc then R.Pass(pop.inc.id) end end)
    local close = UI.Button(f, 24, 24, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function()
        hidden = pop.inc and pop.inc.id
        f:Hide()
    end)
end

function pop.Refresh()
    local inc = R.Incoming()
    local left = inc and inc.ends - ns.Now() or 0
    -- Nothing more to say to those who passed or were late.
    if not inc or inc.id == hidden or (inc.pass or left < 0) and not inc.value and not inc.winner then
        if pop.frame then pop.frame:Hide() end
        return
    end
    if not pop.frame then BuildPop() end
    pop.inc = inc
    pop.icon:SetTexture(L.ItemIcon(inc.lk))
    pop.link:SetText(inc.lk)
    local text
    if inc.winner then
        text = Colored(Tr["Достался: "] .. inc.winner, ns.IsMe(inc.winner) and C.green or C.text)
    elseif inc.value then
        text = (Tr["Ваш ролл: %d. "]):format(inc.value) .. (left >= 0 and (Tr["Осталось %d с"]):format(left) or Tr["Ждём решения."])
    else
        text = (Tr["Разыгрывает %s, осталось %d с"]):format(inc.from, left)
    end
    pop.info:SetText(text)
    local ask = not inc.value and not inc.winner
    pop.roll:SetShown(ask)
    pop.pass:SetShown(ask)
    pop.frame:SetHeight(ask and 92 or 60)
    pop.frame:Show()
end
R.PopupView = pop

ns.Listen("ROLL_INCOMING", function()
    PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
end)
ns.Listen("ROLL_CHANGED", function()
    pop.Refresh()
    w.Refresh()
end)
C_Timer.NewTicker(1, function()
    if pop.frame and pop.frame:IsShown() then pop.Refresh() end
    w.Refresh()
end)
