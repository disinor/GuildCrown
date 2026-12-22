-- GuildCrown: "Гильдия" page — the roster with search, online filter and sorting.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local ROWS = 19
local ROW_H = 24

local state = { onlineOnly = true, sortKey = "name", sortDesc = false, search = "", selected = nil }
local view = {}
local UpdateCard -- defined with the member card below

-- x, w: the usual place; sx, sw: with the "Наиграно" and "30 дней" columns, which
-- only players with the right to see the statistics have.
local COLUMNS = {
    { key = "name", label = Tr["Имя"], x = 30, w = 142, sx = 30, sw = 126 },
    { key = "level", label = Tr["Ур."], x = 176, w = 30, sx = 160, sw = 26 },
    { key = "gs", label = Tr["ГС"], x = 210, w = 42, sx = 190, sw = 38 },
    { key = "class", label = Tr["Класс"], x = 256, w = 84, sx = 232, sw = 74 },
    { key = "rank", label = Tr["Ранг"], x = 344, w = 94, sx = 310, sw = 70 },
    { key = "online", label = Tr["Наиграно"], sx = 384, sw = 74 },
    { key = "month", label = Tr["30 дней"], sx = 462, sw = 58 },
    { key = "zone", label = Tr["Где / когда был"], x = 442, w = 188, sx = 524, sw = 104 },
    { key = "note", label = Tr["Заметка"], x = 634, w = 76, sx = 632, sw = 78 },
}

local function SortValue(m, key)
    if key == "level" then return m.level end
    if key == "gs" then return ns.GS.Get(m.name) or -1 end
    if key == "online" then return ns.Playtime.Shown(m) or -1 end
    if key == "month" then return ns.Playtime.Minutes(m) end
    if key == "class" then return m.className:lower() end
    if key == "rank" then return m.rankIndex end
    if key == "zone" then
        -- Online first (by zone), then by time since last online.
        return m.online and ("0" .. m.zone) or ("1" .. ("%08.2f"):format(m.lastOnlineDays or 0))
    end
    if key == "note" then return m.note:lower() end
    return m.name:lower()
end

