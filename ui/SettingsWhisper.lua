-- GuildCrown: "Настройки" > "Автошёпот": switch this character on as a sender,
-- who sends now, and the shared journal of questions and answers.

local _, ns = ...
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local W = ns.Whisper

local S = {}
ns.SettingsWhisper = S

local V = {}
local ROW_H = 24

local function When(t)
    if not t then return "" end
    if date("%d.%m", t) == date("%d.%m", ns.Now()) then return date("%H:%M", t) end
    return date("%d.%m %H:%M", t)
end

local function NameColor(name)
    local m = ns.Roster.Get(name)
    return m and UI.ClassColor(m.classFile) or C.text
end

local function OpenMenu(entry)
    local name = entry.name
    local m = ns.Roster.Get(name)
    local items = {}
    if m then
        items[#items + 1] = { text = "Написать в ЛС", func = function() ns.GuildActions.Whisper(m) end }
    end
    if entry.d and entry.d.out then
        items[#items + 1] = {
            text = "Разрешить автошёпот снова", disabled = not W.HasRight(ns.PlayerName()),
            func = function()
                local ok, err = W.Allow(name)
                if not ok then V.message = err end
                S.Update()
            end,
        }
    end
    if #items > 0 then UI.ContextMenu(name, items) end
end

local function FillRow(row, entry)
    row.name:SetText(entry.name)
    row.name:SetTextColor(UI.Unpack(NameColor(entry.name)))
    if entry.queued then
        row.q:SetText(entry.item.label)
        row.status:SetText(entry.why and ("в очереди: " .. entry.why) or "сейчас отправим")
        row.status:SetTextColor(UI.Unpack(C.dim))
        row.when:SetText("")
        return
    end
    local d = entry.d
    row.q:SetText(d.q or "")
    if d.out then
        row.status:SetText("отказался (0)")
        row.status:SetTextColor(UI.Unpack(C.red))
    elseif d.open then
        row.status:SetText("ждём ответа")
        row.status:SetTextColor(UI.Unpack(C.gold))
    elseif d.a then
        row.status:SetText("ответил: " .. d.a)
        row.status:SetTextColor(UI.Unpack(C.green))
    else
        row.status:SetText("без ответа")
        row.status:SetTextColor(UI.Unpack(C.dim))
    end
    row.when:SetText(When(d.at) .. (d.by and ("  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t " .. d.by) or ""))
end

function S.Update()
    if not V.panel then return end
    local me = ns.PlayerName()
    local right = W.HasRight(me)
    V.toggle:SetOn(W.IsEnabled(me))
    V.toggle:SetAlpha(right and 1 or 0.4)

    local senders = W.Senders()
    local lines = {}
    if not IsInGuild() then
        lines[1] = "Персонаж не состоит в гильдии."
    else
        if not right then
            lines[#lines + 1] = "|cffff7359Включить может игрок с правом «Объявления и автошёпот» (выдаёт глава гильдии).|r"
        end
        if W.paused then
            lines[#lines + 1] = "|cffff7359Автошёпот остановлен: " .. W.paused .. ".|r"
        end
        if senders[1] then
            lines[#lines + 1] = ("Сейчас отправляет: |cffeee4cc%s|r%s"):format(senders[1],
                #senders > 1 and ("   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   в запасе: " .. table.concat(senders, ", ", 2)) or "")
        else
            lines[#lines + 1] = "Сейчас никто не отправляет: нет в сети игроков, включивших автошёпот."
        end
    end
    V.status:SetText(V.message or table.concat(lines, "\n"))
    V.resume:SetShown(W.paused ~= nil)

    local items = {}
    for _, q in ipairs(W.Queue()) do
        items[#items + 1] = { queued = true, name = q.item.to, item = q.item, why = q.why }
    end
    local journal, totals = W.Journal()
    for _, e in ipairs(journal) do items[#items + 1] = e end
    V.list:SetItems(items)
    V.empty:SetShown(#items == 0)
    V.totals:SetText(("Спрошено %d  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  ответили %d  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  ждём %d  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  отказались %d")
        :format(totals.asked, totals.answered, totals.open, totals.out))
end

function S.Build(frame)
    local w, h = frame:GetWidth(), frame:GetHeight()
    local topH = 168
    local p = UI.Panel(frame, w, topH)
    p:SetPoint("TOPLEFT", 0, -34)
    UI.PanelHeader(p, "megaphone", "Автошёпот")
    V.panel = p

    local about = Text(p, 12, C.dim)
    about:SetPoint("TOPLEFT", 14, -46)
    about:SetPoint("RIGHT", -14, 0)
    about:SetWordWrap(true)
    about:SetJustifyH("LEFT")
    about:SetText("Игрокам без GuildCrown вопросы гильдии (опросы, события, сборы) приходят шёпотом от одного "
        .. "из включивших автошёпот. Отвечают одной цифрой, «0» — больше не писать. Каждому — один вопрос за раз "
        .. "и не повторяясь (кроме «Спросить ещё раз» в опросе); списки общие для всех отправителей.")

    V.toggle = UI.Toggle(p, false, function(on)
        local ok, err = W.SetEnabled(on)
        V.message = not ok and err or nil
        S.Update()
    end)
    V.toggle:SetPoint("TOPLEFT", 14, -96)
    local label = Text(p, 13, C.text)
    label:SetPoint("LEFT", V.toggle, "RIGHT", 10, 0)
    label:SetText("Отправлять автошёпот с этого персонажа")

    V.resume = UI.Button(p, 150, 24, "Возобновить", "gold", "refresh", C.gold)
    V.resume:SetPoint("TOPRIGHT", -12, -94)
    V.resume:SetScript("OnClick", function()
        W.Resume()
        S.Update()
    end)

    V.status = Text(p, 12, C.text)
    V.status:SetPoint("TOPLEFT", 14, -126)
    V.status:SetPoint("RIGHT", -14, 0)
    V.status:SetWordWrap(true)
    V.status:SetJustifyH("LEFT")
    V.status:SetSpacing(4)

    local jh = h - 34 - topH - 8
    local j = UI.Panel(frame, w, jh)
    j:SetPoint("TOPLEFT", 0, -34 - topH - 8)
    UI.PanelHeader(j, "mail", "Журнал")
    V.totals = Text(j, 11, C.dim)
    V.totals:SetPoint("TOPRIGHT", -12, -14)
    V.totals:SetJustifyH("RIGHT")

    local cols = { { "Игрок", 12 }, { "Вопрос", 200 }, { "Статус", 420 }, { "Когда |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t кто спросил", 600 } }
    for _, c in ipairs(cols) do
        local t = Text(j, 11, C.gold)
        t:SetPoint("TOPLEFT", c[2], -44)
        t:SetText(c[1])
    end

    local rows = math.max(3, math.floor((jh - 62 - 10) / ROW_H))
    V.list = UI.ScrollList(j, rows, ROW_H, function(row)
        row.name = Text(row, 13, C.text)
        row.name:SetPoint("LEFT", 4, 0)
        row.name:SetWidth(180)
        row.name:SetWordWrap(false)
        row.q = Text(row, 12, C.text)
        row.q:SetPoint("LEFT", 192, 0)
        row.q:SetWidth(210)
        row.q:SetWordWrap(false)
        row.status = Text(row, 12, C.dim)
        row.status:SetPoint("LEFT", 412, 0)
        row.status:SetWidth(180)
        row.status:SetWordWrap(false)
        row.when = Text(row, 11, C.dim)
        row.when:SetPoint("LEFT", 592, 0)
        row.when:SetPoint("RIGHT", -4, 0)
        row.when:SetWordWrap(false)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" and self.item then OpenMenu(self.item) end
        end)
    end, FillRow)
    V.list:SetPoint("TOPLEFT", 8, -62)
    V.list:SetPoint("RIGHT", -8, 0)
    V.empty = UI.EmptyText(j, "Пока никому ничего не отправляли.", -66)
end

local function Changed()
    if ns.IsPageShown("settings") and V.panel and V.panel:GetParent():IsShown() then S.Update() end
end
ns.Listen("WHISPER", Changed)
ns.Listen("ROSTER", Changed)
ns.Listen("PERMS", Changed)
