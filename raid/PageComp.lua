-- GuildCrown: the "Состав" tab of the Рейды page — roles, classes, what is
-- missing against a template, the eight raid groups.

local _, ns = ...
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local Comp = ns.Comp

ns.RaidTabs = ns.RaidTabs or {}

local v = { template = "" }

local function Colored(text, color)
    return ("|c%s%s|r"):format(UI.Hex(color), text)
end

local function Status(text, good)
    v.status:SetText(text or "")
    v.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

local ROLE_SHORT = { T = "Т", H = "Л", D = "Б" }
local ROLE_COLOR = { T = { 0.45, 0.65, 1 }, H = { 0.4, 0.9, 0.4 }, D = { 0.95, 0.55, 0.45 } }

---------------------------------------------------------------------------
-- Groups grid
---------------------------------------------------------------------------

local GROUP_W, GROUP_H, SLOT_H = 184, 132, 20

local function MemberAt(g, k)
    local i = 0
    for _, m in ipairs(v.members or {}) do
        if m.group == g then
            i = i + 1
            if i == k then return m end
        end
    end
    return nil
end

local function ClickMember(m, button)
    if not m then return end
    if button == "RightButton" then
        local items = {}
        for _, role in ipairs({ "T", "H", "D" }) do
            items[#items + 1] = { text = Comp.ROLE_TEXT[role], checked = m.role == role, func = function()
                Comp.SetRole(m.name, role)
                v.Refresh()
            end }
        end
        items[#items + 1] = { text = "Роль как в статике / игре", func = function()
            Comp.SetRole(m.name, nil)
            v.Refresh()
        end }
        UI.ContextMenu(m.name, items)
        return
    end
    local sel = v.selected
    if sel and sel.name ~= m.name and sel.index and m.index then
        -- Second click on someone in another group: swap them.
        if sel.group ~= m.group then
            local ok, err = Comp.Move(sel.index, m.group, m.index)
            if not ok then Status(err) end
        end
        v.selected = nil
    else
        v.selected = (sel and sel.name == m.name) and nil or m
    end
    v.Refresh()
end

local function ClickGroup(g)
    local sel = v.selected
    if not sel or not sel.index then return end
    local ok, err = Comp.Move(sel.index, g)
    if not ok then Status(err) end
    v.selected = nil
    v.Refresh()
end

local function BuildGroup(parent, g)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(GROUP_W, GROUP_H)
    UI.Solid(box, "BACKGROUND", 0, 0, 0, 0.25):SetAllPoints()
    UI.Border(box, C.bronze[1], C.bronze[2], C.bronze[3], 0.5, 0)
    local head = CreateFrame("Button", nil, box)
    head:SetPoint("TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", 0, 0)
    head:SetHeight(22)
    head.text = Text(head, 12, C.gold)
    head.text:SetPoint("LEFT", 8, 0)
    head.text:SetText("Группа " .. g)
    head:SetScript("OnClick", function() ClickGroup(g) end)
    box.head = head
    UI.Tooltip(head, "Группа " .. g, "Выберите игрока, потом нажмите сюда: он перейдёт в эту группу.")
    box.slots = {}
    for k = 1, 5 do
        local s = CreateFrame("Button", nil, box)
        s:SetHeight(SLOT_H)
        s:SetPoint("TOPLEFT", 4, -22 - (k - 1) * (SLOT_H + 1))
        s:SetPoint("RIGHT", -4, 0)
        s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        s.sel = UI.Solid(s, "BACKGROUND", 1, 0.75, 0.3, 0.25, 1)
        s.sel:SetAllPoints()
        s.role = Text(s, 11, C.text)
        s.role:SetPoint("LEFT", 4, 0)
        s.role:SetWidth(14)
        s.name = Text(s, 12, C.text)
        s.name:SetPoint("LEFT", 20, 0)
        s.name:SetPoint("RIGHT", -2, 0)
        s.name:SetJustifyH("LEFT")
        s.name:SetWordWrap(false)
        s:SetScript("OnClick", function(self, button) ClickMember(self.m, button) end)
        UI.Tooltip(s, function(self) return self.m and self.m.name end, function(self)
            local m = self.m
            if not m then return "Свободное место. Выберите игрока, потом нажмите на заголовок группы." end
            return ("%s, %s (роль: %s)%s\nКлик: выбрать, потом клик по игроку в другой группе - поменять местами.\nПравый клик: роль.")
                :format(Comp.ROLE_TEXT[m.role], Comp.ClassName(m.class or ""), m.roleFrom, m.online and "" or ", не в сети")
        end)
        box.slots[k] = s
    end
    return box
