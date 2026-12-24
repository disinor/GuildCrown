-- GuildCrown: "Опросы" page — list of polls, results, voting, the create form.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local P = ns.Polls

local LIST_W = 290
local LIST_ROW_H = 64
local OPT_H = 36
local VOTER_H = 22

local HEAD_H = 24

local view = { draft = {}, sort = "answer", desc = false }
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

local function EndText(d)
    if d.closed then return Tr["завершён"] end
    local left = d.e - ns.Now()
    if left <= 0 then return Tr["завершён"] end
    if left >= 86400 then return (Tr["ещё %d д"]):format(math.ceil(left / 86400)) end
    if left >= 3600 then return (Tr["ещё %d ч"]):format(math.ceil(left / 3600)) end
    return (Tr["ещё %d мин"]):format(math.ceil(left / 60))
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function MakeListRow(row)
    row:RegisterForClicks("LeftButtonUp")
    row.sel = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.14, 1)
    row.sel:SetAllPoints()
    row.done = UI.Glyph(row, "check", 14, C.green)
    row.done:SetPoint("TOPRIGHT", -6, -8)
    row.q = Text(row, 13, C.gold)
    row.q:SetPoint("TOPLEFT", 10, -8)
    row.q:SetPoint("RIGHT", -24, 0)
    row.q:SetWordWrap(false)
    row.sub = Text(row, 11, C.dim)
    row.sub:SetPoint("TOPLEFT", 10, -28)
    row.sub:SetPoint("RIGHT", -8, 0)
    row.sub:SetWordWrap(false)
    row.by = Text(row, 11, C.dim) -- a line of its own: names are long
    row.by:SetPoint("TOPLEFT", 10, -44)
    row.by:SetPoint("RIGHT", -8, 0)
    row.by:SetWordWrap(false)
    row:SetScript("OnClick", function(self)
        if not self.item then return end
        view.selected = self.item.id
        view.draft = {}
        Status("")
        view.Refresh()
    end)
end

local function FillListRow(row, item)
    local d = item.d
    row.sel:SetShown(item.id == view.selected)
    row.done:SetShown(P.VoteOf(item.id, ns.PlayerName()) ~= nil)
    row.q:SetText(d.q)
    row.q:SetTextColor(UI.Unpack(item.open and C.gold or C.dim))
    local _, _, total, audience = P.Results(item.id, d)
    row.sub:SetText((Tr["%s |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t ответили %d из %d"]):format(EndText(d), total, audience))
    row.by:SetText(Tr["автор "] .. d.by)
end

---------------------------------------------------------------------------
-- Detail
---------------------------------------------------------------------------

local function Selected()
    return view.selected and P.Get(view.selected)
end

local function CanVote(d)
    return P.IsOpen(d) and P.IsFor(d, ns.PlayerName())
end

local function OnOption(i)
    local d = Selected()
    if not d or not CanVote(d) then return end
    if d.multi then
        view.draft[i] = not view.draft[i]
        view.UpdateDetail()
    else
        Done(Tr["Ваш ответ: "] .. d.o[i] .. ".", P.Vote(view.selected, ns.PlayerName(), { i }))
    end
end

