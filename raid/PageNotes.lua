-- GuildCrown: the "Заметки" tab of the Рейды page (tactics and personal tasks)
-- and the small window that shows a note to the raid.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local N = ns.Notes

ns.RaidTabs = ns.RaidTabs or {}

local v = {}

local function Colored(text, color)
    return ("|c%s%s|r"):format(UI.Hex(color), text)
end

local function Status(text, good)
    v.status:SetText(text or "")
    v.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

-- Boss name by encounter id, from the client data.
local function BossName(id)
    for _, raid in pairs(ns.Data.Raids or {}) do
        for _, e in ipairs(raid[4]) do
            if e[1] == id then return e[2], raid[1] end
        end
    end
    return nil
end
N.BossName = BossName

local function RaidOfBoss(id)
    for mapID, raid in pairs(ns.Data.Raids or {}) do
        for _, e in ipairs(raid[4]) do if e[1] == id then return mapID end end
    end
    return nil
end

-- Multi-line text box in a scroll frame; a click anywhere on it focuses it.
local function MultiEdit(parent, w, h, limit)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(w, h)
    UI.Solid(holder, "BACKGROUND", 0, 0, 0, 0.35):SetAllPoints()
    UI.Border(holder, C.bronze[1], C.bronze[2], C.bronze[3], 0.5, 0)
    local scroll = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFont(UI.BODY_FONT, 12, "")
    box:SetTextColor(UI.Unpack(C.text))
    box:SetWidth(w - 36)
    box:SetHeight(h - 12)
    box:SetMaxLetters(limit)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(box)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() box:SetFocus() end)
    holder.box = box
    return holder
end

---------------------------------------------------------------------------
-- The note window players see
---------------------------------------------------------------------------

local win
local function NoteWindow()
    if win then return win end
    win = CreateFrame("Frame", "GuildCrownNoteFrame", UIParent)
    win:SetSize(380, 260)
    win:SetPoint("RIGHT", -160, 60)
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    UI.Solid(win, "BACKGROUND", 0.07, 0.055, 0.04, 0.95):SetAllPoints()
    UI.Border(win, C.gold[1], C.gold[2], C.gold[3], 0.8, 0)
    win.title = Text(win, 14, C.gold)
    win.title:SetPoint("TOPLEFT", 12, -10)
    win.title:SetPoint("RIGHT", -40, 0)
    win.title:SetJustifyH("LEFT")
    win.title:SetWordWrap(false)
    local close = UI.Button(win, 24, 24, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function() win:Hide() end)
    win.task = Text(win, 13, C.text)
    win.task:SetPoint("TOPLEFT", 12, -36)
    win.task:SetPoint("RIGHT", -12, 0)
    win.task:SetJustifyH("LEFT")
    win.task:SetWordWrap(true)
    local scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", win.task, "BOTTOMLEFT", 0, -8)
    scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(330, 10)
    win.text = Text(child, 12, C.text)
    win.text:SetPoint("TOPLEFT")
    win.text:SetWidth(330)
    win.text:SetJustifyH("LEFT")
    win.text:SetWordWrap(true)
    scroll:SetScrollChild(child)
    win.child = child
    tinsert(UISpecialFrames, "GuildCrownNoteFrame")
    win:Hide()
    return win
end

function N.ShowWindow(id)
    local r = N.received[id]
    if not r then return end
    local f = NoteWindow()
    local boss = r.e and BossName(r.e)
    f.title:SetText(r.n .. (boss and ("  |c" .. UI.Hex(C.dim) .. boss .. "|r") or ""))
    local task = N.TaskFor(r.tk, ns.PlayerName())
    f.task:SetText(task and (Tr["Ваша задача: "] .. Colored(task, C.gold)) or Colored(Tr["Личной задачи нет."], C.dim))
    f.text:SetText(r.x ~= "" and r.x or Colored(Tr["(без текста)"], C.dim))
    f.child:SetHeight(math.max(10, (f.text:GetStringHeight() or 10) + 4))
    f.shownId = id
    f:Show()
end

ns.Listen("NOTE_SHOW", function(id)
    if GuildCrownDB.settings and GuildCrownDB.settings.notesOff then return end
    N.ShowWindow(id)
end)

---------------------------------------------------------------------------
-- The tab
---------------------------------------------------------------------------

local cur -- id of the note in the editor, nil for a new one