end

local function FillGroups()
    for g = 1, 8 do
        local box = v.groups[g]
        box:SetShown(IsInRaid() or g == 1)
        for k = 1, 5 do
            local s = box.slots[k]
            local m = MemberAt(g, k)
            s.m = m
            s.sel:SetShown(m ~= nil and v.selected ~= nil and v.selected.name == m.name)
            if m then
                s.role:SetText(ROLE_SHORT[m.role] or "")
                s.role:SetTextColor(UI.Unpack(ROLE_COLOR[m.role] or C.text))
                s.name:SetText(m.name)
                s.name:SetTextColor(UI.Unpack(m.online and UI.ClassColor(m.class) or C.faint))
            else
                s.role:SetText("")
                s.name:SetText(Colored("-", C.faint))
            end
        end
    end
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------

function v.Refresh()
    if not v.groups then return end
    v.members = Comp.Members()
    if v.selected then
        local still
        for _, m in ipairs(v.members) do if m.name == v.selected.name then still = m end end
        v.selected = still
    end
    local items = { { value = "", text = "Без шаблона" } }
    local t
    for _, it in ipairs(Comp.Templates()) do
        items[#items + 1] = { value = it.id, text = it.d.n }
        if it.id == v.template then t = it.d end
    end
    if not t then v.template = "" end
    v.tplDrop:SetItems(items)
    v.tplDrop:SetValue(v.template)
    local c = Comp.Counts(v.members)
    v.roles:SetText(("%s %d   %s %d   %s %d   Всего %d"):format(
        Colored("Танки", ROLE_COLOR.T), c.roles.T, Colored("Лекари", ROLE_COLOR.H), c.roles.H,
        Colored("Бойцы", ROLE_COLOR.D), c.roles.D, c.total))
    local cls = {}
    for _, file in ipairs(Comp.CLASSES) do
        if c.classes[file] then
            cls[#cls + 1] = ("|c%s%s|r %d"):format(UI.Hex(UI.ClassColor(file)), Comp.ClassName(file), c.classes[file])
        end
    end
    v.classes:SetText(#cls > 0 and table.concat(cls, "   ") or "")
    local warn = Comp.Warnings(v.members, t)
    if t and #warn == 0 then
        v.warn:SetText(Colored("Состав соответствует шаблону «" .. t.n .. "».", C.green))
    elseif #warn > 0 then
        v.warn:SetText(Colored("Не хватает: " .. table.concat(warn, " "), C.red))
    else
        v.warn:SetText(Colored("Выберите шаблон, чтобы увидеть, кого не хватает.", C.dim))
    end
    v.note:SetText(t and t.note or "")
    local id = ns.Raids.MyActive()
    local s = id and ns.Raids.Get(id)
    v.arrange:SetShown(IsInRaid() and s ~= nil and s.s ~= nil and ns.Statics.Get(s.s) ~= nil)
    v.tplBtn:SetShown(true)
    v.hint:SetText(v.selected and ("Выбран: " .. v.selected.name .. ". Нажмите на игрока в другой группе или на заголовок группы.")
        or (IsInRaid() and "Клик по игроку - выбрать, затем клик по другой группе. Правый клик - роль." or "Группы появятся, когда вы в рейде."))
    FillGroups()
end

---------------------------------------------------------------------------
-- Template editor
---------------------------------------------------------------------------

local function BuildTemplates(parent)
    local f = UI.Panel(parent, 560, 440)
    f:SetPoint("TOP", 0, -40)
    f:SetFrameLevel(parent:GetFrameLevel() + 40)
    f:EnableMouse(true)
    UI.PanelHeader(f, "swords", "Шаблоны состава")
    local cur
    f.pick = UI.Dropdown(f, 240, 24, function(val)
        cur = val ~= "" and val or nil
        f:Load()
    end)
    f.pick:SetPoint("TOPLEFT", 16, -46)
    local function Label(x, y, text)
        local t = Text(f, 13, C.dim)
        t:SetPoint("TOPLEFT", x, y - 4)
        t:SetText(text)
        return t
    end
    Label(16, -82, "Название")
    f.name = UI.EditBox(f, 240, 24, "например, «Обитель 10»")
    f.name:SetPoint("TOPLEFT", 110, -82)
    f.name:SetMaxLetters(50)
    local function Num(x, y, label)
        Label(x, y, label)
        local b = UI.EditBox(f, 44, 24, "0")
        b:SetPoint("TOPLEFT", x + 70, y)
        b:SetNumeric(true)
        b:SetMaxLetters(2)
        return b
    end
    f.size = Num(16, -114, "Игроков")
    f.tanks = Num(150, -114, "Танков")
    f.heals = Num(284, -114, "Лекарей")
    Label(16, -150, "Классов не меньше:")
    f.cls = {}
    for i, file in ipairs(Comp.CLASSES) do
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        local x, y = 16 + col * 176, -174 - row * 30
        local t = Text(f, 12, UI.ClassColor(file))
        t:SetPoint("TOPLEFT", x, y - 4)
        t:SetText(Comp.ClassName(file))
        local b = UI.EditBox(f, 40, 22, "0")
        b:SetPoint("TOPLEFT", x + 100, y)
        b:SetNumeric(true)
        b:SetMaxLetters(2)
        f.cls[file] = b
    end
    Label(16, -272, "Заметка")
    f.note = UI.EditBox(f, 420, 24, "кто за что отвечает, что взять с собой")
    f.note:SetPoint("TOPLEFT", 110, -272)
    f.note:SetMaxLetters(300)
    f.status = Text(f, 12, C.red)
    f.status:SetPoint("BOTTOMLEFT", 16, 50)
    f.status:SetPoint("RIGHT", -16, 0)
    f.status:SetJustifyH("LEFT")
    f.save = UI.Button(f, 140, 28, "Сохранить", "green", "check")
    f.save:SetPoint("BOTTOMLEFT", 16, 14)
    f.save:SetScript("OnClick", function()
        local d = { n = f.name:GetText():gsub("^%s+", ""):gsub("%s+$", ""), size = tonumber(f.size:GetText()) or 0,
            need = { T = tonumber(f.tanks:GetText()) or 0, H = tonumber(f.heals:GetText()) or 0 }, cls = {},
            note = f.note:GetText() ~= "" and f.note:GetText() or nil }
        for file, b in pairs(f.cls) do
            local n = tonumber(b:GetText()) or 0
            if n > 0 then d.cls[file] = n end
        end
        local ok, err, id = Comp.SaveTemplate(cur, d)
        if not ok then f.status:SetText(err or "Не получилось.") return end
        cur = id
        v.template = id
        f.status:SetText("")
        f:Hide()
        Status("Шаблон сохранён.", true)
        v.Refresh()
    end)
    f.del = UI.Button(f, 110, 28, "Удалить", "danger", "trash")
    f.del:SetPoint("LEFT", f.save, "RIGHT", 6, 0)
    f.del:SetScript("OnClick", function()
        if not cur then return end
        UI.Confirm("Удалить шаблон у всех?", "Удалить", function()
            Comp.DeleteTemplate(cur)
            cur = nil
            f:Hide()
            v.Refresh()
        end)
    end)
    local close = UI.Button(f, 110, 28, "Закрыть", "dark", "close")
    close:SetPoint("BOTTOMRIGHT", -16, 14)
    close:SetScript("OnClick", function() f:Hide() end)
    function f:Load()
        local d = cur and ns.Sync.Get(Comp.COLL, cur)
        f.name:SetText(d and d.n or "")
        f.size:SetText(tostring(d and d.size or 20))
        f.tanks:SetText(tostring(d and d.need.T or 2))
        f.heals:SetText(tostring(d and d.need.H or 4))
        for file, b in pairs(f.cls) do b:SetText(d and d.cls[file] and tostring(d.cls[file]) or "") end
        f.note:SetText(d and d.note or "")
        f.del:SetShown(d ~= nil and Comp.CanEdit())
        f.status:SetText("")
    end
    function f:Open(id)
        cur = id ~= "" and id or nil
        local items = { { value = "", text = "Новый шаблон" } }
        for _, it in ipairs(Comp.Templates()) do items[#items + 1] = { value = it.id, text = it.d.n } end
        f.pick:SetItems(items)
        f.pick:SetValue(cur or "")
        f.save:SetShown(Comp.CanEdit())
        f:Load()
        if not Comp.CanEdit() then f.status:SetText("Шаблоны меняют глава и те, кто проводит рейды.") end
        f:Show()
    end
    f:Hide()
    return f
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

ns.RaidTabs.comp = {
    Build = function(page)
        local w, h = page:GetWidth(), page:GetHeight()
        local panel = UI.Panel(page, w, h - 38)
        panel:SetPoint("TOPLEFT", 0, -38)
        v.tplDrop = UI.Dropdown(panel, 220, 26, function(val)
            v.template = val
            v.Refresh()
        end)
        v.tplDrop:SetPoint("TOPLEFT", 10, -8)
        v.tplBtn = UI.Button(panel, 120, 26, "Шаблоны", "dark", "pencil")
        v.tplBtn:SetPoint("LEFT", v.tplDrop, "RIGHT", 6, 0)
        v.tplBtn:SetScript("OnClick", function() v.tplFrame:Open(v.template) end)
        v.arrange = UI.Button(panel, 200, 26, "Расставить по статику", "gold", "swords", C.gold)
        v.arrange:SetPoint("TOPRIGHT", -10, -8)
        v.arrange:SetScript("OnClick", function()
            local id = ns.Raids.MyActive()
            local s = id and ns.Raids.Get(id)
            local ok, err = ns.Statics.ArrangeRaid(s and s.s)
            if ok then Status("Расставляю игроков по группам статика.", true) else Status(err) end
        end)
        UI.Tooltip(v.arrange, "Расставить по статику", "Переносит игроков по группам так, как они стоят в статике идущего рейда.")
        v.roles = Text(panel, 13, C.text)
        v.roles:SetPoint("TOPLEFT", 12, -44)
        v.classes = Text(panel, 12, C.text)
        v.classes:SetPoint("TOPLEFT", 12, -64)
        v.classes:SetPoint("RIGHT", -12, 0)
        v.classes:SetJustifyH("LEFT")
        v.classes:SetWordWrap(false)
        v.warn = Text(panel, 12, C.text)
        v.warn:SetPoint("TOPLEFT", 12, -84)
        v.warn:SetPoint("RIGHT", -12, 0)
        v.warn:SetJustifyH("LEFT")
        v.warn:SetWordWrap(true)
        v.note = Text(panel, 11, C.dim)
        v.note:SetPoint("TOPLEFT", 12, -116)
        v.note:SetPoint("RIGHT", -12, 0)
        v.note:SetJustifyH("LEFT")
        v.note:SetWordWrap(false)
        v.groups = {}
        local gap = math.floor((w - 8 - 4 * GROUP_W) / 3)
        for g = 1, 8 do
            local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
            local box = BuildGroup(panel, g)
            box:SetPoint("TOPLEFT", 4 + col * (GROUP_W + gap), -136 - row * (GROUP_H + 8))
            v.groups[g] = box
        end
        v.hint = Text(panel, 11, C.dim)
        v.hint:SetPoint("BOTTOMLEFT", 12, 30)
        v.hint:SetPoint("RIGHT", -12, 0)
        v.hint:SetJustifyH("LEFT")
        v.status = Text(panel, 12, C.green)
        v.status:SetPoint("BOTTOMLEFT", 12, 10)
        v.status:SetPoint("RIGHT", -12, 0)
        v.status:SetJustifyH("LEFT")
        v.tplFrame = BuildTemplates(page)
    end,
    Refresh = function()
        Status("")
        v.Refresh()
    end,
}

local queued = false
local function Later()
    if queued or not (v.groups and v.groups[1]:IsVisible()) then return end
    queued = true
    C_Timer.After(0.3, function()
        queued = false
        v.Refresh()
    end)
end
ns.Listen("COMP_CHANGED", Later)
ns.Listen("SYNC_CHANGED", function(coll) if coll == Comp.COLL then Later() end end)

ns.RaidCompView = v -- for debugging
