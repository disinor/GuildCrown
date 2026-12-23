-- GuildCrown: "Статистика" > "Расписание": how many members can raid at each hour of
-- the week, and who plays when. Officers fill in the answers of others here too.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local S = ns.Schedule

local V = { sort = "filled" }
ns.StatsSchedule = V

local ROW_H = 22
local CELL_H = 20
local LEFT = 40
local NONE = "|cff6a6255—|r"
local COLS = {
    { key = "name", text = Tr["Игрок"], x = 6, w = 170 },
    { key = "level", text = Tr["Ур."], x = 182, w = 30 },
    { key = "role", text = Tr["Роль"], x = 218, w = 70 },
    { key = "a", text = Tr["Играет"], x = 294, w = 110 },
    { key = "days", text = Tr["Дни РТ"], x = 410, w = 160 },
    { key = "r", text = Tr["Время РТ"], x = 576, w = 110 },
    { key = "filled", text = Tr["Кто заполнил"], x = 692, w = 250 },
}

local function DayCount(t)
    local n = 0
    for _ in pairs(t.days) do n = n + 1 end
    return n
end

local ROLE_ORDER = { T = 1, H = 2, D = 3 }
-- What a column is sorted by, the smallest first; those who did not answer go last.
local SORT = {
    level = function(i) return -i.m.level end,
    role = function(i) return ROLE_ORDER[i.role] or 4 end,
    a = function(i) return i.t and i.t.a or 99 end,
    days = function(i) return i.t and -DayCount(i.t) or 99 end,
    r = function(i) return i.t and i.t.r or 99 end,
    filled = function(i) return i.t and 0 or 1 end,
}