local function Filtered()
    local items = {}
    local needle = ns.Lower(state.search)
    for _, m in ipairs(ns.Roster.list) do
        if (not state.onlineOnly or m.online)
            and (needle == "" or ns.Lower(m.name):find(needle, 1, true)
                or ns.Lower(m.note):find(needle, 1, true) or ns.Lower(m.rank):find(needle, 1, true)) then
            items[#items + 1] = m
        end
    end
    local key, desc = state.sortKey, state.sortDesc
    table.sort(items, function(a, b)
        local va, vb = SortValue(a, key), SortValue(b, key)
        if va ~= vb then
            if desc then return va > vb end
            return va < vb
        end
        return a.name < b.name
    end)
    return items
end

local function Update()
    if not view.list then return end
    local items = Filtered()
    view.list:SetItems(items)
    view.count:SetText((Tr["Показано: %d из %d   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   онлайн: %d"]):format(#items, ns.Roster.total, ns.Roster.online))
    for _, h in ipairs(view.headers) do
        local sorted = h.key == state.sortKey
        h.text:SetTextColor(UI.Unpack(sorted and C.text or C.gold))
        h.arrow:SetShown(sorted)
        if h.key == "online" then h.text:SetText(ns.Playtime.Mode() == "rec" and Tr["Записано"] or Tr["Наиграно"]) end
        if state.sortDesc then h.arrow:SetTexCoord(0, 1, 0, 1) else h.arrow:SetTexCoord(0, 1, 1, 0) end
    end
    view.empty:SetShown(#items == 0)
    UpdateCard()
    view.empty:SetText(IsInGuild() and (ns.Roster.loaded and Tr["Никого не найдено."] or Tr["Загрузка состава гильдии..."])
        or Tr["Персонаж не состоит в гильдии."])
end

---------------------------------------------------------------------------
-- Member card: rank, notes and actions for the selected member
---------------------------------------------------------------------------

local CARD_W, CARD_H = 300, 436
local card

local function Selected()
    return state.selected and ns.Roster.members[state.selected]
end

local function Feedback(ok, err, success)
    card.status:SetText(ok and (success or Tr["Готово."]) or (err or Tr["Не получилось."]))
    card.status:SetTextColor(UI.Unpack(ok and C.green or C.red))
end

-- Read-only note field: notes are edited in the game's guild window.
local function NoteBox(parent, y, officer)
    local label = Text(parent, 12, C.dim)
    label:SetPoint("TOPLEFT", 12, y)
    label:SetText(officer and Tr["Заметка офицера"] or Tr["Заметка"])
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(CARD_W - 24, 24)
    box:SetPoint("TOPLEFT", 12, y - 18)
    UI.Solid(box, "BACKGROUND", 0.015, 0.012, 0.01, 0.95):SetAllPoints()
    UI.Border(box, C.bronze[1], C.bronze[2], C.bronze[3], 0.5, 0)
    local text = Text(box, 13, C.text)
    text:SetPoint("LEFT", 8, 0)
    text:SetPoint("RIGHT", -8, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    local empty = officer and Tr["нет заметки офицера"] or Tr["нет заметки"]
    function box:SetNote(note)
        local has = note and note ~= ""
        text:SetText(has and note or empty)
        text:SetTextColor(UI.Unpack(has and C.text or C.faint))
    end
    return box, label
end

function UpdateCard()
    if not card then return end
    local m = Selected()
    card:SetShown(m ~= nil)
    if not m then return end
    local A = ns.GuildActions
    card.icon:SetClass(m.classFile)
    card.icon:SetDesaturated(not m.online)
    card.name:SetText(m.name)
    card.name:SetTextColor(UI.Unpack(UI.ClassColor(m.classFile)))
    local gs = ns.GS.Get(m.name)
    card.sub:SetText((Tr["%d ур. %s%s"]):format(m.level, m.className, gs and (Tr["  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  ГС "] .. ns.GS.Text(m.name)) or ""))
    card.rank:SetText(m.rank)
    card.where:SetText(m.online and (Tr["|cff59eb4dВ сети|r — "] .. m.zone) or (Tr["Был в сети "] .. (m.lastOnlineText or "?")))
    card.visits:SetText(ns.Visits.Describe(m))
    local addon = ns.AddonUsers.State(m.name)
    card.addon:SetText(addon == "online" and Tr["|cffffcc44GuildCrown включён|r"]
        or addon == "silent" and Tr["|cffff8c33GuildCrown не отвечает|r"]
        or addon and Tr["|cffa39780GuildCrown есть|r"] or "")

    card.note:SetNote(m.note)

    local viewOfficer = A.CanViewOfficerNote()
    card.officerLabel:SetShown(viewOfficer)
    card.officer:SetShown(viewOfficer)
    if viewOfficer then card.officer:SetNote(m.officerNote) end

    local me = ns.IsMe(m.name)
    card.whisper:SetActive(not me and m.online)
    card.invite:SetActive(not me and m.online)
    card.message:SetActive(not me)
end

local function BuildCard(panel)
    card = UI.Panel(panel, CARD_W, CARD_H)
    card:SetPoint("TOPRIGHT", -8, -36)
    card:SetFrameLevel(panel:GetFrameLevel() + 20)
    card:EnableMouse(true)
    card:Hide()
    local A = ns.GuildActions

    card.icon = UI.ClassIcon(card, nil, 34)
    card.icon:SetPoint("TOPLEFT", 12, -12)
    card.name = Text(card, 16, C.text)
    card.name:SetPoint("TOPLEFT", 54, -13)
    card.name:SetWidth(CARD_W - 54 - 40)
    card.sub = Text(card, 12, C.dim)
    card.sub:SetPoint("TOPLEFT", 54, -33)
    local close = UI.Button(card, 24, 24, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function()
        state.selected = nil
        UpdateCard()
        if view.list then view.list:Update() end
    end)
    UI.Separator(card, -54, 8, 8)

    local rankLabel = Text(card, 12, C.dim)
    rankLabel:SetPoint("TOPLEFT", 12, -64)
    rankLabel:SetText(Tr["Ранг"])
    card.rank = Text(card, 15, C.gold)
    card.rank:SetPoint("TOPLEFT", 12, -84)
    card.rank:SetWidth(CARD_W - 24)

    card.where = Text(card, 12, C.text)
    card.where:SetPoint("TOPLEFT", 12, -108)
    card.where:SetWidth(CARD_W - 24)
    card.addon = Text(card, 11, C.gold)
    card.addon:SetPoint("TOPLEFT", 12, -126)

    card.visits = Text(card, 12, C.text)
    card.visits:SetPoint("TOPLEFT", 12, -146)
    card.visits:SetWidth(CARD_W - 24)
    card.visits:SetHeight(78)
    card.visits:SetJustifyH("LEFT")
    card.visits:SetJustifyV("TOP")
    card.visits:SetSpacing(3)

    card.note = NoteBox(card, -230, false)
    card.officer, card.officerLabel = NoteBox(card, -278, true)

    card.status = Text(card, 12, C.dim)
    card.status:SetPoint("TOPLEFT", 12, -328)
    card.status:SetWidth(CARD_W - 24)

    local half = (CARD_W - 24 - 6) / 2
    card.whisper = UI.Button(card, half, 28, Tr["Написать"], "dark", "mail", C.gold)
    card.whisper:SetPoint("TOPLEFT", 12, -350)
    card.whisper:SetScript("OnClick", function()
        local m = Selected()
        if m then A.Whisper(m) end
    end)
    card.invite = UI.Button(card, half, 28, Tr["В группу"], "dark", "person_add", C.gold)
    card.invite:SetPoint("LEFT", card.whisper, "RIGHT", 6, 0)
    card.invite:SetScript("OnClick", function()
        local m = Selected()
        if m then Feedback(A.InviteToGroup(m)) end
    end)
    card.message = UI.Button(card, half, 28, Tr["Сообщение"], "dark", "mail", C.gold)
    card.message:SetPoint("TOPLEFT", 12, -386)
    card.message:SetScript("OnClick", function()
        local m = Selected()
        if m then ns.OpenMessages(m.name) end
    end)
    UI.Tooltip(card.message, Tr["Сообщение"],
        Tr["Дойдёт, даже если игрок не в сети: он прочитает его, когда зайдёт, и сможет ответить."])
    card.remove = UI.Button(card, half, 28, Tr["Окно гильдии"], "dark", "shield", C.gold)
    card.remove:SetPoint("LEFT", card.message, "RIGHT", 6, 0)
    card.remove:SetScript("OnClick", function() ns.GuildControl.OpenGameWindow() end)
    UI.Tooltip(card.remove, Tr["Окно гильдии игры"],
        Tr["Сменить ранг, заметки или исключить из гильдии можно только там."])
end

local function Select(m)
    state.selected = m and m.name or nil
    if card then
        card.status:SetText("")
    end
    UpdateCard()
    if view.list then view.list:Update() end
end

local function MakeRow(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.icon = UI.ClassIcon(row, nil, 18)
    row.icon:SetPoint("LEFT", 6, 0)
    row.cells = {}
    for _, col in ipairs(COLUMNS) do
        local fs = Text(row, col.key == "name" and 13 or 12, C.text)
        fs:SetPoint("LEFT", col.sx, 0)
        row.cells[col.key] = fs
    end
    row.addon = UI.Glyph(row, "refresh", 12, C.gold)
    row.addon:SetPoint("RIGHT", -6, 0)
    row.selected = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.14, 1)
    row.selected:SetAllPoints()
    row:SetScript("OnClick", function(self, button)
        local m = self.item
        if not m then return end
        if button == "RightButton" then
            ns.GuildActions.Whisper(m)
        elseif state.selected == m.name then
            Select(nil)
        else
            Select(m)
        end
    end)
    UI.Tooltip(row, function(self) return self.item and self.item.name end, function(self)
        local m = self.item
        if not m then return end
        local lines = { (Tr["%d ур. %s, %s"]):format(m.level, m.className, m.rank) }
        lines[#lines + 1] = m.online and (Tr["Сейчас: "] .. m.zone) or (Tr["Был в сети: "] .. (m.lastOnlineText or "?"))
        lines[#lines + 1] = ns.Visits.Describe(m)
        if m.note ~= "" then lines[#lines + 1] = Tr["Заметка: "] .. m.note end
        if m.officerNote ~= "" and ns.GuildActions.CanViewOfficerNote() then
            lines[#lines + 1] = Tr["Заметка офицера: "] .. m.officerNote
        end
        lines[#lines + 1] = ns.GS.Describe(m.name)
        if ns.Stats.CanSee() then lines[#lines + 1] = ns.Playtime.Describe(m) end
        local addon = ns.AddonUsers.State(m.name)
        if addon then
            lines[#lines + 1] = addon == "online" and Tr["GuildCrown включён"] or addon == "silent" and Tr["|cffff8c33GuildCrown не отвечает|r"]
                or Tr["GuildCrown есть"]
        end
        lines[#lines + 1] = Tr["|cff999999Клик — карточка игрока, правый клик — написать|r"]
        return table.concat(lines, "\n")
    end)
end

local function FillRow(row, m)
    row.icon:SetClass(m.classFile)
    row.icon:SetDesaturated(not m.online)
    local cells = row.cells
    cells.name:SetText(m.name)
    local color = UI.ClassColor(m.classFile)
    if m.online then
        cells.name:SetTextColor(UI.Unpack(color))
    else
        cells.name:SetTextColor(color[1] * 0.55, color[2] * 0.55, color[3] * 0.55)
    end
    cells.level:SetText(m.level)
    cells.gs:SetText(ns.GS.Text(m.name))
    cells.online:SetText(ns.Stats.CanSee() and ns.Playtime.ShownText(m) or "")
    cells.month:SetText(ns.Stats.CanSee() and ns.Playtime.Text(m) or "")
    cells.class:SetText(m.className)
    cells.class:SetTextColor(UI.Unpack(m.online and UI.ClassColor(m.classFile) or C.dim))
    cells.rank:SetText(m.rank)
    cells.zone:SetText(m.online and m.zone or (m.lastOnlineText or ""))
    cells.zone:SetTextColor(UI.Unpack(m.online and C.text or C.dim))
    cells.note:SetText(m.note)
    cells.note:SetTextColor(UI.Unpack(C.dim))
    row.addon:SetShown(m.online and ns.Sync.HasAddon(m.name))
    row.selected:SetShown(state.selected == m.name)
end

-- Puts the columns in place, with or without the time played.
local function Layout()
    if not view.list then return end
    local wide = ns.Stats.CanSee()
    if view.wide == wide then return end
    view.wide = wide
    view.timeMode:SetShown(wide)
    if not wide and (state.sortKey == "online" or state.sortKey == "month") then state.sortKey, state.sortDesc = "name", false end
    for _, h in ipairs(view.headers) do
        local col = h.col
        local x, w = wide and col.sx or col.x, wide and col.sw or col.w
        h:SetShown(x ~= nil)
        if x then
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 8 + x - 4, -8)
            h:SetSize(w + 4, 22)
        end
        for _, row in ipairs(view.list.rows) do
            local cell = row.cells[col.key]
            cell:SetShown(x ~= nil)
            if x then
                cell:ClearAllPoints()
                cell:SetPoint("LEFT", x, 0)
                cell:SetWidth(w)
            end
        end
    end
end

ns.Pages.guild = {
    Build = function(page)
        UI.PageTitle(page, Tr["Гильдия"])

        local search = UI.EditBox(page, 190, 26, Tr["Поиск: имя, ранг, заметка"])
        search:SetPoint("TOPLEFT", 0, -38)
        search:HookScript("OnTextChanged", function(self)
            state.search = self:GetText() or ""
            Update()
        end)
        local toggle = UI.Toggle(page, state.onlineOnly, function(on)
            state.onlineOnly = on
            Update()
        end)
        toggle:SetPoint("LEFT", search, "RIGHT", 16, 0)
        local toggleLabel = Text(page, 13, C.text)
        toggleLabel:SetPoint("LEFT", toggle, "RIGHT", 8, 0)
        toggleLabel:SetText(Tr["Только онлайн"])
        view.timeMode = UI.Dropdown(page, 124, 26, function(v)
            ns.Playtime.SetMode(v)
            Update()
        end)
        view.timeMode:SetPoint("LEFT", toggleLabel, "RIGHT", 14, 0)
        view.timeMode:SetItems({ { value = "played", text = Tr["По /played"] }, { value = "rec", text = Tr["Записанное"] } })
        view.timeMode:SetValue(ns.Playtime.Mode())
        view.count = Text(page, 12, C.dim)
        view.count:SetPoint("TOPRIGHT", -4, -45)
        view.count:SetJustifyH("RIGHT")

        local panel = UI.Panel(page, page:GetWidth(), page:GetHeight() - 74)
        panel:SetPoint("TOPLEFT", 0, -74)

        -- Column headers (click to sort)
        view.headers = {}
        for _, col in ipairs(COLUMNS) do
            local h = CreateFrame("Button", nil, panel)
            h.col = col
            h.text = Text(h, 13, C.gold)
            h.text:SetPoint("LEFT", 4, 0)
            h.key, h.label = col.key, col.label
            h.text:SetText(col.label)
            h.arrow = UI.Glyph(h, "arrow_down", 14, C.text)
            h.arrow:SetPoint("LEFT", h.text, "RIGHT", 2, 0)
            h:SetScript("OnClick", function()
                if state.sortKey == col.key then
                    state.sortDesc = not state.sortDesc
                else
                    state.sortKey, state.sortDesc = col.key, col.key == "level" or col.key == "gs" or col.key == "online" or col.key == "month"
                end
                Update()
            end)
            if col.key == "online" then
                UI.Tooltip(h, function() return h.text:GetText() end, function()
                    return (ns.Playtime.Mode() == "rec" and ns.Playtime.RECORDED_NOTE or ns.Playtime.PLAYED_NOTE)
                        .. Tr[" Что показывать, выбирают в списке над таблицей. Подробности — при наведении на игрока."]
                end)
            end
            if col.key == "month" then
                UI.Tooltip(h, Tr["30 дней"], Tr["Время в игре, записанное за последние 30 дней, как в «Статистика» > «Время». "]
                    .. Tr["Последние входы и выходы — в карточке игрока и при наведении на него."])
            end
            view.headers[#view.headers + 1] = h
        end
        UI.Separator(panel, -32, 8, 8)

        view.list = UI.ScrollList(panel, ROWS, ROW_H, MakeRow, FillRow)
        view.list:SetPoint("TOPLEFT", 8, -36)
        view.list:SetPoint("TOPRIGHT", -8, -36)
        Layout()
        view.empty = UI.EmptyText(panel, "", -50)
        BuildCard(panel)

        local hint = Text(page, 11, C.faint)
        hint:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 8)
        hint:SetJustifyH("RIGHT")
        hint:SetText(Tr["Клик по игроку — ранг, заметки и действия. Значок справа — стоит GuildCrown."])
    end,
    OnShow = function()
        ns.Roster.Request()
        Layout()
        Update()
    end,
}

local function Changed()
    if ns.IsPageShown("guild") then Update() end
end
ns.Listen("ROSTER", Changed)
ns.Listen("PEERS", Changed)
ns.Listen("GS_CHANGED", Changed)
ns.Listen("SYNC_CHANGED", function(coll) if coll == "gs" or coll == ns.Visits.COLL or coll == ns.Playtime.COLL or coll == ns.Playtime.ALL or coll == ns.Playtime.PLAYED then Changed() end end)
ns.Listen("PERMS", function()
    Layout()
    Changed()
end)

ns.GuildView = view -- for debugging
function view.Card() return card end
function view.Select(m) Select(m) end
