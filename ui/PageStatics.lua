-- GuildCrown: "Статики" page — list of statics, their groups of five and the
-- reserve, the create / edit form and the member picker.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text, Glyph = UI.Text, UI.Glyph
local St = ns.Statics

local LIST_W = 232
local LIST_ROW_H = 58
local SLOT_H = 19
local GAP = 6

local view = { selected = nil, picked = nil }

local ROLE_COLORS = ns.Roles.COLORS
local ROLE_SHORT = { T = Tr["Т"], H = Tr["Л"], D = Tr["Б"] }
local ANSWER_COLORS = { Y = C.green, L = C.yellow, N = C.red }

local function Selected()
    return view.selected and St.Get(view.selected)
end

local function Status(text, ok)
    view.status:SetText(text or "")
    view.status:SetTextColor(UI.Unpack(ok == false and C.red or (ok and C.green or C.dim)))
end

local function Result(ok, err, success)
    if ok then Status(success, true) else Status(err or Tr["Не получилось."], false) end
end

-- Done("Готово.", Action(...)): the action's error text reaches the status line.
local function Done(okText, ok, err)
    Result(ok, err, okText)
end

---------------------------------------------------------------------------
-- List of statics (left)
---------------------------------------------------------------------------

local function MakeListRow(row)
    row:RegisterForClicks("LeftButtonUp")
    row.sel = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.14, 1)
    row.sel:SetAllPoints()
    row.mine = Glyph(row, "crown", 12, C.gold)
    row.mine:SetPoint("TOPRIGHT", -6, -8)
    row.name = Text(row, 14, C.gold)
    row.name:SetPoint("TOPLEFT", 10, -7)
    row.name:SetPoint("RIGHT", -24, 0)
    row.name:SetWordWrap(false)
    row.sub = Text(row, 11, C.text)
    row.sub:SetPoint("TOPLEFT", 10, -25)
    row.sub:SetPoint("RIGHT", -8, 0)
    row.sub:SetWordWrap(false)
    row.fill = Text(row, 11, C.dim)
    row.fill:SetPoint("TOPLEFT", 10, -40)
    row.fill:SetPoint("RIGHT", -8, 0)
    row.fill:SetWordWrap(false)
    row:SetScript("OnClick", function(self)
        if not self.item then return end
        view.selected = self.item.id
        view.picked = nil
        view.applyForm.frame:Hide()
        Status("")
        view.Refresh()
    end)
end

local function FillListRow(row, item)
    local d = item.d
    row.sel:SetShown(item.id == view.selected)
    row.mine:SetShown(item.mine)
    row.name:SetText(d.name)
    local raid = d.raid ~= "" and ns.Data.PlaceName(d.raid) or Tr["рейд не указан"]
    local apps = St.CanEdit(d) and #St.Apps(item.id) or 0
    row.sub:SetText((apps > 0 and "|cffffcc2e" .. (Tr["Заявок: %d"]):format(apps) .. "|r |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t " or "")
        .. ("%d |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t %s"):format(d.size, raid))
    local online = #St.OnlineMembers(d) + (St.Find(d, ns.PlayerName()) and 1 or 0)
    row.fill:SetText((Tr["Состав %d/%d |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t в сети %d%s"]):format(St.Filled(d), d.size, online,
        d.schedule ~= "" and (" |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t " .. d.schedule) or ""))
end

---------------------------------------------------------------------------
-- Slots
---------------------------------------------------------------------------

