-- GuildCrown: "Статистика" page — online, joined / left, raid and event attendance,
-- and the guild's make-up by level and class.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local S = ns.Stats

local view = { sort = "raid" }

---------------------------------------------------------------------------
-- Small bar chart: chart:SetData({ { v = number|nil, tip = "...", label = "...", sel = bool } ... })
-- onClick(item): the bars can be clicked.
---------------------------------------------------------------------------

local function Chart(parent, w, h, count, onClick)
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(w, h)
    local gap = 2
    local bw = math.floor((w - gap * (count - 1)) / count)
    c.bars = {}
    local base = UI.Solid(c, "BORDER", C.bronze[1], C.bronze[2], C.bronze[3], 0.8)
    base:SetHeight(1)
    base:SetPoint("BOTTOMLEFT", 0, 14)
    base:SetPoint("BOTTOMRIGHT", 0, 14)
    for i = 1, count do
        local slot = CreateFrame("Frame", nil, c)
        slot:SetSize(bw, h - 14)
        slot:SetPoint("BOTTOMLEFT", (i - 1) * (bw + gap), 15)
        slot:EnableMouse(true)
        local hl = UI.Solid(slot, "HIGHLIGHT", 1, 0.9, 0.7, 0.08)
        hl:SetAllPoints()
        slot.sel = UI.Solid(slot, "BACKGROUND", 1, 0.8, 0.3, 0.25)
        slot.sel:SetAllPoints()
        slot.sel:Hide()
        if onClick then
            slot:SetScript("OnMouseUp", function(self) if self.item then onClick(self.item) end end)
        end
        slot.fill = slot:CreateTexture(nil, "ARTWORK")
        slot.fill:SetPoint("BOTTOMLEFT")
        slot.fill:SetPoint("BOTTOMRIGHT")
        slot.label = Text(c, 9, C.dim)
        slot.label:SetPoint("TOP", slot, "BOTTOM", 0, -2)
        UI.Tooltip(slot, function(self) return self.item and self.item.title end,
            function(self) return self.item and self.item.tip end)
        c.bars[i] = slot
    end
    function c:SetData(items)
        local most = 1
        for _, it in ipairs(items) do if it.v and it.v > most then most = it.v end end
        for i, slot in ipairs(self.bars) do
            local it = items[i]
            slot.item = it
            local v = it and it.v
            if v then
                slot.fill:SetHeight(math.max(1, (h - 16) * v / most))
                UI.Gradient(slot.fill, "VERTICAL", 0.55, 0.40, 0.12, 1, 1, 0.80, 0.26, 1)
                slot.fill:Show()
            else
                slot.fill:Hide()
            end
            slot.label:SetText(it and it.label or "")
            slot.sel:SetShown(it ~= nil and it.sel == true)
        end
    end
    return c
end

---------------------------------------------------------------------------
-- Update
---------------------------------------------------------------------------

local COLUMNS = {
    { key = "name", text = Tr["Игрок"], x = 6, w = 128 },
    { key = "level", text = Tr["Ур."], x = 138, w = 24 },
    { key = "online", text = Tr["Наигр."], x = 166, w = 54, tip = ns.Playtime.PLAYED_NOTE },
    { key = "raid", text = Tr["Рейды"], x = 224, w = 42, tip = Tr["Рейды с гильдией за 30 дней (5+ игроков гильдии, записываются сами)."] },
    { key = "party", text = Tr["Подз."], x = 270, w = 36, tip = Tr["Подземелья с согильдийцами (2+ игрока гильдии в группе)."] },
    { key = "pvp", text = Tr["ПБ"], x = 310, w = 24, tip = Tr["Поля боя с согильдийцами (3+ игрока гильдии)."] },
    { key = "Y", text = ns.TrC("Буду", "column"), x = 338, w = 34, tip = Tr["Ответы «Буду» на события за 30 дней."] },
    { key = "L", text = Tr["Опозд."], x = 376, w = 44, tip = Tr["Ответы «Опоздаю»."] },
    { key = "N", text = Tr["Не см."], x = 422, w = 40, tip = Tr["Ответы «Не смогу»."] },
    { key = "silent", text = Tr["Молчал"], x = 464, w = 46, tip = Tr["События, на которые игрок был приглашён и не ответил."] },
}

