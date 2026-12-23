-- GuildCrown: the window where a player says when they play and raid (officers fill it
-- in for others), and the filter by these answers.
--
--   ns.ScheduleForm.Open(name)   ns.ScheduleForm.Ask() — if the player was not asked yet
--   f = UI.ScheduleFilter(parent, onChange): f:Match(name), f:Clear(), f:SetSlot(day, hour)

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local S = ns.Schedule

local F = {}
ns.ScheduleForm = F

local W, H = 430, 312
local win

local function HourItems(first)
    local items = { first }
    for h = 0, 23 do items[#items + 1] = { value = h, text = ("%02d:00"):format(h) } end
    return items
end

local function Build()
    win = UI.Panel(UIParent, W, H)
    F.win = win
    win:SetPoint("CENTER", 0, 60)
    win:SetFrameStrata("FULLSCREEN") -- over the main window, under the drop-down lists
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    local icon = UI.Glyph(win, "calendar", 20, C.gold)
    icon:SetPoint("TOPLEFT", 12, -10)
    win.title = Text(win, 15, C.gold, UI.TITLE_FONT)
    win.title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    win.title:SetPoint("RIGHT", win, "RIGHT", -40, 0)
    win.title:SetWordWrap(false)
    local close = UI.Button(win, 24, 24, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -8)
    win.note = Text(win, 12, C.dim)
    win.note:SetPoint("TOPLEFT", 14, -40)
    win.note:SetPoint("RIGHT", -14, 0)
    win.note:SetWordWrap(true)
    win.note:SetJustifyH("LEFT")

    -- "label   с [18:00] до [23:00]"
    local function Range(y, label)
        local t = Text(win, 13, C.text)
        t:SetPoint("TOPLEFT", 14, y - 5)
        t:SetText(label)
        local from = UI.Dropdown(win, 84, 24)
        from:SetPoint("TOPLEFT", W - 14 - 84 - 30 - 84, y)
        local dash = Text(win, 13, C.dim)
        dash:SetPoint("LEFT", from, "RIGHT", 6, 0)
        dash:SetText(Tr["до"])
        local to = UI.Dropdown(win, 84, 24)
        to:SetPoint("TOPLEFT", W - 14 - 84, y)
        for _, d in ipairs({ from, to }) do d:SetItems(HourItems({ value = "", text = "—" })) end
        return from, to
    end
    win.a, win.b = Range(-82, Tr["Основное время игры"])
    UI.Separator(win, -118, 12, 12)
    local label = Text(win, 13, C.text)
    label:SetPoint("TOPLEFT", 14, -130)
    label:SetText(Tr["Удобные дни для рейда"])
    win.days = {}
    local step = (W - 28) / 7
    for day, text in ipairs(S.DAYS) do
        local c = UI.Check(win, 20)
        c:SetPoint("TOPLEFT", 14 + (day - 1) * step, -152)
        local t = Text(win, 13, C.text)
        t:SetPoint("LEFT", c, "RIGHT", 5, 0)
        t:SetText(text)
        win.days[day] = c
    end
    win.r, win.s = Range(-184, Tr["Удобное время рейда"])
    win.noRaid = UI.Check(win, 20, function() F.Refresh() end)
    win.noRaid:SetPoint("TOPLEFT", 14, -220)
    local nt = Text(win, 13, C.text)
    nt:SetPoint("LEFT", win.noRaid, "RIGHT", 8, 0)
    nt:SetText(Tr["В рейды не хожу"])
    win.error = Text(win, 12, C.red)
    win.error:SetPoint("BOTTOMLEFT", 14, 50)
    win.error:SetPoint("RIGHT", -14, 0)

    win.save = UI.Button(win, 124, 28, Tr["Сохранить"], "green", "check")
    win.save:SetPoint("BOTTOMLEFT", 14, 12)
    win.save:SetScript("OnClick", F.Save)
    win.later = UI.Button(win, 96, 28, Tr["Позже"], "dark")
    win.later:SetPoint("LEFT", win.save, "RIGHT", 8, 0)
    win.never = UI.Button(win, 166, 28, Tr["Больше не спрашивать"], "dark")
    win.never:SetPoint("LEFT", win.later, "RIGHT", 8, 0)
    local function Later()
        if win.asked then S.Later() end
        win:Hide()
    end
    close:SetScript("OnClick", Later)
    win.later:SetScript("OnClick", Later)
    win.never:SetScript("OnClick", function()
        S.Never()
        win:Hide()
        ns.Print(Tr["время игры можно указать позже: «Гильдия», ваша карточка, карандаш."])
    end)
    win:Hide()
end

function F.Refresh()
    local raids = not win.noRaid.checked
    win.r:SetActive(raids)
    win.s:SetActive(raids)
    for _, c in ipairs(win.days) do
        c:SetEnabled(raids)
        c:SetAlpha(raids and 1 or 0.4)
    end
end

function F.Open(name, asked)
    if not win then Build() end
    local me = ns.IsMe(name)
    win.name, win.asked = name, asked
    win.title:SetText(me and Tr["Когда вы играете?"] or (Tr["Когда играет %s"]):format(name))
    win.note:SetText((me and Tr["Так офицерам проще выбрать время рейдов. Ответ видит вся гильдия, изменить его можно в своей карточке."] .. " "
        or "") .. Tr["Время — по вашим часам."])
    local t = S.Get(name) or { days = {} }
    win.a:SetValue(t.a or "")
    win.b:SetValue(t.b or "")
    win.r:SetValue(t.r or "")
    win.s:SetValue(t.s or "")
    for day, c in ipairs(win.days) do c:SetChecked(t.days[day]) end
    win.noRaid:SetChecked(t.a ~= nil and t.r == nil)
    win.error:SetText("")
    win.later:SetLabel(asked and Tr["Позже"] or Tr["Отмена"])
    win.never:SetShown(asked and true or false)
    F.Refresh()
    win:Show()
end

function F.Save()
    local t = { a = tonumber(win.a.value), b = tonumber(win.b.value), r = tonumber(win.r.value), s = tonumber(win.s.value),
        days = {}, noRaid = win.noRaid.checked }
    for day, c in ipairs(win.days) do if c.checked then t.days[day] = true end end
    local ok, err = S.Set(win.name, t)
    if not ok then
        win.error:SetText(err or Tr["Не получилось."])
        return
    end
    win:Hide()
end

function F.Ask()
    if S.ShouldAsk() and not (win and win:IsShown()) then F.Open(ns.PlayerName(), true) end
end

-- At login: a while later, so that an answer an officer gave has time to arrive.
local waiting = false
ns.Listen("ROSTER", function()
    if waiting or not ns.Roster.loaded then return end
    waiting = true
    C_Timer.After(60, function()
        if not (IsInInstance and IsInInstance()) then F.Ask() end
    end)
end)

---------------------------------------------------------------------------
-- Filter
---------------------------------------------------------------------------

function UI.ScheduleFilter(parent, onChange)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(420, 24)
    local function Pick(x, w, items, title, tip)
        local d = UI.Dropdown(f, w, 24, function() onChange() end)
        d:SetPoint("LEFT", x, 0)
        d:SetItems(items)
        d:SetValue("")
        UI.Tooltip(d, title, tip)
        return d
    end
    local plays = HourItems({ value = "", text = Tr["Играет: любое"] })
    for i = 2, #plays do plays[i].text = (Tr["Играет в %s"]):format(plays[i].text) end
    table.insert(plays, 2, { value = "none", text = Tr["Не указано"] })
    f.play = Pick(0, 142, plays, Tr["Основное время игры"], Tr["Кто обычно в игре в этот час (по вашим часам). «Не указано» — кто ещё не заполнил."])
    local days = { { value = "", text = Tr["РТ: любой день"] } }
    for day, text in ipairs(S.DAYS) do days[#days + 1] = { value = day, text = Tr["РТ: "] .. text } end
    f.day = Pick(148, 130, days, Tr["Удобные дни для рейда"])
    local hours = HourItems({ value = "", text = Tr["РТ: любое время"] })
    for i = 2, #hours do hours[i].text = Tr["РТ: "] .. hours[i].text end
    f.hour = Pick(284, 136, hours, Tr["Удобное время рейда"], Tr["Кому удобен рейд в этот час (по вашим часам)."])

    function f:Match(name)
        local play, day, hour = self.play.value, tonumber(self.day.value), tonumber(self.hour.value)
        if play == "" and not day and not hour then return true end
        local t = S.Get(name)
        if play == "none" then return t == nil end
        if not t then return false end
        if play ~= "" and not S.Plays(t, play) then return false end
        return not day and not hour or S.Raids(t, day, hour)
    end
    function f:Clear()
        for _, d in ipairs({ self.play, self.day, self.hour }) do d:SetValue("") end
    end
    function f:SetSlot(day, hour)
        self.day:SetValue(day or "")
        self.hour:SetValue(hour or "")
    end
    return f
end