local function SlotMenu(d, entry, editable)
    local id = view.selected
    local online = ns.Roster.IsOnline(entry.n)
    local me = ns.IsMe(entry.n)
    local items = {
        { text = online and Tr["Написать в ЛС"] or Tr["Написать в ЛС (не в сети)"], disabled = me or not online,
            func = function() ns.GuildActions.Whisper({ fullName = entry.n }) end },
        { text = Tr["Пригласить в группу"], disabled = me or not online,
            func = function() Done(Tr["Приглашение отправлено."], ns.GuildActions.InviteToGroup({ fullName = entry.n })) end },
    }
    if not editable then
        UI.ContextMenu(entry.n, items)
        return
    end
    items[#items + 1] = { separator = true }
    for _, r in ipairs(St.ROLES) do
        items[#items + 1] = {
            text = St.ROLE_NAMES[r], checked = entry.r == r, color = ROLE_COLORS[r],
            func = function() Result(St.SetRole(id, entry.n, r)) end,
        }
    end
    items[#items + 1] = { separator = true }
    local where = St.Find(d, entry.n)
    if where == "slot" then
        items[#items + 1] = { text = Tr["В запас"], disabled = #d.bench >= St.BENCH_MAX,
            func = function() Result(St.Place(id, entry.n, "bench")) end }
    end
    items[#items + 1] = { text = Tr["Убрать из статика"], color = C.red,
        func = function() Done(entry.n .. Tr[" убран из статика."], St.Remove(id, entry.n)) end }
    if St.ActiveCall(d) then
        items[#items + 1] = { separator = true }
        local current = St.Answer(id, d, entry.n)
        for _, a in ipairs({ "Y", "L", "N" }) do
            items[#items + 1] = {
                text = Tr["Ответ: "] .. St.ANSWER_NAMES[a], checked = current == a, color = ANSWER_COLORS[a],
                func = function() Result(St.Respond(id, entry.n, a)) end,
            }
        end
    end
    UI.ContextMenu(entry.n, items)
end

local function OpenPicker(target) view.OpenPicker(target) end

-- Puts `entry` (a player of the static) where it was dropped:
--   { slot = slotFrame } | { group = n } (first free slot) | { bench = true }
function view.DropOn(entry, target)
    local d = Selected()
    if not d or not entry or not St.CanEdit(d) then return end
    local id = view.selected
    if target.slot then
        local s = target.slot
        if s.entry and s.entry.n == entry.n then
            view.Refresh()
            return
        end
        if s.bench and s.entry then
            -- Onto a reserve player: they swap if the dragged one came from a slot.
            local where, i = St.Find(d, entry.n)
            if where == "slot" then Result(St.Place(id, s.entry.n, i)) end
        elseif s.bench then
            if St.Find(d, entry.n) ~= "bench" then Result(St.Place(id, entry.n, "bench")) end
        else
            Result(St.Place(id, entry.n, s.index))
        end
    elseif target.group then
        local free
        for k = 1, 5 do
            local index = (target.group - 1) * 5 + k
            if not d.slots[index] then free = index break end
        end
        local where, i = St.Find(d, entry.n)
        if where == "slot" and math.ceil(i / 5) == target.group then
            -- already in this group
        elseif free then
            Result(St.Place(id, entry.n, free))
        else
            Status((Tr["Группа %d заполнена: отпустите игрока на ячейку, чтобы поменять местами."]):format(target.group), false)
        end
    elseif target.bench then
        if St.Find(d, entry.n) ~= "bench" then Result(St.Place(id, entry.n, "bench")) end
    end
    view.Refresh()
end

---------------------------------------------------------------------------
-- Drag and drop between slots, groups and the reserve
---------------------------------------------------------------------------

local drag

-- What is under the cursor: { slot = } | { group = } | { bench = true } | nil
local function DropTarget()
    local d = Selected()
    if not d then return nil end
    for gi = 1, d.size / 5 do
        local g = view.groups[gi]
        for _, s in ipairs(g.slots) do
            if s:IsVisible() and s:IsMouseOver() then return { slot = s } end
        end
        if g:IsVisible() and g:IsMouseOver() then return { group = gi } end
    end
    for _, s in ipairs(view.bench.slots) do
        if s:IsVisible() and s:IsMouseOver() then return { slot = s } end
    end
    if view.bench:IsVisible() and view.bench:IsMouseOver() then return { bench = true } end
end

local function SetDropHighlight(target)
    local hover = target and target.slot
    local group = target and target.group
    for gi = 1, 8 do
        local g = view.groups[gi]
        g.dropHl:SetShown(group == gi)
        for _, s in ipairs(g.slots) do s.dropHl:SetShown(s == hover) end
    end
    for _, s in ipairs(view.bench.slots) do s.dropHl:SetShown(s == hover) end
    view.bench.dropHl:SetShown(target ~= nil and target.bench == true)
end

local function DragFrame()
    if drag then return drag end
    drag = CreateFrame("Frame", nil, UIParent)
    drag:SetFrameStrata("TOOLTIP")
    drag:SetSize(150, 22)
    UI.Solid(drag, "BACKGROUND", 0.06, 0.045, 0.03, 0.92):SetAllPoints()
    UI.Border(drag, C.gold[1], C.gold[2], C.gold[3], 0.9, 0)
    drag.icon = UI.ClassIcon(drag, nil, 16)
    drag.icon:SetPoint("LEFT", 3, 0)
    drag.name = Text(drag, 12, C.text)
    drag.name:SetPoint("LEFT", 23, 0)
    drag:Hide()
    drag:SetScript("OnUpdate", function(self)
        local scale = self:GetEffectiveScale()
        local x, y = GetCursorPosition()
        self:ClearAllPoints()
        self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / scale + 12, y / scale)
        SetDropHighlight(DropTarget())
    end)
    return drag
end

local function DragStart(slot)
    local d = Selected()
    if not d or not slot.entry or not St.CanEdit(d) then return end
    view.picked = nil
    view.dragging = slot.entry
    local f = DragFrame()
    local m = ns.Roster.Get(slot.entry.n)
    f.icon:SetClass(m and m.classFile)
    f.name:SetText(slot.entry.n)
    f.name:SetTextColor(UI.Unpack(UI.MemberColor(m, C.red)))
    f:SetWidth(math.min(220, f.name:GetStringWidth() + 32))
    f:SetScale(slot:GetEffectiveScale() / UIParent:GetEffectiveScale())
    f:Show()
    slot:SetAlpha(0.4)
    GameTooltip:Hide()
end

local function DragStop(slot)
    slot:SetAlpha(1)
    local entry = view.dragging
    view.dragging = nil
    if drag then drag:Hide() end
    local target = DropTarget()
    SetDropHighlight(nil)
    if entry and target then view.DropOn(entry, target) end
end

-- key: slot index or "b<i>" for the bench.
local function SlotClick(slot, button)
    local d = Selected()
    if not d then return end
    local entry = slot.entry
    if button == "RightButton" then
        if entry then SlotMenu(d, entry, St.CanEdit(d)) end
        return
    end
    if not St.CanEdit(d) then return end
    local picked = view.picked
    if picked then
        view.picked = nil
        view.DropOn(picked, { slot = slot })
        return
    end
    if entry then
        view.picked = entry
        Status(Tr["Выбран "] .. entry.n .. Tr[": кликните место, куда его поставить."])
        view.Refresh()
    elseif slot.bench then
        OpenPicker("bench")
    else
        OpenPicker(slot.index)
    end
end

local function MakeSlot(parent, w)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(w, SLOT_H - 2)
    s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    UI.Solid(s, "BACKGROUND", 0.02, 0.016, 0.012, 0.9):SetAllPoints()
    s.pickedBg = UI.Solid(s, "BACKGROUND", 1, 0.8, 0.3, 0.28, 2)
    s.pickedBg:SetAllPoints()
    s.dropHl = UI.Solid(s, "OVERLAY", 1, 0.85, 0.35, 0.30)
    s.dropHl:SetAllPoints()
    s.dropHl:Hide()
    s:RegisterForDrag("LeftButton")
    s:SetScript("OnDragStart", DragStart)
    s:SetScript("OnDragStop", DragStop)
    local hl = UI.Solid(s, "HIGHLIGHT", 1, 0.85, 0.6, 0.10)
    hl:SetAllPoints()
    s.icon = UI.ClassIcon(s, nil, 16)
    s.icon:SetPoint("LEFT", 3, 0)
    s.answer = Glyph(s, "dot", 9, C.green, "OVERLAY")
    s.answer:SetPoint("CENTER", s.icon, "BOTTOMRIGHT", -1, 2)
    s.role = Text(s, 11, C.text)
    s.role:SetPoint("RIGHT", -5, 0)
    s.gs = Text(s, 10, C.dim)
    s.gs:SetPoint("RIGHT", -17, 0)
    s.gs:SetJustifyH("RIGHT")
    s.name = Text(s, 12, C.text)
    s.name:SetPoint("LEFT", 23, 0)
    s.name:SetPoint("RIGHT", s.gs, "LEFT", -3, 0)
    s.name:SetJustifyH("LEFT")
    s.name:SetWordWrap(false)
    s:SetScript("OnClick", SlotClick)
    UI.Tooltip(s, function(self) return self.entry and self.entry.n end, function(self)
        local e = self.entry
        local d = Selected()
        local editable = d and St.CanEdit(d)
        if not e then
            return editable and Tr["Свободное место. Клик — добавить игрока."] or Tr["Свободное место."]
        end
        local m = ns.Roster.Get(e.n)
        local lines = {}
        if m then
            lines[#lines + 1] = (Tr["%d ур. %s, %s"]):format(m.level, m.className, m.rank)
            lines[#lines + 1] = m.online and (Tr["|cff59eb4dВ сети|r — "] .. m.zone) or (Tr["Был в сети "] .. (m.lastOnlineText or "?"))
        else
            lines[#lines + 1] = Tr["|cffff6644Не в гильдии|r"]
        end
        lines[#lines + 1] = Tr["Роль: "] .. St.ROLE_NAMES[e.r]
        lines[#lines + 1] = ns.GS.Describe(e.n)
        if d and St.ActiveCall(d) then
            local a = St.Answer(view.selected, d, e.n)
            lines[#lines + 1] = Tr["Сбор: "] .. (a and ("|c" .. UI.Hex(ANSWER_COLORS[a]) .. St.ANSWER_NAMES[a] .. "|r") or Tr["|cff999999не ответил|r"])
        end
        if editable then
            lines[#lines + 1] = Tr["|cff999999Перетащите или кликните, чтобы переставить. Правый клик — ЛС, роль и действия|r"]
        else
            lines[#lines + 1] = Tr["|cff999999Правый клик — написать в ЛС или пригласить в группу|r"]
        end
        return table.concat(lines, "\n")
    end)
    return s
end

local function FillSlot(s, entry, editable)
    s.entry = entry
    s.pickedBg:SetShown(entry ~= nil and view.picked ~= nil and view.picked.n == entry.n)
    if not entry then
        s.icon:Hide()
        s.answer:Hide()
        s.role:SetText("")
        s.gs:SetText("")
        s.name:SetText(editable and (view.picked and Tr["сюда"] or Tr["+ свободно"]) or "—")
        s.name:SetTextColor(UI.Unpack(view.picked and C.gold or C.faint))
        return
    end
    local m = ns.Roster.Get(entry.n)
    s.icon:Show()
    s.icon:SetClass(m and m.classFile)
    s.icon:SetDesaturated(not (m and m.online))
    s.name:SetText(entry.n)
    local color = UI.MemberColor(m, C.red)
    s.name:SetTextColor(UI.Unpack(color))
    s.gs:SetText(ns.GS.Get(entry.n) and ns.GS.Text(entry.n) or "")
    local d = Selected()
    if d and St.ActiveCall(d) then
        local a = St.Answer(view.selected, d, entry.n)
        s.answer:SetVertexColor(UI.Unpack(a and ANSWER_COLORS[a] or C.faint))
        s.answer:Show()
    else
        s.answer:Hide()
    end
    s.role:SetText(ROLE_SHORT[entry.r])
    s.role:SetTextColor(UI.Unpack(ROLE_COLORS[entry.r]))
end

---------------------------------------------------------------------------
-- Detail (right): header, groups, reserve
---------------------------------------------------------------------------

local function GroupBox(parent, title)
    local g = CreateFrame("Frame", nil, parent)
    UI.Solid(g, "BACKGROUND", 0, 0, 0, 0.25):SetAllPoints()
    UI.Border(g, C.bronze[1], C.bronze[2], C.bronze[3], 0.5, 0)
    g.title = Text(g, 11, C.gold)
    g.title:SetPoint("TOPLEFT", 6, -4)
    g.title:SetText(title)
    g.count = Text(g, 10, C.dim)
    g.count:SetPoint("TOPRIGHT", -6, -5)
    g.dropHl = UI.Solid(g, "BORDER", 1, 0.8, 0.3, 0.12)
    g.dropHl:SetAllPoints()
    g.dropHl:Hide()
    g.slots = {}
    return g
end

local function LayoutGroups(d)
    local w = view.right:GetWidth() - 20
    local groups = d.size / 5
    local cols = math.min(4, groups)
    local gw = math.floor((w - (cols - 1) * GAP) / cols)
    local gh = 20 + 5 * SLOT_H + 4
    for gi = 1, 8 do
        local g = view.groups[gi]
        local shown = gi <= groups
        g:SetShown(shown)
        if shown then
            local col = (gi - 1) % cols
            local rowN = math.floor((gi - 1) / cols)
            g:ClearAllPoints()
            g:SetPoint("TOPLEFT", col * (gw + GAP), -rowN * (gh + GAP))
            g:SetSize(gw, gh)
            for k = 1, 5 do
                local s = g.slots[k]
                s:SetWidth(gw - 8)
            end
        end
    end
    local rows = math.ceil(groups / cols)
    return rows * gh + (rows - 1) * GAP
end

function view.UpdateDetail()
    local d = Selected()
    view.detail:SetShown(d ~= nil)
    view.noSelection:SetShown(d == nil)
    if not d then return end
    local editable = St.CanEdit(d)
    local manage = St.CanManage(d)

    view.dName:SetText(d.name)
    local parts = {}
    if d.raid ~= "" then parts[#parts + 1] = ns.Data.PlaceName(d.raid) end
    parts[#parts + 1] = d.size .. Tr[" игроков"]
    if d.schedule ~= "" then parts[#parts + 1] = d.schedule end
    local limits = ns.Audience.NeedText(St.Limits(d))
    if limits then parts[#parts + 1] = limits end
    view.dSub:SetText(table.concat(parts, " |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t "))
    local leader = d.leader and ns.Roster.Get(d.leader)
    view.dLeader:SetText((Tr["Лидер: %s   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   создал: %s%s"]):format(
        d.leader and ("|c" .. UI.Hex(UI.MemberColor(leader, C.text)) .. d.leader .. "|r") or Tr["не назначен"],
        d.owner, (d.note and d.note ~= "") and ("   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   |cffeee4cc" .. d.note .. "|r") or ""))
    local c = St.RoleCounts(d)
    local need = d.need or {}
    local function RoleNum(r) return need[r] and need[r] > 0 and (c[r] .. "/" .. need[r]) or tostring(c[r]) end
    local sum, known = 0, 0
    for _, e in pairs(d.slots) do
        local g = ns.GS.Get(e.n)
        if g and g > 0 then sum, known = sum + g, known + 1 end
    end
    local avg = known > 0 and math.floor(sum / known) or nil
    view.dRoles:SetText((Tr["|cff73a6ffТанки %s|r   |cff66f273Лекари %s|r   |cffff7359Бойцы %d|r   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   занято %d из %d, в запасе %d%s"])
        :format(RoleNum("T"), RoleNum("H"), c.D, St.Filled(d), d.size, #d.bench,
            avg and (Tr["   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   средний ГС |c"] .. UI.Hex(ns.GS.Color(avg)) .. avg .. "|r") or ""))
    view.edit:SetShown(editable)
    view.delete:SetShown(manage)
    view.invite:SetActive(#St.OnlineMembers(d) > 0)
    view.arrange:SetActive(IsInRaid() and St.Filled(d) > 0)
    view.vacancy:SetActive(St.Vacancies(d).total > 0)

    -- Roll call
    local call = St.ActiveCall(d)
    local me = ns.PlayerName()
    local inStatic = St.Find(d, me) ~= nil
    if call then
        local n = St.CallCounts(view.selected, d)
        local asked = ns.Whisper.Waiting(St.CallKey(view.selected, call))
        view.callText:SetText((Tr["Сбор%s:  |cff59eb4d%d|r / |cffffcc2e%d|r / |cfff24030%d|r, молчат %d%s"])
            :format(call.w ~= "" and (" " .. call.w) or "", n.Y, n.L, n.N, n.none,
                asked > 0 and (Tr[", спрошены шёпотом "] .. asked) or ""))
    else
        view.callText:SetText(editable and Tr["Сбор не объявлен. Объявите, и участники ответят «Буду / Опоздаю / Не смогу»."] or Tr["Сбор не объявлен."])
    end
    local mine = call and St.Answer(view.selected, d, me)
    for a, b in pairs(view.answerButtons) do
        b:SetShown(call ~= nil and inStatic)
        b.sel:SetShown(mine == a)
    end
    view.callManage:SetShown(editable)
    view.callManage:SetLabel(call and Tr["Завершить"] or Tr["Объявить сбор"])
    -- The summary takes the room left of the visible buttons.
    local edge = editable and view.callManage or nil
    local applyShown = view.UpdateApply(d, editable, inStatic)
    if applyShown then edge = view.apply end
    if call and inStatic then edge = view.answerButtons.Y end
    view.callText:ClearAllPoints()
    view.callText:SetPoint("TOPLEFT", 12, -86)
    if edge then view.callText:SetPoint("RIGHT", edge, "LEFT", -6, 0)
    else view.callText:SetPoint("RIGHT", -12, 0) end

    local h = LayoutGroups(d)
    view.groupsArea:SetHeight(h)
    for gi = 1, d.size / 5 do
        local g = view.groups[gi]
        local filled = 0
        for k = 1, 5 do
            local index = (gi - 1) * 5 + k
            local e = d.slots[index]
            if e then filled = filled + 1 end
            FillSlot(g.slots[k], e, editable)
        end
        g.count:SetText(filled .. "/5")
    end

    -- Reserve: up to 10 in two columns
    local bench = view.bench
    bench:ClearAllPoints()
    bench:SetPoint("TOPLEFT", view.groupsArea, "BOTTOMLEFT", 0, -GAP - 2)
    bench:SetPoint("TOPRIGHT", view.groupsArea, "BOTTOMRIGHT", 0, -GAP - 2)
    local shownBench = math.min(St.BENCH_MAX, #d.bench + (editable and 1 or 0))
    local benchRows = math.max(1, math.min(5, math.ceil(shownBench / 2)))
    bench:SetHeight(20 + benchRows * SLOT_H + 4)
    bench.count:SetText(("%d/%d"):format(#d.bench, St.BENCH_MAX))
    local bw = math.floor((view.right:GetWidth() - 20 - 8 - GAP) / 2)
    for i = 1, St.BENCH_MAX do
        local s = bench.slots[i]
        local col = (i - 1) % 2
        local r = math.floor((i - 1) / 2)
        s:SetWidth(bw)
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", 4 + col * (bw + GAP), -20 - r * SLOT_H)
        local e = d.bench[i]
        local shown = e ~= nil or (editable and i == #d.bench + 1)
        s:SetShown(shown and r < 5)
        if shown then FillSlot(s, e, editable) end
    end
    view.emptyBench:SetShown(#d.bench == 0 and not editable)

    view.hint:SetText(editable
        and Tr["Клик по пустому месту — добавить игрока. Перетащите игрока на другое место, в группу или в запас (или кликните его, затем место). Правый клик — роль, запас, убрать."]
        or Tr["Изменять состав могут лидер статика, его создатель и ранги с правом «Управлять любым статиком»."])
end

---------------------------------------------------------------------------
-- Applications: the player's own button, and the list for those who decide
---------------------------------------------------------------------------

local applyForm, apps = {}, {}

-- The button of a player outside the static and, for those who do not run the
-- roll call, a line in its place. Returns whether the button is shown.
function view.UpdateApply(d, editable, inStatic)
    local waiting = editable and #St.Apps(view.selected) or 0
    view.apps:SetShown(waiting > 0)
    view.apps:SetLabel((Tr["Заявки: %d"]):format(waiting))
    if apps.frame:IsShown() then
        if waiting == 0 then apps.frame:Hide() else apps.list:SetItems(St.Apps(view.selected)) end
    end
    local shown = not inStatic and not St.IsMine(d)
    view.apply:SetShown(shown)
    if not shown then
        applyForm.frame:Hide()
        return false
    end
    view.apply:ClearAllPoints()
    if editable then view.apply:SetPoint("RIGHT", view.callManage, "LEFT", -4, 0)
    else view.apply:SetPoint("TOPRIGHT", -10, -82) end
    local a, by = St.AppOf(view.selected, ns.PlayerName())
    local pending = a and not a.st
    local why = not pending and ns.Audience.WhyNot(St.Limits(d), ns.PlayerName())
    view.apply:SetLabel(pending and Tr["Отозвать заявку"] or Tr["Подать заявку"])
    view.apply:SetActive(not why)
    if why then applyForm.frame:Hide() end
    if editable and not why and not a then return true end
    view.callText:SetText(why and "|cfff24030" .. (Tr["Вы не подходите: %s."]):format(why) .. "|r"
        or pending and Tr["|cffffcc2eВаша заявка отправлена|r, ждёт решения лидера."]
        or a and (Tr["|cfff24030Заявку отклонил %s.|r Можно подать ещё раз."]):format(by)
        or Tr["Вы не в этом статике."])
    return true
end

local function BuildApplyForm(parent)
    local f = UI.Panel(parent, parent:GetWidth() - 20, 148)
    f:SetPoint("TOPLEFT", 10, -104)
    f:SetFrameLevel(parent:GetFrameLevel() + 35)
    f:EnableMouse(true)
    applyForm.frame = f
    applyForm.title = UI.PanelHeader(f, "person_add", Tr["Заявка в статик"])
    local function Label(y, text)
        local t = Text(f, 13, C.dim)
        t:SetPoint("TOPLEFT", 14, y - 5)
        t:SetText(text)
    end
    Label(-44, Tr["Роль"])
    applyForm.role = UI.Dropdown(f, 160, 26, function(v) applyForm.roleValue = v end)
    applyForm.role:SetPoint("TOPLEFT", 120, -44)
    local roles = {}
    for i, r in ipairs(St.ROLES) do roles[i] = { value = r, text = St.ROLE_NAMES[r] } end
    applyForm.role:SetItems(roles)
    Label(-76, Tr["Комментарий"])
    applyForm.text = UI.EditBox(f, f:GetWidth() - 134, 26, Tr["необязательно: опыт, когда можете играть"])
    applyForm.text:SetPoint("TOPLEFT", 120, -76)
    applyForm.text:SetMaxLetters(St.APP_TEXT)
    applyForm.send = UI.Button(f, 140, 26, Tr["Отправить"], "green", "check")
    applyForm.send:SetPoint("BOTTOMLEFT", 14, 10)
    local cancel = UI.Button(f, 110, 26, Tr["Отмена"], "dark", "close")
    cancel:SetPoint("LEFT", applyForm.send, "RIGHT", 8, 0)
    cancel:SetScript("OnClick", function() f:Hide() end)
    applyForm.send:SetScript("OnClick", function()
        local ok, err = St.Apply(applyForm.id, applyForm.roleValue, applyForm.text:GetText())
        f:Hide()
        Result(ok, err, Tr["Заявка отправлена. Лидер увидит её, когда будет в игре."])
        view.Refresh()
    end)
    f:Hide()
end

function view.OpenApply()
    local d = Selected()
    if not d then return end
    local me = ns.PlayerName()
    local m = ns.Roster.Get(me)
    applyForm.id = view.selected
    applyForm.title:SetText((Tr["Заявка в статик «%s»"]):format(d.name))
    applyForm.roleValue = m and ns.Roles.Get(m) or St.DefaultRole(me)
    applyForm.role:SetValue(applyForm.roleValue)
    applyForm.text:SetText("")
    applyForm.frame:Show()
end

local function BuildApps(parent)
    local f = UI.Panel(parent, parent:GetWidth(), parent:GetHeight())
    f:SetPoint("TOPLEFT")
    f:SetFrameLevel(parent:GetFrameLevel() + 30)
    f:EnableMouse(true)
    apps.frame = f
    UI.PanelHeader(f, "person_add", Tr["Заявки в статик"])
    local close = UI.Button(f, 26, 26, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -6)
    close:SetScript("OnClick", function() f:Hide() end)
    apps.status = Text(f, 12, C.dim)
    apps.status:SetPoint("BOTTOMLEFT", 12, 10)
    apps.status:SetPoint("RIGHT", -12, 0)
    local function Decide(okText, ok, err)
        apps.status:SetText(ok and okText or err or Tr["Не получилось."])
        apps.status:SetTextColor(UI.Unpack(ok and C.green or C.red))
        Result(ok, err, okText)
        view.Refresh()
    end
    apps.list = UI.ScrollList(f, 14, 28, function(row)
        row:RegisterForClicks("RightButtonUp")
        row.icon = UI.ClassIcon(row, nil, 18)
        row.icon:SetPoint("LEFT", 6, 0)
        local function Cell(x, w, color)
            local t = Text(row, 12, color or C.dim)
            t:SetPoint("LEFT", x, 0)
            t:SetWidth(w)
            t:SetJustifyH("LEFT")
            t:SetWordWrap(false)
            return t
        end
        row.name = Cell(30, 160)
        row.level = Cell(194, 24)
        row.gs = Cell(222, 44)
        row.role = Cell(270, 60)
        row.no = UI.Button(row, 26, 22, nil, "danger", "close")
        row.no:SetPoint("RIGHT", -4, 0)
        UI.Tooltip(row.no, Tr["Отклонить"], Tr["Игрок увидит, что заявка отклонена, и сможет подать новую."])
        row.yes = UI.Button(row, 26, 22, nil, "green", "check")
        row.yes:SetPoint("RIGHT", row.no, "LEFT", -4, 0)
        UI.Tooltip(row.yes, Tr["Принять"], Tr["Поставить на первое свободное место, а если мест нет - в запас. Переставить можно потом."])
        row.text = Cell(334, 10, C.text)
        row.text:SetPoint("RIGHT", row.yes, "LEFT", -6, 0)
        row.yes:SetScript("OnClick", function()
            local name = row.item and row.item.name
            if not name then return end
            local ok, err, where = St.AcceptApp(view.selected, name)
            Decide(name .. (where == "bench" and Tr[" добавлен в запас."] or Tr[" добавлен в статик."]), ok, err)
        end)
        row.no:SetScript("OnClick", function()
            local name = row.item and row.item.name
            if name then Decide((Tr["Заявка отклонена: %s."]):format(name), St.DeclineApp(view.selected, name)) end
        end)
        row:SetScript("OnClick", function(self)
            local m = self.item and self.item.m
            if not m or not m.online then return end
            UI.ContextMenu(m.name, { { text = Tr["Написать в ЛС"], func = function() ns.GuildActions.Whisper(m) end } })
        end)
        UI.Tooltip(row, function(self) return self.item and self.item.name end, function(self)
            local a = self.item
            if not a then return nil end
            local plays = ns.Schedule.Text(a.name)
            return (Tr["%d ур. %s, %s"]):format(a.m.level, a.m.className, a.m.rank)
                .. "\n" .. ns.GS.Describe(a.name)
                .. (plays and "\n" .. Tr["Играет: "] .. plays or "")
                .. "\n" .. (Tr["Подана: %s"]):format(ns.Events.WhenText(a.at))
                .. (a.text ~= "" and "\n\n" .. a.text or "")
                .. (a.m.online and Tr["\n|cff999999Правый клик — написать в ЛС|r"] or "")
        end)
    end, function(row, a)
        local color = UI.MemberColor(a.m)
        row.icon:SetClass(a.m.classFile)
        row.icon:SetDesaturated(not a.m.online)
        row.name:SetText(a.name)
        row.name:SetTextColor(UI.Unpack(color))
        row.level:SetText(a.m.level)
        row.gs:SetText(ns.GS.Text(a.name))
        row.role:SetText(St.ROLE_NAMES[a.r])
        row.role:SetTextColor(UI.Unpack(ROLE_COLORS[a.r]))
        row.text:SetText(a.text)
    end)
    apps.list:SetPoint("TOPLEFT", 8, -46)
    apps.list:SetPoint("TOPRIGHT", -8, -46)
    f:Hide()
end

function view.OpenApps()
    view.picker:Hide()
    apps.status:SetText("")
    apps.list.offset = 0
    apps.list:SetItems(St.Apps(view.selected))
    apps.frame:Show()
end
view.applyForm, view.appList = applyForm, apps -- for tests

---------------------------------------------------------------------------
-- Create / edit form
---------------------------------------------------------------------------

local form = {}

local function FormRow(parent, y, label)
    local t = Text(parent, 13, C.dim)
    t:SetPoint("TOPLEFT", 16, y - 5)
    t:SetText(label)
    return t
end

local function BuildForm(parent)
    local f = UI.Panel(parent, parent:GetWidth(), parent:GetHeight())
    f:SetPoint("TOPLEFT")
    f:SetFrameLevel(parent:GetFrameLevel() + 30)
    f:EnableMouse(true)
    form.frame = f
    form.title = UI.PanelHeader(f, "swords", Tr["Новый статик"])
    local x, w = 150, parent:GetWidth() - 150 - 16

    FormRow(f, -52, Tr["Название"])
    form.name = UI.EditBox(f, w, 26, Tr["например, «Основа MC»"])
    form.name:SetPoint("TOPLEFT", x, -52)
    form.name:SetMaxLetters(40)

    FormRow(f, -90, Tr["Размер"])
    form.size = UI.Dropdown(f, 160, 26, function(v) form.sizeValue = v form.ShowGroup() end)
    form.size:SetPoint("TOPLEFT", x, -90)
    form.size:SetItems({
        { value = 10, text = Tr["10 игроков (2 группы)"] },
        { value = 20, text = Tr["20 игроков (4 группы)"] },
        { value = 40, text = Tr["40 игроков (8 групп)"] },
    })

    -- A new static: with the players of the group we are in.
    form.group = UI.Toggle(f, false, function(on) form.UseGroup(on) end)
    form.group:SetPoint("LEFT", form.size, "RIGHT", 16, 0)
    form.groupText = Text(f, 13, C.text)
    form.groupText:SetPoint("LEFT", form.group, "RIGHT", 8, 0)
    form.groupText:SetPoint("RIGHT", -16, 0)
    form.groupText:SetWordWrap(false)
    UI.Tooltip(form.group, Tr["Состав из рейда"], Tr["Записать в статик всех, кто сейчас с вами в рейде или группе, по тем же группам и с их ролями. Берём только игроков вашей гильдии."])
    -- What would be taken with the size chosen now.
    function form.ShowGroup()
        local g = not form.id and St.FromGroup(form.sizeValue) or nil
        form.group:SetShown(g ~= nil)
        form.groupText:SetShown(g ~= nil)
        if not g then form.withGroup = false return end
        local text = (Tr["состав из рейда: %d"]):format(g.count)
        if #g.strangers > 0 then text = text .. (Tr[", не из гильдии: %d"]):format(#g.strangers) end
        if #g.left > 0 then text = text .. (Tr[", не поместились: %d"]):format(#g.left) end
        form.groupText:SetText(text)
        form.groupText:SetTextColor(UI.Unpack(form.withGroup and C.text or C.dim))
    end
    function form.UseGroup(on)
        form.withGroup = on
        form.group:SetOn(on)
        local g = on and St.FromGroup()
        if g then
            form.sizeValue = g.size
            form.size:SetValue(g.size)
            local here = St.RaidHere()
            if here and form.raid:GetText() == "" then form.SetRaid(here) end
        end
        form.ShowGroup()
    end

    -- Raid: pick from the list; "Другой..." shows a field for any name.
    FormRow(f, -128, Tr["Рейд"])
    form.raidPick = UI.Dropdown(f, 220, 26, function(v)
        if v ~= "\0other" then
            form.SetRaid(v)
            return
        end
        -- Free text: start empty unless a custom name is already there.
        local current = form.raid:GetText()
        for _, r in ipairs(St.RAIDS) do if r == current then current = "" end end
        form.SetRaid(current, true)
    end)
    form.raidPick:SetPoint("TOPLEFT", x, -128)
    local raids = { { value = "", text = Tr["не указан"] } }
    for _, r in ipairs(St.RAIDS) do raids[#raids + 1] = { value = r, text = r } end
    raids[#raids + 1] = { value = "\0other", text = Tr["Другой..."] }
    form.raidPick:SetItems(raids)
    form.raid = UI.EditBox(f, w - 226, 26, Tr["название рейда"])
    form.raid:SetPoint("LEFT", form.raidPick, "RIGHT", 6, 0)
    form.raid:SetMaxLetters(40)
    -- Shows `raid` in the list, or the free-text field for other names.
    function form.SetRaid(raid, other)
        local known = raid == ""
        for _, r in ipairs(St.RAIDS) do if r == raid then known = true end end
        if other or not known then
            form.raidPick:SetValue("\0other")
            form.raid:SetText(raid)
            form.raid:Show()
            if other then form.raid:SetFocus() end
        else
            form.raidPick:SetValue(raid)
            form.raid:SetText(raid)
            form.raid:Hide()
        end
    end

    FormRow(f, -166, Tr["Расписание"])
    form.schedule = UI.EditBox(f, w, 26, Tr["например, «Ср и Пт, 20:00»"])
    form.schedule:SetPoint("TOPLEFT", x, -166)
    form.schedule:SetMaxLetters(60)

    FormRow(f, -204, Tr["Лидер"])
    form.leader = UI.EditBox(f, 220, 26, Tr["имя игрока"])
    form.leader:SetPoint("TOPLEFT", x, -204)
    form.leader:SetMaxLetters(48)
    form.leaderHint = Text(f, 11, C.dim)
    form.leaderHint:SetPoint("LEFT", form.leader, "RIGHT", 10, 0)
    form.leaderHint:SetPoint("RIGHT", -16, 0)
    form.leaderHint:SetWordWrap(true)

    FormRow(f, -242, Tr["Заметка"])
    form.note = UI.EditBox(f, w, 26, Tr["необязательно: требования, сбор, ссылки"])
    form.note:SetPoint("TOPLEFT", x, -242)
    form.note:SetMaxLetters(200)

    FormRow(f, -280, Tr["Нужно"])
    form.needT = UI.EditBox(f, 60, 26, "0")
    form.needT:SetPoint("TOPLEFT", x, -280)
    form.needT:SetNumeric(true)
    form.needT:SetMaxLetters(2)
    form.needT:SetJustifyH("CENTER")
    local tl = Text(f, 13, C.text)
    tl:SetPoint("LEFT", form.needT, "RIGHT", 8, 0)
    tl:SetText(Tr["танков"])
    form.needH = UI.EditBox(f, 60, 26, "0")
    form.needH:SetPoint("LEFT", tl, "RIGHT", 18, 0)
    form.needH:SetNumeric(true)
    form.needH:SetMaxLetters(2)
    form.needH:SetJustifyH("CENTER")
    local hl = Text(f, 13, C.text)
    hl:SetPoint("LEFT", form.needH, "RIGHT", 8, 0)
    hl:SetText(Tr["лекарей  —  остальные места для бойцов, по ним считаются вакансии"])
    hl:SetPoint("RIGHT", -16, 0)
    hl:SetWordWrap(false)

    FormRow(f, -318, Tr["Для заявок"])
    local function Limit(anchor, gap, text, letters)
        local t = Text(f, 13, C.text)
        if anchor then t:SetPoint("LEFT", anchor, "RIGHT", gap, 0) else t:SetPoint("TOPLEFT", x, -323) end
        t:SetText(text)
        local box = UI.EditBox(f, 60, 26, Tr["любой"])
        box:SetPoint("LEFT", t, "RIGHT", 8, 0)
        box:SetNumeric(true)
        box:SetMaxLetters(letters)
        return box
    end
    form.lo = Limit(nil, 0, Tr["уровень от"], 2)
    form.gs = Limit(form.lo, 18, Tr["ГС от"], 5)

    form.status = Text(f, 12, C.red)
    form.status:SetPoint("TOPLEFT", 16, -356)
    form.status:SetPoint("RIGHT", -16, 0)
    form.status:SetWordWrap(true)

    form.save = UI.Button(f, 180, 30, Tr["Сохранить"], "green", "check")
    form.save:SetPoint("TOPLEFT", 16, -388)
    form.cancel = UI.Button(f, 140, 30, Tr["Отмена"], "dark", "close")
    form.cancel:SetPoint("LEFT", form.save, "RIGHT", 8, 0)
    form.cancel:SetScript("OnClick", function() f:Hide() end)
    form.save:SetScript("OnClick", function()
        local leader = form.leader:GetText():gsub("^%s+", ""):gsub("%s+$", "")
        if leader ~= "" then
            local m = ns.Roster.Get(leader)
            if not m then
                form.status:SetText(Tr["Игрока «"] .. leader .. Tr["» нет в гильдии. Имя пишется полностью, как в списке гильдии."])
                return
            end
            leader = m.name
        end
        local fields = {
            name = form.name:GetText(), size = form.sizeValue, raid = form.raid:GetText(),
            schedule = form.schedule:GetText(), note = form.note:GetText(), leader = leader,
        }
        local t, h = tonumber(form.needT:GetText()) or 0, tonumber(form.needH:GetText()) or 0
        if t + h > (form.sizeValue or 40) then
            form.status:SetText(Tr["Танков и лекарей вместе больше, чем мест в статике."])
            return
        end
        fields.need = (t > 0 or h > 0) and { T = t, H = h } or nil
        local lo, gs = tonumber(form.lo:GetText()) or 0, tonumber(form.gs:GetText()) or 0
        fields.lo, fields.gs = lo > 0 and lo or nil, gs > 0 and gs or nil
        local ok, err, id
        local g = not form.id and form.withGroup and St.FromGroup(form.sizeValue) or nil -- who is there now
        if g then fields.slots, fields.bench = g.slots, g.bench end
        if form.id then
            ok, err = St.Update(form.id, fields)
            id = form.id
        else
            ok, err, id = St.Create(fields)
        end
        if not ok then
            form.status:SetText(err or Tr["Не получилось сохранить."])
            return
        end
        f:Hide()
        view.selected = id
        if g then
            local text = (Tr["Статик создан, игроков: %d."]):format(g.count)
            if #g.strangers > 0 then text = text .. " " .. Tr["Не из гильдии: "] .. table.concat(g.strangers, ", ") .. "." end
            if #g.left > 0 then text = text .. " " .. Tr["Не поместились: "] .. table.concat(g.left, ", ") .. "." end
            Status(text, true)
        else
            Status(form.id and Tr["Статик сохранён."] or Tr["Статик создан. Добавьте игроков в группы."], true)
        end
        view.Refresh()
    end)
    f:Hide()
end

-- group = true: a new one with the players of our group.
function view.OpenForm(id, group)
    view.picker:Hide()
    local d = id and St.Get(id)
    form.id = d and id or nil
    form.title:SetText(d and Tr["Настройки статика"] or Tr["Новый статик"])
    form.name:SetText(d and d.name or "")
    form.sizeValue = d and d.size or 40
    form.size:SetValue(form.sizeValue)
    form.SetRaid(d and ns.Data.PlaceName(d.raid) or "")
    form.schedule:SetText(d and d.schedule or "")
    form.note:SetText(d and d.note or "")
    form.needT:SetText(d and d.need and d.need.T and tostring(d.need.T) or "")
    form.needH:SetText(d and d.need and d.need.H and tostring(d.need.H) or "")
    form.lo:SetText(d and d.lo and tostring(d.lo) or "")
    form.gs:SetText(d and d.gs and tostring(d.gs) or "")
    form.leader:SetText(d and (d.leader or "") or (ns.PlayerName() or ""))
    local canLead = not d or St.CanManage(d)
    form.leader:SetEnabled(canLead)
    form.leaderHint:SetText(canLead and Tr["Лидер может менять состав статика."]
        or Tr["Лидера меняет создатель статика или офицер."])
    form.status:SetText("")
    form.UseGroup(group == true and not d)
    form.frame:Show()
    form.name:SetFocus()
end

---------------------------------------------------------------------------
-- Roll-call form: when, and whether to tell the guild chat
---------------------------------------------------------------------------

local callForm = {}

local function BuildCallForm(parent)
    local f = UI.Panel(parent, parent:GetWidth() - 20, 112)
    f:SetPoint("TOPLEFT", 10, -104)
    f:SetFrameLevel(parent:GetFrameLevel() + 35)
    f:EnableMouse(true)
    callForm.frame = f
    UI.PanelHeader(f, "calendar", Tr["Объявить сбор"])
    local l = Text(f, 13, C.dim)
    l:SetPoint("TOPLEFT", 14, -50)
    l:SetText(Tr["Когда"])
    callForm.when = UI.EditBox(f, 260, 26, Tr["например, «Ср 20:00, сбор у входа»"])
    callForm.when:SetPoint("TOPLEFT", 70, -45)
    callForm.when:SetMaxLetters(60)
    callForm.chat = UI.Check(f, 18)
    callForm.chat:SetPoint("LEFT", callForm.when, "RIGHT", 16, 0)
    local cl = Text(f, 12, C.text)
    cl:SetPoint("LEFT", callForm.chat, "RIGHT", 6, 0)
    cl:SetText(Tr["сообщить в чат гильдии"])
    local go = UI.Button(f, 140, 26, Tr["Объявить"], "green", "check")
    go:SetPoint("BOTTOMLEFT", 14, 10)
    local cancel = UI.Button(f, 110, 26, Tr["Отмена"], "dark", "close")
    cancel:SetPoint("LEFT", go, "RIGHT", 8, 0)
    cancel:SetScript("OnClick", function() f:Hide() end)
    local hint = Text(f, 11, C.dim)
    hint:SetPoint("LEFT", cancel, "RIGHT", 12, 0)
    hint:SetPoint("RIGHT", -12, 0)
    hint:SetWordWrap(true)
    hint:SetText(Tr["У кого стоит GuildCrown, появится окно с ответом. За остальных ответ отмечает лидер: правый клик по игроку."])
    go:SetScript("OnClick", function()
        local d = Selected()
        if not d then return end
        local when = callForm.when:GetText()
        local ok, err = St.StartCall(view.selected, when)
        if ok and callForm.chat.checked then
            local text = (Tr["[Статик «%s»] Сбор%s! Отметьтесь в GuildCrown или напишите %s: буду / опоздаю / не смогу."])
                :format(d.name, when ~= "" and (" " .. when) or "", ns.PlayerName() or Tr["мне"])
            for _, line in ipairs(ns.SplitChat(text, 2)) do SendChatMessage(line, "GUILD") end
        end
        f:Hide()
        Result(ok, err, Tr["Сбор объявлен."])
    end)
    f:Hide()
end

function view.OpenCallForm()
    local d = Selected()
    if not d then return end
    form.frame:Hide()
    view.picker:Hide()
    callForm.when:SetText(d.schedule or "")
    callForm.chat:SetChecked(false)
    callForm.frame:Show()
    callForm.when:SetFocus()
end

---------------------------------------------------------------------------
-- Member picker
---------------------------------------------------------------------------

local picker = { onlineOnly = false, search = "" }
local PICK_ROWS = 15

local function PickerItems()
    local d = Selected()
    local items = {}
    if not d then return items end
    local q = ns.Lower(picker.search)
    for _, m in ipairs(ns.Roster.list) do
        if not St.Find(d, m.name) and (not picker.onlineOnly or m.online)
            and (q == "" or ns.Lower(m.name):find(q, 1, true) or ns.Lower(m.className):find(q, 1, true)) then
            items[#items + 1] = m
        end
    end
    table.sort(items, function(a, b)
        if a.online ~= b.online then return a.online end
        if a.level ~= b.level then return a.level > b.level end
        local ga, gb = ns.GS.Get(a.name) or -1, ns.GS.Get(b.name) or -1
        if ga ~= gb then return ga > gb end
        return a.name < b.name
    end)
    return items
end

local function BuildPicker(parent)
    local f = UI.Panel(parent, parent:GetWidth(), parent:GetHeight())
    f:SetPoint("TOPLEFT")
    f:SetFrameLevel(parent:GetFrameLevel() + 30)
    f:EnableMouse(true)
    picker.frame = f
    picker.title = UI.PanelHeader(f, "person_add", Tr["Добавить игрока"])
    local close = UI.Button(f, 26, 26, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -6)
    close:SetScript("OnClick", function() f:Hide() end)

    picker.searchBox = UI.EditBox(f, 240, 26, Tr["Поиск: имя или класс"])
    picker.searchBox:SetPoint("TOPLEFT", 12, -46)
    picker.searchBox:HookScript("OnTextChanged", function(self)
        picker.search = self:GetText()
        picker.list:SetItems(PickerItems())
    end)
    local toggle = UI.Toggle(f, picker.onlineOnly, function(on)
        picker.onlineOnly = on
        picker.list:SetItems(PickerItems())
    end)
    toggle:SetPoint("LEFT", picker.searchBox, "RIGHT", 16, 0)
    local tl = Text(f, 13, C.text)
    tl:SetPoint("LEFT", toggle, "RIGHT", 8, 0)
    tl:SetText(Tr["Только онлайн"])

    picker.list = UI.ScrollList(f, PICK_ROWS, 24, function(row)
        row.icon = UI.ClassIcon(row, nil, 18)
        row.icon:SetPoint("LEFT", 6, 0)
        row.name = Text(row, 13, C.text)
        row.name:SetPoint("LEFT", 30, 0)
        row.name:SetWidth(180)
        row.name:SetWordWrap(false)
        row.level = Text(row, 12, C.dim)
        row.level:SetPoint("LEFT", 214, 0)
        row.gs = Text(row, 12, C.dim)
        row.gs:SetPoint("LEFT", 244, 0)
        row.rank = Text(row, 12, C.dim)
        row.rank:SetPoint("LEFT", 290, 0)
        row.rank:SetWidth(90)
        row.rank:SetWordWrap(false)
        row.where = Text(row, 12, C.dim)
        row.where:SetPoint("LEFT", 386, 0)
        row.where:SetPoint("RIGHT", -6, 0)
        row.where:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            local m = self.item
            if not m then return end
            f:Hide()
            local ok, err = St.Place(view.selected, m.name, picker.target)
            Result(ok, err, m.name .. (picker.target == "bench" and Tr[" добавлен в запас."] or Tr[" добавлен в статик."]))
            view.Refresh()
        end)
    end, function(row, m)
        row.icon:SetClass(m.classFile)
        row.icon:SetDesaturated(not m.online)
        row.name:SetText(m.name)
        local color = UI.MemberColor(m)
        row.name:SetTextColor(UI.Unpack(color))
        row.level:SetText(m.level)
        row.gs:SetText(ns.GS.Text(m.name))
        row.rank:SetText(m.rank)
        row.where:SetText(m.online and m.zone or (m.lastOnlineText or ""))
    end)
    picker.list:SetPoint("TOPLEFT", 8, -82)
    picker.list:SetPoint("TOPRIGHT", -8, -82)
    f:Hide()
end

function view.OpenPicker(target)
    form.frame:Hide()
    picker.target = target
    picker.title:SetText(target == "bench" and Tr["Добавить в запас"]
        or (Tr["Добавить в группу %d"]):format(math.ceil(target / 5)))
    picker.searchBox:SetText("")
    picker.search = ""
    picker.list.offset = 0
    picker.list:SetItems(PickerItems())
    picker.frame:Show()
    picker.searchBox:SetFocus()
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

function view.Refresh()
    if not view.list then return end
    local items = St.List()
    if view.selected and not St.Get(view.selected) then view.selected = nil end
    if not view.selected and items[1] then view.selected = items[1].id end
    view.list:SetItems(items)
    view.listEmpty:SetShown(#items == 0)
    view.create:SetShown(St.CanCreate())
    view.fromGroup:SetShown(St.CanCreate() and IsInGroup())
    view.listEmpty:SetText(St.CanCreate()
        and Tr["Статиков пока нет. Нажмите «Создать статик»."]
        or Tr["Статиков пока нет. Создают их ранги с правом «Создавать и удалять статики»."])
    view.UpdateDetail()
end

ns.Pages.statics = {
    Build = function(page)
        UI.PageTitle(page, Tr["Статики"])
        local w, h = page:GetWidth(), page:GetHeight()

        view.create = UI.Button(page, 180, 28, Tr["Создать статик"], "gold", "plus", C.gold)
        view.create:SetPoint("TOPRIGHT", 0, -2)
        view.create:SetScript("OnClick", function() view.OpenForm(nil) end)
        view.fromGroup = UI.Button(page, 190, 28, Tr["Из текущего рейда"], "dark", "plus", C.gold)
        view.fromGroup:SetPoint("RIGHT", view.create, "LEFT", -6, 0)
        view.fromGroup:SetScript("OnClick", function() view.OpenForm(nil, true) end)
        UI.Tooltip(view.fromGroup, Tr["Из текущего рейда"], Tr["Новый статик сразу с теми, кто сейчас с вами в рейде или группе. Состав потом можно изменить."])

        -- Left: list
        local left = UI.Panel(page, LIST_W, h - 38)
        left:SetPoint("TOPLEFT", 0, -38)
        local rows = math.floor((h - 38 - 12) / LIST_ROW_H)
        view.list = UI.ScrollList(left, rows, LIST_ROW_H, MakeListRow, FillListRow)
        view.list:SetPoint("TOPLEFT", 4, -6)
        view.list:SetPoint("TOPRIGHT", -4, -6)
        view.listEmpty = UI.EmptyText(left, "", -14)

        -- Right: detail
        local rw = w - LIST_W - 8
        local right = UI.Panel(page, rw, h - 38)
        right:SetPoint("TOPLEFT", LIST_W + 8, -38)
        view.right = right
        view.noSelection = UI.EmptyText(right, Tr["Выберите статик слева."], -20)

        local d = CreateFrame("Frame", nil, right)
        d:SetAllPoints()
        view.detail = d
        view.dName = Text(d, 18, C.gold, UI.TITLE_FONT)
        view.dName:SetPoint("TOPLEFT", 12, -10)
        view.dName:SetPoint("RIGHT", -320, 0)
        view.dName:SetWordWrap(false)
        view.dSub = Text(d, 12, C.text)
        view.dSub:SetPoint("TOPLEFT", 12, -32)
        view.dSub:SetPoint("RIGHT", -320, 0)
        view.dSub:SetWordWrap(false)
        view.dLeader = Text(d, 12, C.dim)
        view.dLeader:SetPoint("TOPLEFT", 12, -50)
        view.dLeader:SetPoint("RIGHT", -12, 0)
        view.dLeader:SetWordWrap(false)
        view.dRoles = Text(d, 12, C.text)
        view.dRoles:SetPoint("TOPLEFT", 12, -66)
        view.dRoles:SetPoint("RIGHT", -12, 0)
        view.dRoles:SetWordWrap(false)
        -- Roll-call row
        view.callManage = UI.Button(d, 112, 20, Tr["Объявить сбор"], "gold")
        view.callManage:SetPoint("TOPRIGHT", -10, -82)
        view.callManage:SetScript("OnClick", function()
            local s2 = Selected()
            if not s2 then return end
            if St.ActiveCall(s2) then
                local id = view.selected
                UI.Confirm(Tr["Завершить сбор? Ответы перестанут показываться."], Tr["Завершить"], function()
                    Done(Tr["Сбор завершён."], St.EndCall(id))
                end)
            else
                view.OpenCallForm()
            end
        end)
        UI.Tooltip(view.callManage, ns.TrC("Сбор", "call"), Tr["Объявить сбор статика: у участников с GuildCrown появится окно «Буду / Опоздаю / Не смогу», остальных спросит автошёпот (Настройки > Автошёпот). Цифры в строке: буду / опоздают / не смогут."])
        view.answerButtons = {}
        local prev = view.callManage
        for _, a in ipairs({ "N", "L", "Y" }) do
            local b = UI.Button(d, a == "Y" and 50 or 72, 20, St.ANSWER_NAMES[a], "dark")
            b:SetPoint("RIGHT", prev, "LEFT", -4, 0)
            b.text:SetTextColor(UI.Unpack(ANSWER_COLORS[a]))
            b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.25)
            b.sel:SetPoint("TOPLEFT", 2, -2)
            b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
            b:SetScript("OnClick", function()
                Done(Tr["Ваш ответ: "] .. St.ANSWER_NAMES[a] .. ".", St.Respond(view.selected, ns.PlayerName(), a))
            end)
            view.answerButtons[a] = b
            prev = b
        end
        view.callText = Text(d, 12, C.text)
        view.callText:SetWordWrap(false)
        view.callText:SetJustifyH("LEFT")

        view.delete = UI.Button(d, 32, 28, nil, "danger", "trash")
        view.delete:SetPoint("TOPRIGHT", -10, -10)
        UI.Tooltip(view.delete, Tr["Удалить статик"], Tr["Удалить статик у всех. Отменить нельзя."])
        view.delete:SetScript("OnClick", function()
            local s = Selected()
            if not s then return end
            local id = view.selected
            UI.Confirm((Tr["Удалить статик |cffffcc44%s|r у всех?\nОтменить это нельзя."]):format(s.name), Tr["Удалить"], function()
                local ok, err = St.Delete(id)
                if ok then view.selected = nil end
                Result(ok, err, Tr["Статик удалён."])
                view.Refresh()
            end)
        end)
        view.edit = UI.Button(d, 32, 28, nil, "dark", "pencil", C.gold)
        view.edit:SetPoint("RIGHT", view.delete, "LEFT", -6, 0)
        UI.Tooltip(view.edit, Tr["Настройки статика"], Tr["Название, размер, рейд, расписание, лидер и заметка."])
        view.edit:SetScript("OnClick", function() view.OpenForm(view.selected) end)
        view.vacancy = UI.Button(d, 32, 28, nil, "dark", "megaphone", C.gold)
        view.vacancy:SetPoint("RIGHT", view.edit, "LEFT", -6, 0)
        UI.Tooltip(view.vacancy, Tr["Свободные места"], function()
            local s2 = Selected()
            local text = s2 and St.VacancyText(s2)
            return text and (Tr["Объявить о свободных местах:\n|cffeee4cc"] .. text .. "|r") or Tr["Свободных мест нет."]
        end)
        view.vacancy:SetScript("OnClick", function()
            local s2 = Selected()
            local text = s2 and St.VacancyText(s2)
            if not text then return end
            UI.ContextMenu(Tr["Свободные места"], {
                { text = Tr["Написать в чат гильдии"], func = function()
                    SendChatMessage(text, "GUILD")
                    Status(Tr["Отправлено в чат гильдии."], true)
                end },
                { text = Tr["Написать в канал «Общий»"], func = function()
                    local ch = C_ChatInfo and C_ChatInfo.GetGeneralChannelLocalID and C_ChatInfo.GetGeneralChannelLocalID()
                    if type(ch) ~= "number" or ch <= 0 then
                        Status(Tr["Сначала подключитесь к каналу «Общий»."], false)
                        return
                    end
                    SendChatMessage(text, "CHANNEL", nil, ch)
                    Status(Tr["Отправлено в «Общий»."], true)
                end },
                { text = Tr["Подставить в рекламу набора"], disabled = not (ns.Recruit and ns.Perms.ICan("recruit")), func = function()
                    ns.Recruit.SetAnnouncement(text, function()
                        Status(Tr["Текст подставлен в объявление во вкладке «Набор»."], true)
                    end)
                end },
            })
        end)
        view.arrange = UI.Button(d, 32, 28, nil, "dark", "swords", C.gold)
        view.arrange:SetPoint("RIGHT", view.vacancy, "LEFT", -6, 0)
        UI.Tooltip(view.arrange, Tr["Расставить рейд по группам"],
            Tr["Переставить игроков рейда в те группы, где они стоят в статике. Нужно быть лидером или помощником рейда."])
        view.arrange:SetScript("OnClick", function()
            Done(Tr["Расставляю рейд по группам..."], St.ArrangeRaid(view.selected))
        end)
        view.invite = UI.Button(d, 32, 28, nil, "dark", "person_add", C.green)
        view.invite:SetPoint("RIGHT", view.arrange, "LEFT", -6, 0)
        UI.Tooltip(view.invite, Tr["Пригласить в рейд"], Tr["Пригласить всех игроков статика, кто сейчас в сети, и собрать рейд."])
        view.invite:SetScript("OnClick", function()
            local ok, result = St.InviteOnline(view.selected)
            Result(ok, result, ok and (Tr["Отправлено приглашений: %d."]):format(result) or nil)
        end)

        view.apps = UI.Button(d, 104, 28, "", "gold", "person_add", C.gold)
        view.apps:SetPoint("RIGHT", view.invite, "LEFT", -6, 0)
        view.apps:SetScript("OnClick", view.OpenApps)
        UI.Tooltip(view.apps, Tr["Заявки в статик"], Tr["Игроки, которые просятся в этот статик: принять или отклонить."])
        view.apply = UI.Button(d, 130, 20, Tr["Подать заявку"], "green")
        view.apply:SetScript("OnClick", function()
            local a = St.AppOf(view.selected, ns.PlayerName())
            if a and not a.st then
                Done(Tr["Заявка отозвана."], St.Withdraw(view.selected))
                view.Refresh()
            else
                view.OpenApply()
            end
        end)

        -- Groups and reserve
        local area = CreateFrame("Frame", nil, d)
        area:SetPoint("TOPLEFT", 10, -108)
        area:SetPoint("TOPRIGHT", -10, -108)
        area:SetHeight(100)
        view.groupsArea = area
        view.groups = {}
        for gi = 1, 8 do
            local g = GroupBox(area, Tr["Группа "] .. gi)
            for k = 1, 5 do
                local s = MakeSlot(g, 100)
                s.index = (gi - 1) * 5 + k
                s:SetPoint("TOPLEFT", 4, -20 - (k - 1) * SLOT_H)
                g.slots[k] = s
            end
            view.groups[gi] = g
        end
        local bench = GroupBox(d, Tr["Запас"])
        for i = 1, St.BENCH_MAX do
            local s = MakeSlot(bench, 100)
            s.bench = true
            bench.slots[i] = s
        end
        view.bench = bench
        view.emptyBench = Text(bench, 11, C.faint)
        view.emptyBench:SetPoint("TOPLEFT", 8, -22)
        view.emptyBench:SetText(Tr["в запасе никого"])

        view.status = Text(d, 12, C.dim)
        view.status:SetPoint("BOTTOMLEFT", 12, 36)
        view.status:SetPoint("RIGHT", -12, 0)
        view.status:SetWordWrap(false)
        view.hint = Text(d, 11, C.faint)
        view.hint:SetPoint("BOTTOMLEFT", 12, 8)
        view.hint:SetPoint("RIGHT", -12, 0)
        view.hint:SetJustifyH("LEFT")
        view.hint:SetWordWrap(true)

        BuildForm(right)
        BuildPicker(right)
        BuildCallForm(right)
        BuildApplyForm(right)
        BuildApps(right)
        view.picker = picker.frame
    end,
    OnShow = function()
        view.picked = nil
        view.Refresh()
    end,
}

local function Changed(coll)
    if coll and coll ~= St.COLL and coll ~= "gs" and coll ~= St.RSVP and coll ~= St.APPS and coll ~= ns.Whisper.LOG then return end
    if ns.IsPageShown("statics") then view.Refresh() end
end
ns.Listen("SYNC_CHANGED", Changed)
ns.Listen("ROSTER", function() Changed() end)
ns.Listen("PERMS", function() Changed() end)
ns.Listen("GS_CHANGED", function() Changed() end)

-- Joined or left a group: the button for it.
ns.On("GROUP_ROSTER_UPDATE", function()
    if view.fromGroup then view.fromGroup:SetShown(St.CanCreate() and IsInGroup()) end
end)

-- For other pages: open a static (or the create form).
function ns.OpenStatic(id)
    ns.OpenMain("statics")
    if id then
        view.selected = id
        view.Refresh()
    elseif St.CanCreate() then
        view.OpenForm(nil)
    end
end
---------------------------------------------------------------------------
-- Pop-up for statics members: answer an open roll call in one click.
---------------------------------------------------------------------------

local popup

local function BuildPopup()
    popup = UI.Panel(UIParent, 380, 118)
    popup:SetPoint("TOP", 0, -140)
    popup:SetFrameStrata("DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup:SetMovable(true)
    popup:RegisterForDrag("LeftButton")
    popup:SetScript("OnDragStart", popup.StartMoving)
    popup:SetScript("OnDragStop", popup.StopMovingOrSizing)
    local icon = Glyph(popup, "swords", 20, C.gold)
    icon:SetPoint("TOPLEFT", 12, -10)
    popup.title = Text(popup, 15, C.gold, UI.TITLE_FONT)
    popup.title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    popup.title:SetPoint("RIGHT", popup, "RIGHT", -40, 0)
    popup.title:SetWordWrap(false)
    local close = UI.Button(popup, 24, 24, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() popup:Hide() end)
    popup.when = Text(popup, 13, C.text)
    popup.when:SetPoint("TOPLEFT", 14, -42)
    popup.when:SetPoint("RIGHT", -14, 0)
    popup.when:SetWordWrap(false)
    local x = 14
    for _, a in ipairs({ "Y", "L", "N" }) do
        local b = UI.Button(popup, 110, 30, St.ANSWER_NAMES[a], "dark")
        b:SetPoint("BOTTOMLEFT", x, 12)
        b.text:SetTextColor(UI.Unpack(ANSWER_COLORS[a]))
        b:SetScript("OnClick", function()
            if popup.id then
                local ok, err = St.Respond(popup.id, ns.PlayerName(), a)
                if not ok then ns.Print(err or Tr["не удалось ответить."]) end
            end
            popup:Hide()
            C_Timer.After(0.5, view.ShowPendingCall)
        end)
        x = x + 118
    end
    popup:Hide()
end

-- Shows the next unanswered call of the player's statics, if any.
function view.ShowPendingCall()
    if popup and popup:IsShown() then return end
    local item = St.PendingCalls()[1]
    if not item then return end
    if not popup then BuildPopup() end
    St.MarkPrompted(item.id, item.c)
    popup.id = item.id
    popup.title:SetText(Tr["Сбор статика «"] .. item.d.name .. "»")
    popup.when:SetText((item.c.w ~= "" and item.c.w or Tr["Сбор объявлен"]) .. (item.d.raid ~= "" and (" |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t " .. ns.Data.PlaceName(item.d.raid)) or ""))
    popup:Show()
    PlaySound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960)
end

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == St.COLL and ns.Roster.loaded then C_Timer.After(1, view.ShowPendingCall) end
end)

-- After login: ask once the data has had time to sync.
local loginChecked = false
ns.Listen("ROSTER", function()
    if loginChecked or not ns.Roster.loaded then return end
    loginChecked = true
    C_Timer.After(20, view.ShowPendingCall)
end)
ns.On("GROUP_ROSTER_UPDATE", function()
    if ns.IsPageShown("statics") then view.UpdateDetail() end
end)

ns.StaticsView = view -- for debugging
view.form = form