-- Right click on a player of the voter list: a whisper, and for the author of the poll
-- or the guild master the answer of this player.
local function VoterMenu(name, inPlace)
    local id, d = view.selected, Selected()
    if not d then return end
    local items = {}
    local m = ns.Roster.Get(name)
    if m and m.online and not ns.IsMe(name) then
        items[#items + 1] = { text = Tr["Написать в ЛС"], func = function() ns.GuildActions.Whisper(m) end }
    end
    if P.CanManage(d) then
        if #items > 0 then items[#items + 1] = { separator = true } end
        local chosen = {}
        for _, i in ipairs(P.VoteOf(id, name) or {}) do chosen[i] = true end
        for i, label in ipairs(d.o) do
            items[#items + 1] = {
                text = Tr["Ответ: "] .. label, checked = chosen[i], color = C.gold, keepOpen = d.multi,
                func = function()
                    local choices = { i }
                    if d.multi then
                        chosen[i] = not chosen[i] or nil
                        choices = {}
                        for k = 1, #d.o do if chosen[k] then choices[#choices + 1] = k end end
                    end
                    Done(name .. ": " .. (#choices > 0 and Tr["ответ записан."] or Tr["ответ убран."]), P.VoteFor(id, name, choices))
                    if d.multi then VoterMenu(name, true) end
                end,
            }
        end
        if next(chosen) then
            items[#items + 1] = { separator = true }
            items[#items + 1] = { text = Tr["Убрать ответ"], color = C.red, func = function()
                Done(name .. ": " .. Tr["ответ убран."], P.VoteFor(id, name, {}))
            end }
        end
    end
    if #items > 0 then UI.ContextMenu(name, items, inPlace) end
end

-- Players in the voter list. By answer: in the order of the options, a better gear
-- score first, then those who have not answered (online and recently seen first).
-- Players with an unknown gear score are always last when sorting by it.
local function SortVoters(items)
    local key, desc = view.sort, view.desc
    for _, e in ipairs(items) do
        e.gs = ns.GS.Get(e.name) or 0
        e.lower = ns.Lower(e.name)
    end
    table.sort(items, function(a, b)
        if key == "answer" then
            if a.order ~= b.order then
                if desc then return a.order > b.order end
                return a.order < b.order
            end
            if a.silent and a.away ~= b.away then return a.away < b.away end
            if a.gs ~= b.gs then return a.gs > b.gs end
        elseif key == "gs" and a.gs ~= b.gs then
            if a.gs <= 0 or b.gs <= 0 then return b.gs <= 0 end
            if desc then return a.gs > b.gs end
            return a.gs < b.gs
        elseif key == "name" and desc and a.lower ~= b.lower then
            return a.lower > b.lower
        end
        if a.lower ~= b.lower then return a.lower < b.lower end
        return a.name < b.name
    end)
    for _, h in ipairs(view.heads) do
        local active = h.key == key
        h.text:SetTextColor(UI.Unpack(active and C.text or C.gold))
        h.arrow:SetShown(active)
        if desc then h.arrow:SetTexCoord(0, 1, 0, 1) else h.arrow:SetTexCoord(0, 1, 1, 0) end
    end
end

function view.UpdateDetail()
    local d = Selected()
    view.detail:SetShown(d ~= nil)
    view.noSelection:SetShown(d == nil)
    if not d then return end
    local id = view.selected
    local me = ns.PlayerName()
    view.q:SetText(d.q)
    local dot = "  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  "
    local meta = { Tr["для: "] .. ns.Audience.Text(d.aud) }
    if d.on then meta[#meta + 1] = Tr["только кто был в сети"] end
    if d.ad then meta[#meta + 1] = Tr["только с GuildCrown"] end
    if d.multi then meta[#meta + 1] = Tr["можно несколько ответов"] end
    if d.anon then meta[#meta + 1] = Tr["анонимный"] end
    if d.priv then meta[#meta + 1] = Tr["скрыт от остальных"] end
    view.meta:SetText(Tr["автор "] .. d.by .. dot .. (P.IsOpen(d) and (Tr["до "] .. ns.Events.WhenText(d.e)) or Tr["завершён"])
        .. "\n" .. table.concat(meta, dot))
    -- Two lines fit above the options; longer details push the options down.
    local shift = math.max(0, math.ceil((view.meta:GetStringHeight() or 0) - 26))

    local counts, voters, total, audience = P.Results(id, d)
    local mine = {}
    for _, i in ipairs(P.VoteOf(id, me) or {}) do mine[i] = true end
    local canVote = CanVote(d)
    local most = 0
    for _, c in ipairs(counts) do most = math.max(most, c) end
    for i, row in ipairs(view.options) do
        local label = d.o[i]
        row:SetShown(label ~= nil)
        row:SetPoint("TOPLEFT", 8, -80 - shift - (i - 1) * OPT_H)
        if label then
            local chosen = (d.multi and canVote and next(view.draft)) and view.draft[i] or mine[i]
            row.mark:SetShown(chosen and true or false)
            row.label:SetText(label)
            row.label:SetTextColor(UI.Unpack(mine[i] and C.gold or C.text))
            local frac = total > 0 and counts[i] / total or 0
            row.bar:SetValue(frac, counts[i] == most and most > 0 and C.gold or C.bronze)
            row.count:SetText(("%d  |cffa39780%d%%|r"):format(counts[i], math.floor(frac * 100 + 0.5)))
            row:EnableMouse(canVote)
        end
    end
    local y = -96 - shift - #d.o * OPT_H
    view.vote:ClearAllPoints()
    view.vote:SetPoint("TOPLEFT", 12, y - 4)
    view.vote:SetShown(canVote and d.multi and true or false)
    view.vote:SetActive(next(view.draft) ~= nil)
    local hint
    if canVote then
        hint = d.multi and Tr["Отметьте варианты и нажмите «Ответить»."] or Tr["Нажмите на вариант, чтобы ответить."]
        if next(mine) then hint = hint .. Tr[" Ответ можно изменить, пока опрос открыт."] end
    elseif P.IsOpen(d) then
        hint = Tr["Этот опрос не для вас."]
    else
        hint = Tr["Опрос завершён."]
    end
    view.hint:SetText((Tr["Ответили %d из %d.  %s"]):format(total, audience, hint))
    view.hint:ClearAllPoints()
    view.hint:SetPoint("TOPLEFT", 12, y - (canVote and d.multi and 38 or 6))
    view.hint:SetPoint("RIGHT", -12, 0)

    local manage = P.CanManage(d)
    view.close:SetShown(manage and P.IsOpen(d))
    view.delete:SetShown(manage)
    local _, silent = P.Silent(id, d)
    local _, toAsk = P.Silent(id, d.on and P.NextRound(id, d) or d)
    view.again:SetShown(manage and #toAsk > 0)

    -- Who answered what
    -- The hint may wrap to two lines; the list takes all the place left below it.
    local hintH = math.max(14, view.hint:GetStringHeight() or 0)
    local listTop = y - (canVote and d.multi and 38 or 6) - math.ceil(hintH) - 10
    for _, h in ipairs(view.heads) do
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", h.x, listTop)
    end
    view.search:ClearAllPoints()
    view.search:SetPoint("TOPLEFT", view.search.x, listTop)
    listTop = listTop - HEAD_H
    view.voters:SetRowCount(math.max(3, (view.detailH + listTop - 8) / VOTER_H))
    view.voters:ClearAllPoints()
    view.voters:SetPoint("TOPLEFT", 8, listTop)
    view.voters:SetPoint("RIGHT", -8, 0)
    if d.anon then
        view.search:Hide()
        view.voters:SetItems({})
        view.votersNote:SetText(Tr["Анонимный опрос: видно только число ответов."])
    else
        local items = {}
        for _, v in ipairs(voters) do
            local parts = {}
            for _, i in ipairs(v.c) do parts[#parts + 1] = d.o[i] or "?" end
            -- Several answers: by the first one, then by the second, and so on.
            local order = 0
            for k = 1, P.MAX_OPTIONS do order = order * 10 + (v.c[k] or 0) end
            items[#items + 1] = { name = v.name, text = table.concat(parts, ", "), order = order }
        end
        for _, m in ipairs(silent) do
            items[#items + 1] = { name = m.name, silent = true, order = math.huge,
                away = m.online and -1 or (m.lastOnlineDays or math.huge),
                text = Tr["не ответил"] .. (m.online and Tr[", в сети"] or (m.lastOnlineText and (Tr[", был "] .. m.lastOnlineText) or "")) }
        end
        SortVoters(items)
        local found = view.search:Filter(items)
        view.search:SetShown(#items > 0)
        view.voters:SetItems(found)
        view.votersNote:SetText(#items == 0 and Tr["Ответов пока нет."] or #found == 0 and Tr["Никого не найдено."] or "")
    end
    for _, h in ipairs(view.heads) do h:SetShown(#view.voters.items > 0) end
    view.votersNote:ClearAllPoints()
    view.votersNote:SetPoint("TOPLEFT", 14, listTop - 4)
end

---------------------------------------------------------------------------
-- Create form
---------------------------------------------------------------------------

local function UpdateClassText()
    local c = ns.Audience.ClassField(form.classSet)
    form.classes.text:SetText(c and ns.Audience.ClassText(c) or Tr["Все классы"])
end

local function UpdateNote()
    local text = Tr["У игроков с GuildCrown появится окно с вопросом. "]
    if form.addonValue == "with" then
        text = text .. Tr["Остальных не спросим, автошёпот им не напишет. "]
    else
        text = text .. Tr["Остальных спросит автошёпот "]
            .. Tr["(Настройки > Автошёпот): они ответят цифрой, в опросе с несколькими ответами — одним вариантом. "]
    end
    form.note:SetText(text .. (form.whenValue == "now" and Tr["Кто зайдёт позже, того не спросим."]
        or Tr["Кто не в сети, того спросим, когда зайдёт, пока опрос открыт."]))
end

local function BuildForm(parent)
    local f = UI.Panel(parent, parent:GetWidth(), parent:GetHeight())
    f:SetPoint("TOPLEFT")
    f:SetFrameLevel(parent:GetFrameLevel() + 30)
    f:EnableMouse(true)
    form.frame = f
    UI.PanelHeader(f, "poll", Tr["Новый опрос"])
    local x, w = 130, parent:GetWidth() - 130 - 16
    local function Label(y, text)
        local t = Text(f, 13, C.dim)
        t:SetPoint("TOPLEFT", 16, y - 5)
        t:SetText(text)
    end

    Label(-52, Tr["Вопрос"])
    form.q = UI.EditBox(f, w, 26, Tr["например, «Во сколько удобнее рейд в субботу?»"])
    form.q:SetPoint("TOPLEFT", x, -52)
    form.q:SetMaxLetters(150)

    Label(-88, Tr["Варианты"])
    form.o = {}
    local ow = math.floor((w - 6) / 2)
    for i = 1, P.MAX_OPTIONS do
        local col, rowi = (i - 1) % 2, math.floor((i - 1) / 2)
        local box = UI.EditBox(f, ow, 26, (Tr["вариант %d"]):format(i))
        box:SetPoint("TOPLEFT", x + col * (ow + 6), -88 - rowi * 32)
        box:SetMaxLetters(40)
        form.o[i] = box
    end

    Label(-190, Tr["Кому"])
    form.aud = UI.Dropdown(f, w, 26, function(v)
        form.audValue = v
        form.level:Update()
    end)
    form.aud:SetPoint("TOPLEFT", x, -190)

    Label(-226, Tr["Уровень"])
    form.level = UI.LevelLimit(f, x, -226, function()
        local aud = ns.Audience.FromValue(form.audValue)
        aud.c = ns.Audience.ClassField(form.classSet)
        return aud
    end)

    Label(-262, Tr["Класс"])
    form.classSet = {}
    form.classes = UI.Dropdown(f, w, 26, function(v, on)
        form.classSet[v] = on or nil
        UpdateClassText()
        form.level:Update()
    end)
    form.classes:SetPoint("TOPLEFT", x, -262)

    Label(-298, Tr["Срок"])
    form.dur = UI.Dropdown(f, 160, 26, function(v) form.durValue = v end)
    form.dur:SetPoint("TOPLEFT", x, -298)
    form.dur:SetItems(P.DURATIONS)
    form.when = UI.Dropdown(f, w - 168, 26, function(v) form.whenValue = v UpdateNote() end)
    form.when:SetPoint("TOPLEFT", x + 168, -298)
    form.when:SetItems({
        { value = "all", text = Tr["Всем, и тем, кто зайдёт позже"] },
        { value = "now", text = Tr["Только тем, кто сейчас онлайн"] },
    })

    Label(-334, Tr["Аддон"])
    form.addon = UI.Dropdown(f, w, 26, function(v) form.addonValue = v UpdateNote() end)
    form.addon:SetPoint("TOPLEFT", x, -334)
    form.addon:SetItems({
        { value = "any", text = Tr["Без разницы"] },
        { value = "with", text = Tr["Только тем, у кого есть GuildCrown"] },
    })

    form.multi = UI.Check(f, 18)
    form.multi:SetPoint("TOPLEFT", x, -372)
    local t1 = Text(f, 13, C.text)
    t1:SetPoint("LEFT", form.multi, "RIGHT", 8, 0)
    t1:SetText(Tr["Можно выбрать несколько вариантов"])
    form.anon = UI.Check(f, 18)
    form.anon:SetPoint("TOPLEFT", x, -396)
    local t2 = Text(f, 13, C.text)
    t2:SetPoint("LEFT", form.anon, "RIGHT", 8, 0)
    t2:SetText(Tr["Анонимный: показывать только числа"])
    form.priv = UI.Check(f, 18)
    form.priv:SetPoint("TOPLEFT", x, -420)
    local t3 = Text(f, 13, C.text)
    t3:SetPoint("LEFT", form.priv, "RIGHT", 8, 0)
    t3:SetText(Tr["Скрыть от тех, кому опрос не адресован"])

    local note = Text(f, 11, C.dim)
    note:SetPoint("TOPLEFT", 16, -446)
    note:SetPoint("RIGHT", -16, 0)
    note:SetWordWrap(true)
    note:SetJustifyH("LEFT")
    form.note = note

    form.status = Text(f, 12, C.red)
    form.status:SetPoint("TOPLEFT", 16, -490)
    form.status:SetPoint("RIGHT", -16, 0)

    form.save = UI.Button(f, 180, 30, Tr["Создать опрос"], "green", "check")
    form.save:SetPoint("TOPLEFT", 16, -510)
    form.cancel = UI.Button(f, 140, 30, Tr["Отмена"], "dark", "close")
    form.cancel:SetPoint("LEFT", form.save, "RIGHT", 8, 0)
    form.cancel:SetScript("OnClick", function() f:Hide() end)
    form.save:SetScript("OnClick", function()
        local aud, audErr = form.level:Audience()
        if not aud then
            form.status:SetText(audErr)
            return
        end
        local options = {}
        for i, box in ipairs(form.o) do options[i] = box:GetText() end
        local ok, err, id = P.Create({
            q = form.q:GetText(), o = options, multi = form.multi.checked, anon = form.anon.checked,
            priv = form.priv.checked,
            aud = aud, dur = form.durValue,
            online = form.whenValue == "now", addon = form.addonValue == "with",
        })
        if not ok then
            form.status:SetText(err or Tr["Не получилось создать опрос."])
            return
        end
        f:Hide()
        view.selected = id
        Result(true, nil, Tr["Опрос создан."])
    end)
    f:Hide()
end

function view.OpenForm()
    form.q:SetText("")
    for _, box in ipairs(form.o) do box:SetText("") end
    form.audValue = "all"
    form.aud:SetItems(ns.Audience.Items())
    form.aud:SetValue("all")
    form.classSet = {}
    local classes = {}
    for i, cf in ipairs(ns.Audience.CLASSES) do
        classes[i] = { value = cf, text = ns.Audience.ClassName(cf), checked = false }
    end
    form.classes:SetItems(classes)
    UpdateClassText()
    form.level:Set(nil)
    form.durValue = 86400
    form.dur:SetValue(86400)
    form.whenValue, form.addonValue = "all", "any"
    form.when:SetValue("all")
    form.addon:SetValue("any")
    UpdateNote()
    form.multi:SetChecked(false)
    form.anon:SetChecked(false)
    form.priv:SetChecked(true) -- changes nothing in a poll for the whole guild
    form.status:SetText("")
    form.frame:Show()
    form.q:SetFocus()
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

function view.Refresh()
    if not view.list then return end
    local items = P.List()
    if view.selected and not P.CanSee(P.Get(view.selected)) then view.selected = nil end
    if not view.selected and items[1] then view.selected = items[1].id end
    view.list:SetItems(items)
    view.listEmpty:SetShown(#items == 0)
    view.listEmpty:SetText(P.CanCreate() and Tr["Опросов пока нет. Нажмите «Создать опрос»."]
        or Tr["Опросов пока нет. Создают их ранги с правом «Создавать опросы»."])
    view.create:SetShown(P.CanCreate())
    view.UpdateDetail()
end

ns.Pages.polls = {
    Build = function(page)
        UI.PageTitle(page, Tr["Опросы"])
        local w, h = page:GetWidth(), page:GetHeight()

        view.create = UI.Button(page, 180, 28, Tr["Создать опрос"], "gold", "plus", C.gold)
        view.create:SetPoint("TOPRIGHT", 0, -2)
        view.create:SetScript("OnClick", function() view.OpenForm() end)
        view.status = Text(page, 12, C.green)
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
        view.noSelection = UI.EmptyText(right, Tr["Выберите опрос слева."], -20)
        local d = CreateFrame("Frame", nil, right)
        d:SetAllPoints()
        view.detail = d
        view.detailH = h - 38

        view.q = Text(d, 16, C.gold, UI.TITLE_FONT)
        view.q:SetPoint("TOPLEFT", 12, -12)
        view.q:SetPoint("RIGHT", -90, 0)
        view.q:SetWordWrap(true)
        view.q:SetHeight(40)
        view.q:SetJustifyV("TOP")
        view.meta = Text(d, 11, C.dim)
        view.meta:SetPoint("TOPLEFT", 12, -52)
        view.meta:SetPoint("RIGHT", -190, 0)
        view.again = UI.Button(d, 170, 24, Tr["Спросить ещё раз"], "gold", "refresh", C.gold)
        view.again:SetPoint("TOPRIGHT", -10, -48)
        UI.Tooltip(view.again, Tr["Спросить ещё раз"], Tr["Повторить вопрос тем, кто не ответил. Ответившим ничего не придёт."])
        view.again:SetScript("OnClick", function()
            local id, dd = view.selected, Selected()
            if not dd then return end
            local n = P.Silent(id, P.NextRound(id, dd))
            local text = dd.on and (Tr["Повторить вопрос тем, кто сейчас в сети и не ответил?\nС аддоном: %d (окно), без аддона: %d (ЛС)."])
                :format(n.popup, n.whisper) or (Tr["Повторить вопрос тем, кто не ответил?\nСейчас в сети: с аддоном %d (окно), без аддона %d (ЛС). Не в сети: %d — спросим, когда зайдут."])
                :format(n.popup, n.whisper, n.offline)
            if n.out > 0 then text = text .. (Tr["\nПросили не писать: %d."]):format(n.out) end
            if not P.IsOpen(dd) then text = text .. Tr["\nОпрос завершён: он откроется ещё на сутки."] end
            if not dd.ad and not ns.Whisper.SenderFor(dd.by) then
                text = text .. Tr["\nАвтошёпот выключен (Настройки > Автошёпот): без аддона никого не спросим."]
            end
            UI.Confirm(text, Tr["Спросить"], function() Done(Tr["Спрашиваем ещё раз."], P.Repeat(id)) end)
        end)
        view.meta:SetWordWrap(true)
        view.meta:SetJustifyH("LEFT")

        view.delete = UI.Button(d, 32, 28, nil, "danger", "trash")
        view.delete:SetPoint("TOPRIGHT", -10, -10)
        UI.Tooltip(view.delete, Tr["Удалить опрос"], Tr["Удалить опрос и ответы у всех."])
        view.delete:SetScript("OnClick", function()
            local id = view.selected
            UI.Confirm(Tr["Удалить опрос у всех? Отменить это нельзя."], Tr["Удалить"], function()
                local ok, err = P.Delete(id)
                if ok then view.selected = nil end
                Result(ok, err, Tr["Опрос удалён."])
            end)
        end)
        view.close = UI.Button(d, 32, 28, nil, "dark", "check", C.gold)
        view.close:SetPoint("RIGHT", view.delete, "LEFT", -6, 0)
        UI.Tooltip(view.close, Tr["Завершить опрос"], Tr["Закрыть голосование сейчас. Итоги останутся."])
        view.close:SetScript("OnClick", function()
            local id = view.selected
            UI.Confirm(Tr["Завершить опрос сейчас?"], Tr["Завершить"], function()
                Done(Tr["Опрос завершён."], P.Close(id))
            end)
        end)

        view.options = {}
        local barW = rw - 24 - 220 - 70
        for i = 1, P.MAX_OPTIONS do
            local row = CreateFrame("Button", nil, d)
            row:SetHeight(OPT_H - 4)
            row:SetPoint("TOPLEFT", 8, -80 - (i - 1) * OPT_H)
            row:SetPoint("RIGHT", -8, 0)
            UI.StripeRow(row, i)
            local hl = UI.Solid(row, "HIGHLIGHT", 1, 0.85, 0.6, 0.08)
            hl:SetAllPoints()
            row.mark = UI.Glyph(row, "check", 14, C.green)
            row.mark:SetPoint("LEFT", 6, 0)
            row.label = Text(row, 13, C.text)
            row.label:SetPoint("LEFT", 26, 0)
            row.label:SetWidth(200)
            row.label:SetWordWrap(false)
            row.bar = UI.Bar(row, barW, 14, 0, C.bronze)
            row.bar:SetPoint("LEFT", 232, 0)
            row.count = Text(row, 12, C.text)
            row.count:SetPoint("LEFT", row.bar, "RIGHT", 8, 0)
            row:SetScript("OnClick", function() OnOption(i) end)
            -- Who chose this option (not for anonymous polls).
            UI.Tooltip(row, function() local dd = Selected() return dd and dd.o[i] end, function()
                local dd = Selected()
                if not dd then return nil end
                if dd.anon then return Tr["Анонимный опрос: имена не показываются."] end
                local _, voters = P.Results(view.selected, dd)
                local names = {}
                for _, v in ipairs(voters) do
                    for _, c in ipairs(v.c) do
                        if c == i then names[#names + 1] = v.name end
                    end
                end
                return UI.PlayerList(names) or Tr["Никто не выбрал."]
            end)
            view.options[i] = row
        end
        view.vote = UI.Button(d, 150, 28, Tr["Ответить"], "green", "check")
        view.vote:SetScript("OnClick", function()
            local dd = Selected()
            if not dd then return end
            local choices = {}
            for i = 1, #dd.o do if view.draft[i] then choices[#choices + 1] = i end end
            view.draft = {}
            Done(Tr["Ответ принят."], P.Vote(view.selected, ns.PlayerName(), choices))
        end)
        view.hint = Text(d, 12, C.dim)
        view.hint:SetWordWrap(true)
        view.hint:SetJustifyH("LEFT")

        -- The number of rows is set in UpdateDetail: it depends on the options shown.
        view.voters = UI.ScrollList(d, 3, VOTER_H, function(row)
            row.name = Text(row, 12, C.text)
            row.name:SetPoint("LEFT", 28, 0)
            row.name:SetWidth(174)
            row.name:SetWordWrap(false)
            row.gs = Text(row, 12, C.dim)
            row.gs:SetPoint("RIGHT", -8, 0)
            row.gs:SetWidth(64)
            row.gs:SetJustifyH("RIGHT")
            row.gs:SetWordWrap(false)
            row.level = Text(row, 12, C.dim)
            row.level:SetPoint("LEFT", 6, 0)
            row.level:SetWidth(20)
            row.level:SetWordWrap(false)
            row.answer = Text(row, 12, C.dim)
            row.answer:SetPoint("LEFT", 208, 0)
            row.answer:SetPoint("RIGHT", row.gs, "LEFT", -6, 0)
            row.answer:SetWordWrap(false)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row:SetScript("OnClick", function(self, button)
                if button == "RightButton" and self.item then VoterMenu(self.item.name) end
            end)
            UI.Tooltip(row, function(self) return self.item and self.item.name end, function(self)
                if not self.item then return nil end
                return self.item.text .. (P.CanManage(Selected()) and Tr["\nПравый клик: ответить за игрока."] or "")
            end)
        end, function(row, item)
            local m = ns.Roster.Get(item.name)
            row.name:SetText(item.name)
            row.name:SetTextColor(UI.Unpack(UI.MemberColor(m, C.text)))
            row.answer:SetText(item.text)
            row.level:SetText(m and m.level or "")
            row.level:SetAlpha(item.silent and 0.6 or 1)
            row.gs:SetText(ns.GS.Text(item.name))
        end)
        -- Column headers: a click sorts, another click turns the order around.
        view.heads = {}
        for _, col in ipairs({
            { key = "name", label = Tr["Игрок"], x = 32, w = 170 },
            { key = "answer", label = Tr["Ответ"], x = 212, w = 58 },
            { key = "gs", label = Tr["ГС"], x = rw - 84, w = 56 },
        }) do
            local b = CreateFrame("Button", nil, d)
            b:SetSize(col.w, HEAD_H - 2)
            b.key, b.x = col.key, col.x
            b.text = Text(b, 12, C.dim)
            b.text:SetText(col.label)
            b.arrow = UI.Glyph(b, "arrow_down", 12, C.text)
            if col.key == "gs" then
                b.text:SetPoint("RIGHT", 0, 0)
                b.arrow:SetPoint("RIGHT", b.text, "LEFT", -2, 0)
            else
                b.text:SetPoint("LEFT", 4, 0)
                b.arrow:SetPoint("LEFT", b.text, "RIGHT", 2, 0)
            end
            b:SetScript("OnClick", function()
                if view.sort == col.key then view.desc = not view.desc
                else view.sort, view.desc = col.key, col.key == "gs" end
                view.voters.offset = 0
                view.UpdateDetail()
            end)
            view.heads[#view.heads + 1] = b
        end
        view.search = UI.NameSearch(d, rw - 84 - 6 - 274, HEAD_H - 3, function()
            view.voters.offset = 0
            view.UpdateDetail()
        end, Tr["поиск"])
        view.search.x = 274 -- between the headers
        view.votersNote = Text(d, 12, C.dim)

        BuildForm(right)
        view.Refresh()
    end,
    OnShow = function()
        Status("")
        view.Refresh()
    end,
}

local function Changed(coll)
    if coll and coll ~= P.COLL and coll ~= P.VOTES and coll ~= ns.GS.COLL then return end
    if ns.IsPageShown("polls") then view.Refresh() end
end
ns.Listen("SYNC_CHANGED", Changed)
ns.Listen("ROSTER", function() Changed() end)
ns.Listen("GS_CHANGED", function() Changed() end)
ns.Listen("PERMS", function() Changed() end)
C_Timer.NewTicker(60, function() Changed() end)

view.form = form
ns.PollsView = view -- for debugging