local function FillRow(row, item)
    row.item = item
    local d = item.d
    row.name:SetText(d.n)
    row.name:SetTextColor(UI.Unpack(item.id == cur and C.gold or C.text))
    local boss = d.e and BossName(d.e)
    local n = 0
    for _ in pairs(d.tk) do n = n + 1 end
    row.info:SetText((boss or "") .. (n > 0 and ((boss and ", " or "") .. Tr["задач: "] .. n) or ""))
end

local function LoadEditor()
    local d = cur and N.Get(cur)
    v.title:SetText(d and d.n or "")
    v.text.box:SetText(d and d.x or "")
    v.tasks.box:SetText(d and N.TasksText(d.tk) or "")
    local raidID = d and d.e and RaidOfBoss(d.e)
    v.raidDrop:SetValue(raidID or 0)
    v.FillBosses(raidID)
    v.bossDrop:SetValue(d and d.e or 0)
    local can = N.CanEdit()
    v.save:SetShown(can)
    v.del:SetShown(can and d ~= nil)
    v.show:SetShown(d ~= nil and IsInGroup())
    v.by:SetText(d and (Tr["Написал %s, %s"]):format(d.by, date("%d.%m %H:%M", d.t)) or (can and Tr["Новая заметка"] or ""))
end

function v.Refresh()
    if not v.list then return end
    if cur and not N.Get(cur) then cur = nil end
    local items = N.List()
    v.list:SetItems(items)
    v.empty:SetShown(#items == 0)
    v.new:SetShown(N.CanEdit())
    v.readonly:SetShown(not N.CanEdit())
end

function v.FillBosses(raidID)
    local items = { { value = 0, text = Tr["Без босса"] } }
    local raid = raidID and ns.Data.Raids[raidID]
    if raid then
        for _, e in ipairs(raid[4]) do items[#items + 1] = { value = e[1], text = e[2] } end
    end
    v.bossDrop:SetItems(items)
    v.bossDrop:SetValue(0)
end

ns.RaidTabs.notes = {
    Build = function(page)
        local w, h = page:GetWidth(), page:GetHeight()
        local left = UI.Panel(page, 230, h - 38)
        left:SetPoint("TOPLEFT", 0, -38)
        v.new = UI.Button(left, 210, 26, Tr["Новая заметка"], "gold", "plus", C.gold)
        v.new:SetPoint("TOP", 0, -8)
        v.new:SetScript("OnClick", function()
            cur = nil
            LoadEditor()
            v.Refresh()
            v.title:SetFocus()
        end)
        local rows = math.floor((h - 38 - 50) / 24)
        v.list = UI.ScrollList(left, rows, 24, function(row)
            row.name = Text(row, 13, C.text)
            row.name:SetPoint("TOPLEFT", 8, -2)
            row.name:SetPoint("RIGHT", -4, 0)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.info = Text(row, 10, C.dim)
            row.info:SetPoint("BOTTOMLEFT", 8, 1)
            row.info:SetPoint("RIGHT", -4, 0)
            row.info:SetJustifyH("LEFT")
            row.info:SetWordWrap(false)
            row:SetScript("OnClick", function(self)
                if not self.item then return end
                cur = self.item.id
                LoadEditor()
                v.Refresh()
            end)
        end, FillRow)
        v.list:SetPoint("TOPLEFT", 4, -40)
        v.list:SetPoint("RIGHT", -4, 0)
        v.empty = UI.EmptyText(left, Tr["Заметок пока нет."], -80)

        local right = UI.Panel(page, w - 236, h - 38)
        right:SetPoint("TOPRIGHT", 0, -38)
        local rw = w - 236
        local function Label(y, text)
            local t = Text(right, 12, C.dim)
            t:SetPoint("TOPLEFT", 12, y)
            t:SetText(text)
            return t
        end
        Label(-14, Tr["Название"])
        v.title = UI.EditBox(right, rw - 110, 24, Tr["например, «Рагнарос, тактика»"])
        v.title:SetPoint("TOPLEFT", 96, -8)
        v.title:SetMaxLetters(60)
        Label(-46, Tr["Босс"])
        v.raidDrop = UI.Dropdown(right, 200, 24, function(val)
            v.FillBosses(val ~= 0 and val or nil)
        end)
        v.raidDrop:SetPoint("TOPLEFT", 96, -40)
        local raids = { { value = 0, text = Tr["Любой рейд"] } }
        local ids = {}
        for id in pairs(ns.Data.Raids or {}) do ids[#ids + 1] = id end
        table.sort(ids, function(a, b)
            local A, B = ns.Data.Raids[a], ns.Data.Raids[b]
            if A[3] ~= B[3] then return A[3] end
            return A[1] < B[1]
        end)
        for _, id in ipairs(ids) do raids[#raids + 1] = { value = id, text = ns.Data.Raids[id][1] } end
        v.raidDrop:SetItems(raids)
        v.bossDrop = UI.Dropdown(right, 220, 24)
        v.bossDrop:SetPoint("LEFT", v.raidDrop, "RIGHT", 8, 0)
        UI.Tooltip(v.bossDrop, Tr["Босс"], Tr["Заметка с боссом сама откроется у игроков, когда начнётся бой с ним (если её показали рейду)."])
        Label(-76, Tr["Тактика"])
        v.text = MultiEdit(right, rw - 24, 170, 2000)
        v.text:SetPoint("TOPLEFT", 12, -92)
        local tl = Label(-272, Tr["Задачи: каждая строка «Имя: задача»"])
        UI.Tooltip(tl, Tr["Задачи"], Tr["Одна строка - один игрок. Можно писать только имя, без фамилии. "]
            .. Tr["Игрок с аддоном увидит свою задачу вверху окна заметки."])
        v.tasks = MultiEdit(right, rw - 24, 150, 4000)
        v.tasks:SetPoint("TOPLEFT", 12, -288)
        v.by = Text(right, 11, C.dim)
        v.by:SetPoint("TOPLEFT", 12, -446)
        v.status = Text(right, 12, C.green)
        v.status:SetPoint("BOTTOMLEFT", 12, 46)
        v.status:SetPoint("RIGHT", -12, 0)
        v.status:SetJustifyH("LEFT")
        v.save = UI.Button(right, 130, 28, Tr["Сохранить"], "green", "check")
        v.save:SetPoint("BOTTOMLEFT", 12, 10)
        v.save:SetScript("OnClick", function()
            local ok, err, id = N.Save(cur, { title = v.title:GetText(), encounter = v.bossDrop.value,
                text = v.text.box:GetText(), tasks = v.tasks.box:GetText() })
            if not ok then Status(err or Tr["Не получилось."]) return end
            cur = id
            LoadEditor()
            v.Refresh()
            Status(Tr["Заметка сохранена, гильдия её увидит."], true)
        end)
        v.show = UI.Button(right, 170, 28, Tr["Показать рейду"], "gold", "megaphone", C.gold)
        v.show:SetPoint("LEFT", v.save, "RIGHT", 6, 0)
        v.show:SetScript("OnClick", function()
            local ok, err = N.ShowToRaid(cur)
            if ok then Status(Tr["Отправил игрокам с аддоном."], true) else Status(err) end
        end)
        UI.Tooltip(v.show, Tr["Показать рейду"], Tr["У игроков с аддоном откроется окно с заметкой и их личной задачей. "]
            .. Tr["Сохраните заметку перед показом."])
        v.del = UI.Button(right, 110, 28, Tr["Удалить"], "danger", "trash")
        v.del:SetPoint("BOTTOMRIGHT", -12, 10)
        v.del:SetScript("OnClick", function()
            UI.Confirm(Tr["Удалить заметку у всех?"], Tr["Удалить"], function()
                local ok, err = N.Delete(cur)
                if not ok then Status(err or Tr["Не получилось."]) return end
                cur = nil
                LoadEditor()
                v.Refresh()
                Status(Tr["Заметка удалена."], true)
            end)
        end)
        v.readonly = Text(right, 11, C.dim)
        v.readonly:SetPoint("BOTTOMLEFT", 12, 18)
        v.readonly:SetText(Tr["Писать заметки могут глава и те, кто проводит рейды."])
        LoadEditor()
    end,
    Refresh = function()
        Status("")
        v.Refresh()
        LoadEditor()
    end,
}

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == N.COLL and v.list and v.list:IsVisible() then v.Refresh() end
end)
ns.Listen("RAID_CHANGED", function() if v.show then v.show:SetShown(cur ~= nil and IsInGroup()) end end)

ns.RaidNotesView = v -- for debugging
