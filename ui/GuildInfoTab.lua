-- GuildCrown: "Гильдия" > "О гильдии" — the text about the guild and links to copy.
-- Everyone reads; the buttons to change things are for the ranks with the right "info".

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local I = ns.GuildInfo

local TOP = 38
local ROW_H = 58
local DOT = "  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  "

local V = {}
ns.GuildInfoTab = V

local function Say(fs, text, good)
    fs:SetText(text or "")
    fs:SetTextColor(UI.Unpack(good and C.green or C.red))
end

---------------------------------------------------------------------------
-- The text
---------------------------------------------------------------------------

local function Facts()
    local master
    for _, m in ipairs(ns.Roster.list) do if m.rankIndex == 0 then master = m.name end end
    local parts = {}
    if master then parts[1] = Tr["Глава: "] .. master end
    parts[#parts + 1] = (Tr["Игроков: %d, онлайн: %d"]):format(ns.Roster.total, ns.Roster.online)
    parts[#parts + 1] = (Tr["60 уровня: %d"]):format(ns.Roster.Summary().maxLevel)
    parts[#parts + 1] = (Tr["С аддоном: %d"]):format(ns.AddonUsers.Counts().users)
    return table.concat(parts, DOT)
end

local function UpdateAbout()
    local can = I.CanEdit()
    if V.editing and not can then V.editing = false end
    local text, by, at = I.About()
    V.edit:SetShown(can and not V.editing)
    V.save:SetShown(V.editing)
    V.cancel:SetShown(V.editing)
    V.facts:SetText(Facts())
    if V.editing then return end -- what is being written stays
    V.shown = text
    if V.box:GetText() ~= text then V.box:SetText(text) end
    V.empty:SetShown(text == "")
    V.empty:SetText(can and Tr["Расскажите о гильдии: правила, время рейдов, набор, к кому обращаться. Нажмите «Изменить»."]
        or Tr["Офицеры ещё не заполнили информацию о гильдии."])
    V.changed:SetText(by and (Tr["Изменено: %s, %s"]):format(by, ns.Events.WhenText(at)) or "")
end

local function StartEdit()
    local text, _, _, version = I.About()
    V.editing, V.base = true, version
    V.empty:Hide()
    V.box:SetText(text)
    V.box:SetFocus()
    Say(V.aboutStatus, "")
    UpdateAbout()
end

local function StopEdit()
    V.editing = false
    V.box:ClearFocus()
    UpdateAbout()
end

local function SaveAbout()
    local function Go()
        local ok, err = I.SetAbout(V.box:GetText())
        if ok then StopEdit() end
        Say(V.aboutStatus, ok and Tr["Сохранено."] or err, ok)
    end
    local _, by, _, version = I.About()
    if version == V.base then return Go() end
    UI.Confirm((Tr["Пока вы писали, текст изменил игрок %s. Заменить его вашим?"]):format(by or "?"), Tr["Заменить"], Go)
end

local function BuildAbout(parent, w, h)
    local p = UI.Panel(parent, w, h)
    p:SetPoint("TOPLEFT", 0, -TOP)
    UI.PanelHeader(p, "shield", Tr["О гильдии"])
    V.edit = UI.Button(p, 110, 24, Tr["Изменить"], "dark", "pencil", C.gold)
    V.edit:SetPoint("TOPRIGHT", -8, -7)
    V.edit:SetScript("OnClick", StartEdit)
    V.save = UI.Button(p, 110, 24, Tr["Сохранить"], "green", "check")
    V.save:SetPoint("TOPRIGHT", -8, -7)
    V.save:SetScript("OnClick", SaveAbout)
    V.cancel = UI.Button(p, 100, 24, Tr["Отмена"], "dark", "close")
    V.cancel:SetPoint("RIGHT", V.save, "LEFT", -6, 0)
    V.cancel:SetScript("OnClick", function()
        Say(V.aboutStatus, "")
        StopEdit()
    end)

    V.facts = Text(p, 12, C.dim)
    V.facts:SetPoint("TOPLEFT", 14, -46)
    V.facts:SetPoint("RIGHT", -14, 0)
    V.facts:SetJustifyH("LEFT")
    V.facts:SetWordWrap(true)

    local scroll = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -82)
    scroll:SetPoint("BOTTOMRIGHT", -32, 32)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFont(UI.BODY_FONT, 13, "")
    box:SetTextColor(UI.Unpack(C.text))
    box:SetWidth(w - 50)
    box:SetMaxLetters(I.TEXT_MAX)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    -- Read only outside of editing, but the text can be selected and copied.
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput and not V.editing then self:SetText(V.shown or "") end
    end)
    box:SetScript("OnCursorChanged", function(_, _, y, _, lineH)
        if not V.editing then return end
        local top, shown, see = -(y or 0), scroll:GetVerticalScroll() or 0, scroll:GetHeight() or 0
        if top < shown then scroll:SetVerticalScroll(top)
        elseif top + (lineH or 0) > shown + see then scroll:SetVerticalScroll(top + lineH - see) end
    end)
    scroll:SetScrollChild(box)
    -- A click below the last line is a click into the text, too.
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() if V.editing then box:SetFocus() end end)
    V.box = box
    V.empty = UI.EmptyText(p, "", -84)

    V.changed = Text(p, 11, C.faint)
    V.changed:SetPoint("BOTTOMLEFT", 14, 10)
    V.aboutStatus = Text(p, 12, C.green)
    V.aboutStatus:SetPoint("BOTTOMRIGHT", -14, 10)
