-- GuildCrown: "Объявления" page — the announcements of the week and the lasting ones, who has read
-- each of them and who got a whisper, and the form for a new one.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local E = ns.Events
local N = ns.Announce

local LIST_W = 290
local LIST_ROW_H = 64
local ROW_H = 22
local DOT = " |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t "
local RECEIPTS_SINCE = "1.45.0" -- older copies show the window but do not report it

local view = {}
local form = {}

local CHANNELS = { guild = Tr["чат гильдии"], pm = Tr["личные сообщения"] }
local STATES = {
    R = { Tr["прочитал"], { 0.35, 0.92, 0.30 } },
    S = { Tr["окно показано"], { 1, 0.80, 0.18 } },
    W = { Tr["отправлено в ЛС"], { 0.45, 0.75, 1 } },
    G = { Tr["в группе, пропущен"], { 0.64, 0.59, 0.50 } },
}

local LIFE_TEXT = {
    now = Tr["Сразу: только тем, кто сейчас в игре"],
    once = Tr["Один раз каждому: сейчас или при следующем входе"],
    [3600] = Tr["1 час: и тем, кто зайдёт за это время"],
    [3 * 3600] = Tr["3 часа"],
    [12 * 3600] = Tr["12 часов"],
    [86400] = Tr["Сутки"],
    [3 * 86400] = Tr["3 дня"],
    [7 * 86400] = Tr["Неделя"],
    keep = Tr["Постоянно: и новым игрокам, пока не удалите"],
}

-- How long the announcement is shown, for its details.
local function ShownText(d)
    if d.f == "without" then return nil end
    if d.l == "now" then return Tr["показ: только тем, кто был в игре"] end
    if d.o and N.IsOn(d) then return (Tr["показ: каждому один раз, до %s"]):format(E.WhenText(d.e)) end
    if d.l == "keep" and not d.o then return Tr["показ: постоянно, и новым игрокам"] end
    return N.IsOn(d) and (Tr["показ до %s"]):format(E.WhenText(d.e)) or Tr["показ окончен"]
end

local function Status(text, good)
    view.status:SetText(text or "")
    view.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function MakeListRow(row)
    row:RegisterForClicks("LeftButtonUp")
    row.sel = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.14, 1)
    row.sel:SetAllPoints()
    row.text = Text(row, 13, C.gold)
    row.text:SetPoint("TOPLEFT", 10, -8)
    row.text:SetPoint("RIGHT", -8, 0)
    row.text:SetWordWrap(false)
    row.sub = Text(row, 11, C.dim)
    row.sub:SetPoint("TOPLEFT", 10, -28)
    row.sub:SetPoint("RIGHT", -8, 0)
    row.sub:SetWordWrap(false)
    row.by = Text(row, 11, C.dim)
    row.by:SetPoint("TOPLEFT", 10, -44)
    row.by:SetPoint("RIGHT", -8, 0)
    row.by:SetWordWrap(false)
    row:SetScript("OnClick", function(self)
        if not self.item then return end
        Status("")
        view.Select(self.item.id)
    end)
end

local function FillListRow(row, item)
    local d = item.d
    row.sel:SetShown(item.id == view.selected)
    row.text:SetText(d.text)
    row.sub:SetText(N.CategoryText(d) .. DOT .. E.WhenText(d.t) .. (d.l == "keep" and not d.o and DOT .. Tr["постоянное"] or ""))
    row.by:SetText(Tr["автор "] .. d.by)
end

---------------------------------------------------------------------------
-- Detail
---------------------------------------------------------------------------

-- Why there is no mark from this player.
local function NoMarkText(d, m)
    if not ns.AddonUsers.Uses(m.name) then
        return m.online and Tr["нет аддона"] or Tr["нет аддона, не в сети"]
    end
    local _, ver = ns.AddonUsers.State(m.name)
    if ver and ns.Sync.VersionNumber(ver) < ns.Sync.VersionNumber(RECEIPTS_SINCE) then
        return Tr["старая версия, не сообщает"]
    end
    if N.MarksGone(d) then return Tr["за неделю отметки нет"] end
    if not N.IsOn(d) and ns.Now() > d.t + 60 then return Tr["не был в игре"] end
    return m.online and Tr["ещё не получил"] or Tr["не в сети"]
end

