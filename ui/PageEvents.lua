-- GuildCrown: "События" page — events with sign-up.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local E, X = ns.Events, ns.AllyEvents
local N = ns.Announce

local LIST_W = 290
local LIST_ROW_H = 50
local ANSWER_COLORS = E.ANSWER_COLORS

local view = {}
local form = {}

local function Status(text, good)
    view.status:SetText(text or "")
    view.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

local function Result(ok, err, okText)
    if ok then Status(okText or "", true) else Status(err or Tr["Не получилось."]) end
    view.Refresh()
end

-- Done("Готово.", Action(...)): the action's error text reaches the status line.
local function Done(okText, ok, err)
    Result(ok, err, okText)
end

local function Colored(r)
    return ("|c%s%s|r"):format(UI.Hex(ANSWER_COLORS[r]), E.ANSWER_NAMES[r])
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

-- Events of the allies are in the list as "al:<id>".
local function AllyId(id)
    return id and id:match("^al:(.+)$")
end

local function MakeListRow(row)
    row:RegisterForClicks("LeftButtonUp")
    row.sel = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.14, 1)
    row.sel:SetAllPoints()
    row.title = Text(row, 13, C.gold)
    row.title:SetPoint("TOPLEFT", 10, -8)
    row.title:SetPoint("RIGHT", -70, 0)
    row.title:SetWordWrap(false)
    row.mine = Text(row, 11, C.text)
    row.mine:SetPoint("TOPRIGHT", -8, -9)
    row.sub = Text(row, 11, C.dim)
    row.sub:SetPoint("TOPLEFT", 10, -28)
    row.sub:SetPoint("RIGHT", -8, 0)
    row.sub:SetWordWrap(false)
    row:SetScript("OnClick", function(self)
        if not self.item then return end
        view.selected = self.item.id
        Status("")
        view.Refresh()
    end)
end

local function FillListRow(row, item)
    local d = item.d
    row.sel:SetShown(item.id == view.selected)
    if item.guild then
        row.title:SetText(E.KIND_NAMES[d.k] .. ": " .. d.x)
        row.title:SetTextColor(UI.Unpack(C.gold))
        local mine = X.AnswerOf(AllyId(item.id), ns.PlayerName())
        row.mine:SetText(mine and Colored(mine) or "|cff40ff40" .. Tr["союз"] .. "|r")
        row.sub:SetText(("«%s», %s, %s"):format(item.guild, E.WhenText(d.a), X.CountText(d)))
        return
    end
    row.title:SetText(("%s |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t %s"):format(E.KIND_NAMES[d.kind], d.title))
    row.title:SetTextColor(UI.Unpack(item.past and C.dim or C.gold))
    local a = E.AnswerOf(item.id, ns.PlayerName())
    row.mine:SetText(a and Colored(a) or "")
    local n = E.Signups(item.id, d)
    row.sub:SetText((Tr["%s |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t %s |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t буду %d, опоздают %d"]):format(E.WhenText(d.at), E.LeftText(d.at), n.Y, n.L))
end

---------------------------------------------------------------------------
-- Detail
---------------------------------------------------------------------------

-- Ours, and among the coming ones those of the allies.
local function Items()
    local items = E.List()
    for _, it in ipairs(X.List()) do
        local pos = 1
        while items[pos] and not items[pos].past and (items[pos].d.at or items[pos].d.a) <= it.d.a do pos = pos + 1 end
        table.insert(items, pos, { id = "al:" .. it.id, d = it.d, guild = it.guild })
    end
    return items
end

local function Selected()
    return view.selected and E.Get(view.selected)
end

