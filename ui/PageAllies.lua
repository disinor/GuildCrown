-- GuildCrown: "Союзы" page — guilds with the addon, their envoys, our alliances and our own
-- card. For a player without a guild it is the search for one, with applications.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local R, A, P = ns.Realm, ns.Allies, ns.Applications

local LEFT_W, ROW_H = 560, 44
local ALLY = { 0.25, 1, 0.25 }
local DOT = "  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  "
local ROLE_NAMES = { T = Tr["Танк"], H = Tr["Лекарь"], D = Tr["Боец"] }

local view = { filter = "all", mode = "info" }
ns.AlliesView = view

local function Say(ok, err, done)
    view.message, view.good = ok and done or err, ok
    view.Refresh()
end

local function AgoText(at)
    local min = math.floor((ns.Now() - at) / 60)
    if min < 1 then return Tr["только что"] end
    if min < 60 then return (Tr["%d мин. назад"]):format(min) end
    if min < 1440 then return (Tr["%d ч. назад"]):format(math.floor(min / 60)) end
    return (Tr["%d д. назад"]):format(math.floor(min / 1440))
end

local function Tell(name)
    if ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(name)
    elseif ChatFrame_SendTell then ChatFrame_SendTell(name) end
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local function StateText(g)
    if g.own then return A.IsShown() and Tr["ваша гильдия"] or "|cfff24030" .. Tr["не видна другим"] .. "|r" end
    if not IsInGuild() then
        local app = P.Mine(g.key)
        if not app then return "" end
        if app.st == "wait" then return "|cffffcc2e" .. Tr["заявка ещё не доставлена"] .. "|r" end
        if app.st == "sent" then return "|cffffcc2e" .. Tr["заявка подана"] .. "|r" end
        if app.st == "inv" then return "|cff59eb4d" .. Tr["вас приняли"] .. "|r" end
        return "|cfff24030" .. Tr["отказ"] .. "|r"
    end
    local st = g.d and g.d.st
    if st == "in" then return "|cffffcc2e" .. Tr["предлагает союз"] .. "|r" end
    if st == "out" then return "|cffffcc2e" .. (g.d.q and Tr["ещё не доставлено"] or Tr["получено, ждём ответа"]) .. "|r" end
    if st == "ally" then return "|cff40ff40" .. Tr["союз"] .. "|r" end
    if g.ally then return "|cff40ff40" .. Tr["союз (отмечен вами)"] .. "|r" end
    return ""
end

