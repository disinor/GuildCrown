-- GuildCrown: "События" page — events with sign-up, and announcements.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local E = ns.Events
local N = ns.Announce

local LIST_W = 290
local LIST_ROW_H = 50
local ANSWER_COLORS = { Y = { 0.35, 0.92, 0.30 }, L = { 1, 0.80, 0.18 }, N = { 0.95, 0.25, 0.18 } }

local view = {}
local form = {}
local annForm = {}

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

local function Selected()
    return view.selected and E.Get(view.selected)
end

local function SignupMenu(item)
    local id, d = view.selected, Selected()
    if not d then return end
    local items = {}
    local m = item.m
    if m and m.online and not ns.IsMe(item.name) then
        items[#items + 1] = { text = Tr["Написать в ЛС"], func = function() ns.GuildActions.Whisper(m) end }
    end
    if E.CanManage(d) and not E.IsPast(d) then
        if #items > 0 then items[#items + 1] = { separator = true } end
        for _, r in ipairs({ "Y", "L", "N" }) do
            items[#items + 1] = {
                text = Tr["Ответ: "] .. E.ANSWER_NAMES[r], checked = item.r == r, color = ANSWER_COLORS[r],
                func = function() Result(E.Answer(id, item.name, r)) end,
            }
        end
    end
    if #items > 0 then UI.ContextMenu(item.name, items) end
end

function view.UpdateDetail()
    local d = Selected()
    view.detail:SetShown(d ~= nil)
    view.noSelection:SetShown(d == nil)
    if not d then return end
    local id, me = view.selected, ns.PlayerName()
    view.title:SetText(d.title)
    view.when:SetText(("%s  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  %s  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  %s"):format(E.KIND_NAMES[d.kind], E.DateText(d.at), E.LeftText(d.at)))
    view.meta:SetText((Tr["Для: %s  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  создал %s"]):format(ns.Audience.Text(d.aud), d.by))
    view.note:SetText(d.note ~= "" and d.note or "")
    local manage = E.CanManage(d)
    view.edit:SetShown(manage)
    view.delete:SetShown(manage)
    view.again:SetShown(manage and d.at > ns.Now())

    local mine = E.AnswerOf(id, me)
    local can = not E.IsPast(d) and ns.Audience.Includes(d.aud, me)
    for r, b in pairs(view.answerButtons) do
        b:SetShown(can)
        b.sel:SetShown(mine == r)
    end
    local n, list = E.Signups(id, d)
    view.counts:SetText((Tr["Буду |cff59eb4d%d|r   Опоздаю |cffffcc2e%d|r   Не смогу |cfff24030%d|r   Молчат %d"])
        :format(n.Y, n.L, n.N, n.none))
    local wait = ns.Whisper.Waiting("event|" .. id)
    view.countsNote:SetText(wait > 0 and (Tr["спрошены шёпотом: "] .. wait) or "")
    local found = view.search:Filter(list)
    view.signups:SetItems(found)
    view.signupsEmpty:SetShown(#found == 0 and view.search:Active())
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
    end

    Label(-52, Tr["Название"])
    form.title = UI.EditBox(f, w, 26, Tr["например, «Курганные глубины, полный клир»"])
    form.title:SetPoint("TOPLEFT", x, -52)
    form.title:SetMaxLetters(60)

    Label(-88, Tr["Вид"])
    form.kind = UI.Dropdown(f, 180, 26, function(v) form.kindValue = v end)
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

    Label(-220, Tr["Уровень"])
    form.level = UI.LevelLimit(f, x, -220, function() return ns.Audience.FromValue(form.audValue) end, true)
    Label(-256, Tr["ГС"])

    Label(-292, Tr["Заметка"])
    form.note = UI.EditBox(f, w, 26, Tr["сбор, требования, что взять с собой..."])
    form.note:SetPoint("TOPLEFT", x, -292)
    form.note:SetMaxLetters(200)

    local about = Text(f, 11, C.dim)
    about:SetPoint("TOPLEFT", 16, -332)
    about:SetPoint("RIGHT", -16, 0)
    about:SetWordWrap(true)
    about:SetJustifyH("LEFT")
    about:SetText(Tr["У игроков с GuildCrown появится окно «Буду / Опоздаю / Не смогу», за час и за 15 минут "]
        .. Tr["до начала — напоминание в центре экрана. Остальных спросит автошёпот (Настройки > Автошёпот)."])

    form.status = Text(f, 12, C.red)
    form.status:SetPoint("TOPLEFT", 16, -378)
    form.status:SetPoint("RIGHT", -16, 0)

    form.save = UI.Button(f, 180, 30, Tr["Сохранить"], "green", "check")
    form.save:SetPoint("TOPLEFT", 16, -402)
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
            note = form.note:GetText(), aud = aud,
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
    annForm.frame:Hide()
    local d = id and E.Get(id)
    form.id = d and id or nil
    form.header:SetText(d and Tr["Изменить событие"] or Tr["Новое событие"])
    form.title:SetText(d and d.title or "")
    form.kindValue = d and d.kind or "raid"
    form.kind:SetValue(form.kindValue)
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
    form.level:Set(d and d.aud)
    form.note:SetText(d and d.note or "")
    form.status:SetText("")
    form.frame:Show()
    form.title:SetFocus()
end

---------------------------------------------------------------------------
-- Announcement form, with the last announcements
---------------------------------------------------------------------------

local function UpdateAnnList()
    if not annForm.list then return end
    local items = N.List()
    annForm.list:SetItems(items)
    annForm.empty:SetShown(#items == 0)
end

local ANN_CHANNELS = { guild = Tr["чат гильдии"], pm = Tr["личные сообщения"] }

local function NonEmpty(v)
    return v ~= "" and v or nil
end

-- The chosen audience. The form has no level limit: an event's own one stays
-- while the drop-down is not touched.
local function AnnAudience()
    return annForm.eventAud or ns.Audience.FromValue(annForm.audValue)
end

-- Says who will get the announcement as the form is filled now.
function annForm.Update()
    local filter, channel = NonEmpty(annForm.filterValue), NonEmpty(annForm.channelValue)
    local parts = {}
    if filter ~= "without" then
        parts[1] = Tr["Игроки с GuildCrown увидят окно посреди экрана, оно висит до «Понятно»; "]
            .. Tr["кто зайдёт в ближайшие 12 часов — увидит при входе."]
    end
    if channel == "guild" then
        parts[#parts + 1] = Tr["Строку в чате гильдии видят все, кто в сети: игра не даёт скрыть её от части игроков."]
    elseif channel == "pm" then
        local names, out = N.Recipients(AnnAudience(), filter)
        parts[#parts + 1] = (Tr["ЛС получат те, кто сейчас в сети: %d%s. Уходят по очереди, не выходите из игры."]):format(#names,
            out > 0 and (Tr[" (ещё %d отказались от сообщений)"]):format(out) or "")
    elseif filter == "without" then
        parts[#parts + 1] = Tr["У игроков без GuildCrown окна нет: выберите чат гильдии или ЛС."]
    end
    if N.Waiting() > 0 then parts[#parts + 1] = (Tr["Осталось отправить ЛС: %d."]):format(N.Waiting()) end
    annForm.about:SetText(table.concat(parts, " "))
end

local function BuildAnnForm(parent)
    local f = UI.Panel(parent, parent:GetWidth(), parent:GetHeight())
    f:SetPoint("TOPLEFT")
    f:SetFrameLevel(parent:GetFrameLevel() + 30)
    f:EnableMouse(true)
    annForm.frame = f
    UI.PanelHeader(f, "megaphone", Tr["Объявление"])
    local x, w = 130, parent:GetWidth() - 130 - 16
    local function Label(y, text)
        local t = Text(f, 13, C.dim)
        t:SetPoint("TOPLEFT", 16, y - 5)
        t:SetText(text)
    end
    Label(-52, Tr["Текст"])
    annForm.text = UI.EditBox(f, w, 26, Tr["например, «Сбор у входа в Хиджал через 10 минут!»"])
    annForm.text:SetPoint("TOPLEFT", x, -52)
    annForm.text:SetMaxLetters(N.MAX)
    Label(-88, Tr["Кому"])
    annForm.aud = UI.Dropdown(f, w, 26, function(v)
        annForm.audValue, annForm.eventAud = v, nil
        annForm.Update()
    end)
    annForm.aud:SetPoint("TOPLEFT", x, -88)
    Label(-124, Tr["Аддон"])
    annForm.filter = UI.Dropdown(f, w, 26, function(v)
        annForm.filterValue = v
        annForm.Update()
    end)
    annForm.filter:SetPoint("TOPLEFT", x, -124)
    annForm.filter:SetItems({
        { value = "", text = Tr["Всем: с GuildCrown и без него"] },
        { value = "with", text = Tr["Только тем, у кого есть GuildCrown"] },
        { value = "without", text = Tr["Только тем, у кого нет GuildCrown"] },
    })
    Label(-160, Tr["Куда"])
    annForm.channel = UI.Dropdown(f, w, 26, function(v)
        annForm.channelValue = v
        annForm.Update()
    end)
    annForm.channel:SetPoint("TOPLEFT", x, -160)
    annForm.channel:SetItems({
        { value = "guild", text = Tr["В чат гильдии"] },
        { value = "pm", text = Tr["В личные сообщения (ЛС)"] },
        { value = "", text = Tr["Только окно GuildCrown"] },
    })
    annForm.about = Text(f, 11, C.dim)
    annForm.about:SetPoint("TOPLEFT", 16, -196)
    annForm.about:SetPoint("RIGHT", -16, 0)
    annForm.about:SetWordWrap(true)
    annForm.about:SetJustifyH("LEFT")
    annForm.status = Text(f, 12, C.red)
    annForm.status:SetPoint("TOPLEFT", 16, -258)
    annForm.status:SetPoint("RIGHT", -16, 0)
    annForm.send = UI.Button(f, 180, 30, Tr["Отправить"], "green", "megaphone")
    annForm.send:SetPoint("TOPLEFT", 16, -280)
    annForm.cancel = UI.Button(f, 140, 30, Tr["Закрыть"], "dark", "close")
    annForm.cancel:SetPoint("LEFT", annForm.send, "RIGHT", 8, 0)
    annForm.cancel:SetScript("OnClick", function() f:Hide() end)
    annForm.send:SetScript("OnClick", function()
        annForm.text:ClearFocus()
        local ok, err = N.Send(annForm.text:GetText(), AnnAudience(),
            NonEmpty(annForm.channelValue), NonEmpty(annForm.filterValue))
        annForm.status:SetTextColor(UI.Unpack(ok and not err and C.green or C.red))
        annForm.status:SetText(ok and (err or Tr["Объявление отправлено."]) or (err or Tr["Не получилось."]))
        if ok then
            annForm.text:SetText("")
            -- After the chat line, so nothing comes between the click and it.
            if annForm.eventId then E.AskAgain(annForm.eventId) end
            annForm.eventId = nil
        end
        annForm.Update()
        UpdateAnnList()
    end)

    UI.Separator(f, -322, 8, 8)
    local lt = Text(f, 15, C.gold, UI.TITLE_FONT)
    lt:SetPoint("TOPLEFT", 12, -330)
    lt:SetText(Tr["Последние объявления"])
    local rows = math.max(3, math.floor((f:GetHeight() - 360) / 22))
    annForm.list = UI.ScrollList(f, rows, 22, function(row)
        row.when = Text(row, 11, C.dim)
        row.when:SetPoint("LEFT", 6, 0)
        row.when:SetWidth(150)
        row.when:SetWordWrap(false)
        row.text = Text(row, 12, C.text)
        row.text:SetPoint("LEFT", 160, 0)
        row.text:SetPoint("RIGHT", -4, 0)
        row.text:SetWordWrap(false)
        UI.Tooltip(row, function(self) return self.item and self.item.d.by end,
            function(self)
                local d = self.item and self.item.d
                if not d then return nil end
                return (Tr["%s\n\nДля: %s%s\nКуда: %s"]):format(d.text, ns.Audience.Text(d.aud),
                    d.f == "with" and Tr[", только с GuildCrown"] or d.f == "without" and Tr[", только без GuildCrown"] or "",
                    ANN_CHANNELS[d.ch] or Tr["окно GuildCrown"])
            end)
    end, function(row, item)
        row.when:SetText(E.WhenText(item.d.t) .. " |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t " .. item.d.by)
        row.text:SetText(item.d.text)
    end)
    annForm.list:SetPoint("TOPLEFT", 8, -354)
    annForm.list:SetPoint("RIGHT", -8, 0)
    annForm.empty = UI.EmptyText(f, Tr["Объявлений за неделю не было."], -358)
    f:Hide()
end

-- eventId: the form is filled to announce this event again.
function view.OpenAnnounce(eventId)
    form.frame:Hide()
    local d = eventId and E.Get(eventId)
    annForm.eventId = d and eventId or nil
    annForm.audValue = ns.Audience.ToValue(d and d.aud)
    annForm.aud:SetItems(ns.Audience.Items())
    annForm.aud:SetValue(annForm.audValue)
    annForm.eventAud = d and ns.Audience.Copy(d.aud) or nil
    annForm.text:SetText(d and E.AnnounceText(eventId) or "")
    annForm.filterValue = ""
    annForm.filter:SetValue("")
    annForm.channelValue = "guild"
    annForm.channel:SetValue("guild")
    annForm.Update()
    annForm.status:SetText("")
    UpdateAnnList()
    annForm.frame:Show()
    annForm.text:SetFocus()
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

function view.Refresh()
    if not view.list then return end
    local items = E.List()
    if view.selected and not E.Get(view.selected) then view.selected = nil end
    if not view.selected and items[1] then view.selected = items[1].id end
    view.list:SetItems(items)
    view.listEmpty:SetShown(#items == 0)
    view.listEmpty:SetText(E.CanCreate() and Tr["Событий пока нет. Нажмите «Создать событие»."]
        or Tr["Событий пока нет. Создают их ранги с правом «Создавать события»."])
    view.create:SetShown(E.CanCreate())
    view.announce:SetShown(N.CanSend())
    view.UpdateDetail()
    UpdateAnnList()
end

ns.Pages.events = {
    Build = function(page)
        UI.PageTitle(page, Tr["События"])
        local w, h = page:GetWidth(), page:GetHeight()

        view.create = UI.Button(page, 180, 28, Tr["Создать событие"], "gold", "plus", C.gold)
        view.create:SetPoint("TOPRIGHT", 0, -2)
        view.create:SetScript("OnClick", function() view.OpenForm(nil) end)
        view.announce = UI.Button(page, 150, 28, Tr["Объявление"], "dark", "megaphone", C.gold)
        view.announce:SetPoint("RIGHT", view.create, "LEFT", -8, 0)
        view.announce:SetScript("OnClick", function() view.OpenAnnounce() end)
        view.status = Text(page, 12, C.green)
        view.status:SetPoint("TOPLEFT", 140, -10)
        view.status:SetPoint("RIGHT", view.announce, "LEFT", -12, 0)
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
        view.note = Text(d, 12, C.text)
        view.note:SetPoint("TOPLEFT", 12, -74)
        view.note:SetPoint("RIGHT", -12, 0)
        view.note:SetWordWrap(true)
        view.note:SetJustifyH("LEFT")
        view.note:SetHeight(30)
        view.note:SetJustifyV("TOP")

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

        view.again = UI.Button(d, 106, 28, Tr["Объявить"], "gold", "megaphone")
        view.again:SetPoint("TOPRIGHT", -10, -110)
        UI.Tooltip(view.again, Tr["Объявить ещё раз"],
            Tr["Откроется объявление с готовым текстом. После отправки у игроков с GuildCrown, которые ещё не ответили, снова появится окно с вопросом."])
        view.again:SetScript("OnClick", function()
            if N.CanSend() then return view.OpenAnnounce(view.selected) end
            Done(Tr["Не ответивших спросили ещё раз."], E.AskAgain(view.selected)) -- no right to announce
        end)

        view.answerButtons = {}
        local x = 12
        for _, r in ipairs({ "Y", "L", "N" }) do
            local b = UI.Button(d, 110, 28, E.ANSWER_NAMES[r], "dark")
            b:SetPoint("TOPLEFT", x, -110)
            b.text:SetTextColor(UI.Unpack(ANSWER_COLORS[r]))
            b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.25)
            b.sel:SetPoint("TOPLEFT", 2, -2)
            b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
            b:SetScript("OnClick", function()
                Done(Tr["Ваш ответ: "] .. E.ANSWER_NAMES[r] .. ".", E.Answer(view.selected, ns.PlayerName(), r))
            end)
            view.answerButtons[r] = b
            x = x + 116
        end

        view.counts = Text(d, 13, C.text)
        view.counts:SetPoint("TOPLEFT", 12, -150)
        view.countsNote = Text(d, 11, C.dim)
        view.countsNote:SetPoint("LEFT", view.counts, "RIGHT", 12, 0)

        local srows = math.max(3, math.floor((h - 38 - 200 - 10) / 22))
        view.signups = UI.ScrollList(d, srows, 22, function(row)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row.name = Text(row, 12, C.text)
            row.name:SetPoint("LEFT", 28, 0)
            row.name:SetWidth(178)
            row.name:SetWordWrap(false)
            row.answer = Text(row, 12, C.dim)
            row.answer:SetPoint("LEFT", 210, 0)
            row.level = Text(row, 12, C.dim)
            row.level:SetPoint("LEFT", 6, 0)
            row.level:SetWidth(20)
            row.level:SetWordWrap(false)
            row.info = Text(row, 11, C.dim)
            row.info:SetPoint("LEFT", 320, 0)
            row.info:SetPoint("RIGHT", -4, 0)
            row.info:SetWordWrap(false)
            row:SetScript("OnClick", function(self, button)
                if button == "RightButton" and self.item then SignupMenu(self.item) end
            end)
        end, function(row, item)
            local m = item.m
            row.name:SetText(item.name)
            local color = UI.ClassColor(m.classFile)
            if m.online then row.name:SetTextColor(UI.Unpack(color))
            else row.name:SetTextColor(color[1] * 0.55, color[2] * 0.55, color[3] * 0.55) end
            row.answer:SetText(item.r and Colored(item.r) or "—")
            row.level:SetText(m.level)
            row.info:SetText(ns.Sync.HasAddon(item.name) and Tr["с аддоном"]
                or (m.online and Tr["в сети"] or (m.lastOnlineText or "")))
        end)
        view.search = UI.NameSearch(d, 200, 22, function()
            view.signups.offset = 0
            view.UpdateDetail()
        end)
        view.search:SetPoint("TOPLEFT", 12, -172)
        view.signupsEmpty = UI.EmptyText(d, Tr["Никого не найдено."], -206)
        view.signups:SetPoint("TOPLEFT", 8, -200)
        view.signups:SetPoint("RIGHT", -8, 0)

        BuildForm(right)
        BuildAnnForm(right)
        view.Refresh()
    end,
    OnShow = function()
        Status("")
        view.Refresh()
    end,
}

local function Changed(coll)
    if coll and coll ~= E.COLL and coll ~= E.SIGNUP and coll ~= N.COLL and coll ~= ns.Whisper.LOG then return end
    if ns.IsPageShown("events") then view.Refresh() end
end
ns.Listen("SYNC_CHANGED", Changed)
ns.Listen("ROSTER", function() Changed() end)
ns.Listen("PERMS", function() Changed() end)
C_Timer.NewTicker(60, function() Changed() end)

local function UpdateAnnForm()
    if annForm.frame and annForm.frame:IsVisible() then annForm.Update() end
end
ns.Listen("ANNOUNCE_QUEUE", UpdateAnnForm)
ns.Listen("PEERS", UpdateAnnForm)
ns.Listen("ROSTER", UpdateAnnForm)

view.form = form
view.annForm = annForm
ns.EventsView = view -- for debugging