function view.UpdateDetail()
    local d = Selected()
    local theirs = view.ally:SetEvent(AllyId(view.selected))
    view.detail:SetShown(d ~= nil)
    view.noSelection:SetShown(d == nil and not theirs)
    if not d then return end
    view.title:SetText(d.title)
    view.when:SetText(("%s  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  %s  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  %s"):format(E.KIND_NAMES[d.kind], E.DateText(d.at), E.LeftText(d.at)))
    view.meta:SetText((Tr["Для: %s  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  создал %s"]):format(ns.Audience.Text(d.aud)
        .. (X.Text(d.al) and Tr[" и союзники: "] .. X.Text(d.al) or ""), d.by))
    local lead = E.LeadOf(view.selected)
    if lead or d.kind == "raid" then
        view.meta:SetText(view.meta:GetText() .. "  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  "
            .. (d.kind == "raid" and Tr["РЛ: "] or Tr["ответственный: "]) .. (lead or Tr["не назначен"]))
    end
    local change = E.CanSetLead(view.selected)
    view.setLead:SetShown(change)
    view.setLead:SetLabel(d.kind == "raid" and Tr["Сменить РЛ"] or Tr["Ответственный"])
    view.title:SetPoint("RIGHT", change and -214 or -90, 0)
    view.note:SetText(d.note ~= "" and d.note or "")
    local manage = E.CanManage(d)
    view.edit:SetShown(manage)
    view.delete:SetShown(manage)
    view.again:SetShown(manage and d.at > ns.Now())

    view.signup:SetEvent(view.selected)
end

---------------------------------------------------------------------------
-- Event form
---------------------------------------------------------------------------

local WEEKDAYS = { Tr["Вс"], Tr["Пн"], Tr["Вт"], Tr["Ср"], Tr["Чт"], Tr["Пт"], Tr["Сб"] }

local function DayStart(offset)
    local t = date("*t")
    return time({ year = t.year, month = t.month, day = t.day + offset, hour = 12 })
end