function view.UpdateDetail()
    local d = view.selected and N.Get(view.selected)
    view.detail:SetShown(d ~= nil)
    view.noSelection:SetShown(d == nil)
    if not d then return end
    view.title:SetText(N.CategoryText(d))
    local shown = ShownText(d)
    view.meta:SetText(Tr["автор "] .. d.by .. DOT .. E.WhenText(d.t) .. (shown and DOT .. shown or ""))
    view.delete:SetShown(N.CanDelete(d))
    local aud = ns.Audience.Text(d.aud)
        .. (d.f == "with" and Tr[", только с GuildCrown"] or d.f == "without" and Tr[", только без GuildCrown"] or "")
        .. (d.ng and Tr[", кроме тех, кто в группе"] or "")
    view.aud:SetText((Tr["Для: %s"]):format(aud))
    view.channel:SetText((Tr["Куда: %s"]):format((CHANNELS[d.ch] or Tr["окно GuildCrown"]) .. (d.pm and ", " .. CHANNELS.pm or "")))
    view.text:SetText(d.text)

    local may = N.CanSeeReceipts(d)
    for _, part in ipairs({ view.line, view.counts, view.search, view.people }) do part:SetShown(may) end
    if not may then
        view.peopleEmpty:Hide()
        return
    end
    local list, n = N.Receipts(view.selected, d)
    view.counts:SetText((Tr["Прочитали |cff59eb4d%d|r из %d  Показано |cffffcc2e%d|r  В ЛС |cff73bfff%d|r  В группе %d  Без отметки %d"])
        :format(n.R, n.total, n.S, n.W, n.G, n.none))
    local found = view.search:Filter(list)
    view.people:SetItems(found)
    view.peopleEmpty:SetShown(#found == 0)
end

local function MakePersonRow(row)
    row:RegisterForClicks("RightButtonUp")
    row.level = Text(row, 12, C.dim)
    row.level:SetPoint("LEFT", 6, 0)
    row.level:SetWidth(20)
    row.level:SetWordWrap(false)
    row.name = Text(row, 12, C.text)
    row.name:SetPoint("LEFT", 28, 0)
    row.name:SetWidth(170)
    row.name:SetWordWrap(false)
    row.state = Text(row, 12, C.dim)
    row.state:SetPoint("LEFT", 204, 0)
    row.when = Text(row, 11, C.dim)
    row.when:SetPoint("RIGHT", -6, 0)
    row.when:SetJustifyH("RIGHT")
    row:SetScript("OnClick", function(self)
        local m = self.item and self.item.m
        if not m or not m.online or ns.IsMe(m.name) then return end
        UI.ContextMenu(m.name, { { text = Tr["Написать в ЛС"], func = function() ns.GuildActions.Whisper(m) end } })
    end)
end

local function FillPersonRow(row, item)
    local m, color = item.m, UI.MemberColor(item.m)
    row.level:SetText(m.level)
    row.name:SetText(item.name)
    row.name:SetTextColor(UI.Unpack(color))
    local s = STATES[item.st]
    row.state:SetText(s and s[1] or NoMarkText(N.Get(view.selected), m))
    row.state:SetTextColor(UI.Unpack(s and s[2] or C.dim))
    row.when:SetText(item.at and E.WhenText(item.at) or "")
end

---------------------------------------------------------------------------
-- Form
---------------------------------------------------------------------------

local function NonEmpty(v)
    return v ~= "" and v or nil
end

local function Channel()
    local guild, pm = form.guild.checked, form.pm.checked
    return guild and pm and "both" or guild and "guild" or pm and "pm" or nil
end

-- Says who will get the announcement as the form is filled now.
function form.Update()
    local filter, channel = NonEmpty(form.filterValue), Channel()
    local noGroup = form.noGroup.checked
    local parts = {}
    if filter ~= "without" then
        local life = form.lifeValue
        parts[1] = Tr["Игроки с GuildCrown увидят окно посреди экрана, оно висит до «Понятно»; "]
            .. (life == "now" and Tr["кто зайдёт позже — окна не увидит."]
                or life == "once" and Tr["остальные увидят его один раз при следующем входе в течение 30 дней. На других персонажах того же игрока оно не повторится."]
                or life == "keep" and Tr["остальные, и новые игроки тоже, увидят при входе, пока вы не удалите объявление."]
                or Tr["кто зайдёт до конца срока — увидит при входе."])
    end
    if form.guild.checked then
        parts[#parts + 1] = Tr["Строку в чате гильдии видят все, кто в сети: игра не даёт скрыть её от части игроков."]
    end
    if form.pm.checked then
        if noGroup then N.AskGroups() end
        local aud = form.level:Audience()
        local names, out, grouped = {}, 0, 0
        if aud then names, out, grouped = N.Recipients(aud, filter, noGroup) end
        parts[#parts + 1] = (Tr["ЛС получат те, кто сейчас в сети: %d%s. Уходят по очереди, не выходите из игры."]):format(#names,
            (out > 0 and (Tr[" (ещё %d отказались от сообщений)"]):format(out) or "")
            .. (grouped > 0 and (Tr[" (ещё %d в группе)"]):format(grouped) or ""))
    end
    if filter == "without" and not channel then
        parts[#parts + 1] = Tr["У игроков без GuildCrown окна нет: выберите чат гильдии или ЛС."]
    end
    if noGroup then
        parts[#parts + 1] = Tr["Кто в группе, знают только сами игроки с GuildCrown новой версии и их спутники: остальных аддон не отличит."]
    end
    if N.Waiting() > 0 then parts[#parts + 1] = (Tr["Осталось отправить ЛС: %d."]):format(N.Waiting()) end
    form.about:SetText(table.concat(parts, " "))
end

local function UpdateClassText()
    local c = ns.Audience.ClassField(form.classSet)
    form.classes.text:SetText(c and ns.Audience.ClassText(c) or Tr["Все классы"])
end

local function Send()
    form.text:ClearFocus()
    local aud, audErr = form.level:Audience()
    if not aud then
        form.status:SetText(audErr)
        return
    end
    local ok, err, id = N.Send(form.text:GetText(), aud, Channel(), NonEmpty(form.filterValue),
        { cat = form.catValue, noGroup = form.noGroup.checked, life = form.lifeValue })
    if not ok then
        form.status:SetText(err or Tr["Не получилось."])
        return
    end
    -- After the chat line, so nothing comes between the click and it.
    if form.eventId then E.AskAgain(form.eventId) end
    form.eventId = nil
    form.text:SetText("")
    form.frame:Hide()
    view.selected = id
    Status(err or Tr["Объявление отправлено."], not err)
    view.Refresh()
end

local function BuildForm(parent)
    local f = UI.Panel(parent, parent:GetWidth(), parent:GetHeight())
    f:SetPoint("TOPLEFT")
    f:SetFrameLevel(parent:GetFrameLevel() + 30)
    f:EnableMouse(true)
    form.frame = f
    UI.PanelHeader(f, "megaphone", Tr["Новое объявление"])
    local x, w = 130, parent:GetWidth() - 130 - 16
    local function Label(y, text)
        local t = Text(f, 13, C.dim)
        t:SetPoint("TOPLEFT", 16, y - 5)
        t:SetText(text)
    end
    local function Pick(y, label, key, items)
        Label(y, label)
        form[key] = UI.Dropdown(f, w, 26, function(v)
            form[key .. "Value"] = v
            form.Update()
        end)
        form[key]:SetPoint("TOPLEFT", x, y)
        if items then form[key]:SetItems(items) end
    end

    Label(-52, Tr["Текст"])
    form.text = UI.EditBox(f, w, 26, Tr["например, «Сбор у входа в Хиджал через 10 минут!»"])
    form.text:SetPoint("TOPLEFT", x, -52)
    form.text:SetMaxLetters(N.MAX)

    local cats = {}
    for _, c in ipairs(N.CATEGORIES) do cats[#cats + 1] = { value = c.key, text = c.text } end
    Pick(-88, Tr["Категория"], "cat", cats)

    local lives = {}
    for i, v in ipairs(N.LIVES) do lives[i] = { value = v, text = LIFE_TEXT[v] } end
    Pick(-124, Tr["Показ"], "life", lives)

    Label(-160, Tr["Кому"])
    form.aud = UI.Dropdown(f, w, 26, function(v)
        form.audValue = v
        form.level:Update()
    end)
    form.aud:SetPoint("TOPLEFT", x, -160)
    Label(-196, Tr["Уровень"])
    Label(-232, Tr["ГС"])
    form.level = UI.LevelLimit(f, x, -196, function()
        local aud = ns.Audience.FromValue(form.audValue)
        aud.c = ns.Audience.ClassField(form.classSet)
        return aud
    end, true)
    Label(-268, Tr["Класс"])
    form.classSet = {}
    form.classes = UI.Dropdown(f, w, 26, function(v, on)
        form.classSet[v] = on or nil
        UpdateClassText()
        form.level:Update()
    end)
    form.classes:SetPoint("TOPLEFT", x, -268)

    Pick(-304, Tr["Аддон"], "filter", {
        { value = "", text = Tr["Всем: с GuildCrown и без него"] },
        { value = "with", text = Tr["Только тем, у кого есть GuildCrown"] },
        { value = "without", text = Tr["Только тем, у кого нет GuildCrown"] },
    })
    local function Tick(y, key, text)
        form[key] = UI.Check(f, 18, function() form.Update() end)
        form[key]:SetPoint("TOPLEFT", x, y)
        local t = Text(f, 13, C.text)
        t:SetPoint("LEFT", form[key], "RIGHT", 8, 0)
        t:SetText(text)
    end
    Label(-339, Tr["Ещё и"])
    Tick(-340, "guild", Tr["Написать в чат гильдии"])
    Tick(-366, "pm", Tr["Рассылка в ЛС"])
    Tick(-392, "noGroup", Tr["Не отправлять тем, кто в группе или рейде"])

    form.about = Text(f, 11, C.dim)
    form.about:SetPoint("TOPLEFT", 16, -418)
    form.about:SetPoint("RIGHT", -16, 0)
    form.about:SetWordWrap(true)
    form.about:SetJustifyH("LEFT")
    form.status = Text(f, 12, C.red)
    form.status:SetPoint("TOPLEFT", 16, -502)
    form.status:SetPoint("RIGHT", -16, 0)
    form.send = UI.Button(f, 180, 30, Tr["Отправить"], "green", "megaphone")
    form.send:SetPoint("TOPLEFT", 16, -520)
    form.send:SetScript("OnClick", Send)
    form.cancel = UI.Button(f, 140, 30, Tr["Отмена"], "dark", "close")
    form.cancel:SetPoint("LEFT", form.send, "RIGHT", 8, 0)
    form.cancel:SetScript("OnClick", function() f:Hide() end)
    -- The level and the gear score change who gets a whisper.
    local recount = form.level.Update
    function form.level:Update()
        recount(self)
        form.Update()
    end
    f:Hide()
end

-- eventId: the form is filled to announce this event again.
-- draft: { text, cat, aud, noGroup } to fill it with (a post of the "Группы" page).
function view.OpenForm(eventId, draft)
    local d = eventId and E.Get(eventId)
    local aud = d and d.aud or draft and draft.aud
    form.eventId = d and eventId or nil
    form.catValue = d and (d.kind == "raid" and "raid" or d.kind == "dungeon" and "group" or d.kind == "pvp" and "pvp") or draft and draft.cat or ""
    form.cat:SetValue(form.catValue)
    form.lifeValue = "now"
    form.life:SetValue("now")
    form.filterValue = ""
    form.filter:SetValue("")
    form.guild:SetChecked(true)
    form.pm:SetChecked(false)
    form.noGroup:SetChecked(draft ~= nil and draft.noGroup == true)
    form.audValue = ns.Audience.ToValue(aud)
    form.aud:SetItems(ns.Audience.Items())
    form.aud:SetValue(form.audValue)
    form.classSet = {}
    local classes = {}
    for _, cf in ipairs(ns.Audience.CLASSES) do
        classes[#classes + 1] = { value = cf, text = ns.Audience.ClassName(cf), checked = false }
    end
    form.classes:SetItems(classes)
    UpdateClassText()
    form.level:Set(aud)
    form.text:SetText(d and E.AnnounceText(eventId) or draft and draft.text or "")
    form.status:SetText("")
    form.Update()
    form.frame:Show()
    form.text:SetFocus()
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

function view.Refresh()
    if not view.list then return end
    local items = N.List()
    if view.selected and not N.Get(view.selected) then view.selected = nil end
    if not view.selected and items[1] then view.selected = items[1].id end
    view.list:SetItems(items)
    view.listEmpty:SetShown(#items == 0)
    view.create:SetShown(N.CanSend())
    view.UpdateDetail()
end

-- The player opens an announcement: that counts as reading it.
function view.Select(id)
    view.selected = id
    form.frame:Hide()
    N.MarkRead(id)
    view.people.offset = 0
    view.Refresh()
end

function ns.OpenAnnouncement(id)
    ns.OpenMain("announce")
    view.Select(id)
end

function ns.OpenAnnounceForm(eventId, draft)
    ns.OpenMain("announce")
    view.OpenForm(eventId, draft)
end

ns.Pages.announce = {
    Build = function(page)
        UI.PageTitle(page, Tr["Объявления"])
        local w, h = page:GetWidth(), page:GetHeight()

        view.create = UI.Button(page, 180, 28, Tr["Новое объявление"], "gold", "plus", C.gold)
        view.create:SetPoint("TOPRIGHT", 0, -2)
        view.create:SetScript("OnClick", function() view.OpenForm() end)
        view.status = Text(page, 12, C.green)
        view.status:SetPoint("TOPLEFT", 160, -10)
        view.status:SetPoint("RIGHT", view.create, "LEFT", -12, 0)
        view.status:SetJustifyH("RIGHT")

        local left = UI.Panel(page, LIST_W, h - 38)
        left:SetPoint("TOPLEFT", 0, -38)
        view.list = UI.ScrollList(left, math.floor((h - 38 - 12) / LIST_ROW_H), LIST_ROW_H, MakeListRow, FillListRow)
        view.list:SetPoint("TOPLEFT", 4, -6)
        view.list:SetPoint("TOPRIGHT", -4, -6)
        view.listEmpty = UI.EmptyText(left, Tr["Объявлений за неделю не было."], -14)

        local right = UI.Panel(page, w - LIST_W - 8, h - 38)
        right:SetPoint("TOPLEFT", LIST_W + 8, -38)
        view.noSelection = UI.EmptyText(right, Tr["Выберите объявление слева."], -20)
        local d = CreateFrame("Frame", nil, right)
        d:SetAllPoints()
        view.detail = d

        local function Line(size, color, y, font)
            local t = Text(d, size, color, font)
            t:SetPoint("TOPLEFT", 12, y)
            t:SetPoint("RIGHT", -12, 0)
            t:SetJustifyH("LEFT")
            t:SetWordWrap(false)
            return t
        end
        view.title = Line(18, C.gold, -10, UI.TITLE_FONT)
        view.title:SetPoint("RIGHT", -52, 0)
        view.delete = UI.Button(d, 32, 28, nil, "danger", "trash")
        view.delete:SetPoint("TOPRIGHT", -10, -6)
        UI.Tooltip(view.delete, Tr["Удалить объявление"], Tr["Удалить у всех: кто ещё не видел, уже не увидит."])
        view.delete:SetScript("OnClick", function()
            local id = view.selected
            UI.Confirm(Tr["Удалить объявление у всех? Отменить это нельзя."], Tr["Удалить"], function()
                local ok, err = N.Delete(id)
                if ok and view.selected == id then view.selected = nil end
                Status(ok and Tr["Объявление удалено."] or err or Tr["Не получилось."], ok)
                view.Refresh()
            end)
        end)
        view.meta = Line(11, C.dim, -36)
        view.aud = Line(11, C.dim, -52)
        view.channel = Line(11, C.dim, -68)
        view.text = Line(13, C.text, -90)
        view.text:SetWordWrap(true)
        view.text:SetHeight(68)
        view.text:SetJustifyV("TOP")
        view.line = UI.Separator(d, -164, 8, 8)
        view.counts = Line(11, C.text, -174)
        view.search = UI.NameSearch(d, 200, 22, function()
            view.people.offset = 0
            view.UpdateDetail()
        end)
        view.search:SetPoint("TOPLEFT", 12, -194)
        view.people = UI.ScrollList(d, math.max(3, math.floor((h - 38 - 222 - 10) / ROW_H)), ROW_H, MakePersonRow, FillPersonRow)
        view.people:SetPoint("TOPLEFT", 8, -222)
        view.people:SetPoint("RIGHT", -8, 0)
        view.peopleEmpty = UI.EmptyText(d, Tr["Никого не найдено."], -228)

        BuildForm(right)
        view.Refresh()
    end,
    OnShow = function()
        Status("")
        view.Refresh()
    end,
}

-- Marks come by the dozen after an announcement: redraw once after them.
local waiting = false
local function Changed()
    if waiting or not ns.IsPageShown("announce") then return end
    waiting = true
    C_Timer.After(0.3, function()
        waiting = false
        if ns.IsPageShown("announce") then view.Refresh() end
    end)
end
ns.Listen("SYNC_CHANGED", function(coll)
    if coll == N.COLL or coll == N.READ or coll == N.PM then Changed() end
end)
ns.Listen("ROSTER", Changed)
ns.Listen("PERMS", Changed)
ns.Listen("PEERS", Changed)

local function UpdateForm()
    if form.frame and form.frame:IsVisible() then form.Update() end
end
ns.Listen("ANNOUNCE_QUEUE", UpdateForm)
ns.Listen("PEERS", UpdateForm)
ns.Listen("ROSTER", UpdateForm)
C_Timer.NewTicker(10, UpdateForm) -- who is in a group is asked again while the form is open

view.form = form
ns.AnnounceView = view -- for debugging
