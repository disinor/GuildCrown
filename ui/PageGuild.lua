-- GuildCrown: "Гильдия" page — the roster with search, online filter and sorting.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local ROWS = 18
local ROW_H = 24

local state = { onlineOnly = true, sortKey = "name", sortDesc = false, search = "", selected = nil }
local view = {}
local Update, UpdateCard -- defined below

-- x, w: the usual place; sx, sw: with the "Наиграно" and "30 дней" columns, which
-- only players with the right to see the statistics have.
local COLUMNS = {
    { key = "name", label = Tr["Имя"], x = 30, w = 150, sx = 30, sw = 142 },
    { key = "level", label = Tr["Ур."], x = 184, w = 30, sx = 176, sw = 28 },
    { key = "gs", label = Tr["ГС"], x = 218, w = 42, sx = 208, sw = 40 },
    { key = "class", label = Tr["Класс"], x = 264, w = 90, sx = 252, sw = 84 },
    { key = "role", label = Tr["Роль"], x = 358, w = 64, sx = 340, sw = 62 },
    { key = "rank", label = Tr["Ранг"], x = 426, w = 100, sx = 406, sw = 84 },
    { key = "online", label = Tr["Наиграно"], sx = 494, sw = 76 },
    { key = "month", label = Tr["30 дней"], sx = 574, sw = 62 },
    { key = "zone", label = Tr["Где / когда был"], x = 530, w = 170, sx = 640, sw = 116 },
    { key = "note", label = Tr["Заметка"], x = 704, w = 236, sx = 760, sw = 180 },
}

-- Tanks, healers, fighters, then those without a role.
local ROLE_ORDER = { T = 1, H = 2, D = 3 }

local function RoleName(m)
    local role = ns.Roles.Get(m)
    return role and ns.Statics.ROLE_NAMES[role] or "", role
end

local function SortValue(m, key)
    if key == "role" then return ROLE_ORDER[ns.Roles.Get(m)] or 4 end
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
        if (not state.onlineOnly or m.online) and view.filter:Match(m) and view.when:Match(m.name)
            and (needle == "" or ns.Lower(m.name):find(needle, 1, true)
                or ns.Lower(m.note):find(needle, 1, true) or ns.Lower(m.rank):find(needle, 1, true)
                or ns.Lower((RoleName(m))):find(needle, 1, true)
                or ns.Lower(ns.Officer.Note(m.name) or ""):find(needle, 1, true)) then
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

function Update()
    if not view.list then return end
    view.filter:Refresh()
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

local CARD_W, CARD_H = 300, 422
local OWN_H = 58 -- the officers' note of the addon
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

-- The officers' note kept by the addon: shown, and edited, with the right "officer".
local function UpdateOwnNote(m)
    local can = ns.Officer.CanSee()
    if card.ownShown ~= can then
        card.ownShown = can
        card.own:SetShown(can)
        card.star:SetShown(can)
        card.lower:SetPoint("TOPLEFT", 0, can and -342 - OWN_H or -342)
        card:SetHeight(can and CARD_H + OWN_H or CARD_H)
    end
    if not can then return end
    card.star:SetOn(ns.Officer.IsFavorite(m.name))
    local text, by, at = ns.Officer.Note(m.name)
    card.ownBy:SetText(by and ("%s, %s"):format(by, date("%d.%m.%y", at)) or "")
    if card.ownFor ~= m.name or not card.ownDirty then -- do not wipe what is being typed
        card.ownFor, card.ownDirty = m.name, false
        card.ownBox:SetText(text or "")
        card.ownBox:SetCursorPosition(0)
    end
    card.ownSave:SetActive(card.ownDirty)
end