end

---------------------------------------------------------------------------
-- Links
---------------------------------------------------------------------------

local form = {}

local function OpenForm(item)
    form.id = item and item.id
    form.title:SetText(item and Tr["Изменить ссылку"] or Tr["Новая ссылка"])
    form.name:SetText(item and item.n or "")
    form.url:SetText(item and item.u or "")
    form.status:SetText("")
    Say(V.linkStatus, "")
    form.frame:Show()
    form.name:SetFocus()
end

local function SaveForm()
    local ok, err = I.SaveLink(form.id, form.name:GetText(), form.url:GetText())
    if not ok then
        form.status:SetText(err or Tr["Не получилось."])
        return
    end
    form.frame:Hide()
    Say(V.linkStatus, Tr["Сохранено."], true)
    V.Update()
end

local function MakeRow(row)
    row.name = Text(row, 13, C.gold)
    row.name:SetPoint("TOPLEFT", 10, -8)
    row.name:SetPoint("RIGHT", -76, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    -- A field that cannot be changed: a click selects the address for Ctrl+C.
    local url = UI.EditBox(row, 100, 22)
    url:SetPoint("BOTTOMLEFT", 8, 6)
    url:SetPoint("RIGHT", -8, 0)
    url:HookScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        self:SetText(self.value or "")
        self:HighlightText()
    end)
    url:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
    url:HookScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
    url:HookScript("OnMouseUp", function(self) self:HighlightText() end)
    UI.Tooltip(url, function() return row.item and row.item.n end, function()
        return row.item and row.item.u .. "\n" .. (Tr["Клик выделит ссылку, затем Ctrl+C.\nДобавил или изменил: %s"]):format(row.item.by)
    end)
    row.url = url
    row.delete = UI.Button(row, 26, 22, nil, "danger", "trash")
    row.delete:SetPoint("TOPRIGHT", -8, -4)
    UI.Tooltip(row.delete, Tr["Удалить ссылку"])
    row.delete:SetScript("OnClick", function()
        local item = row.item
        if not item then return end
        UI.Confirm((Tr["Удалить ссылку «%s» у всех?"]):format(item.n), Tr["Удалить"], function()
            local ok, err = I.DeleteLink(item.id)
            Say(V.linkStatus, ok and Tr["Ссылка удалена."] or err, ok)
            V.Update()
        end)
    end)
    row.edit = UI.Button(row, 26, 22, nil, "dark", "pencil", C.gold)
    row.edit:SetPoint("RIGHT", row.delete, "LEFT", -4, 0)
    UI.Tooltip(row.edit, Tr["Изменить ссылку"])
    row.edit:SetScript("OnClick", function() if row.item then OpenForm(row.item) end end)
end

local function FillRow(row, item)
    row.name:SetText(item.n)
    if row.url.value ~= item.u then
        row.url:ClearFocus()
        row.url.value = item.u
        row.url:SetText(item.u)
        row.url:SetCursorPosition(0) -- a long address is shown from its beginning
    end
    local can = I.CanEdit()
    row.edit:SetShown(can)
    row.delete:SetShown(can)