local function InfoText(g)
    local c = g.card
    if not c then return g.d and g.d.note ~= "" and g.d.note or Tr["аддон не замечен"] end
    local parts = { (Tr["Игроков: %d, онлайн: %d"]):format(c.c, c.o) }
    if c.r then parts[#parts + 1] = c.l > 0 and (Tr["набор с %d ур."]):format(c.l) or Tr["идёт набор"] end
    if not g.own then parts[#parts + 1] = AgoText(c.at) end
    return table.concat(parts, DOT)
end

local function MakeRow(row)
    row.name = Text(row, 14, C.text)
    row.name:SetPoint("TOPLEFT", 8, -6)
    row.name:SetPoint("RIGHT", -170, 0)
    row.name:SetWordWrap(false)
    row.state = Text(row, 12, C.dim)
    row.state:SetPoint("TOPRIGHT", -8, -7)
    row.info = Text(row, 11, C.dim)
    row.info:SetPoint("TOPLEFT", 8, -26)
    row.info:SetPoint("RIGHT", -8, 0)
    row.info:SetWordWrap(false)
    row.mark = UI.Solid(row, "BACKGROUND", C.gold[1], C.gold[2], C.gold[3], 0.16, 1)
    row.mark:SetAllPoints()
    row:SetScript("OnClick", function(self)
        if not self.item then return end
        if view.selected ~= self.item.key then view.words:SetText("") end -- they were for the other guild
        view.selected, view.mode, view.message = self.item.key, "info", nil
        view.Refresh()
    end)
end

local function FillRow(row, g)
    row.name:SetText(g.name)
    row.name:SetTextColor(UI.Unpack(g.ally and ALLY or g.own and C.gold or C.text))
    row.state:SetText(StateText(g))
    row.info:SetText(InfoText(g))
    row.mark:SetShown(view.mode == "info" and g.key == view.selected)
end

local function Fits(g)
    if view.filter == "ally" then return g.ally end
    if view.filter == "ask" then return g.d ~= nil and (g.d.st == "in" or g.d.st == "out") end
    if view.filter == "rec" then return g.card ~= nil and g.card.r end
    if view.filter == "mine" then return P.Mine(g.key) ~= nil end
    return true
end

local function BuildList(page, h)
    local p = UI.Panel(page, LEFT_W, h)
    p:SetPoint("TOPLEFT", 0, -38)
    view.search = UI.NameSearch(p, 210, 24, function() view.Refresh() end, Tr["Поиск гильдии"])
    view.search:SetPoint("TOPLEFT", 10, -10)
    view.pick = UI.Dropdown(p, 150, 24, function(v) view.filter = v view.Refresh() end)
    view.pick:SetPoint("LEFT", view.search, "RIGHT", 6, 0)
    view.add = UI.Button(p, 170, 24, Tr["Добавить вручную"], "dark", "plus", C.gold)
    view.add:SetPoint("TOPRIGHT", -10, -10)
    view.add:SetScript("OnClick", function()
        view.mode, view.message = "add", nil
        -- Whoever is the target now, if they are in a guild.
        local guild = UnitIsPlayer("target") and GetGuildInfo("target")
        if issecretvalue and issecretvalue(guild) then guild = nil end
        view.addName:SetText(type(guild) == "string" and guild or "")
        view.addNote:SetText("")
        view.Refresh()
    end)
    UI.Tooltip(view.add, Tr["Добавить вручную"], Tr["Для союзников без GuildCrown: название их гильдии станет зелёным в подсказке при наведении на игрока. Если союзник у вас в цели, название подставится само."])
    view.list = UI.ScrollList(p, math.floor((h - 80) / ROW_H), ROW_H, MakeRow, FillRow)
    view.list:SetPoint("TOPLEFT", 6, -44)
    view.list:SetPoint("RIGHT", -6, 0)
    view.empty = UI.EmptyText(p, "", -56)
    view.net = Text(p, 11, C.dim)
    view.net:SetPoint("BOTTOMLEFT", 10, 10)
    view.net:SetPoint("RIGHT", -10, 0)
    view.net:SetJustifyH("LEFT")
end

local NET = {
    ["in"] = Tr["Связь с другими гильдиями есть. Данные гильдий — с их слов."],
    joining = Tr["Подключаемся к другим гильдиям..."],
    rest = Tr["Канал аддона сейчас недоступен, попробуем ещё раз через несколько минут."],
    full = Tr["Слишком много каналов чата: выйдите из одного, чтобы увидеть другие гильдии."],
    out = "",
}

---------------------------------------------------------------------------
-- One guild
---------------------------------------------------------------------------

local function Selected()
    for _, g in ipairs(view.all or {}) do if g.key == view.selected then return g end end
end

-- Asks the game whether their envoy is in that guild, then goes on. `who`: a name.
local function Verified(g, who, go)
    local asks = (Tr["Проверяем, состоит ли %s в этой гильдии..."]):format(who)
    view.message, view.good = asks, true
    local started = R.Verify(who, g.name, function(result)
        if result then return go() end
        view.message = nil
        UI.Confirm(result == false and (Tr["%s не состоит в гильдии «%s»! Кто-то может выдавать себя за неё. Всё равно продолжить?"]):format(who, g.name)
            or (Tr["Не удалось проверить, что %s состоит в гильдии «%s»: игрока нет в сети или игра не ответила. Продолжить без проверки?"]):format(who, g.name), Tr["Продолжить"], go)
        view.Refresh()
    end)
    if not started then view.message, view.good = Tr["Ещё идёт проверка другой гильдии, повторите через несколько секунд."], false end
    view.Refresh()
end

local function MainAction()
    local g = Selected()
    if not g then return end
    if not IsInGuild() then
        view.appTime:ClearFocus()
        view.appWords:ClearFocus()
        local ok, err = P.Apply(g.key, { r = view.role, h = view.appTime:GetText(), x = view.appWords:GetText() })
        return Say(ok, err, Tr["Заявка сохранена. Она уйдёт, как только в сети будет кто-то из гильдии с аддоном."])
    end
    if g.d and g.d.st == "in" then
        local who = A.Bringer(g.key) or "?"
        return Verified(g, who, function()
            local ok, err = A.Accept(g.key, who)
            Say(ok, err, Tr["Союз заключён."])
        end)
    end
    if g.card then
        local words = view.words:GetText()
        Verified(g, ns.ShortName(g.card.by), function()
            local ok, err = A.Offer(g.key, words)
            Say(ok, err, Tr["Предложение уйдёт, как только в сети будет кто-то из той гильдии с аддоном."])
        end)
    end
end

local function SecondAction()
    local g = Selected()
    if not g then return end
    if not IsInGuild() then
        P.Withdraw(g.key)
        return Say(true, nil, Tr["Заявка отозвана."])
    end
    if not g.d then return end
    local st = g.d.st
    if st == "in" then
        local ok, err = A.Break(g.key)
        return Say(ok, err, Tr["Предложение отклонено."])
    end
    UI.Confirm(st == "ally" and (Tr["Разорвать союз с гильдией «%s»?"]):format(g.name)
        or st == "out" and (Tr["Отозвать предложение союза гильдии «%s»?"]):format(g.name)
        or (Tr["Убрать гильдию «%s» из союзников?"]):format(g.name), Tr["Да"], function()
            local ok, err = A.Break(g.key)
            Say(ok, err, Tr["Готово."])
        end)
end

local function BuildInfo(p, w)
    local f = CreateFrame("Frame", nil, p)
    f:SetAllPoints()
    view.info = f
    f.title = Text(f, 18, C.gold, UI.TITLE_FONT)
    f.title:SetPoint("TOPLEFT", 14, -12)
    f.title:SetPoint("RIGHT", -14, 0)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)
    f.facts = Text(f, 13, C.text)
    f.facts:SetPoint("TOPLEFT", 14, -42)
    f.facts:SetPoint("RIGHT", -14, 0)
    f.facts:SetJustifyH("LEFT")
    f.facts:SetWordWrap(true)
    UI.Separator(f, -220, 8, 8)
    local head = Text(f, 14, C.gold, UI.TITLE_FONT)
    head:SetPoint("TOPLEFT", 14, -228)
    head:SetText(Tr["Послы"])
    f.noEnvoys = Text(f, 12, C.dim)
    f.noEnvoys:SetPoint("TOPLEFT", 14, -252)
    f.rows = {}
    for i = 1, R.ENVOYS_MAX do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(w - 28, 26)
        row:SetPoint("TOPLEFT", 14, -248 - (i - 1) * 28)
        row.name = Text(row, 13, C.text)
        row.name:SetPoint("LEFT", 0, 0)
        row.tell = UI.Button(row, 130, 24, Tr["Написать в ЛС"], "dark", "mail", C.gold)
        row.tell:SetPoint("RIGHT", 0, 0)
        row.tell:SetScript("OnClick", function() Tell(row.who) end)
        f.rows[i] = row
    end
    UI.Separator(f, -394, 8, 8)

    -- In a guild: the words of an offer, or a note about an ally.
    view.words = UI.EditBox(f, w - 28, 26, Tr["пара слов к предложению (не обязательно)"])
    view.words:SetPoint("TOPLEFT", 14, -406)
    view.words:SetMaxLetters(A.OFFER_MAX)
    view.note = UI.EditBox(f, w - 28 - 118, 26, Tr["заметка для своих"])
    view.note:SetPoint("TOPLEFT", 14, -406)
    view.note:SetMaxLetters(A.NOTE_MAX)
    view.saveNote = UI.Button(f, 110, 26, Tr["Сохранить"], "dark", "check", C.gold)
    view.saveNote:SetPoint("LEFT", view.note, "RIGHT", 8, 0)
    view.saveNote:SetScript("OnClick", function()
        view.note:ClearFocus()
        local ok, err = A.SetNote(view.selected, view.note:GetText())
        Say(ok, err, Tr["Заметка сохранена."])
    end)

    -- Without a guild: the application.
    view.roleIn = UI.Dropdown(f, 120, 26, function(v) view.role = v end)
    view.roleIn:SetPoint("TOPLEFT", 14, -406)
    view.roleIn:SetItems({ { value = "T", text = ROLE_NAMES.T }, { value = "H", text = ROLE_NAMES.H }, { value = "D", text = ROLE_NAMES.D } })
    view.role = "D"
    view.roleIn:SetValue("D")
    view.appTime = UI.EditBox(f, w - 28 - 128, 26, Tr["когда играете: будни 20-23"])
    view.appTime:SetPoint("LEFT", view.roleIn, "RIGHT", 8, 0)
    view.appTime:SetMaxLetters(P.TIME_MAX)
    view.appWords = UI.EditBox(f, w - 28, 26, Tr["пара слов о себе"])
    view.appWords:SetPoint("TOPLEFT", 14, -438)
    view.appWords:SetMaxLetters(P.WORDS_MAX)

    local bw = math.floor((w - 36) / 2)
    f.main = UI.Button(f, bw, 30, "?", "gold", "check", C.gold)
    f.main:SetPoint("BOTTOMLEFT", 14, 52)
    f.main:SetScript("OnClick", MainAction)
    f.second = UI.Button(f, bw, 30, "?", "danger", "close")
    f.second:SetPoint("BOTTOMRIGHT", -14, 52)
    f.second:SetScript("OnClick", SecondAction)
end

local function FactsText(g)
    local c, lines = g.card, {}
    if c then
        if c.m ~= "" then lines[#lines + 1] = Tr["Глава: "] .. c.m end
        lines[#lines + 1] = (Tr["Игроков: %d, онлайн: %d"]):format(c.c, c.o)
        local need = {}
        if c.l > 0 then need[#need + 1] = (Tr["от %d ур."]):format(c.l) end
        if c.s > 0 then need[#need + 1] = (Tr["ГС от %d"]):format(c.s) end
        lines[#lines + 1] = c.r and Tr["Набор: идёт"] .. (#need > 0 and " (" .. table.concat(need, ", ") .. ")" or "") or Tr["Набор: закрыт"]
        lines[#lines + 1] = not g.own and Tr["Обновлено: "] .. AgoText(c.at)
            or A.IsShown() and Tr["Такой вашу гильдию видят другие."]
            or "|cfff24030" .. Tr["Другие вашу гильдию не видят: показ включает её глава."] .. "|r"
        if c.x ~= "" then lines[#lines + 1] = "\n|cffe8dcc4" .. c.x .. "|r" end
    else
        lines[1] = Tr["Аддона у этой гильдии пока не видно, поэтому данных о ней нет."]
    end
    if g.d and g.d.st == "in" then
        lines[#lines + 1] = "\n|cffffcc2e" .. Tr["Предлагают союз."] .. (g.d.x and g.d.x ~= "" and " «" .. g.d.x .. "»" or "") .. "|r"
    end
    return table.concat(lines, "\n")
end

local function UpdateInfo()
    local f, g = view.info, Selected()
    local home = IsInGuild()
    f.title:SetText(g and g.name or Tr["Выберите гильдию"])
    f.title:SetTextColor(UI.Unpack(g and g.ally and ALLY or C.gold))
    f.facts:SetText(g and FactsText(g) or (home and Tr["Слева гильдии, у которых стоит GuildCrown, и ваши союзники."]
        or Tr["Слева гильдии, у которых стоит GuildCrown. Выберите подходящую и подайте заявку."]))
    local envoys = g and g.card and g.card.e or {}
    for i, row in ipairs(f.rows) do
        local e = envoys[i]
        row:SetShown(e ~= nil)
        if e then
            row.who = e.n
            local on = e.on and (g.own or R.IsNear(g.key))
            row.tell:SetShown(not g.own)
            row.name:SetText(e.n .. (on and "  |cff59eb4d" .. Tr["в сети"] or "  |cffa39780" .. Tr["не в сети"]) .. "|r")
        end
    end
    f.noEnvoys:SetText(g and #envoys == 0 and Tr["Послы неизвестны."] or "")
    local d, st = g and g.d, g and g.d and g.d.st
    local can = home and A.ICan() and not (g and g.own)
    local app = g and not home and P.Mine(g.key)
    local active = app and (app.st == "wait" or app.st == "sent")
    view.words:SetShown(can and g ~= nil and g.card ~= nil and (st == nil or st == "man"))
    local noted = home and d ~= nil and (st == "ally" or st == "out" or (st == "man" and not g.card))
    view.note:SetShown(noted)
    view.saveNote:SetShown(noted and can)
    if noted and view.notedKey ~= g.key then view.note:SetText(d.note or "") end
    view.notedKey = noted and g.key or nil
    for _, w in ipairs({ view.roleIn, view.appTime, view.appWords }) do w:SetShown(not home and not active) end

    local main, second
    if not home then
        -- Always in sight, also before a guild is chosen.
        main = not active and Tr["Подать заявку в гильдию"]
        second = active and Tr["Отозвать заявку"]
        f.main:SetActive(g ~= nil and P.WhyNot(g.key) == nil)
    elseif g and can then
        main = st == "in" and Tr["Принять союз"] or g.card and (st == nil or st == "man" or st == "end") and Tr["Заключить союз"]
        second = st == "in" and Tr["Отклонить"] or st == "ally" and Tr["Разорвать союз"] or st == "out" and Tr["Отозвать"]
            or (st == "man" or st == "end" and d.m) and Tr["Убрать из союзников"]
        f.main:SetActive(true)
    end
    f.main:SetShown(main and true or false)
    f.second:SetShown(second and true or false)
    if main then f.main:SetLabel(main) end
    if second then f.second:SetLabel(second) end
    view.hint = nil
    if not view.message and not home and not active then
        view.hint = not g and Tr["Чтобы подать заявку, выберите гильдию в списке слева."] or g and P.WhyNot(g.key) or nil
    end
end

---------------------------------------------------------------------------
-- A guild written down by hand
---------------------------------------------------------------------------

local function BuildAdd(p, w)
    local f = CreateFrame("Frame", nil, p)
    f:SetAllPoints()
    view.addForm = f
    UI.PanelHeader(f, "plus", Tr["Добавить союзника"])
    view.addName = UI.EditBox(f, w - 28, 26, Tr["название гильдии, точно как в игре"])
    view.addName:SetPoint("TOPLEFT", 14, -50)
    view.addName:SetMaxLetters(40)
    view.addNote = UI.EditBox(f, w - 28, 26, Tr["заметка для своих"])
    view.addNote:SetPoint("TOPLEFT", 14, -84)
    view.addNote:SetMaxLetters(A.NOTE_MAX)
    local save = UI.Button(f, 180, 28, Tr["Добавить"], "gold", "check", C.gold)
    save:SetPoint("TOPLEFT", 14, -120)
    save:SetScript("OnClick", function()
        view.addName:ClearFocus()
        view.addNote:ClearFocus()
        local name = view.addName:GetText()
        local ok, err = A.AddManual(name, view.addNote:GetText())
        if ok then view.mode, view.selected = "info", R.Key(R.Clean(name, 40)) end
        Say(ok, err, Tr["Гильдия добавлена в союзники."])
    end)
    f.save = save
    local cancel = UI.Button(f, 130, 28, Tr["Отмена"], "dark", "close")
    cancel:SetPoint("LEFT", save, "RIGHT", 8, 0)
    cancel:SetScript("OnClick", function() view.mode, view.message = "info", nil view.Refresh() end)
end

---------------------------------------------------------------------------
-- Our own card
---------------------------------------------------------------------------

local function LoadCard()
    local d = A.Card()
    view.cardText:SetText(d.x or "")
    view.cardRec:SetChecked(d.r)
    view.cardLevel:SetText(d.l > 0 and tostring(d.l) or "")
    view.cardScore:SetText(d.s > 0 and tostring(d.s) or "")
end

local function BuildCard(p, w)
    local f = CreateFrame("Frame", nil, p)
    f:SetAllPoints()
    view.card = f
    UI.PanelHeader(f, "crown", Tr["Наша гильдия в каталоге"])
    view.show = UI.Toggle(f, false, function(on)
        local ok, err = A.SetShown(on)
        Say(ok, err, on and Tr["Гильдия видна другим."] or Tr["Гильдия больше не видна другим."])
    end)
    view.show:SetPoint("TOPLEFT", 14, -50)
    local label = Text(f, 13, C.text)
    label:SetPoint("LEFT", view.show, "RIGHT", 10, 0)
    label:SetText(Tr["Показывать гильдию в каталоге"])
    UI.Tooltip(view.show, Tr["Показывать гильдию в каталоге"], Tr["Другие гильдии и игроки без гильдии увидят название, число игроков, главу, описание и послов. Без этого нельзя заключить союз и получать заявки. Включает и выключает глава гильдии, в любой момент."])

    local about = Text(f, 12, C.dim)
    about:SetPoint("TOPLEFT", 14, -84)
    about:SetText((Tr["О гильдии: чем занимаетесь, время рейдов, кого ищете (до %d букв)"]):format(R.TEXT_MAX))
    view.cardText = UI.EditBox(f, w - 28, 26, Tr["рейды Ср и Вс в 20:00, нужны лекари"])
    view.cardText:SetPoint("TOPLEFT", 14, -102)
    view.cardText:SetMaxLetters(R.TEXT_MAX)
    view.cardRec = UI.Check(f, 18)
    view.cardRec:SetPoint("TOPLEFT", 14, -142)
    local rec = Text(f, 13, C.text)
    rec:SetPoint("LEFT", view.cardRec, "RIGHT", 6, 0)
    rec:SetText(Tr["Идёт набор"])
    local lv = Text(f, 12, C.dim)
    lv:SetPoint("TOPLEFT", 140, -144)
    lv:SetText(Tr["с уровня"])
    view.cardLevel = UI.EditBox(f, 44, 24)
    view.cardLevel:SetPoint("LEFT", lv, "RIGHT", 6, 0)
    view.cardLevel:SetNumeric(true)
    view.cardLevel:SetMaxLetters(2)
    local gs = Text(f, 12, C.dim)
    gs:SetPoint("LEFT", view.cardLevel, "RIGHT", 12, 0)
    gs:SetText(Tr["ГС от"])
    view.cardScore = UI.EditBox(f, 60, 24)
    view.cardScore:SetPoint("LEFT", gs, "RIGHT", 6, 0)
    view.cardScore:SetNumeric(true)
    view.cardScore:SetMaxLetters(5)
    f.save = UI.Button(f, 150, 28, Tr["Сохранить"], "gold", "check", C.gold)
    f.save:SetPoint("TOPLEFT", 14, -178)
    f.save:SetScript("OnClick", function()
        for _, b in ipairs({ view.cardText, view.cardLevel, view.cardScore }) do b:ClearFocus() end
        local ok, err = A.SaveCard({ x = view.cardText:GetText(), r = view.cardRec.checked, l = view.cardLevel:GetText(), s = view.cardScore:GetText() })
        Say(ok, err, Tr["Сохранено."])
    end)

    UI.Separator(f, -218, 8, 8)
    local head = Text(f, 14, C.gold, UI.TITLE_FONT)
    head:SetPoint("TOPLEFT", 14, -228)
    head:SetText(Tr["Наши послы"])
    f.add = UI.Button(f, 160, 24, Tr["Назначить посла"], "dark", "person_add", C.gold)
    f.add:SetPoint("TOPRIGHT", -14, -224)
    f.add:SetScript("OnClick", function()
        UI.PickPlayer(Tr["Кого назначить послом?"], UI.PlayerItems(function(name)
            local d = ns.Sync.Get(A.ENVOY, name)
            return (d == nil or d.ok == false) and ns.AddonUsers.State(name) ~= nil
        end), function(name)
            local ok, err = A.AddEnvoy(name)
            Say(ok, err, ns.IsMe(name) and Tr["Вы теперь посол."] or (Tr["%s получит вопрос, согласен ли быть послом."]):format(name))
        end)
    end)
    local hint = Text(f, 12, C.dim)
    hint:SetPoint("TOPLEFT", 14, -254)
    hint:SetPoint("RIGHT", -14, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    hint:SetText(Tr["Послам пишут из других гильдий и те, кто хочет вступить. Карточку, заявки и предложения союза передаёт аддон посла, а когда послов нет в сети, аддон другого игрока гильдии."])
    f.now = Text(f, 12, C.dim)
    f.now:SetPoint("TOPLEFT", 14, -452)
    f.rows = {}
    for i = 1, R.ENVOYS_MAX do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(w - 28, 26)
        row:SetPoint("TOPLEFT", 14, -306 - (i - 1) * 28)
        row.name = Text(row, 13, C.text)
        row.name:SetPoint("LEFT", 0, 0)
        row.drop = UI.Button(row, 26, 22, nil, "dark", "close")
        row.drop:SetPoint("RIGHT", 0, 0)
        row.drop:SetScript("OnClick", function()
            local ok, err = A.RemoveEnvoy(row.who)
            Say(ok, err, Tr["Готово."])
        end)
        UI.Tooltip(row.drop, Tr["Больше не посол"])
        f.rows[i] = row
    end
end

local function UpdateCard()
    local f, can = view.card, A.ICan()
    view.show:SetOn(A.IsShown())
    view.show:SetEnabled(ns.Roster.RankIndex(ns.PlayerName()) == 0)
    view.show:SetAlpha(ns.Roster.RankIndex(ns.PlayerName()) == 0 and 1 or 0.5)
    f.save:SetActive(can)
    f.add:SetActive(can)
    local envoys, speaker = A.Envoys(), A.Speaker()
    f.now:SetText(not A.IsShown() and "" or speaker and Tr["На связи: "] .. speaker or Tr["На связи никого"])
    for i, row in ipairs(f.rows) do
        local e = envoys[i]
        row:SetShown(e ~= nil)
        if e then
            row.who = e.name
            row.name:SetText(UI.ColorName(e.name) .. "  |cffa39780" .. (e.ok == nil and Tr["ещё не согласился"]
                or e.name == speaker and Tr["сейчас говорит за гильдию"] or e.m.online and Tr["в сети"] or Tr["не в сети"]) .. "|r")
            row.drop:SetShown(can or ns.IsMe(e.name))
        end
    end
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

function view.Refresh()
    if not view.list then return end
    local home = IsInGuild()
    if view.home ~= home then
        view.home, view.filter = home, "all"
        view.title:SetText(home and Tr["Союзы"] or Tr["Поиск гильдии"])
        view.pick:SetItems(home and { { value = "all", text = Tr["Все гильдии"] }, { value = "ally", text = Tr["Союзники"] },
            { value = "ask", text = Tr["Предложения"] }, { value = "rec", text = Tr["Идёт набор"] } }
            or { { value = "all", text = Tr["Все гильдии"] }, { value = "rec", text = Tr["Идёт набор"] }, { value = "mine", text = Tr["Мои заявки"] } })
        view.pick:SetValue("all")
        if not home then view.mode = "info" end
    end
    view.all, view.hint = A.List(), nil
    -- A player looking for a guild sees the first one at once.
    if not home and not Selected() and view.all[1] then view.selected = view.all[1].key end
    local items = {}
    for _, g in ipairs(view.all) do if Fits(g) then items[#items + 1] = g end end
    items = view.search:Filter(items)
    view.list:SetItems(items)
    -- Our own guild alone: the reason why there are no others stands below it.
    local alone = #view.all == 1 and view.all[1].own and #items == 1
    view.empty:SetShown(#items == 0 or alone)
    view.empty:ClearAllPoints()
    view.empty:SetPoint("TOPLEFT", 14, alone and -104 or -56)
    view.empty:SetPoint("RIGHT", -14, 0)
    view.empty:SetText(#view.all > 0 and not alone and Tr["Ничего не найдено."]
        or Tr["Пока никого. Здесь появятся гильдии с GuildCrown, у которых кто-то в сети и чей глава разрешил показ в каталоге."])
    view.net:SetText(NET[R.State()])
    local can = home and A.ICan()
    view.add:SetShown(can)
    view.ours:SetShown(can)
    view.leave:SetShown(home and not can and A.IsEnvoy(ns.PlayerName() or ""))
    if not can and view.mode ~= "info" then view.mode = "info" end
    view.info:SetShown(view.mode == "info")
    view.card:SetShown(view.mode == "card")
    view.addForm:SetShown(view.mode == "add")
    view.ours:SetLabel(view.mode == "card" and Tr["Назад к гильдиям"] or Tr["Наша гильдия"])
    if view.mode == "info" then UpdateInfo() elseif view.mode == "card" then UpdateCard() end
    local by = home and A.EnvoyQuestion()
    view.ask:SetShown(by ~= nil and by ~= false)
    if by then view.ask.text:SetText((Tr["%s просит вас быть послом: вам смогут писать из других гильдий."]):format(by)) end
    view.status:SetText(view.message or view.hint or "")
    view.status:SetTextColor(UI.Unpack(view.message and (view.good and C.green or C.red) or C.dim))
end

-- The guild master decides once whether others may see the guild; later on the page.
function A.AskConsent()
    if not A.ShouldAsk() or ns.Schedule.ShouldAsk() or (UI.ConfirmFrame() and UI.ConfirmFrame():IsShown()) then return end
    GuildCrownDB.cardAsked = true
    UI.Confirm(Tr["Показывать вашу гильдию в каталоге GuildCrown? Другие гильдии и игроки без гильдии увидят название, число игроков, главу, описание и послов. Решение можно изменить во вкладке «Союзы»."],
        Tr["Показывать"], function()
            A.SetShown(true)
            view.mode = "card"
            ns.OpenMain("allies")
        end)
end

ns.Pages.allies = {
    Build = function(page)
        view.title = UI.PageTitle(page, "")
        local w, h = page:GetWidth(), page:GetHeight() - 38
        BuildList(page, h)
        local rw = w - LEFT_W - 8
        local p = UI.Panel(page, rw, h)
        p:SetPoint("TOPLEFT", LEFT_W + 8, -38)
        BuildInfo(p, rw)
        BuildAdd(p, rw)
        BuildCard(p, rw)
        view.status = Text(p, 12, C.dim)
        view.status:SetPoint("BOTTOMLEFT", 14, 12)
        view.status:SetPoint("RIGHT", -14, 0)
        view.status:SetJustifyH("LEFT")
        view.status:SetWordWrap(true)
        view.ours = UI.Button(page, 170, 26, Tr["Наша гильдия"], "dark", "crown", C.gold)
        view.ours:SetPoint("TOPRIGHT", 0, -4)
        view.ours:SetScript("OnClick", function()
            view.mode, view.message = view.mode == "card" and "info" or "card", nil
            LoadCard()
            view.Refresh()
        end)
        -- An envoy without the right does not see our card, so the way out is here.
        view.leave = UI.Button(page, 170, 26, Tr["Больше не посол"], "dark", "close")
        view.leave:SetPoint("TOPRIGHT", 0, -4)
        view.leave:SetScript("OnClick", function()
            UI.Confirm(Tr["Перестать быть послом гильдии?"], Tr["Да"], function()
                local ok, err = A.RemoveEnvoy(ns.PlayerName())
                Say(ok, err, Tr["Вы больше не посол."])
            end)
        end)
        local ask = CreateFrame("Frame", nil, page)
        ask:SetSize(620, 28)
        ask:SetPoint("TOPRIGHT", -178, -3)
        ask.no = UI.Button(ask, 80, 24, Tr["Нет"], "dark")
        ask.no:SetPoint("RIGHT", 0, 0)
        ask.no:SetScript("OnClick", function() A.AnswerEnvoy(false) end)
        ask.yes = UI.Button(ask, 100, 24, Tr["Согласен"], "green")
        ask.yes:SetPoint("RIGHT", ask.no, "LEFT", -6, 0)
        ask.yes:SetScript("OnClick", function() A.AnswerEnvoy(true) end)
        ask.text = Text(ask, 12, C.yellow)
        ask.text:SetPoint("RIGHT", ask.yes, "LEFT", -10, 0)
        ask.text:SetWidth(420)
        ask.text:SetJustifyH("RIGHT")
        ask.text:SetWordWrap(true)
        view.ask = ask
        LoadCard()
    end,
    OnShow = function()
        view.message = nil
        if view.mode == "card" then LoadCard() end
        R.Ask()
        view.Refresh()
    end,
}

R.Want(function() return ns.IsPageShown("allies") and true or false end)

local function Changed()
    if ns.IsPageShown("allies") then view.Refresh() end
end
for _, message in ipairs({ "CATALOG", "ALLIES", "APPLICATIONS", "REALM", "PERMS", "ROSTER" }) do ns.Listen(message, Changed) end
C_Timer.NewTicker(10, Changed)