-- The star of a favourite. onClick(on)
local function Star(parent, size, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.glyph = UI.Glyph(b, "star", size - 2)
    b.glyph:SetPoint("CENTER")
    local hl = UI.Glyph(b, "star", size - 2, C.gold, "HIGHLIGHT")
    hl:SetPoint("CENTER")
    hl:SetAlpha(0.5)
    function b:SetOn(on)
        self.on = on
        self.glyph:SetVertexColor(UI.Unpack(on and { 1, 0.8, 0.2 } or C.faint, on and 1 or 0.45))
    end
    b:SetScript("OnClick", function(self) onClick(self, not self.on) end)
    UI.Tooltip(b, function(self) return self.on and Tr["Убрать из избранных"] or Tr["В избранные"] end,
        Tr["Избранных видят только ранги с правом «Избранные и офицерские заметки», список у них общий."])
    return b
end

function UpdateCard()
    if not card then return end
    local m = Selected()
    card:SetShown(m ~= nil)
    if not m then return end
    local A = ns.GuildActions
    card.icon:SetClass(m.classFile)
    card.name:SetText(m.name)
    card.name:SetTextColor(UI.Unpack(UI.MemberColor(m)))
    local gs = ns.GS.Get(m.name)
    card.sub:SetText((Tr["%d ур. %s%s"]):format(m.level, m.className, gs and (Tr["  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  ГС "] .. ns.GS.Text(m.name)) or ""))
    card.rank:SetText(m.rank)
    local names = ns.Statics.ROLE_NAMES
    local auto = ns.Roles.Auto(m)
    local items = { { value = "", text = Tr["Авто: "] .. (auto and names[auto] or "—") } }
    for _, r in ipairs(ns.Statics.ROLES) do items[#items + 1] = { value = r, text = names[r] } end
    card.role.value = ns.Roles.Manual(m.name) or ""
    card.role:SetItems(items)
    local canSet = ns.Roles.CanSet(m.name)
    if card.canSetRole ~= canSet then -- only on a change: it closes open menus
        card.canSetRole = canSet
        card.role:SetActive(canSet)
        card.role:SetAlpha(1) -- without the right it is still there to read
    end
    card.where:SetText(m.online and (Tr["|cff59eb4dВ сети|r — "] .. m.zone) or (Tr["Был в сети "] .. (m.lastOnlineText or "?")))
    card.visits:SetText(ns.Visits.Describe(m))
    local addon = ns.AddonUsers.State(m.name)
    card.addon:SetText(addon == "online" and Tr["|cffffcc44GuildCrown включён|r"]
        or addon == "silent" and Tr["|cffff8c33GuildCrown не отвечает|r"]
        or addon and Tr["|cffa39780GuildCrown есть|r"] or "")

    local plays = ns.Schedule.Text(m.name)
    card.sched:SetText(plays or Tr["Время игры не указано"])
    card.sched:SetTextColor(UI.Unpack(plays and C.text or C.faint))
    card.schedEdit:SetShown(ns.Schedule.CanSet(m.name))

    card.note:SetNote(m.note)

    local viewOfficer = A.CanViewOfficerNote()
    card.officerLabel:SetShown(viewOfficer)
    card.officer:SetShown(viewOfficer)
    if viewOfficer then card.officer:SetNote(m.officerNote) end
    UpdateOwnNote(m)

    local me = ns.IsMe(m.name)
    card.whisper:SetActive(not me and m.online)
    card.invite:SetActive(not me and m.online)
    card.message:SetActive(not me)
end

local function BuildCard(panel)
    card = UI.Panel(panel, CARD_W, CARD_H)
    card:SetPoint("TOPRIGHT", -8, -4)
    card:SetFrameLevel(panel:GetFrameLevel() + 20)
    card:EnableMouse(true)
    card:Hide()
    local A = ns.GuildActions

    card.icon = UI.ClassIcon(card, nil, 34)
    card.icon:SetPoint("TOPLEFT", 12, -12)
    card.name = Text(card, 16, C.text)
    card.name:SetPoint("TOPLEFT", 54, -13)
    card.name:SetWidth(CARD_W - 54 - 62)
    card.name:SetWordWrap(false)
    card.sub = Text(card, 12, C.dim)
    card.sub:SetPoint("TOPLEFT", 54, -33)
    local close = UI.Button(card, 24, 24, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function()
        state.selected = nil
        UpdateCard()
        if view.list then view.list:Update() end
    end)
    card.star = Star(card, 22, function(_, on)
        local m = Selected()
        if m then Feedback(ns.Officer.SetFavorite(m.name, on), nil, on and Tr["Добавлен в избранные."] or Tr["Убран из избранных."]) end
    end)
    card.star:SetPoint("RIGHT", close, "LEFT", -4, 0)
    UI.Separator(card, -54, 8, 8)

    local rankLabel = Text(card, 12, C.dim)
    rankLabel:SetPoint("TOPLEFT", 12, -64)
    rankLabel:SetText(Tr["Ранг"])
    card.rank = Text(card, 15, C.gold)
    card.rank:SetPoint("TOPLEFT", 12, -84)
    card.rank:SetWidth(CARD_W - 24 - 140)
    local roleLabel = Text(card, 12, C.dim)
    roleLabel:SetPoint("TOPLEFT", CARD_W - 144, -64)
    roleLabel:SetText(Tr["Роль"])
    card.role = UI.Dropdown(card, 132, 24, function(value)
        local m = Selected()
        if not m then return end
        Feedback(ns.Roles.Set(m.name, value ~= "" and value or nil))
        Update()
    end)
    card.role:SetPoint("TOPLEFT", CARD_W - 144, -80)
    card.role:SetMotionScriptsWhileDisabled(true) -- the tooltip without the right too
    UI.Tooltip(card.role, Tr["Роль"], function()
        local m = Selected()
        return m and ns.Roles.Describe(m) .. "\n" .. Tr["«Авто» — роль по классу или из заметки: «танк», «хил», «дд», «прот»... Свою роль выбирает каждый, чужую — ранги с правом «Назначать роли и время игры»."]
    end)

    card.where = Text(card, 12, C.text)
    card.where:SetPoint("TOPLEFT", 12, -108)
    card.where:SetWidth(CARD_W - 24)
    card.addon = Text(card, 11, C.gold)
    card.addon:SetPoint("TOPLEFT", 12, -126)

    card.sched = Text(card, 12, C.text)
    card.sched:SetPoint("TOPLEFT", 12, -145)
    card.sched:SetWidth(CARD_W - 24 - 26)
    card.sched:SetWordWrap(false)
    card.schedEdit = UI.Button(card, 22, 20, nil, "dark", "pencil", C.gold)
    card.schedEdit:SetPoint("TOPRIGHT", -12, -142)
    card.schedEdit:SetScript("OnClick", function()
        local m = Selected()
        if m then ns.ScheduleForm.Open(m.name) end
    end)
    UI.Tooltip(card.schedEdit, Tr["Время игры и рейдов"], function()
        local m = Selected()
        local t, by, at = ns.Schedule.Get(m and m.name)
        return Tr["Когда игрок обычно играет и когда ему удобно ходить в рейды (РТ — рейд-тайм)."]
            .. (t and "\n" .. (Tr["Заполнено: %s, %s"]):format(by, date("%d.%m.%y", at)) or "")
    end)

    card.visits = Text(card, 12, C.text)
    card.visits:SetPoint("TOPLEFT", 12, -164)
    card.visits:SetWidth(CARD_W - 24)
    card.visits:SetHeight(78)
    card.visits:SetJustifyH("LEFT")
    card.visits:SetJustifyV("TOP")
    card.visits:SetSpacing(3)

    card.note = NoteBox(card, -248, false)
    card.officer, card.officerLabel = NoteBox(card, -296, true)

    local own = CreateFrame("Frame", nil, card)
    own:SetSize(CARD_W, OWN_H)
    own:SetPoint("TOPLEFT", 0, -342)
    card.own = own
    local ownLabel = Text(own, 12, C.gold)
    ownLabel:SetPoint("TOPLEFT", 12, -2)
    ownLabel:SetText(Tr["Заметка офицеров"])
    card.ownBy = Text(own, 11, C.faint)
    card.ownBy:SetPoint("TOPRIGHT", -12, -3)
    card.ownBy:SetJustifyH("RIGHT")
    card.ownBox = UI.EditBox(own, CARD_W - 24 - 30, 26, Tr["впишите и нажмите Enter"])
    card.ownBox:SetPoint("TOPLEFT", 12, -20)
    card.ownBox:SetMaxLetters(ns.Officer.NOTE_MAX)
    card.ownBox:HookScript("OnTextChanged", function(_, user)
        if not user then return end
        card.ownDirty = true
        card.ownSave:SetActive(true)
    end)
    local function SaveOwn()
        local m = Selected()
        if not m then return end
        local ok, err = ns.Officer.SetNote(m.name, card.ownBox:GetText())
        if ok then card.ownDirty = false end
        card.ownBox:ClearFocus()
        Feedback(ok, err, Tr["Заметка сохранена."])
        Update()
    end
    card.ownBox:SetScript("OnEnterPressed", SaveOwn)
    card.ownSave = UI.Button(own, 26, 26, nil, "dark", "check", C.green)
    card.ownSave:SetPoint("LEFT", card.ownBox, "RIGHT", 4, 0)
    card.ownSave:SetScript("OnClick", SaveOwn)
    UI.Tooltip(card.ownBox, Tr["Заметка офицеров"], function()
        local m = Selected()
        local text = m and ns.Officer.Note(m.name)
        return (text and text .. "\n" or "")
            .. Tr["|cff999999Хранится в аддоне. Видят и меняют только ранги с правом «Избранные и офицерские заметки».|r"]
    end)

    -- Everything below moves down when the officers' note is shown.
    card.lower = CreateFrame("Frame", nil, card)
    card.lower:SetSize(CARD_W, 80)
    card.lower:SetPoint("TOPLEFT", 0, -342)
    card.status = Text(card.lower, 12, C.dim)
    card.status:SetPoint("TOPLEFT", 12, -2)
    card.status:SetWidth(CARD_W - 24)

    local half = (CARD_W - 24 - 6) / 2
    card.whisper = UI.Button(card.lower, half, 24, Tr["Написать"], "dark", "mail", C.gold)
    card.whisper:SetPoint("TOPLEFT", 12, -20)
    card.whisper:SetScript("OnClick", function()
        local m = Selected()
        if m then A.Whisper(m) end
    end)
    card.invite = UI.Button(card.lower, half, 24, Tr["В группу"], "dark", "person_add", C.gold)
    card.invite:SetPoint("LEFT", card.whisper, "RIGHT", 6, 0)
    card.invite:SetScript("OnClick", function()
        local m = Selected()
        if m then Feedback(A.InviteToGroup(m)) end
    end)
    card.message = UI.Button(card.lower, half, 24, Tr["Сообщение"], "dark", "mail", C.gold)
    card.message:SetPoint("TOPLEFT", 12, -48)
    card.message:SetScript("OnClick", function()
        local m = Selected()
        if m then ns.OpenMessages(m.name) end
    end)
    UI.Tooltip(card.message, Tr["Сообщение"],
        Tr["Дойдёт, даже если игрок не в сети: он прочитает его, когда зайдёт, и сможет ответить."])
    card.remove = UI.Button(card.lower, half, 24, Tr["Окно гильдии"], "dark", "shield", C.gold)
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
    row.star = Star(row, 18, function(_, on)
        if row.item then ns.Officer.SetFavorite(row.item.name, on) end
    end)
    row.star:SetPoint("LEFT", 26, 0)
    row.addon = UI.Glyph(row, "check", 12, C.gold)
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
        lines[#lines + 1] = ns.Roles.Describe(m)
        lines[#lines + 1] = m.online and (Tr["Сейчас: "] .. m.zone) or (Tr["Был в сети: "] .. (m.lastOnlineText or "?"))
        lines[#lines + 1] = ns.Visits.Describe(m)
        local plays = ns.Schedule.Text(m.name)
        if plays then lines[#lines + 1] = Tr["Играет: "] .. plays end
        if m.note ~= "" then lines[#lines + 1] = Tr["Заметка: "] .. m.note end
        if m.officerNote ~= "" and ns.GuildActions.CanViewOfficerNote() then
            lines[#lines + 1] = Tr["Заметка офицера: "] .. m.officerNote
        end
        local own, by = ns.Officer.Note(m.name)
        if own then lines[#lines + 1] = (Tr["|cffffcc44Заметка офицеров (%s): %s|r"]):format(by, own) end
        lines[#lines + 1] = ns.GS.Describe(m.name)
        if ns.Stats.CanSee() then lines[#lines + 1] = ns.Playtime.Describe(m) end
        local addon = ns.AddonUsers.State(m.name)
        lines[#lines + 1] = addon == "online" and Tr["GuildCrown включён"] or addon == "silent" and Tr["|cffff8c33GuildCrown не отвечает|r"]
            or addon and Tr["GuildCrown есть"] or Tr["GuildCrown у игрока ещё не видели"]
        lines[#lines + 1] = Tr["|cff999999Клик — карточка игрока, правый клик — написать|r"]
        return table.concat(lines, "\n")
    end)
end

-- The mark at the right edge, for every player: glyph, color.
local ADDON_MARKS = {
    online = { "check", C.green },
    known = { "check", C.gold },
    silent = { "check", { 1, 0.55, 0.2 } },
    none = { "close", { 0.75, 0.22, 0.18 } },
}

local function FillRow(row, m)
    row.icon:SetClass(m.classFile)
    local cells = row.cells
    cells.name:SetText(m.name)
    cells.name:SetTextColor(UI.Unpack(UI.MemberColor(m)))
    cells.level:SetText(m.level)
    cells.gs:SetText(ns.GS.Text(m.name))
    cells.online:SetText(ns.Stats.CanSee() and ns.Playtime.ShownText(m) or "")
    cells.month:SetText(ns.Stats.CanSee() and ns.Playtime.Text(m) or "")
    cells.class:SetText(m.className)
    cells.class:SetTextColor(UI.Unpack(UI.MemberColor(m)))
    local roleName, role = RoleName(m)
    cells.role:SetText(role and roleName or "—")
    cells.role:SetTextColor(UI.Unpack(role and ns.Roles.COLORS[role] or C.faint, m.online and 1 or 0.6))
    cells.rank:SetText(m.rank)
    cells.zone:SetText(m.online and m.zone or (m.lastOnlineText or ""))
    cells.zone:SetTextColor(UI.Unpack(m.online and C.text or C.dim))
    cells.note:SetText(m.note)
    cells.note:SetTextColor(UI.Unpack(C.dim))
    local mark = ADDON_MARKS[ns.AddonUsers.State(m.name) or "none"]
    row.addon:SetTexture(UI.MEDIA .. mark[1])
    row.addon:SetVertexColor(UI.Unpack(mark[2]))
    if view.stars then row.star:SetOn(ns.Officer.IsFavorite(m.name)) end
    row.selected:SetShown(state.selected == m.name)
end

-- Puts the columns in place, with or without the time played and the stars.
local STAR_W = 16
local function Layout()
    if not view.list then return end
    local wide = ns.Stats.CanSee()
    local stars = ns.Officer.CanSee()
    if view.wide == wide and view.stars == stars then return end
    view.wide, view.stars = wide, stars
    for _, row in ipairs(view.list.rows) do row.star:SetShown(stars) end
    view.timeMode:SetShown(wide)
    if not wide and (state.sortKey == "online" or state.sortKey == "month") then state.sortKey, state.sortDesc = "name", false end
    for _, h in ipairs(view.headers) do
        local col = h.col
        local x, w = wide and col.sx or col.x, wide and col.sw or col.w
        if x and stars then
            x = x + STAR_W
            if col.key == "note" then w = w - STAR_W end
        end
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

local function ShowTab(key)
    view.tab = key
    for k, b in pairs(view.tabs) do
        b.sel:SetShown(k == key)
        b.text:SetTextColor(UI.Unpack(k == key and C.gold or C.text))
    end
    view.content:SetShown(key == "roster")
    ns.GuildProfessions.frame:SetShown(key == "prof")
    ns.GuildInfoTab.frame:SetShown(key == "info")
    if key == "prof" then ns.GuildProfessions.Update()
    elseif key == "info" then ns.GuildInfoTab.Update()
    else Update() end
end
view.ShowTab = ShowTab

local function UpdateVoice()
    if not view.voice then return end
    local state, n = ns.Voice.State()
    view.voice:SetLabel(state == "on" and (n and (Tr["Выйти из голосового (%d)"]):format(n) or Tr["Выйти из голосового"])
        or state == "joining" and Tr["Подключение..."] or Tr["Голосовой чат"])
    view.voice:SetActive(IsInGuild() and state ~= "joining")
    view.voice.on:SetShown(state == "on")
end
ns.Listen("VOICE", UpdateVoice)

local function BuildVoice(root, after)
    local b = UI.Button(root, 210, 26, Tr["Голосовой чат"], "dark", "megaphone", C.gold)
    b:SetPoint("LEFT", after, "RIGHT", 14, 0)
    b.on = UI.Solid(b, "BORDER", 0.35, 0.9, 0.3, 0.22)
    b.on:SetPoint("TOPLEFT", 2, -2)
    b.on:SetPoint("BOTTOMRIGHT", -2, 2)
    b:SetScript("OnClick", function()
        if ns.Voice.State() == "on" then return ns.Voice.Leave() end
        local ok, err = ns.Voice.Join()
        if not ok then ns.Print(err) end
    end)
    UI.Tooltip(b, Tr["Голосовой чат гильдии"],
        Tr["Подключиться к голосовому каналу гильдии в самой игре, ещё раз — выйти. Если вы в голосовом канале группы или рейда, игра переключит вас на канал гильдии. Микрофон и громкость — в настройках игры."])
    view.voice = b
end

ns.Pages.guild = {
    Build = function(root)
        local title = UI.PageTitle(root, Tr["Гильдия"])
        view.tabs = {}
        local before = title
        for _, t in ipairs({ { "roster", Tr["Состав"] }, { "prof", Tr["Профессии"] }, { "info", Tr["О гильдии"] } }) do
            local b = UI.Button(root, 130, 26, t[2], "dark")
            b:SetPoint("LEFT", before, "RIGHT", before == title and 24 or 6, 0)
            b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.22)
            b.sel:SetPoint("TOPLEFT", 2, -2)
            b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
            b:SetScript("OnClick", function() ShowTab(t[1]) end)
            view.tabs[t[1]] = b
            before = b
        end
        BuildVoice(root, before)
        ns.GuildProfessions.Build(root, root:GetWidth(), root:GetHeight())
        ns.GuildInfoTab.Build(root, root:GetWidth(), root:GetHeight())
        local page = CreateFrame("Frame", nil, root)
        page:SetPoint("TOPLEFT")
        page:SetSize(root:GetWidth(), root:GetHeight())
        view.content = page

        local search = UI.EditBox(page, 236, 26, Tr["Поиск: имя, роль, ранг, заметка"])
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
        view.onlineToggle = toggle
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
        view.count:SetPoint("TOPRIGHT", -4, -12)
        view.count:SetJustifyH("RIGHT")

        view.filter = UI.MemberFilter(page, function()
            if not view.list then return end
            view.list.offset = 0
            Update()
        end)
        view.filter:SetPoint("TOPLEFT", 0, -72)
        view.when = UI.ScheduleFilter(page, function()
            view.list.offset = 0
            Update()
        end)
        view.when:SetPoint("TOPRIGHT", 0, -39)
        view.filter.extra = view.when -- "Сбросить" clears it too

        local panel = UI.Panel(page, page:GetWidth(), page:GetHeight() - 104)
        panel:SetPoint("TOPLEFT", 0, -104)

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
        hint:SetText(Tr["GuildCrown у игрока: зелёная галочка — включён, жёлтая — установлен, оранжевая — не отвечает, красный крестик — ещё не видели. Клик — карточка."])
    end,
    OnShow = function()
        ns.Roster.Request()
        Layout()
        ShowTab(view.tab or "roster")
        UpdateVoice()
    end,
}

local function Changed()
    if ns.IsPageShown("guild") then Update() end
end
ns.Listen("ROSTER", Changed)
ns.Listen("ADDON_USERS", Changed) -- also after PEERS
ns.Listen("GS_CHANGED", Changed)
ns.Listen("SYNC_CHANGED", function(coll) if coll == "gs" or coll == ns.Officer.FAV or coll == ns.Officer.NOTE or coll == ns.Roles.COLL or coll == ns.Schedule.COLL or coll == ns.Visits.COLL or coll == ns.Playtime.COLL or coll == ns.Playtime.ALL or coll == ns.Playtime.PLAYED then Changed() end end)
ns.Listen("PERMS", function()
    Layout()
    Changed()
end)

ns.GuildView = view -- for debugging
function view.Card() return card end
function view.Select(m) Select(m) end