function V.Update()
    if not V.list then return end
    V.filter:Refresh()
    local items, counts, filled, total = {}, {}, 0, 0
    for day = 1, 7 do counts[day] = {} end
    for _, m in ipairs(ns.Roster.list) do
        if V.filter:Match(m) then
            local t, by, at = S.Get(m.name)
            total = total + 1
            if t then filled = filled + 1 end
            for hour = 0, t and t.r and 23 or -1 do
                for day = 1, 7 do
                    if S.Raids(t, day, hour) then 
                        counts[day][hour] = counts[day][hour] or {}
                        table.insert(counts[day][hour], m.name)
                    end
                end
            end
            if V.when:Match(m.name) then
                items[#items + 1] = { m = m, name = m.name, t = t, by = by, at = at, role = ns.Roles.Get(m) }
            end
        end
    end

    local most, bestDay, bestHour = 0, nil, nil
    for day = 1, 7 do
        for hour = 0, 23 do
            local n = counts[day][hour] and #counts[day][hour] or 0
            if n > most then most, bestDay, bestHour = n, day, hour end
        end
    end
    local pickedDay, pickedHour = V.when.day.value, V.when.hour.value
    for day = 1, 7 do
        for hour = 0, 23 do
            local cell, names = V.cells[day][hour], counts[day][hour] or {}
            local n = #names
            cell.n, cell.names = n, names
            cell.text:SetText(n > 0 and n or "")
            cell.fill:SetVertexColor(1, 0.72, 0.2, n > 0 and 0.12 + 0.6 * n / most or 0.03)
            cell.sel:SetShown(pickedDay == day and pickedHour == hour)
        end
    end
    V.summary:SetText((Tr["Время указали: %d из %d."]):format(filled, total) .. (bestDay
        and "  " .. (Tr["Удобнее всего для рейда: %s, %d:00 — игроков: %d."]):format(S.DAYS[bestDay], bestHour, most) or ""))

    local value = SORT[V.sort]
    table.sort(items, function(a, b)
        if value then
            local va, vb = value(a), value(b)
            if va ~= vb then return va < vb end
        end
        return a.name < b.name
    end)
    items = V.search:Filter(items)
    V.list:SetItems(items)
    V.empty:SetShown(#items == 0)
    V.shown:SetText((Tr["Показано: %d"]):format(#items))
    for _, h in ipairs(V.headers) do h.text:SetTextColor(UI.Unpack(h.key == V.sort and C.text or C.gold)) end
end

local function Changed()
    V.list.offset = 0
    V.Update()
end

local function BuildGrid(p, w)
    local cw = math.floor((w - LEFT - 16) / 24)
    for hour = 0, 23 do
        local t = Text(p, 10, C.dim)
        t:SetPoint("TOP", p, "TOPLEFT", LEFT + hour * cw + cw / 2, -8)
        t:SetText(hour)
    end
    V.cells = {}
    for day, name in ipairs(S.DAYS) do
        local y = -22 - (day - 1) * CELL_H
        local t = Text(p, 12, C.gold)
        t:SetPoint("TOPLEFT", 12, y - 3)
        t:SetText(name)
        V.cells[day] = {}
        for hour = 0, 23 do
            local c = CreateFrame("Button", nil, p)
            c:SetPoint("TOPLEFT", LEFT + hour * cw, y)
            c:SetSize(cw - 2, CELL_H - 2)
            c.fill = UI.Solid(c, "BACKGROUND", 1, 0.72, 0.2, 0.03)
            c.fill:SetAllPoints()
            UI.Solid(c, "HIGHLIGHT", 1, 0.9, 0.7, 0.15):SetAllPoints()
            c.text = Text(c, 11, C.text)
            c.text:SetPoint("CENTER")
            c.sel = CreateFrame("Frame", nil, c)
            c.sel:SetAllPoints()
            UI.Border(c.sel, C.gold[1], C.gold[2], C.gold[3], 1, 0)
            c.sel:Hide()
            c:SetScript("OnClick", function()
                if V.when.day.value == day and V.when.hour.value == hour then V.when:SetSlot() else V.when:SetSlot(day, hour) end
                Changed()
            end)
            UI.Tooltip(c, ("%s, %02d:00"):format(name, hour), function(self)
                return (Tr["Могут прийти в рейд: %d"]):format(self.n or 0)
                    .. (self.n and self.n > 0 and ("\n" .. UI.PlayerList(self.names)) or "") .. Tr["\n|cff999999Клик — показать их в списке, ещё клик — снова всех|r"]
            end)
            V.cells[day][hour] = c
        end
    end
end

function V.Build(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, -38)
    f:SetSize(w, h - 38)
    V.frame = f

    V.filter = UI.MemberFilter(f, Changed)
    V.filter:SetPoint("TOPLEFT")
    V.summary = Text(f, 13, C.text)
    V.summary:SetPoint("TOPLEFT", 4, -34)
    local gridH = 22 + 7 * CELL_H + 8
    local grid = UI.Panel(f, w, gridH)
    grid:SetPoint("TOPLEFT", 0, -56)
    BuildGrid(grid, w)

    local y = -56 - gridH - 8
    V.when = UI.ScheduleFilter(f, Changed)
    V.when:SetPoint("TOPLEFT", 0, y)
    V.filter.extra = V.when -- "Сбросить" clears it too
    V.search = UI.NameSearch(f, 200, 24, Changed)
    V.search:SetPoint("LEFT", V.when, "RIGHT", 14, 0)
    V.shown = Text(f, 11, C.dim)
    V.shown:SetPoint("TOPRIGHT", -4, y - 7)

    local top = -y + 32
    local lh = h - 38 - top
    local p = UI.Panel(f, w, lh)
    p:SetPoint("TOPLEFT", 0, -top)
    V.headers = {}
    for _, col in ipairs(COLS) do
        local b = CreateFrame("Button", nil, p)
        b.key = col.key
        b:SetPoint("TOPLEFT", 6 + col.x, -8)
        b:SetSize(col.w, 16)
        b.text = Text(b, 11, C.gold)
        b.text:SetPoint("LEFT")
        b.text:SetText(col.text)
        b:SetScript("OnClick", function()
            V.sort = col.key
            Changed()
        end)
        UI.Tooltip(b, col.text, Tr["Нажмите, чтобы отсортировать."])
        V.headers[#V.headers + 1] = b
    end
    V.list = UI.ScrollList(p, math.max(3, math.floor((lh - 34) / ROW_H)), ROW_H, function(row)
        row.cells = {}
        for _, col in ipairs(COLS) do
            local t = Text(row, 12, C.text)
            t:SetPoint("LEFT", col.x, 0)
            t:SetWidth(col.w)
            t:SetWordWrap(false)
            row.cells[col.key] = t
        end
        row:SetScript("OnClick", function(self)
            if self.item and S.CanSet(self.item.name) then ns.ScheduleForm.Open(self.item.name) end
        end)
        UI.Tooltip(row, function(self) return self.item and self.item.name end, function(self)
            if not self.item then return nil end
            return (S.Text(self.item.name) or Tr["Время игры не указано"])
                .. (S.CanSet(self.item.name) and Tr["\n|cff999999Клик — заполнить или изменить|r"] or "")
        end)
    end, function(row, item)
        local m, c, t = item.m, row.cells, item.t
        c.name:SetText(m.name .. ns.Officer.Mark(m.name))
        c.name:SetTextColor(UI.Unpack(UI.ClassColor(m.classFile)))
        c.level:SetText(m.level)
        c.role:SetText(item.role and ns.Statics.ROLE_NAMES[item.role] or NONE)
        c.role:SetTextColor(UI.Unpack(item.role and ns.Roles.COLORS[item.role] or C.faint))
        c.a:SetText(t and S.HoursText(t.a, t.b) or NONE)
        c.days:SetText(t and (t.r and S.DaysText(t) or Tr["не ходит"]) or NONE)
        c.r:SetText(t and t.r and S.HoursText(t.r, t.s) or NONE)
        c.filled:SetText(t and ("%s, %s"):format(item.by == m.name and Tr["сам игрок"] or item.by, date("%d.%m.%y", item.at)) or NONE)
        c.filled:SetTextColor(UI.Unpack(C.dim))
    end)
    V.list:SetPoint("TOPLEFT", 6, -28)
    V.list:SetPoint("RIGHT", -6, 0)
    V.empty = UI.EmptyText(p, Tr["Таких игроков нет."], -34)
    f:Hide()
end