local function DayItems(extraOffset)
    local items = {}
    local function Add(offset)
        local t = date("*t", DayStart(offset))
        local name = ("%s %02d.%02d"):format(WEEKDAYS[t.wday], t.day, t.month)
        if offset == 0 then name = Tr["Сегодня, "] .. name elseif offset == 1 then name = Tr["Завтра, "] .. name end
        items[#items + 1] = { value = offset, text = name }
    end
    if extraOffset and extraOffset < 0 then Add(extraOffset) end
    for offset = 0, 20 do Add(offset) end
    if extraOffset and extraOffset > 20 then Add(extraOffset) end
    return items
end

local function FormTime()
    local t = date("*t", DayStart(form.day or 0))
    return time({ year = t.year, month = t.month, day = t.day, hour = form.hour or 20, min = form.min or 0, sec = 0 })
end

-- The chosen start in words, under the pickers.
local function UpdateWhen()
    local at = FormTime()
    local past = at < ns.Now()
    form.whenText:SetText(E.DateText(at) .. (past and Tr[" (это время уже прошло)"] or (" (" .. E.LeftText(at) .. ")")))
    form.whenText:SetTextColor(UI.Unpack(past and C.red or C.gold))
end

local function BuildForm(parent)
    local f = UI.Panel(parent, parent:GetWidth(), parent:GetHeight())
    f:SetPoint("TOPLEFT")
    f:SetFrameLevel(parent:GetFrameLevel() + 30)
    f:EnableMouse(true)
    form.frame = f
    form.header = UI.PanelHeader(f, "calendar", Tr["Новое событие"])
    local x, w = 130, parent:GetWidth() - 130 - 16
    local function Label(y, text)
        local t = Text(f, 13, C.dim)
        t:SetPoint("TOPLEFT", 16, y - 5)
        t:SetText(text)
        return t
    end

    Label(-52, Tr["Название"])
    form.title = UI.EditBox(f, w, 26, Tr["например, «Курганные глубины, полный клир»"])
    form.title:SetPoint("TOPLEFT", x, -52)
    form.title:SetMaxLetters(60)

    Label(-88, Tr["Вид"])
    form.kind = UI.Dropdown(f, 180, 26, function(v)
        form.kindValue = v
        form.SetLead(form.lead, true)
    end)
    form.kind:SetPoint("TOPLEFT", x, -88)
    local kinds = {}
    for _, k in ipairs(E.KINDS) do kinds[#kinds + 1] = { value = k.key, text = k.text } end
    form.kind:SetItems(kinds)

    Label(-124, Tr["Когда"])
    form.dayPick = UI.Dropdown(f, 190, 26, function(v) form.day = v UpdateWhen() end)
    form.dayPick:SetPoint("TOPLEFT", x, -124)
    form.hourPick = UI.Dropdown(f, 70, 26, function(v) form.hour = v UpdateWhen() end)
    form.hourPick:SetPoint("LEFT", form.dayPick, "RIGHT", 6, 0)
    local hours = {}
    for h = 0, 23 do hours[#hours + 1] = { value = h, text = ("%02d"):format(h) } end
    form.hourPick:SetItems(hours)
    form.minPick = UI.Dropdown(f, 70, 26, function(v) form.min = v UpdateWhen() end)
    form.minPick:SetPoint("LEFT", form.hourPick, "RIGHT", 6, 0)
    form.minPick:SetItems({ { value = 0, text = ":00" }, { value = 15, text = ":15" },
        { value = 30, text = ":30" }, { value = 45, text = ":45" } })
    local tz = Text(f, 11, C.dim)
    tz:SetPoint("LEFT", form.minPick, "RIGHT", 8, 0)
    tz:SetText(Tr["по вашим часам"])
    form.whenText = Text(f, 13, C.gold)
    form.whenText:SetPoint("TOPLEFT", x + 2, -157)
    form.whenText:SetPoint("RIGHT", -8, 0)
    form.whenText:SetJustifyH("LEFT")
    form.whenText:SetWordWrap(false)

    Label(-184, Tr["Кому"])
    form.aud = UI.Dropdown(f, w, 26, function(v)
        form.audValue = v
        form.level:Update()
    end)
    form.aud:SetPoint("TOPLEFT", x, -184)

    Label(-220, Tr["Союзникам"])
    form.allies = UI.AllyPick(f, w, 26)
    form.allies:SetPoint("TOPLEFT", x, -220)

    Label(-256, Tr["Уровень"])
    form.level = UI.LevelLimit(f, x, -256, function() return ns.Audience.FromValue(form.audValue) end, true)
    Label(-292, Tr["ГС"])

    form.leadLabel = Label(-328, Tr["Рейд-лидер"])
    form.leadPick = UI.Button(f, w, 26, "", "dark")
    form.leadPick:SetPoint("TOPLEFT", x, -328)
    form.leadPick:SetScript("OnClick", function()
        UI.PickPlayer(E.LeadTitle(form.kindValue), UI.PlayerItems(function(name) return E.CanLead(form.kindValue, name) end),
            function(name) form.SetLead(name) end, form.kindValue ~= "raid" and Tr["Без ответственного"] or nil)
    end)
    -- newKind: another kind was chosen. A raid gets the player by default, other events nobody.
    function form.SetLead(name, newKind)
        local raid, me = form.kindValue == "raid", ns.PlayerName()
        if newKind then
            if not raid and name == me then name = nil end
            if raid and not (name and E.CanLead("raid", name)) then name = E.CanLead("raid", me) and me or nil end
        end
        form.lead = name
        form.leadLabel:SetText(E.LeadTitle(form.kindValue))
        form.leadPick:SetLabel(name or (raid and Tr["Выберите рейд-лидера"] or Tr["Не указан (необязательно)"]))
    end

    Label(-364, Tr["Заметка"])
    form.note = UI.EditBox(f, w, 26, Tr["сбор, требования, что взять с собой..."])
    form.note:SetPoint("TOPLEFT", x, -364)
    form.note:SetMaxLetters(200)

    local about = Text(f, 11, C.dim)
    about:SetPoint("TOPLEFT", 16, -402)
    about:SetPoint("RIGHT", -16, 0)
    about:SetWordWrap(true)
    about:SetJustifyH("LEFT")
    about:SetText(Tr["У игроков с GuildCrown появится окно «Буду / Опоздаю / Не уверен / Не смогу», за час и за 15 минут "]
        .. Tr["до начала — напоминание в центре экрана. Остальных спросит автошёпот (Настройки > Автошёпот)."])

    form.status = Text(f, 12, C.red)
    form.status:SetPoint("TOPLEFT", 16, -442)
    form.status:SetPoint("RIGHT", -16, 0)

    form.save = UI.Button(f, 180, 30, Tr["Сохранить"], "green", "check")
    form.save:SetPoint("TOPLEFT", 16, -464)
    form.cancel = UI.Button(f, 140, 30, Tr["Отмена"], "dark", "close")
    form.cancel:SetPoint("LEFT", form.save, "RIGHT", 8, 0)
    form.cancel:SetScript("OnClick", function() f:Hide() end)
    form.save:SetScript("OnClick", function()
        local aud, audErr = form.level:Audience()
        if not aud then
            form.status:SetText(audErr)
            return
        end
        local ok, err, id = E.Save(form.id, {
            title = form.title:GetText(), kind = form.kindValue, at = FormTime(),
            note = form.note:GetText(), aud = aud, lead = form.lead or "", allies = form.allies:Get() or "",
        })
        if not ok then
            form.status:SetText(err or Tr["Не получилось сохранить."])
            return
        end
        f:Hide()
        view.selected = id
        Result(true, nil, form.id and Tr["Событие сохранено."] or Tr["Событие создано."])
    end)
    f:Hide()
end

function view.OpenForm(id)
    local d = id and E.Get(id)
    form.id = d and id or nil
    form.header:SetText(d and Tr["Изменить событие"] or Tr["Новое событие"])
    form.title:SetText(d and d.title or "")
    form.kindValue = d and d.kind or "raid"
    form.kind:SetValue(form.kindValue)
    form.SetLead(d and E.LeadOf(id) or nil, d == nil)
    form.leadPick:SetActive(d == nil or E.CanSetLead(id))
    local offset, hour, min = 0, 20, 0
    if d then
        local t = date("*t", d.at)
        local today = date("*t")
        local a = time({ year = t.year, month = t.month, day = t.day, hour = 12 })
        local b = time({ year = today.year, month = today.month, day = today.day, hour = 12 })
        offset = math.floor((a - b) / 86400 + 0.5)
        hour, min = t.hour, t.min - t.min % 15
    end
    form.day, form.hour, form.min = offset, hour, min
    form.dayPick:SetItems(DayItems(offset))
    form.dayPick:SetValue(offset)
    form.hourPick:SetValue(hour)
    form.minPick:SetValue(min)
    UpdateWhen()
    form.audValue = ns.Audience.ToValue(d and d.aud)
    form.aud:SetItems(ns.Audience.Items())
    form.aud:SetValue(form.audValue)
    form.allies:Set(d and d.al)
    form.level:Set(d and d.aud)
    form.note:SetText(d and d.note or "")
    form.status:SetText("")
    form.frame:Show()
    form.title:SetFocus()
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

function view.Refresh()
    if not view.list then return end
    local items = Items()
    if view.selected and not E.Get(view.selected) and not X.Get(AllyId(view.selected)) then view.selected = nil end
    if not view.selected and items[1] then view.selected = items[1].id end
    view.list:SetItems(items)
    view.listEmpty:SetShown(#items == 0)
    view.listEmpty:SetText(E.CanCreate() and Tr["Событий пока нет. Нажмите «Создать событие»."]
        or Tr["Событий пока нет. Создают их ранги с правом «Создавать события»."])
    view.create:SetShown(E.CanCreate())
    view.UpdateDetail()
end

ns.Pages.events = {
    Build = function(page)
        UI.PageTitle(page, Tr["События"])
        local w, h = page:GetWidth(), page:GetHeight()

        view.create = UI.Button(page, 180, 28, Tr["Создать событие"], "gold", "plus", C.gold)
        view.create:SetPoint("TOPRIGHT", 0, -2)
        view.create:SetScript("OnClick", function() view.OpenForm(nil) end)
        view.status = Text(page, 12, C.green)
        view.status:SetPoint("TOPLEFT", 140, -10)
        view.status:SetPoint("RIGHT", view.create, "LEFT", -12, 0)
        view.status:SetJustifyH("RIGHT")

        local left = UI.Panel(page, LIST_W, h - 38)
        left:SetPoint("TOPLEFT", 0, -38)
        local rows = math.floor((h - 38 - 12) / LIST_ROW_H)
        view.list = UI.ScrollList(left, rows, LIST_ROW_H, MakeListRow, FillListRow)
        view.list:SetPoint("TOPLEFT", 4, -6)
        view.list:SetPoint("TOPRIGHT", -4, -6)
        view.listEmpty = UI.EmptyText(left, "", -14)

        local rw = w - LIST_W - 8
        local right = UI.Panel(page, rw, h - 38)
        right:SetPoint("TOPLEFT", LIST_W + 8, -38)
        view.noSelection = UI.EmptyText(right, Tr["Выберите событие слева."], -20)
        local d = CreateFrame("Frame", nil, right)
        d:SetAllPoints()
        view.detail = d
        view.ally = UI.AllyEvent(right, Done)

        view.title = Text(d, 18, C.gold, UI.TITLE_FONT)
        view.title:SetPoint("TOPLEFT", 12, -10)
        view.title:SetPoint("RIGHT", -90, 0)
        view.title:SetWordWrap(false)
        view.when = Text(d, 13, C.text)
        view.when:SetPoint("TOPLEFT", 12, -36)
        view.when:SetPoint("RIGHT", -12, 0)
        view.meta = Text(d, 11, C.dim)
        view.meta:SetPoint("TOPLEFT", 12, -56)
        view.meta:SetPoint("RIGHT", -12, 0)
        view.meta:SetWordWrap(false)
        view.note = Text(d, 12, C.text)
        view.note:SetPoint("TOPLEFT", 12, -74)
        view.note:SetPoint("RIGHT", -12, 0)
        view.note:SetWordWrap(true)
        view.note:SetJustifyH("LEFT")
        view.note:SetHeight(30)
        view.note:SetJustifyV("TOP")
        local noteTip = CreateFrame("Frame", nil, d) -- all of it, when it is cut
        noteTip:SetAllPoints(view.note)
        noteTip:EnableMouse(true)
        UI.Tooltip(noteTip, function() return (view.note:GetText() or "") ~= "" and Tr["Заметка"] or nil end,
            function() return view.note:GetText() end)

        view.delete = UI.Button(d, 32, 28, nil, "danger", "trash")
        view.delete:SetPoint("TOPRIGHT", -10, -10)
        UI.Tooltip(view.delete, Tr["Удалить событие"], Tr["Удалить событие и записи у всех."])
        view.delete:SetScript("OnClick", function()
            local id = view.selected
            UI.Confirm(Tr["Удалить событие у всех? Отменить это нельзя."], Tr["Удалить"], function()
                local ok, err = E.Delete(id)
                if ok then view.selected = nil end
                Result(ok, err, Tr["Событие удалено."])
            end)
        end)
        view.edit = UI.Button(d, 32, 28, nil, "dark", "pencil", C.gold)
        view.edit:SetPoint("RIGHT", view.delete, "LEFT", -6, 0)
        UI.Tooltip(view.edit, Tr["Изменить событие"])
        view.edit:SetScript("OnClick", function() view.OpenForm(view.selected) end)

        view.setLead = UI.Button(d, 118, 28, Tr["Сменить РЛ"], "dark")
        view.setLead:SetPoint("RIGHT", view.edit, "LEFT", -6, 0)
        UI.Tooltip(view.setLead, Tr["Кто проводит событие"], Tr["Рейду нужен лидер с правом «Проводить рейды». Менять его могут автор события и офицеры."])
        view.setLead:SetScript("OnClick", function() UI.PickLead(view.selected, Done) end)

        view.again = UI.Button(d, 106, 28, Tr["Объявить"], "gold", "megaphone")
        view.again:SetPoint("TOPRIGHT", -10, -110)
        UI.Tooltip(view.again, Tr["Объявить ещё раз"],
            Tr["Откроется объявление с готовым текстом. После отправки у игроков с GuildCrown, которые ещё не ответили, снова появится окно с вопросом."])
        view.again:SetScript("OnClick", function()
            if N.CanSend() then return ns.OpenAnnounceForm(view.selected) end
            Done(Tr["Не ответивших спросили ещё раз."], E.AskAgain(view.selected)) -- no right to announce
        end)

        view.signup = UI.SignupList(d, h - 38 - 110 - 10, { done = Done })
        view.signup:SetPoint("TOPLEFT", 0, -110)
        view.signup:SetPoint("RIGHT")
        view.again:SetFrameLevel(view.signup:GetFrameLevel() + 5)

        BuildForm(right)
        view.Refresh()
    end,
    OnShow = function()
        Status("")
        view.Refresh()
    end,
}

local function Changed(coll)
    if coll and coll ~= E.COLL and coll ~= E.SIGNUP and coll ~= E.LEAD and coll ~= X.COLL and coll ~= X.ANSWERS and coll ~= X.GUESTS and coll ~= ns.Allies.COLL and coll ~= ns.Raids.COLL and coll ~= ns.Whisper.LOG then return end
    if ns.IsPageShown("events") then view.Refresh() end
end
ns.Listen("SYNC_CHANGED", Changed)
ns.Listen("ROSTER", function() Changed() end)
ns.Listen("PERMS", function() Changed() end)
C_Timer.NewTicker(60, function() Changed() end)

view.form = form
ns.EventsView = view -- for debugging