local function SortRows(rows)
    local key = view.sort
    table.sort(rows, function(a, b)
        if key == "name" then return a.name < b.name end
        local va = key == "level" and a.m.level or a[key]
        local vb = key == "level" and b.m.level or b[key]
        if va ~= vb then return va > vb end
        return a.name < b.name
    end)
end

local function Short(t)
    return date("%d.%m", t)
end

function view.Update()
    if not view.cards then return end
    local allowed = S.CanSee()
    local tab = view.tab or "activity"
    view.content:SetShown(allowed and tab == "activity")
    if view.comp then view.comp:SetShown(allowed and tab == "comp") end
    ns.StatsAddon.frame:SetShown(allowed and tab == "addon")
    ns.StatsTime.frame:SetShown(allowed and tab == "time")
    ns.StatsSchedule.frame:SetShown(allowed and tab == "sched")
    view.locked:SetShown(not allowed)
    if not allowed then return end
    if tab == "comp" then
        view.UpdateComposition()
        return
    elseif tab == "addon" then
        ns.StatsAddon.Update()
        return
    elseif tab == "time" then
        ns.StatsTime.Update()
        return
    elseif tab == "sched" then
        ns.StatsSchedule.Update()
        return
    end

    local seen, away = S.Activity(view.period)
    view.seenList, view.awayList = seen, away
    local total = #seen + #away
    view.seenPart.text:SetText((Tr["Заходили: |cff59eb4d%d|r из %d"]):format(#seen, total))
    view.awayPart.text:SetText((Tr["Не заходили: |cfff24030%d|r  |cffa39780(наведите — список)|r"]):format(#away))

    local days, byHour, totals = S.Online()
    local joined, left = S.Changes(S.DAYS)
    local rows, runs, eventCount = S.Attendance()
    view.cards.avg:SetText(totals.avg and ("%.1f"):format(totals.avg) or "—")
    view.cards.peak:SetText(totals.peak > 0 and totals.peak or "—")
    view.cards.joined:SetText(#joined)
    view.cards.left:SetText(#left)
    view.cards.raids:SetText(("%d |cffa39780/ %d / %d|r"):format(runs.raid, runs.party, runs.pvp))

    local items, picked = {}, nil
    for i, d in ipairs(days) do
        if d.key == view.day then picked = d end
        items[i] = {
            key = d.key, sel = d.key == view.day, v = d.avg, label = (i % 5 == 0) and Short(d.t) or "",
            title = date("%d.%m.%Y", d.t),
            tip = (d.avg and (Tr["В среднем %.1f, пик %d (по %d ч наблюдений)"]):format(d.avg, d.peak, d.hours)
                or Tr["Нет данных: никто с аддоном не был в игре."])
                .. Tr["\n|cff999999Клик — этот день по часам, ещё клик — снова за 30 дней|r"],
        }
    end
    view.dayChart:SetData(items)
    local hours = {}
    for h = 0, 23 do
        local v = byHour[h]
        if picked then v = picked.h[h] end
        hours[h + 1] = {
            v = v, label = (h % 3 == 0) and tostring(h) or "",
            title = ("%02d:00-%02d:59"):format(h, h),
            tip = v and (picked and (Tr["В сети: %d"]):format(v) or (Tr["В среднем в сети %.1f"]):format(v)) or Tr["Нет данных."],
        }
    end
    view.hourChart:SetData(hours)
    view.hourTitle:SetText(picked and (Tr["Онлайн по часам за %s"]):format(date("%d.%m.%Y", picked.t))
        or Tr["Когда гильдия в игре (по вашим часам)"])
    view.dayReset:SetShown(picked ~= nil)
    view.chartNote:SetText(totals.hours > 0
        and (Tr["Наблюдений: %d ч за %d дней. Данные копят все, у кого запущен GuildCrown."]):format(totals.hours, S.DAYS)
        or Tr["Данных пока нет: они появятся, пока кто-то с GuildCrown в игре."])

    view.filter:Refresh()
    local all = rows
    rows = {}
    for _, r in ipairs(all) do
        if view.filter:Match(r.m) then
            r.online = ns.Playtime.Played(r.m) or -1
            rows[#rows + 1] = r
        end
    end
    SortRows(rows)
    view.table:SetItems(rows)
    view.tableNote:SetText((Tr["За %d дней: рейдов %d, подземелий %d, полей боя %d, событий %d."])
        :format(S.DAYS, runs.raid, runs.party, runs.pvp, eventCount))

    local changes = {}
    for _, j in ipairs(joined) do changes[#changes + 1] = { name = j.name, t = j.t, joined = true } end
    for _, l in ipairs(left) do changes[#changes + 1] = { name = l.name, t = l.t } end
    table.sort(changes, function(a, b) return a.t > b.t end)
    view.changes:SetItems(changes)
    view.changesEmpty:SetShown(#changes == 0)
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

local function Card(parent, x, w, label, tip)
    local p = UI.Panel(parent, w, 62)
    p:SetPoint("TOPLEFT", x, 0)
    local value = Text(p, 22, C.gold, UI.TITLE_FONT)
    value:SetPoint("TOPLEFT", 12, -8)
    local l = Text(p, 11, C.dim)
    l:SetPoint("BOTTOMLEFT", 12, 9)
    l:SetText(label)
    p:EnableMouse(true)
    UI.Tooltip(p, label, tip)
    return value
end

---------------------------------------------------------------------------
-- "Состав": members by level range and by class
---------------------------------------------------------------------------

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local LEVELS = { { 1, 9 }, { 10, 19 }, { 20, 29 }, { 30, 39 }, { 40, 49 }, { 50, 59 }, { 60, 60 } }

local function BarRow(parent, y, w, label, color)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", 12, y)
    row:SetSize(w - 24, 30)
    row:EnableMouse(true)
    row.label = Text(row, 13, color or C.text)
    row.label:SetPoint("TOPLEFT", 0, 0)
    row.label:SetText(label)
    row.value = Text(row, 12, C.dim)
    row.value:SetPoint("TOPRIGHT", 0, 0)
    row.value:SetJustifyH("RIGHT")
    row.bar = UI.Bar(row, w - 24, 7, 0, color or C.gold)
    row.bar:SetPoint("BOTTOMLEFT", 0, 4)
    row.color = color or C.gold
    UI.Tooltip(row, function(self) return self.label:GetText() end,
        function(self) return self.names end)
    return row
end

local function FillBar(row, list, total)
    local n = #list
    local share = total > 0 and n / total or 0
    row.value:SetText(("%d  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  %s%%"):format(n, (("%.1f"):format(share * 100)):gsub("%.", ",")))
    row.bar:SetValue(share, row.color)
    row.names = UI.PlayerList(list)
end

local function BuildComposition(parent, w, h)
    local comp = CreateFrame("Frame", nil, parent)
    comp:SetPoint("TOPLEFT", 0, -38)
    comp:SetSize(w, h - 38)
    view.comp = comp

    local bar = UI.Panel(comp, w, 30)
    bar:SetPoint("TOPLEFT")
    view.compSummary = Text(bar, 13, C.text)
    view.compSummary:SetPoint("LEFT", 10, 0)
    view.compOnline = false
    local function Mode(online)
        view.compOnline = online
        view.UpdateComposition()
    end
    view.compAll = UI.Button(bar, 130, 22, Tr["Весь состав"], "dark")
    view.compOnlineBtn = UI.Button(bar, 130, 22, Tr["Только онлайн"], "dark", "dot", C.green)
    view.compOnlineBtn:SetPoint("RIGHT", -4, 0)
    view.compAll:SetPoint("RIGHT", view.compOnlineBtn, "LEFT", -6, 0)
    view.compAll:SetScript("OnClick", function() Mode(false) end)
    view.compOnlineBtn:SetScript("OnClick", function() Mode(true) end)
    for _, b in ipairs({ view.compAll, view.compOnlineBtn }) do
        b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.22)
        b.sel:SetPoint("TOPLEFT", 2, -2)
        b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
    end

    -- Level filter: works on both panels
    local filter = UI.Panel(comp, w, 30)
    filter:SetPoint("TOPLEFT", 0, -36)
    local function Label(text, anchor, gap)
        local t = Text(filter, 13, C.dim)
        if anchor then t:SetPoint("LEFT", anchor, "RIGHT", gap, 0) else t:SetPoint("LEFT", 10, 0) end
        t:SetText(text)
        return t
    end
    local function LevelBox(anchor)
        local box = UI.EditBox(filter, 44, 22)
        box:SetPoint("LEFT", anchor, "RIGHT", 8, 0)
        box:SetNumeric(true)
        box:SetMaxLetters(2)
        box:HookScript("OnTextChanged", function() view.UpdateComposition() end)
        return box
    end
    view.levelFrom = LevelBox(Label(Tr["Уровень от"]))
    view.levelTo = LevelBox(Label(Tr["до"], view.levelFrom, 8))
    local function SetLevels(from, to)
        view.levelFrom:SetText(from)
        view.levelTo:SetText(to)
        view.levelFrom:ClearFocus()
        view.levelTo:ClearFocus()
        view.UpdateComposition()
    end
    view.levelTop = UI.Button(filter, 90, 22, Tr["Только 60"], "dark")
    view.levelTop:SetPoint("LEFT", view.levelTo, "RIGHT", 12, 0)
    view.levelTop:SetScript("OnClick", function() SetLevels("60", "60") end)
    view.levelAll = UI.Button(filter, 100, 22, Tr["Все уровни"], "dark")
    view.levelAll:SetPoint("LEFT", view.levelTop, "RIGHT", 6, 0)
    view.levelAll:SetScript("OnClick", function() SetLevels("", "") end)

    -- Class, role, time in the game, favourites (the level has its own row above)
    view.compFilter = UI.MemberFilter(comp, function() view.UpdateComposition() end, true)
    view.compFilter:SetPoint("TOPLEFT", 0, -72)

    local pw = math.floor((w - 8) / 2)
    local ph = h - 38 - 104
    local lp = UI.Panel(comp, pw, ph)
    lp:SetPoint("TOPLEFT", 0, -104)
    UI.PanelHeader(lp, "chart", Tr["Уровни"])
    local rp = UI.Panel(comp, w - pw - 8, ph)
    rp:SetPoint("TOPLEFT", pw + 8, -104)
    UI.PanelHeader(rp, "person", Tr["Классы"])
    view.classSort = "most"
    view.classSortPick = UI.Dropdown(rp, 160, 22, function(v)
        view.classSort = v
        view.UpdateComposition()
    end)
    view.classSortPick:SetPoint("TOPRIGHT", -10, -8)
    view.classSortPick:SetItems({
        { value = "most", text = Tr["Сначала больше"] },
        { value = "least", text = Tr["Сначала меньше"] },
        { value = "name", text = Tr["По алфавиту"] },
    })
    view.classSortPick:SetValue(view.classSort)

    local step = math.min(46, math.floor((ph - 50) / (#CLASSES + 1)))
    view.levelRows, view.classRows, view.classStep = {}, {}, step
    for i, r in ipairs(LEVELS) do
        local label = r[1] == r[2] and (r[1] .. Tr[" уровень"]) or ("%d-%d"):format(r[1], r[2])
        view.levelRows[i] = BarRow(lp, -44 - (i - 1) * step, pw, label, { 0.30, 0.72, 0.58 })
    end
    for i, cf in ipairs(CLASSES) do
        local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cf] or cf
        view.classRows[cf] = BarRow(rp, -44 - (i - 1) * step, w - pw - 8, name, UI.ClassColor(cf))
    end
    comp:Hide()
end

-- The level range typed in the filter; an empty box means no limit.
local function LevelRange()
    local from = tonumber(view.levelFrom:GetText()) or 0
    local to = tonumber(view.levelTo:GetText()) or math.huge
    if from > to then from, to = to, from end
    return from, to
end

-- Puts the class rows in the chosen order; equal counts go by the alphabet.
local function SortClasses(byClass)
    local order = {}
    for i, cf in ipairs(CLASSES) do order[i] = cf end
    local function Name(cf) return ns.Lower(view.classRows[cf].label:GetText()) end
    table.sort(order, function(a, b)
        local na, nb = #byClass[a], #byClass[b]
        if view.classSort ~= "name" and na ~= nb then
            if view.classSort == "least" then return na < nb end
            return na > nb
        end
        local la, lb = Name(a), Name(b)
        if la ~= lb then return la < lb end
        return a < b
    end)
    for i, cf in ipairs(order) do
        local row = view.classRows[cf]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 12, -44 - (i - 1) * view.classStep)
    end
    view.classOrder = order
end

function view.UpdateComposition()
    if not view.comp or not view.classStep then return end
    local from, to = LevelRange()
    local R = ns.Roster
    view.compFilter:Refresh()
    local byLevel, byClass, total = {}, {}, 0
    for i = 1, #LEVELS do byLevel[i] = {} end
    for _, cf in ipairs(CLASSES) do byClass[cf] = {} end
    for _, m in ipairs(R.list or {}) do
        if (m.online or not view.compOnline) and m.level >= from and m.level <= to
            and view.compFilter:Match(m) then
            total = total + 1
            for i, r in ipairs(LEVELS) do
                if m.level >= r[1] and m.level <= r[2] then
                    table.insert(byLevel[i], m.name)
                    break
                end
            end
            if m.classFile and byClass[m.classFile] then table.insert(byClass[m.classFile], m.name) end
        end
    end
    for i, row in ipairs(view.levelRows) do FillBar(row, byLevel[i], total) end
    for cf, row in pairs(view.classRows) do FillBar(row, byClass[cf], total) end
    SortClasses(byClass)
    view.compSummary:SetText(IsInGuild() and ((Tr["Участников: %d   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   В игре: %d   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   |cffa39780В таблицах: %d|r"])
        :format(R.total or 0, R.online or 0, total)) or Tr["Персонаж не в гильдии."])
    view.compAll.sel:SetShown(not view.compOnline)
    view.compOnlineBtn.sel:SetShown(view.compOnline)
end

local function ShowTab(key)
    view.tab = key
    for k, b in pairs(view.tabButtons) do
        b.sel:SetShown(k == key)
        b.text:SetTextColor(UI.Unpack(k == key and C.gold or C.text))
    end
    view.Update()
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

ns.Pages.stats = {
    Build = function(page)
        UI.PageTitle(page, Tr["Статистика"])
        local w, h = page:GetWidth(), page:GetHeight()
        view.locked = UI.EmptyText(page, Tr["Статистика доступна рангам с правом «Видеть статистику гильдии». "]
            .. Tr["Права настраивает глава гильдии во вкладке «Настройки»."], -50)
        local content = CreateFrame("Frame", nil, page)
        content:SetPoint("TOPLEFT", 0, -38)
        content:SetSize(w, h - 38)
        view.content = content

        view.tabButtons = {}
        local x = 0
        for _, t in ipairs({ { "addon", Tr["Аддон"] }, { "sched", Tr["Расписание"] }, { "time", Tr["Время"] }, { "comp", Tr["Состав"] }, { "activity", Tr["Активность"] } }) do
            local b = UI.Button(page, 130, 26, t[2], "dark")
            b:SetPoint("TOPRIGHT", -x, -2)
            b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.22)
            b.sel:SetPoint("TOPLEFT", 2, -2)
            b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
            b:SetScript("OnClick", function() ShowTab(t[1]) end)
            view.tabButtons[t[1]] = b
            x = x + 136
        end
        BuildComposition(page, w, h)
        ns.StatsAddon.Build(page, w, h)
        ns.StatsTime.Build(page, w, h)
        ns.StatsSchedule.Build(page, w, h)

        -- Cards
        local cw = math.floor((w - 4 * 8) / 5)
        view.cards = {
            avg = Card(content, 0, cw, Tr["Средний онлайн"], Tr["Среднее число игроков гильдии в сети за 30 дней (по часам, когда был запущен аддон)."]),
            peak = Card(content, (cw + 8), cw, Tr["Пик онлайна"], Tr["Больше всего игроков в сети одновременно за 30 дней."]),
            joined = Card(content, (cw + 8) * 2, cw, Tr["Пришли за 30 дн."], Tr["Новые игроки гильдии."]),
            left = Card(content, (cw + 8) * 3, cw, Tr["Ушли за 30 дн."], Tr["Вышли или исключены из гильдии."]),
            raids = Card(content, (cw + 8) * 4, cw, Tr["Рейды / подз. / ПБ"],
                Tr["За 30 дней: рейды (5+ игроков гильдии), подземелья (2+) и поля боя (3+) с согильдийцами. Записываются сами."]),
        }

        -- Activity: who was in the game during the chosen period
        local strip = UI.Panel(content, w, 30)
        strip:SetPoint("TOPLEFT", 0, -70)
        local st = Text(strip, 12, C.gold)
        st:SetPoint("LEFT", 10, 0)
        st:SetText(Tr["Активность за"])
        view.period = 14
        view.periodPick = UI.Dropdown(strip, 120, 22, function(v)
            view.period = v
            view.Update()
        end)
        view.periodPick:SetPoint("LEFT", st, "RIGHT", 8, 0)
        local items = {}
        for _, p in ipairs(S.PERIODS) do items[#items + 1] = { value = p.days, text = p.text } end
        view.periodPick:SetItems(items)
        view.periodPick:SetValue(view.period)
        local function Part(x, w, title, tip)
            local b = CreateFrame("Frame", nil, strip)
            b:SetPoint("LEFT", x, 0)
            b:SetSize(w, 26)
            b:EnableMouse(true)
            b.text = Text(b, 13, C.text)
            b.text:SetPoint("LEFT")
            UI.Tooltip(b, title, tip)
            return b
        end
        local function Names(list)
            local items = {}
            for i, m in ipairs(list) do
                items[i] = { name = m.name, note = not m.online and (m.lastOnlineText or "") ~= ""
                    and (" |cffa39780" .. m.lastOnlineText .. "|r") or nil }
            end
            return UI.PlayerList(items) or Tr["Никого."]
        end
        view.seenPart = Part(280, 200, Tr["Заходили в игру"], function() return Names(view.seenList or {}) end)
        view.awayPart = Part(490, w - 500, Tr["Не заходили"], function() return Names(view.awayList or {}) end)

        -- Charts
        local chw = math.floor((w - 8) / 2)
        local chartH = 150
        local left = UI.Panel(content, chw, chartH)
        left:SetPoint("TOPLEFT", 0, -106)
        local t1 = Text(left, 13, C.gold)
        t1:SetPoint("TOPLEFT", 10, -8)
        t1:SetText(Tr["Средний онлайн по дням"])
        view.dayChart = Chart(left, chw - 20, chartH - 40, S.DAYS, function(item)
            view.day = view.day ~= item.key and item.key or nil
            view.Update()
        end)
        view.dayChart:SetPoint("BOTTOMLEFT", 10, 6)
        local right = UI.Panel(content, w - chw - 8, chartH)
        right:SetPoint("TOPLEFT", chw + 8, -106)
        local t2 = Text(right, 13, C.gold)
        t2:SetPoint("TOPLEFT", 10, -8)
        view.hourTitle = t2
        view.dayReset = UI.Button(right, 90, 20, Tr["За 30 дней"], "dark")
        view.dayReset:SetPoint("TOPRIGHT", -8, -5)
        view.dayReset:SetScript("OnClick", function()
            view.day = nil
            view.Update()
        end)
        view.hourChart = Chart(right, w - chw - 28, chartH - 40, 24)
        view.hourChart:SetPoint("BOTTOMLEFT", 10, 6)
        view.chartNote = Text(content, 11, C.dim)
        view.chartNote:SetPoint("TOPLEFT", 4, -106 - chartH - 6)

        -- Attendance table
        view.filter = UI.MemberFilter(content, function()
            view.table.offset = 0
            view.Update()
        end)
        view.filter:SetPoint("TOPLEFT", 0, -106 - chartH - 24)
        local top = -106 - chartH - 24 - 30
        local bh = h - 38 + top
        local tw = math.floor(w * 0.68)
        local tp = UI.Panel(content, tw, bh)
        tp:SetPoint("TOPLEFT", 0, top)
        local t3 = Text(tp, 13, C.gold)
        t3:SetPoint("TOPLEFT", 10, -8)
        t3:SetText(Tr["Посещаемость за 30 дней"])
        view.tableNote = Text(tp, 11, C.dim)
        view.tableNote:SetPoint("TOPRIGHT", -10, -9)
        for _, col in ipairs(COLUMNS) do
            local b = CreateFrame("Button", nil, tp)
            b:SetPoint("TOPLEFT", 8 + col.x, -28)
            b:SetSize(col.w, 16)
            b.text = Text(b, 11, C.gold)
            b.text:SetPoint("LEFT")
            b.text:SetText(col.text)
            b:SetScript("OnClick", function()
                view.sort = col.key
                view.Update()
            end)
            UI.Tooltip(b, col.text, (col.tip and (col.tip .. "\n") or "") .. Tr["Нажмите, чтобы отсортировать."])
        end
        local rows = math.max(3, math.floor((bh - 50) / 20))
        view.table = UI.ScrollList(tp, rows, 20, function(row)
            row.cells = {}
            for _, col in ipairs(COLUMNS) do
                local t = Text(row, 12, C.text)
                t:SetPoint("LEFT", col.x, 0)
                t:SetWidth(col.w)
                t:SetWordWrap(false)
                row.cells[col.key] = t
            end
            UI.Tooltip(row, function(self) return self.item and self.item.name end, function(self)
                local r = self.item
                if not r then return nil end
                return ns.Playtime.Describe(r.m) .. "\n" .. (r.m.online and (Tr["Сейчас: "] .. r.m.zone)
                    or (Tr["Был в сети: "] .. (r.m.lastOnlineText or "?"))) .. "\n|cff999999" .. ns.Playtime.NOTE .. "|r"
            end)
        end, function(row, r)
            local m = r.m
            local color = UI.ClassColor(m.classFile)
            row.cells.name:SetText(r.name .. ns.Officer.Mark(r.name))
            row.cells.name:SetTextColor(UI.Unpack(color))
            row.cells.level:SetText(m.level)
            row.cells.online:SetText(ns.Playtime.PlayedText(m))
            for _, k in ipairs({ "raid", "party", "pvp" }) do
                row.cells[k]:SetText(r[k] > 0 and r[k] or "|cff6a6255—|r")
            end
            row.cells.Y:SetText(r.Y > 0 and ("|cff59eb4d" .. r.Y .. "|r") or "|cff6a6255—|r")
            row.cells.L:SetText(r.L > 0 and ("|cffffcc2e" .. r.L .. "|r") or "|cff6a6255—|r")
            row.cells.N:SetText(r.N > 0 and ("|cfff24030" .. r.N .. "|r") or "|cff6a6255—|r")
            row.cells.silent:SetText(r.silent > 0 and r.silent or "|cff6a6255—|r")
        end)
        view.table:SetPoint("TOPLEFT", 6, -46)
        view.table:SetPoint("RIGHT", -6, 0)

        -- Joined / left
        local rp = UI.Panel(content, w - tw - 8, bh)
        rp:SetPoint("TOPLEFT", tw + 8, top)
        local t4 = Text(rp, 13, C.gold)
        t4:SetPoint("TOPLEFT", 10, -8)
        t4:SetText(Tr["Пришли и ушли"])
        local crows = math.max(3, math.floor((bh - 34) / 20))
        view.changes = UI.ScrollList(rp, crows, 20, function(row)
            row.text = Text(row, 12, C.text)
            row.text:SetPoint("LEFT", 6, 0)
            row.text:SetPoint("RIGHT", -50, 0)
            row.text:SetWordWrap(false)
            row.when = Text(row, 11, C.dim)
            row.when:SetPoint("RIGHT", -4, 0)
        end, function(row, item)
            row.text:SetText((item.joined and "|cff59eb4d+|r " or "|cfff24030-|r ") .. item.name)
            row.when:SetText(Short(item.t))
        end)
        view.changes:SetPoint("TOPLEFT", 4, -30)
        view.changes:SetPoint("RIGHT", -4, 0)
        view.changesEmpty = UI.EmptyText(rp, Tr["Пока никого: изменения состава записываются с момента установки аддона."], -32)

        ShowTab("activity")
    end,
    OnShow = function() view.Update() end,
}

local function Changed(coll)
    if coll and coll ~= S.ONLINE and coll ~= S.MEMBERS and coll ~= S.RAIDS and coll ~= ns.Playtime.COLL and coll ~= ns.Playtime.ALL and coll ~= ns.Playtime.PLAYED
        and coll ~= ns.Events.SIGNUP and coll ~= ns.Events.COLL and coll ~= ns.Roles.COLL and coll ~= ns.Schedule.COLL
        and coll ~= ns.Officer.FAV and coll ~= ns.Officer.NOTE then
        return
    end
    if ns.IsPageShown("stats") then view.Update() end
end
ns.Listen("SYNC_CHANGED", Changed)
ns.Listen("PERMS", function() Changed() end)
ns.Listen("ROSTER", function() Changed() end)

ns.StatsView = view -- for debugging
