-- GuildCrown: the "Состав" tab of the Рейды page — the raid as it is now:
-- roles, classes, what is missing against a static, the eight raid groups.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local Comp = ns.Comp

ns.RaidTabs = ns.RaidTabs or {}

local v = { static = nil, picked = false }

local function Colored(text, color)
    return ("|c%s%s|r"):format(UI.Hex(color), text)
end

local function Status(text, good)
    v.status:SetText(text or "")
    v.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

local ROLE_SHORT = { T = Tr["Т"], H = Tr["Л"], D = Tr["Б"] }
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
        items[#items + 1] = { text = Tr["Роль как в статике / игре"], func = function()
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
    head.text:SetText(Tr["Группа "] .. g)
    head:SetScript("OnClick", function() ClickGroup(g) end)
    box.head = head
    UI.Tooltip(head, Tr["Группа "] .. g, Tr["Выберите игрока, потом нажмите сюда: он перейдёт в эту группу."])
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
            if not m then return Tr["Свободное место. Выберите игрока, потом нажмите на заголовок группы."] end
            return (Tr["%s, %s (роль: %s)%s\nКлик: выбрать, потом клик по игроку в другой группе - поменять местами.\nПравый клик: роль."])
                :format(Comp.ROLE_TEXT[m.role], Comp.ClassName(m.class or ""), m.roleFrom, m.online and "" or Tr[", не в сети"])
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
                s.name:SetTextColor(UI.Unpack(UI.MemberColor({ classFile = m.class, online = m.online })))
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
    if v.selected then
        local still
        for _, m in ipairs(v.members) do if m.name == v.selected.name then still = m end end
        v.selected = still
    end
    -- The static: the one picked here, else the static of the raid going on.
    if not v.picked or (v.static and not ns.Statics.Get(v.static)) then
        v.static = Comp.ActiveStatic()
        v.picked = false
    end
    local items = { { value = "", text = Tr["Без статика"] } }
    for _, it in ipairs(ns.Statics.List()) do items[#items + 1] = { value = it.id, text = it.d.name } end
    v.staticDrop:SetItems(items)
    v.staticDrop:SetValue(v.static or "")
    local st = v.static and ns.Statics.Get(v.static)
    v.members = Comp.Members(st)
    local c = Comp.Counts(v.members)
    v.roles:SetText((Tr["%s %d   %s %d   %s %d   Всего %d"]):format(
        Colored(Tr["Танки"], ROLE_COLOR.T), c.roles.T, Colored(Tr["Лекари"], ROLE_COLOR.H), c.roles.H,
        Colored(Tr["Бойцы"], ROLE_COLOR.D), c.roles.D, c.total))
    local cls = {}
    for _, file in ipairs(Comp.CLASSES) do
        if c.classes[file] then
            cls[#cls + 1] = ("|c%s%s|r %d"):format(UI.Hex(UI.ClassColor(file)), Comp.ClassName(file), c.classes[file])
        end
    end
    v.classes:SetText(#cls > 0 and table.concat(cls, "   ") or "")
    local warn, extra, absent = Comp.Warnings(v.members, st)
    local guild = IsInGuild() and true or false -- without one there are no statics
    v.staticLabel:SetShown(guild)
    v.staticDrop:SetShown(guild)
    if not guild then
        v.warn:SetText("")
    elseif not st then
        v.warn:SetText(Colored(Tr["Выберите статик, чтобы сравнить рейд с его составом."], C.dim))
    elseif #warn == 0 then
        v.warn:SetText(Colored(Tr["Состав статика «"] .. st.name .. Tr["» собран."], C.green))
    else
        v.warn:SetText(Colored(Tr["Не хватает: "] .. table.concat(warn, " "), C.red))
    end
    local lines = {}
    if #absent > 0 then lines[#lines + 1] = Tr["Из статика нет в рейде: "] .. table.concat(absent, ", ") .. "." end
    if #extra > 0 then lines[#lines + 1] = Tr["В рейде, но не в статике: "] .. table.concat(extra, ", ") .. "." end
    v.note:SetText(table.concat(lines, "  "))
    v.arrange:SetShown(IsInRaid() and st ~= nil)
    v.hint:SetText(v.selected and (Tr["Выбран: "] .. v.selected.name .. Tr[". Нажмите на игрока в другой группе или на заголовок группы."])
        or (IsInRaid() and Tr["Клик по игроку - выбрать, затем клик по другой группе. Правый клик - роль."] or Tr["Группы появятся, когда вы в рейде."]))
    FillGroups()
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

ns.RaidTabs.comp = {
    Build = function(page)
        local w, h = page:GetWidth(), page:GetHeight()
        local panel = UI.Panel(page, w, h - 38)
        panel:SetPoint("TOPLEFT", 0, -38)
        local sl = Text(panel, 12, C.dim)
        sl:SetPoint("TOPLEFT", 12, -14)
        sl:SetText(Tr["Сравнить со статиком"])
        v.staticLabel = sl
        v.staticDrop = UI.Dropdown(panel, 220, 26, function(val)
            v.static = val ~= "" and val or nil
            v.picked = true
            v.Refresh()
        end)
        v.staticDrop:SetPoint("LEFT", sl, "RIGHT", 10, 0)
        UI.Tooltip(v.staticDrop, Tr["Статик"], Tr["Сколько нужно игроков, танков и лекарей и кто в составе - берётся из статика. "]
            .. Tr["По умолчанию - статик идущего рейда."])
        v.arrange = UI.Button(panel, 200, 26, Tr["Расставить по статику"], "gold", "swords", C.gold)
        v.arrange:SetPoint("TOPRIGHT", -10, -8)
        v.arrange:SetScript("OnClick", function()
            local ok, err = ns.Statics.ArrangeRaid(v.static)
            if ok then Status(Tr["Расставляю игроков по группам статика."], true) else Status(err) end
        end)
        UI.Tooltip(v.arrange, Tr["Расставить по статику"], Tr["Переносит игроков по группам так, как они стоят в выбранном статике."])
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
        v.note:SetWordWrap(true)
        v.note:SetMaxLines(2)
        v.groups = {}
        local gap = math.floor((w - 8 - 4 * GROUP_W) / 3)
        for g = 1, 8 do
            local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
            local box = BuildGroup(panel, g)
            box:SetPoint("TOPLEFT", 4 + col * (GROUP_W + gap), -150 - row * (GROUP_H + 8))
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
ns.Listen("SYNC_CHANGED", function(coll) if coll == ns.Statics.COLL or coll == ns.Raids.COLL then Later() end end)

ns.RaidCompView = v -- for debugging
