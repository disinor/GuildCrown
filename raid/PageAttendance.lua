-- GuildCrown: the "Посещаемость" and "История" tabs of the Рейды page.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local A = ns.Attendance
local H = ns.RaidHistory

ns.RaidTabs = ns.RaidTabs or {}

local function Colored(text, color)
    return ("|c%s%s|r"):format(UI.Hex(color), text)
end

local function PctColor(v)
    if not v then return C.faint end
    if v >= 0.8 then return C.green elseif v >= 0.5 then return C.yellow end
    return C.red
end

---------------------------------------------------------------------------
-- Period picker shared by both tabs: dropdown + "own period" boxes
---------------------------------------------------------------------------

-- "05.12", "5.12.2026" -> time at 00:00 (or 23:59:59 with endOfDay).
local function ParseDay(s, endOfDay)
    local d, m, y = (s or ""):match("^%s*(%d%d?)%.(%d%d?)%.?(%d*)%s*$")
    d, m = tonumber(d), tonumber(m)
    if not d or not m or d < 1 or d > 31 or m < 1 or m > 12 then return nil end
    y = tonumber(y) or date("*t").year
    if y < 100 then y = y + 2000 end
    if endOfDay then return time({ year = y, month = m, day = d, hour = 23, min = 59, sec = 59 }) end
    return time({ year = y, month = m, day = d, hour = 0 })
end