end

local function BuildLinks(parent, x, w, h)
    local p = UI.Panel(parent, w, h)
    p:SetPoint("TOPLEFT", x, -TOP)
    UI.PanelHeader(p, "search", Tr["Ссылки"])
    V.add = UI.Button(p, 110, 24, Tr["Добавить"], "gold", "plus", C.gold)
    V.add:SetPoint("TOPRIGHT", -8, -7)
    V.add:SetScript("OnClick", function() OpenForm() end)
    V.links = UI.ScrollList(p, math.floor((h - 44 - 32) / ROW_H), ROW_H, MakeRow, FillRow)
    V.links:SetPoint("TOPLEFT", 4, -42)
    V.links:SetPoint("TOPRIGHT", -4, -42)
    V.noLinks = UI.EmptyText(p, "", -50)
    local hint = Text(p, 11, C.faint)
    hint:SetPoint("BOTTOMLEFT", 14, 10)
    hint:SetText(Tr["Клик по ссылке, затем Ctrl+C"])
    V.linkStatus = Text(p, 12, C.green)
    V.linkStatus:SetPoint("BOTTOMRIGHT", -14, 10)

    local f = UI.Panel(p, w, h)
    f:SetPoint("TOPLEFT")
    f:SetFrameLevel(p:GetFrameLevel() + 30)
    f:EnableMouse(true)
    form.frame = f
    form.title = UI.PanelHeader(f, "pencil", "")
    local function Label(y, text)
        local t = Text(f, 13, C.dim)
        t:SetPoint("TOPLEFT", 16, y)
        t:SetText(text)
    end
    Label(-50, Tr["Название"])
    form.name = UI.EditBox(f, w - 32, 26, Tr["например, «Discord гильдии»"])
    form.name:SetPoint("TOPLEFT", 16, -68)
    form.name:SetMaxLetters(I.NAME_MAX)
    Label(-106, Tr["Ссылка"])
    form.url = UI.EditBox(f, w - 32, 26, "https://")
    form.url:SetPoint("TOPLEFT", 16, -124)
    form.url:SetMaxLetters(I.URL_MAX)
    form.name:SetScript("OnEnterPressed", function() form.url:SetFocus() end)
    form.name:SetScript("OnTabPressed", function() form.url:SetFocus() end)
    form.url:SetScript("OnTabPressed", function() form.name:SetFocus() end)
    form.url:SetScript("OnEnterPressed", SaveForm)
    form.status = Text(f, 12, C.red)
    form.status:SetPoint("TOPLEFT", 16, -162)
    form.status:SetPoint("RIGHT", -16, 0)
    form.status:SetJustifyH("LEFT")
    form.status:SetWordWrap(true)
    form.save = UI.Button(f, 140, 28, Tr["Сохранить"], "green", "check")
    form.save:SetPoint("TOPLEFT", 16, -198)
    form.save:SetScript("OnClick", SaveForm)
    form.cancel = UI.Button(f, 120, 28, Tr["Отмена"], "dark", "close")
    form.cancel:SetPoint("LEFT", form.save, "RIGHT", 8, 0)
    form.cancel:SetScript("OnClick", function() f:Hide() end)
    f:Hide()
end

---------------------------------------------------------------------------

function V.Update()
    if not V.frame then return end
    UpdateAbout()
    local can, items = I.CanEdit(), I.Links()
    V.add:SetShown(can)
    if not can then form.frame:Hide() end
    V.links:SetItems(items)
    V.noLinks:SetShown(#items == 0)
    V.noLinks:SetText(can and Tr["Ссылок пока нет. Нажмите «Добавить»: Discord, сайт, таблица, запись рейда."] or Tr["Ссылок пока нет."])
end

function V.Build(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT")
    f:SetSize(w, h)
    V.frame, V.form = f, form
    local leftW = math.floor(w * 0.56)
    BuildAbout(f, leftW, h - TOP)
    BuildLinks(f, leftW + 8, w - leftW - 8, h - TOP)
end

local function Changed()
    if V.frame and V.frame:IsShown() and ns.IsPageShown("guild") then V.Update() end
end
ns.Listen("SYNC_CHANGED", function(coll) if coll == I.COLL then Changed() end end)
ns.Listen("ROSTER", Changed)
ns.Listen("PERMS", Changed)
