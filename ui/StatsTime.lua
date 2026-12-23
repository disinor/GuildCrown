-- GuildCrown: "Статистика" > "Время": the whole time played (/played, players
-- with the addon) next to the time recorded by watching who comes and goes.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local P = ns.Playtime

local V = { sort = "rec" }
ns.StatsTime = V

local ROW_H = 22
local NONE = "|cff6a6255—|r"
local COLS = {
    { key = "name", text = Tr["Игрок"], x = 6, w = 160 },
    { key = "level", text = Tr["Ур."], x = 172, w = 28 },
    { key = "played", text = Tr["Всего (/played)"], x = 206, w = 110, tip = P.PLAYED_NOTE },
    { key = "rec", text = Tr["Записано"], x = 322, w = 90, tip = P.RECORDED_NOTE },
    { key = "today", text = Tr["Сегодня"], x = 418, w = 72, tip = Tr["Записано за сегодня (сутки считаются по UTC)."] },
    { key = "week", text = Tr["7 дней"], x = 496, w = 66, tip = Tr["Записано за последние 7 дней."] },
    { key = "month", text = Tr["30 дней"], x = 568, w = 66, tip = Tr["Записано за последние 30 дней."] },
    { key = "seen", text = Tr["Был в игре"], x = 640, w = 100 },
}

function V.Update()
    if not V.list then return end
    local needle = ns.Lower(V.search:GetText() or "")
    local items = {}
    V.filter:Refresh()
    for _, m in ipairs(ns.Roster.list) do
        if V.filter:Match(m) and (m.online or not V.online.checked) and (needle == "" or ns.Lower(m.name):find(needle, 1, true)) then
            local r = P.Get(m)
            items[#items + 1] = {
                m = m, name = m.name, level = m.level, played = P.Played(m) or -1, rec = P.Recorded(m) or -1,
                today = r and r.today or 0, week = r and r.week or 0, month = r and r.month or 0,
                seen = m.online and 0 or -(m.lastOnlineDays or 0) - 0.001, -- the latest first
            }
        end
    end
    local key = V.sort
    table.sort(items, function(a, b)
        if key ~= "name" and a[key] ~= b[key] then return a[key] > b[key] end
        return a.name < b.name
    end)
    V.list:SetItems(items)
    V.empty:SetShown(#items == 0)
    for _, h in ipairs(V.headers) do h.text:SetTextColor(UI.Unpack(h.key == key and C.text or C.gold)) end
    V.shown:SetText((Tr["Показано: %d"]):format(#items))
    local since = P.Since()
    V.note:SetText(since and (Tr["Запись идёт с %s. Время идёт в счёт, пока в игре есть хоть один человек с GuildCrown."]):format(since)
        or Tr["Записей пока нет: они появятся, пока кто-то с GuildCrown в игре."])
end

function V.Build(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, -38)
    f:SetSize(w, h - 38)
    V.frame = f

    V.search = UI.EditBox(f, 200, 26, Tr["Поиск по имени"])
    V.search:SetPoint("TOPLEFT")
    V.search:HookScript("OnTextChanged", function() V.Update() end)
    V.online = UI.Check(f, 18, function() V.Update() end)
    V.online:SetPoint("LEFT", V.search, "RIGHT", 16, 0)
    local label = Text(f, 13, C.text)
    label:SetPoint("LEFT", V.online, "RIGHT", 8, 0)
    label:SetText(Tr["Только в сети"])
    V.shown = Text(f, 11, C.dim)
    V.shown:SetPoint("TOPRIGHT", -4, -8)

    V.filter = UI.MemberFilter(f, function()
        V.list.offset = 0
        V.Update()
    end)
    V.filter:SetPoint("TOPLEFT", 0, -34)

    local lh = h - 38 - 66 - 20
    local p = UI.Panel(f, w, lh)
    p:SetPoint("TOPLEFT", 0, -66)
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
            V.list.offset = 0
            V.Update()
        end)
        UI.Tooltip(b, col.text, (col.tip and (col.tip .. "\n") or "") .. Tr["Нажмите, чтобы отсортировать."])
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
        UI.Tooltip(row, function(self) return self.item and self.item.name end,
            function(self) return self.item and P.Describe(self.item.m) end)
    end, function(row, item)
        local m, c = item.m, row.cells
        c.name:SetText(m.name .. ns.Officer.Mark(m.name))
        c.name:SetTextColor(UI.Unpack(UI.ClassColor(m.classFile)))
        c.level:SetText(m.level)
        c.played:SetText(P.PlayedText(m))
        c.rec:SetText(P.RecordedText(m))
        for _, k in ipairs({ "today", "week", "month" }) do
            c[k]:SetText(item[k] > 0 and P.Format(item[k]) or NONE)
        end
        c.seen:SetText(m.online and Tr["|cff59eb4dв сети|r"] or m.lastOnlineText or "")
    end)
    V.list:SetPoint("TOPLEFT", 6, -28)
    V.list:SetPoint("RIGHT", -6, 0)
    V.empty = UI.EmptyText(p, Tr["Таких игроков нет."], -34)
    V.note = Text(f, 11, C.dim)
    V.note:SetPoint("BOTTOMLEFT", 4, 2)
    f:Hide()
end