local function PeriodPicker(parent, onChange)
    local p = { days = 30 }
    local items = {}
    for _, per in ipairs(A.PERIODS) do items[#items + 1] = { value = per.days, text = per.text } end
    items[#items + 1] = { value = -1, text = Tr["Свой период"] }
    p.drop = UI.Dropdown(parent, 140, 26, function(v)
        p.days = v
        p.from:SetShown(v == -1)
        p.to:SetShown(v == -1)
        p.dash:SetShown(v == -1)
        onChange()
    end)
    p.drop:SetItems(items)
    p.drop:SetValue(30)
    p.from = UI.EditBox(parent, 80, 26, Tr["дд.мм"])
    p.from:SetPoint("LEFT", p.drop, "RIGHT", 6, 0)
    p.dash = Text(parent, 13, C.dim)
    p.dash:SetPoint("LEFT", p.from, "RIGHT", 4, 0)
    p.dash:SetText("—")
    p.to = UI.EditBox(parent, 80, 26, Tr["дд.мм"])
    p.to:SetPoint("LEFT", p.dash, "RIGHT", 4, 0)
    for _, box in ipairs({ p.from, p.to }) do
        box:Hide()
        box:SetScript("OnEnterPressed", function(self) self:ClearFocus() onChange() end)
        box:SetScript("OnEditFocusLost", function() onChange() end)
    end
    p.dash:Hide()
    -- from, to, text; nil from when the own period is not filled in right.
    function p:Range()
        if self.days ~= -1 then
            local from, to = A.Range(self.days)
            for _, per in ipairs(A.PERIODS) do if per.days == self.days then return from, to, per.text end end
            return from, to, ""
        end
        local from, to = ParseDay(self.from:GetText()), ParseDay(self.to:GetText(), true)
        if self.to:GetText():match("^%s*$") then to = math.huge end
        if not from or not to or from > to then return nil end
        return from, to, ("%s - %s"):format(date("%d.%m.%Y", from), to == math.huge and Tr["сегодня"] or date("%d.%m.%Y", to))
    end
    return p
end

---------------------------------------------------------------------------
-- Attendance
---------------------------------------------------------------------------

local att = { sort = "raidPct", desc = true }

local COLUMNS = {
    { key = "name", text = Tr["Игрок"], x = 8, w = 180 },
    { key = "raids", text = Tr["Рейды"], x = 190, w = 60, tip = Tr["Посещено из рейдов, которые касались игрока: был, стоял в резерве или состоит в статике рейда."] },
    { key = "raidPct", text = Tr["% рейдов"], x = 252, w = 70, tip = Tr["Доля рейдов, где игрок пробыл не меньше порога из правил."] },
    { key = "timePct", text = Tr["% времени"], x = 324, w = 76, tip = Tr["Доля времени рейдов, которое игрок был в рейде."] },
    { key = "bossPct", text = Tr["% боссов"], x = 402, w = 70, tip = Tr["Доля убитых боссов, при которых игрок был в рейде."] },
    { key = "late", text = Tr["Опозд."], x = 474, w = 56, tip = Tr["Сколько раз пришёл позже допустимого."] },
    { key = "early", text = Tr["Раньше"], x = 532, w = 56, tip = Tr["Сколько раз ушёл раньше конца рейда."] },
    { key = "bench", text = Tr["Резерв"], x = 590, w = 56, tip = Tr["Сколько раз стоял в резерве."] },
    { key = "excused", text = Tr["Уваж."], x = 648, w = 50, tip = Tr["Пропуски по уважительной причине: в процентах не учитываются."] },
}

local function Status(text, good)
    att.status:SetText(text or "")
    att.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

local function SortRows(rows)
    local key, desc = att.sort, att.desc
    table.sort(rows, function(a, b)
        local va, vb
        if key == "raids" then va, vb = a.attended, b.attended else va, vb = a[key], b[key] end
        if key == "name" then
            if desc then return a.name > b.name end
            return a.name < b.name
        end
        va, vb = va or -1, vb or -1
        if va ~= vb then
            if desc then return va > vb end
            return va < vb
        end
        return a.name < b.name
    end)
end

local function FillAtt(row, p)
    row.p = p
    local m = ns.Roster.Get(p.name)
    row.cells.name:SetText(p.name)
    row.cells.name:SetTextColor(UI.Unpack(m and UI.ClassColor(m.classFile) or C.dim))
    row.cells.raids:SetText(p.attended .. "/" .. p.raids)
    for _, key in ipairs({ "raidPct", "timePct", "bossPct" }) do
        row.cells[key]:SetText(H.Pct(p[key]))
        row.cells[key]:SetTextColor(UI.Unpack(PctColor(p[key])))
    end
    for _, key in ipairs({ "late", "early", "bench", "excused" }) do
        row.cells[key]:SetText(p[key] > 0 and p[key] or "-")
        row.cells[key]:SetTextColor(UI.Unpack(p[key] > 0 and C.text or C.faint))
    end
end

local function UpdateHeaders()
    for _, col in ipairs(COLUMNS) do
        local mark = att.sort == col.key and (att.desc and " v" or " ^") or ""
        att.headers[col.key].text:SetText(col.text .. mark)
    end
end

function att.Refresh()
    if not att.list then return end
    local from, to, label = att.period:Range()
    if not from then
        att.list:SetItems({})
        att.summary:SetText(Tr["Укажите период: с какого и по какое число, например 01.12 и 20.12."])
        return
    end
    local rows, count = A.Summary(from, to)
    local all = A.CanSeeAll()
    if not all then
        local mine = {}
        for _, p in ipairs(rows) do if p.name == ns.PlayerName() then mine[1] = p end end
        rows = mine
    elseif att.onlyGuild then
        local members = {}
        for _, p in ipairs(rows) do if ns.Roster.IsMember(p.name) then members[#members + 1] = p end end
        rows = members
    end
    SortRows(rows)
    att.rows, att.count, att.label = rows, count, label
    att.search:SetShown(all)
    local found = all and att.search:Filter(rows) or rows
    att.list:SetItems(found)
    att.empty:SetShown(#found == 0)
    att.empty:SetText(count == 0 and Tr["За этот период завершённых рейдов нет."]
        or #rows > 0 and Tr["Никого не найдено."] or Tr["Нет игроков для показа."])
    local r = A.Rules()
    att.summary:SetText((Tr["Рейдов: %d.  Рейд засчитан, если игрок был в нём от %d%% времени; опоздание - позже %d мин; "]
        .. Tr["резерв %s."]):format(count, r.share, r.late, r.bench and Tr["засчитывается"] or Tr["не засчитывается"])
        .. (all and "" or Tr["  Вы видите только свою посещаемость."]))
    att.rulesBtn:SetShown(A.CanEditRules())
    att.guildBtn:SetShown(all)
    UpdateHeaders()
end

local function RulesFrame(parent)
    local f = UI.Panel(parent, 420, 260)
    f:SetPoint("TOP", 0, -70)
    f:SetFrameLevel(parent:GetFrameLevel() + 40)
    f:EnableMouse(true)
    UI.PanelHeader(f, "gear", Tr["Правила посещаемости"])
    local rules = {}
    local function Row(y, label, items, key)
        local t = Text(f, 13, C.dim)
        t:SetPoint("TOPLEFT", 16, y - 5)
        t:SetText(label)
        local d = UI.Dropdown(f, 110, 26, function(v) rules[key] = v end)
        d:SetPoint("TOPRIGHT", -16, y)
        d:SetItems(items)
        return d
    end
    local function Items(list, suffix)
        local out = {}
        for _, v in ipairs(list) do out[#out + 1] = { value = v, text = v .. suffix } end
        return out
    end
    local share = Row(-50, Tr["Рейд засчитан от доли времени"], Items({ 10, 25, 50, 75, 90, 100 }, "%"), "share")
    local late = Row(-84, Tr["Опоздание - позже начала на"], Items({ 0, 5, 10, 15, 20, 30, 45, 60 }, Tr[" мин"]), "late")
    local early = Row(-118, Tr["Ранний уход - раньше конца на"], Items({ 0, 5, 10, 15, 20, 30, 45, 60 }, Tr[" мин"]), "early")
    local function Check(y, label, key)
        local c = UI.Check(f, 20, function(v) rules[key] = v end)
        c:SetPoint("TOPLEFT", 16, y)
        local t = Text(f, 13, C.text)
        t:SetPoint("LEFT", c, "RIGHT", 8, 0)
        t:SetText(label)
        return c
    end
    local bench = Check(-154, Tr["Резерв засчитывается как присутствие"], "bench")
    local excused = Check(-180, Tr["Уважительные пропуски не учитываются"], "excused")
    local save = UI.Button(f, 150, 28, Tr["Сохранить"], "green", "check")
    save:SetPoint("BOTTOMLEFT", 16, 14)
    local close = UI.Button(f, 120, 28, Tr["Отмена"], "dark", "close")
    close:SetPoint("LEFT", save, "RIGHT", 8, 0)
    close:SetScript("OnClick", function() f:Hide() end)
    save:SetScript("OnClick", function()
        local ok, err = A.SaveRules(rules)
        f:Hide()
        if ok then Status(Tr["Правила сохранены и разосланы гильдии."], true) else Status(err or Tr["Не получилось."]) end
        att.Refresh()
    end)
    function f:Open()
        rules = A.Rules()
        share:SetValue(rules.share)
        late:SetValue(rules.late)
        early:SetValue(rules.early)
        bench:SetChecked(rules.bench)
        excused:SetChecked(rules.excused)
        self:Show()
    end
    f:Hide()
    return f
end

ns.RaidTabs.attendance = {
    Build = function(page)
        local w, h = page:GetWidth(), page:GetHeight()
        local panel = UI.Panel(page, w, h - 38)
        panel:SetPoint("TOPLEFT", 0, -38)
        att.period = PeriodPicker(panel, function() att.Refresh() end)
        att.period.drop:SetPoint("TOPLEFT", 12, -10)
        att.export = UI.Button(panel, 100, 26, Tr["Экспорт"], "dark")
        att.export:SetPoint("TOPRIGHT", -12, -10)
        att.export:SetScript("OnClick", function()
            UI.CopyWindow(Tr["Посещаемость"], H.SummaryText(att.rows or {}, att.count or 0,
                Tr["Посещаемость рейдов, "] .. (att.label or "")))
        end)
        att.rulesBtn = UI.Button(panel, 110, 26, Tr["Правила"], "dark", "gear")
        att.rulesBtn:SetPoint("RIGHT", att.export, "LEFT", -6, 0)
        att.rulesBtn:SetScript("OnClick", function() att.rules:Open() end)
        att.guildBtn = UI.Button(panel, 150, 26, Tr["Только гильдия"], "dark")
        att.guildBtn:SetPoint("RIGHT", att.rulesBtn, "LEFT", -6, 0)
        att.onlyGuild = true
        att.guildBtn:SetScript("OnClick", function(self)
            att.onlyGuild = not att.onlyGuild
            self:SetLabel(att.onlyGuild and Tr["Только гильдия"] or Tr["Все игроки"])
            att.Refresh()
        end)
        UI.Tooltip(att.guildBtn, Tr["Кого показывать"], Tr["Только гильдия: без случайных игроков и гостей. Все игроки: все, кто был в рейдах.\nКлик: переключить."])

        att.summary = Text(panel, 11, C.dim)
        att.summary:SetPoint("TOPLEFT", 12, -44)
        att.summary:SetPoint("RIGHT", -184, 0)
        att.search = UI.NameSearch(panel, 160, 22, function()
            att.list.offset = 0
            att.Refresh()
        end)
        att.search:SetPoint("TOPRIGHT", -12, -44)
        att.summary:SetJustifyH("LEFT")
        att.summary:SetWordWrap(true)

        att.headers = {}
        for _, col in ipairs(COLUMNS) do
            local b = CreateFrame("Button", nil, panel)
            b:SetSize(col.w, 18)
            b:SetPoint("TOPLEFT", col.x, -76)
            b.text = Text(b, 11, C.gold)
            b.text:SetPoint("LEFT")
            b:SetScript("OnClick", function()
                if att.sort == col.key then att.desc = not att.desc
                else att.sort, att.desc = col.key, col.key ~= "name" end
                att.Refresh()
            end)
            if col.tip then UI.Tooltip(b, col.text, col.tip .. Tr["\nКлик: сортировать."]) end
            att.headers[col.key] = b
        end
        local rows = math.max(5, math.floor((h - 38 - 130) / 22))
        att.list = UI.ScrollList(panel, rows, 22, function(row)
            row.cells = {}
            for _, col in ipairs(COLUMNS) do
                local t = Text(row, col.key == "name" and 13 or 12, C.text)
                t:SetPoint("LEFT", col.x - 4, 0)
                t:SetWidth(col.w)
                t:SetJustifyH("LEFT")
                t:SetWordWrap(false)
                row.cells[col.key] = t
            end
            row:SetScript("OnClick", function(self)
                if self.p and ns.RaidTabs.history.ShowPlayer then ns.RaidTabs.history.ShowPlayer(self.p.name) end
            end)
            UI.Tooltip(row, function(self) return self.p and self.p.name end, function(self)
                local p = self.p
                if not p then return nil end
                return (Tr["Был в рейдах %d из %d, %s в рейде.\nБоссов: %d из %d.\nКлик: рейды игрока в истории."])
                    :format(p.attended, p.raids, H.Dur(p.sec), p.kills, p.killsTotal)
            end)
        end, FillAtt)
        att.list:SetPoint("TOPLEFT", 4, -96)
        att.list:SetPoint("RIGHT", -4, 0)
        att.empty = UI.EmptyText(panel, "", -130)
        att.status = Text(panel, 12, C.green)
        att.status:SetPoint("BOTTOMLEFT", 12, 10)
        att.rules = RulesFrame(panel)
    end,
    Refresh = function()
        Status("")
        att.Refresh()
    end,
}

---------------------------------------------------------------------------
-- History
---------------------------------------------------------------------------

local hist = { filter = {} }

local function FillHist(row, item)
    local d = item.d
    row.item = item
    local count = 0
    for _ in pairs(d.p) do count = count + 1 end
    local raid = d.m ~= 0 and ns.Data.Raid(d.m)
    row.date:SetText(date("%d.%m %H:%M", d.t0))
    row.name:SetText(d.n)
    row.zone:SetText(d.z ~= "" and ns.Data.PlaceName(d.z) or "-")
    row.dur:SetText(H.Dur(ns.Raids.Duration(d)))
    row.people:SetText(count)
    row.bosses:SetText(H.Kills(d) .. (raid and ("/" .. #raid.bosses) or ""))
    local mine = hist.filter.player
    if mine then
        local sec = ns.Raids.Presence(d, mine)
        local total = ns.Raids.Duration(d)
        local share = total > 0 and sec / total or 0
        row.mine:SetText(ns.Raids.IsExcused(d, mine) and Colored(Tr["уваж."], C.dim)
            or (sec == 0 and ns.Raids.IsBench(d, mine)) and Colored(Tr["резерв"], C.text)
            or Colored(math.floor(share * 100 + 0.5) .. "%", PctColor(share)))
    else
        row.mine:SetText("")
    end
end

local function Items(list, allText)
    local out = { { value = "", text = allText } }
    for _, v in ipairs(list) do out[#out + 1] = v end
    return out
end

local function FilterOf(v) if v == "" then return nil end return v end

function hist.Refresh()
    if not hist.list then return end
    local from, to, label = hist.period:Range()
    if not from then
        hist.list:SetItems({})
        hist.count:SetText(Tr["Укажите период."])
        return
    end
    local f = hist.filter
    -- Choices come from the raids of the period, so every one finds something.
    local inPeriod = H.List(from, to)
    local maps, statics, players, seenM, seenS, seenP = {}, {}, {}, {}, {}, {}
    for _, item in ipairs(inPeriod) do
        local d = item.d
        if not seenM[d.m] then seenM[d.m] = true maps[#maps + 1] = { value = d.m, text = d.z ~= "" and ns.Data.PlaceName(d.z) or Tr["Другое"] } end
        if d.s and not seenS[d.s] then
            seenS[d.s] = true
            local st = ns.Statics.Get(d.s)
            statics[#statics + 1] = { value = d.s, text = st and st.name or Tr["удалённый статик"] }
        end
        for _, name in ipairs(ns.Raids.People(d)) do
            if not seenP[name] then seenP[name] = true players[#players + 1] = { value = name, text = name } end
        end
    end
    if not A.CanSeeAll() then players = { { value = ns.PlayerName(), text = ns.PlayerName() } } end
    table.sort(players, function(a, b) return a.text < b.text end)
    hist.mapDrop:SetItems(Items(maps, Tr["Все рейды"]))
    hist.staticDrop:SetItems(Items(statics, Tr["Все статики"]))
    hist.playerDrop:SetItems(Items(players, Tr["Все игроки"]))
    local bosses = {}
    for _, b in ipairs(H.Bosses(inPeriod)) do bosses[#bosses + 1] = { value = b.id, text = b.name } end
    hist.bossDrop:SetItems(Items(bosses, Tr["Все боссы"]))
    hist.mapDrop:SetValue(f.map or "")
    hist.staticDrop:SetValue(f.static or "")
    hist.playerDrop:SetValue(f.player or "")
    hist.bossDrop:SetValue(f.boss or "")

    local list = H.List(from, to, f)
    hist.items, hist.label = list, label
    hist.list:SetItems(list)
    hist.mineHead:SetText(f.player and Tr["Игрок"] or "")
    hist.empty:SetShown(#list == 0)
    local total = 0
    for _, item in ipairs(list) do total = total + ns.Raids.Duration(item.d) end
    hist.count:SetText((Tr["Рейдов: %d, в сумме %s."]):format(#list, H.Dur(total)))
end

ns.RaidTabs.history = {
    Build = function(page)
        local w, h = page:GetWidth(), page:GetHeight()
        local panel = UI.Panel(page, w, h - 38)
        panel:SetPoint("TOPLEFT", 0, -38)
        hist.period = PeriodPicker(panel, function() hist.Refresh() end)
        hist.period.drop:SetPoint("TOPLEFT", 12, -10)
        local function Filter(key, width)
            return UI.Dropdown(panel, width, 26, function(v)
                hist.filter[key] = FilterOf(v)
                hist.Refresh()
            end)
        end
        hist.mapDrop = Filter("map", 170)
        hist.mapDrop:SetPoint("TOPLEFT", 12, -42)
        hist.staticDrop = Filter("static", 150)
        hist.staticDrop:SetPoint("LEFT", hist.mapDrop, "RIGHT", 6, 0)
        hist.playerDrop = Filter("player", 170)
        hist.playerDrop:SetPoint("LEFT", hist.staticDrop, "RIGHT", 6, 0)
        hist.bossDrop = Filter("boss", 170)
        hist.bossDrop:SetPoint("LEFT", hist.playerDrop, "RIGHT", 6, 0)
        hist.export = UI.Button(panel, 100, 26, Tr["Экспорт"], "dark")
        hist.export:SetPoint("TOPRIGHT", -12, -10)
        hist.export:SetScript("OnClick", function()
            local title = Tr["Журнал рейдов, "] .. (hist.label or "")
            if hist.filter.player then title = title .. Tr[", игрок "] .. hist.filter.player end
            UI.CopyWindow(Tr["Журнал рейдов"], H.ListText(hist.items or {}, title))
        end)
        hist.reset = UI.Button(panel, 130, 26, Tr["Сбросить"], "dark", "refresh")
        hist.reset:SetPoint("RIGHT", hist.export, "LEFT", -6, 0)
        hist.reset:SetScript("OnClick", function()
            hist.filter = {}
            hist.Refresh()
        end)

        local cols = { { Tr["Дата"], 8 }, { Tr["Название"], 96 }, { Tr["Рейд"], 290 }, { Tr["Длит."], 430 }, { Tr["Игроков"], 520 },
            { Tr["Боссы"], 586 } }
        for _, c in ipairs(cols) do
            local t = Text(panel, 11, C.gold)
            t:SetPoint("TOPLEFT", c[2], -80)
            t:SetText(c[1])
        end
        hist.mineHead = Text(panel, 11, C.gold)
        hist.mineHead:SetPoint("TOPLEFT", 650, -80)
        local rows = math.max(5, math.floor((h - 38 - 136) / 24))
        hist.list = UI.ScrollList(panel, rows, 24, function(row)
            local function Cell(x, width, size, color)
                local t = Text(row, size or 12, color or C.text)
                t:SetPoint("LEFT", x - 4, 0)
                t:SetWidth(width)
                t:SetJustifyH("LEFT")
                t:SetWordWrap(false)
                return t
            end
            row.date = Cell(8, 86, 12, C.dim)
            row.name = Cell(96, 190, 13, C.gold)
            row.zone = Cell(290, 136)
            row.dur = Cell(430, 88)
            row.people = Cell(520, 60)
            row.bosses = Cell(586, 60)
            row.mine = Cell(650, 60)
            row:SetScript("OnClick", function(self)
                if self.item then ns.RaidsView.OpenRaid(self.item.id) end
            end)
            UI.Tooltip(row, function(self) return self.item and self.item.d.n end, function(self)
                if not self.item then return nil end
                local d = self.item.d
                return (Tr["Лидер: %s\n%s - %s\nКлик: открыть карточку рейда."]):format(UI.ColorName(d.lead),
                    date("%d.%m.%Y %H:%M", d.t0), date("%H:%M", d.t1))
            end)
        end, FillHist)
        hist.list:SetPoint("TOPLEFT", 4, -100)
        hist.list:SetPoint("RIGHT", -4, 0)
        hist.empty = UI.EmptyText(panel, Tr["Рейдов по этим условиям нет."], -140)
        hist.count = Text(panel, 12, C.dim)
        hist.count:SetPoint("BOTTOMLEFT", 12, 10)
    end,
    Refresh = function() hist.Refresh() end,
    -- From the attendance table: this player's raids over the same period.
    ShowPlayer = function(name)
        hist.filter = { player = name }
        if hist.period and att.period then
            hist.period.drop:SetValue(att.period.days)
            hist.period.days = att.period.days
            hist.period.from:SetText(att.period.from:GetText())
            hist.period.to:SetText(att.period.to:GetText())
            for _, box in ipairs({ hist.period.from, hist.period.to, hist.period.dash }) do
                box:SetShown(att.period.days == -1)
            end
        end
        ns.RaidsView.ShowTab("history")
    end,
}

ns.RaidAttView, ns.RaidHistView = att, hist -- for debugging
