-- GuildCrown: "Настройки" > "Автошёпот": switch this character on as a sender,
-- who sends now, and the shared journal of questions and answers.

local _, ns = ...
local Tr = ns.Tr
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
    return UI.MemberColor(m, C.text)
end

local function OpenMenu(entry)
    local name = entry.name
    local m = ns.Roster.Get(name)
    local items = {}
    if m then
        items[#items + 1] = { text = Tr["Написать в ЛС"], func = function() ns.GuildActions.Whisper(m) end }
    end
    if entry.d and entry.d.out then
        items[#items + 1] = {
            text = Tr["Разрешить автошёпот снова"], disabled = not W.HasRight(ns.PlayerName()),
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
        row.status:SetText(entry.why and (Tr["в очереди: "] .. entry.why) or Tr["сейчас отправим"])
        row.status:SetTextColor(UI.Unpack(C.dim))
        row.when:SetText("")
        return
    end
    local d = entry.d
    row.q:SetText(d.q or "")
    if d.out then
        row.status:SetText(Tr["отказался (0)"])
        row.status:SetTextColor(UI.Unpack(C.red))
    elseif entry.gone then
        row.status:SetText(Tr["больше не ждём"])
        row.status:SetTextColor(UI.Unpack(C.dim))
    elseif d.open then
        row.status:SetText(Tr["ждём ответа"])
        row.status:SetTextColor(UI.Unpack(C.gold))
    elseif d.a then
        row.status:SetText(Tr["ответил: "] .. d.a)
        row.status:SetTextColor(UI.Unpack(C.green))
    else
        row.status:SetText(Tr["без ответа"])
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
    V.own:SetOn(W.OwnOn(me))

    local senders = W.Senders()
    local lines = {}
    if not IsInGuild() then
        lines[1] = Tr["Персонаж не состоит в гильдии."]
    else
        if not right then
            lines[#lines + 1] = Tr["|cffff7359Включить может игрок с правом «Объявления и автошёпот» (выдаёт глава гильдии).|r"]
        end
        if W.paused then
            lines[#lines + 1] = Tr["|cffff7359Автошёпот остановлен: "] .. W.paused .. ".|r"
        end
        if senders[1] then
            lines[#lines + 1] = (Tr["За авторов не в сети отправляет: |cffeee4cc%s|r%s"]):format(senders[1],
                #senders > 1 and (Tr["   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   в запасе: "] .. table.concat(senders, ", ", 2)) or "")
        else
            lines[#lines + 1] = Tr["За авторов не в сети сейчас никто не отправляет: нет в сети игроков, включивших это."]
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
    items = V.search:Filter(items)
    V.list:SetItems(items)
    V.empty:SetShown(#items == 0)
    V.empty:SetText(V.search:Active() and Tr["Никого не найдено."] or Tr["Пока никому ничего не отправляли."])
    V.totals:SetText((Tr["Спрошено %d  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  ответили %d  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  ждём %d  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  отказались %d"])
        :format(totals.asked, totals.answered, totals.open, totals.out))
end

-- "Как это работает": who is written to, what exactly they get, what each reply does.
local function HelpText()
    local E, R = ns.Events, W.REPLIES
    local function Head(t) return "|cffffcc44" .. t .. "|r" end
    local function Quote(t) return "|cffeee4cc" .. t .. "|r" end
    local t = date("*t", ns.Now() + 86400)
    local at = time({ year = t.year, month = t.month, day = t.day, hour = 20, min = 0 })
    local event = table.concat(W.Compose({
        text = ("%s «%s»: %s."):format(E.KIND_NAMES.raid, Tr["Вершина Хиджала"], E.WhenText(at)),
        options = { Tr["буду"], Tr["опоздаю"], Tr["не смогу"] },
    }), " ")
    local lines = {
        Head(Tr["Кому приходит"]),
        Tr["Игрокам гильдии без GuildCrown, когда они в сети. У кого аддон есть, видит окно с вопросом, шёпот ему не идёт."],
        Tr["Пишет автор опроса, события или сбора, пока он в сети. Если его нет или он это отключил — старший по рангу из тех, кто в сети и включил отправку за других."],
        "",
        Head(Tr["О чём спрашивает"]),
        Tr["Опросы, события (за 7 дней до начала и ближе) и сборы статиков. Только тех, для кого они созданы: ранг, статик, уровень."],
        Tr["После включения спросит и по уже созданным опросам и событиям, если игрок ещё не ответил."],
        "",
        Head(Tr["Что видит игрок, например"]),
        Quote(event),
        "",
        Head(Tr["Что он может ответить"]),
        Quote("1, 2, 3...") .. Tr[" — номер варианта. Ответ сразу попадает в опрос, событие или сбор. Игроку придёт: "] .. Quote(R.saved:format(Tr["буду"])),
        Tr["Цифра вместе с текстом, например «1, буду вовремя»: засчитается цифра, а само сообщение останется в чате."],
        Tr["Передумал: ещё одна цифра в течение 10 минут меняет ответ. В опросе с несколькими ответами она добавляет вариант, а «1 3» одним сообщением задаёт весь ответ."],
        Quote("0") .. Tr[" — больше не писать, никто из отправителей его не побеспокоит. Придёт: "] .. Quote(R.out),
        Quote("+") .. Tr[" — после «0» снова получать вопросы. Придёт: "] .. Quote(R.back),
        Tr["Цифра, которой нет среди вариантов. Придёт: "] .. Quote(R.range:format(3)),
        Tr["Ответ, когда опрос или событие уже закрыты. Придёт: "] .. Quote(R.closed),
        Tr["Любой другой текст — обычное личное сообщение: вы увидите его в чате, аддон на него не отвечает."],
        "",
        Head(Tr["Как часто"]),
        Tr["Один вопрос за раз, следующий не раньше чем через 10 минут. Пока игрок не ответил, другой вопрос ждёт до 12 часов."],
        Tr["Один и тот же вопрос дважды не приходит, кроме «Спросить ещё раз» в опросе."],
        Tr["Если опрос, событие, сбор или статик удалили или закрыли, вопрос сразу уходит из очереди."],
        "",
        Head(Tr["Что ещё может прийти"]),
        Tr["Объявление, если его отправили в ЛС, и ссылка на аддон новичкам, если это включено в «Статистика» > «Аддон»."],
    }
    return table.concat(lines, "\n")
end

local function BuildHelp(frame, w, h)
    local f = UI.Panel(frame, w, h - 34)
    f:SetPoint("TOPLEFT", 0, -34)
    f:SetFrameLevel(frame:GetFrameLevel() + 40)
    f:EnableMouse(true)
    UI.PanelHeader(f, "megaphone", Tr["Как работает автошёпот"])
    local close = UI.Button(f, 110, 24, Tr["Закрыть"], "dark", "close")
    close:SetPoint("TOPRIGHT", -10, -7)
    close:SetScript("OnClick", function() f:Hide() end)
    f.text = Text(f, 12, C.dim)
    f.text:SetPoint("TOPLEFT", 14, -46)
    f.text:SetPoint("RIGHT", -14, 0)
    f.text:SetWordWrap(true)
    f.text:SetJustifyH("LEFT")
    f.text:SetSpacing(2)
    f:SetScript("OnShow", function() f.text:SetText(HelpText()) end)
    f:Hide()
    V.help = f
end

function S.Build(frame)
    local w, h = frame:GetWidth(), frame:GetHeight()
    local topH = 198
    local p = UI.Panel(frame, w, topH)
    p:SetPoint("TOPLEFT", 0, -34)
    UI.PanelHeader(p, "megaphone", Tr["Автошёпот"])
    V.panel = p

    local about = Text(p, 12, C.dim)
    about:SetPoint("TOPLEFT", 14, -46)
    about:SetPoint("RIGHT", -14, 0)
    about:SetWordWrap(true)
    about:SetJustifyH("LEFT")
    about:SetText(Tr["Игрокам без GuildCrown вопросы гильдии (опросы, события, сборы) приходят шёпотом от их автора, а если его нет в сети — от "]
        .. Tr["одного из включивших отправку за других. Они отвечают номером варианта, и ответ сам попадает в опрос или событие; "]
        .. Tr["«0» — больше не писать, «+» — писать снова. Тексты сообщений и правила: «Подробнее»."])

    V.more = UI.Button(p, 130, 24, Tr["Подробнее"], "gold", "mail", C.gold)
    V.more:SetPoint("TOPRIGHT", -10, -7)
    V.more:SetScript("OnClick", function() V.help:Show() end)

    V.toggle = UI.Toggle(p, false, function(on)
        local ok, err = W.SetEnabled(on)
        V.message = not ok and err or nil
        S.Update()
    end)
    V.toggle:SetPoint("TOPLEFT", 14, -96)
    local label = Text(p, 13, C.text)
    label:SetPoint("LEFT", V.toggle, "RIGHT", 10, 0)
    label:SetText(Tr["Отправлять за других авторов, когда их нет в сети"])

    V.own = UI.Toggle(p, true, function(on)
        local ok, err = W.SetOwn(on)
        V.message = not ok and err or nil
        S.Update()
    end)
    V.own:SetPoint("TOPLEFT", 14, -124)
    local ownLabel = Text(p, 13, C.text)
    ownLabel:SetPoint("LEFT", V.own, "RIGHT", 10, 0)
    ownLabel:SetText(Tr["Отправлять от меня вопросы по моим опросам, событиям и сборам"])

    V.resume = UI.Button(p, 150, 24, Tr["Возобновить"], "gold", "refresh", C.gold)
    V.resume:SetPoint("TOPRIGHT", -12, -94)
    V.resume:SetScript("OnClick", function()
        W.Resume()
        S.Update()
    end)

    V.status = Text(p, 12, C.text)
    V.status:SetPoint("TOPLEFT", 14, -156)
    V.status:SetPoint("RIGHT", -14, 0)
    V.status:SetWordWrap(true)
    V.status:SetJustifyH("LEFT")
    V.status:SetSpacing(4)

    local jh = h - 34 - topH - 8
    local j = UI.Panel(frame, w, jh)
    j:SetPoint("TOPLEFT", 0, -34 - topH - 8)
    UI.PanelHeader(j, "mail", Tr["Журнал"])
    V.totals = Text(j, 11, C.dim)
    V.totals:SetPoint("TOPRIGHT", -12, -14)
    V.totals:SetJustifyH("RIGHT")
    V.search = UI.NameSearch(j, 150, 22, function() V.list.offset = 0 S.Update() end)
    V.search:SetPoint("TOPLEFT", 130, -8)

    local cols = { { Tr["Игрок"], 12 }, { Tr["Вопрос"], 200 }, { Tr["Статус"], 420 }, { Tr["Когда |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t кто спросил"], 600 } }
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
    V.empty = UI.EmptyText(j, Tr["Пока никому ничего не отправляли."], -66)
    BuildHelp(frame, w, h)
    S.view = V -- for debugging
end

local function Changed()
    if ns.IsPageShown("settings") and V.panel and V.panel:GetParent():IsShown() then S.Update() end
end
ns.Listen("WHISPER", Changed)
ns.Listen("ROSTER", Changed)
ns.Listen("PERMS", Changed)

-- A poll, event or static was changed or deleted: its questions leave the queue
-- at once. Records come in bunches, so the page is redrawn once for a bunch.
local redraw = false
ns.Listen("SYNC_CHANGED", function()
    if redraw then return end
    redraw = true
    C_Timer.After(0.3, function()
        redraw = false
        Changed()
    end)
end)
