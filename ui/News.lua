-- GuildCrown: "Что нового" — a window at the first login after an update: what was added and
-- what was fixed since the version seen before. Once per version, never in combat. "Больше не
-- показывать" turns it off; the switch and the list are in "Настройки" > "Об аддоне".
--
-- A new release needs an entry at the top of N.list (dev/harness/news.lua checks it).

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local N = { MOST = 3 } -- versions at once
ns.News = N

N.list = {
    { ver = "1.53.0",
        new = {
            Tr["Танкам: голос говорит, когда забирать босса у другого танка. В бою видно окно с эффектами на танках и числом стаков."],
            Tr["«Окно мобов рядом» на вкладке «Тактики»: здоровье и ресурс мобов, ваши дебаффы и их баффы. Включается там же или командой /gcrown mobs."],
            Tr["Метки на полу: рейд-лидер может переставить метку щелчком по её значку в легенде."],
            Tr["Статики: кнопка «Из текущего рейда» собирает статик из тех, кто сейчас в рейде."],
            Tr["Чат гильдии и чат союзов: поиск по нику и по словам."],
            Tr["Кнопка голосового чата теперь в шапке окна и видна на всех вкладках."],
            Tr["Совет Терний: пока друид колдует ураган, на экране появляется предупреждение."],
        },
        fixed = {
            Tr["Вопрос «Посмотреть тактику?» рядом с боссом убран: в рейде он открывал не того босса. Тактики на месте: «Рейды», «Тактики»."],
            Tr["Легенда меток появляется с началом боя, а не при виде босса."],
        },
    },
    { ver = "1.52.0",
        new = {
            Tr["Тактики: метки на полу для всех 23 боссов. Рейд-лидер ставит их с панели «Метки» до боя, и рейд видит легенду: какой цвет что значит."],
            Tr["Подписи к меткам можно изменить. Места меток видны на арене в симуляции боя."],
            Tr["Лужа или метка босса на вас: кроме голоса появляется красный текст с названием. Если стоит DBM, текста нет."],
            Tr["«Писать в чат рейда»: важные подсказки уходят и в чат рейда. Пишет один, лидер или помощник. Включается на вкладке «Тактики»."],
            Tr["Новые подсказки в бою: Бандалар, помеченные к краю; Миндерел, вороны на льдинах и медведь."],
        },
        fixed = {
            Tr["Боссы названы своими именами: Анара Холодный Ветер, Старейшина Миндерел, Равус и Дарлисса."],
        },
    },
    { ver = "1.51.0",
        new = {
            Tr["«Главная»: ссылки гильдии, Discord первым. Клик по ссылке, затем Ctrl+C. Добавляют их в «Гильдия», «О гильдии»."],
            Tr["«Сообщения»: кнопка голосового чата в чате гильдии."],
            Tr["«Рейды»: вкладка «Закупка». Что купить перед рейдом для каждого класса и специализации, сколько нужно и сколько уже в сумках."],
            Tr["Там же «Чары»: что зачаровать в каждом слоте и что на вас уже есть. Где гайды расходятся, показаны все варианты."],
            Tr["Обе подсказки есть и для уровней с 20-го по 59-й: что взять в подземелье и какие недорогие чары поставить."],
            Tr["В «Закупке» есть цены с аукциона и кнопка поиска у каждой строки, а «Найти всё» ищет сразу всё, чего не хватает. Нужен Auctionator."],
            Tr["В «Закупке» видно, кто из гильдии может сделать зелье, еду или чары. Клик — написать игроку."],
            Tr["Без гильдии теперь тоже открываются «Рейды»: закупка и чары, тактики с симуляцией боя, подготовка и состав вашей группы."],
        },
    },
    { ver = "1.50.0",
        new = {
            Tr["Вкладка «Союзы»: гильдии с GuildCrown, их послы, заключение союза. Название союзной гильдии зелёное в подсказке при наведении на игрока."],
            Tr["События, рейды и объявления в «Группах» можно показать союзникам: всем или выбранным гильдиям. Союзники записываются и просятся в группу сами. В форме рейда появился выбор, кому адресована запись."],
            Tr["Глава гильдии решает, показывать ли гильдию в каталоге, и может изменить решение."],
            Tr["Игроки без гильдии видят каталог гильдий и подают заявки. Заявки приходят во вкладку «Набор»."],
            Tr["Когда послов нет в сети, связь с другими гильдиями держит аддон другого игрока. Отключить у себя: «Настройки», «Помогать гильдии со связью»."],
            Tr["Чат гильдии во вкладке «Сообщения»: последние 300 сообщений и то, что написали без вас, ссылки, ответ прямо из окна."],
            Tr["Чат союзов там же: переписка своей и союзных гильдий для тех, у кого есть GuildCrown."],
            Tr["Новое право «Союзы с гильдиями»: глава гильдии выдаёт его в «Правах GuildCrown»."],
            Tr["После входа в верхней полосе окна видно, какие данные гильдии ещё загружаются."],
        },
        fixed = {
            Tr["Автошёпот писал тем, кто уже ответил, если отправитель только что вошёл в игру."],
            Tr["Автошёпот: вторую цифру от игрока аддон молча пропускал. Теперь она меняет ответ, а в опросе с несколькими ответами добавляет вариант."],
            Tr["Удалённый рейд снова появлялся в списке, если был создан из события. Теперь событие удаляется вместе с ним."],
        },
    },
    { ver = "1.49.0",
        new = {
            Tr["После обновления аддон один раз показывает, что нового и что исправлено."],
            Tr["Объявления: показ «Один раз каждому», сейчас или при следующем входе."],
            Tr["Рейд, созданный в «Событиях», сам появляется во вкладке «Рейды»."],
            Tr["У рейда в событиях есть рейд-лидер, у других событий может быть ответственный. Офицеры могут их менять."],
            Tr["Запись на событие и рейд: правый клик по игроку ставит ответ за него."],
            Tr["Симуляция боя с Ониксией сделана заново: две пещеры, облёт зала, рёв и страх, главное в конце."],
            Tr["Симуляция боя с Бандаларом сделана заново: древни, корни и гнев небес на помеченных."],
            Tr["Симуляция боя с Древом Гниения сделана заново: болезнь за спину, обход поляны, смена танков."],
            Tr["Симуляция боя со Старым мглистым скрытнем сделана заново: поиск ужасов, метки, увод босса вдоль склона."],
            Tr["Симуляция боя с Гаралисом Пучинным сделана заново: бой у воды, смена танков, выход Катрис в центре."],
            Tr["Симуляция боя с Катрис Одержимой сделана заново: визг по очереди, три места для меток, души и Гнев небес."],
            Tr["Симуляция боя с Затерянным во времени батальоном сделана заново: одно место для троих, смена командиров, валун, щит и второй выход."],
            Tr["Симуляция боя с Сильвестрой сделана заново: гиппогриф улетает и возвращается, она садится на него верхом, показаны рикошет, дождь стрел и прыжки."],
            Tr["Симуляция боя с Анарой сделана заново: рейд идёт за ней по кругу, показаны метки, звездопад, каскад, чёрные дыры и притяжение."],
            Tr["Симуляция боя с Миндерелом сделана заново: две охотницы с лунной яростью, вороны на льдинах, друид-медведь, которого уводит охотник, и сам Миндерел."],
            Tr["Симуляция боя со Следопытом сделана заново: огонь и холод, конус по игроку, ледяные ловушки и ветер, который сбрасывает с хребта."],
            Tr["Симуляция боя с Советом Терний сделана заново: четыре танка, север и юг, древни у паладина, буря и прерывания."],
            Tr["Симуляция боя с Нитусом сделана заново: кучка на севере, приманка для молнии, смена танков, корни и сон."],
            Tr["Симуляция боя с Диким королём сделана заново: паук, ящер, ворон, духи и зелёные лужи."],
            Tr["Симуляция боя с Хладовым сделана заново: шипы, валун, притяжение, прыжок и дорога по чистому полу."],
            Tr["Симуляция боя с древнем и тотемами в Обители сделана заново: четыре тотема по порядку, пузырь и возвращение на 30%."],
            Tr["Симуляция боя с Аметраксом сделана заново: дорога вдоль стены, кристаллы и смена танков."],
            Tr["Симуляция боя с Кхалит и Арраксом сделана заново: погоня, кокон, порча и общая смерть."],
            Tr["Симуляция боя с Купелью Скорби сделана заново: сила, слёзы и зелёные лужи."],
            Tr["Симуляция боя с Дел'линаром сделана заново: сферы, двойники и бег к дальней стене."],
            Tr["Симуляция боя с Равусом и Дарлиссой сделана заново: два помоста, взрывы у края и спасение очарованных."],
            Tr["Симуляция боя с Соней сделана заново: удар тенью, тьма, луч ворона и аватара."],
            Tr["Симуляция боя с Умбринотом сделана заново: общий удар, две метки, бесы, страж Скверны и охотники."],
        },
        fixed = {
            Tr["События и рейды: кто зашёл позже, видит всех, кто записался, и сам рейд."],
            Tr["Список записавшихся в рейде и в событии теперь один и тот же, с одинаковыми словами."],
        },
    },
    { ver = "1.48.0",
        new = {
            Tr["Рейды: вкладка «Тактики» с 23 боссами. Что губит рейд, что делать танкам, лекарям и бойцам."],
            Tr["Симуляция боя в 3D или на виде сверху, с озвучкой на русском."],
            Tr["Подсказки в бою, когда босс начинает опасную способность. Включите полоски здоровья врагов."],
            Tr["Кнопка с жучком вверху окна: сообщить об ошибке в Discord."],
        },
    },
    { ver = "1.47.0",
        new = {
            Tr["Гильдия: вкладка «О гильдии» со ссылками и кнопка голосового чата."],
            Tr["Опросы только для тех, кто сейчас онлайн или у кого есть GuildCrown."],
            Tr["Группы: уведомление, когда собирают группу для вашего уровня."],
        },
        fixed = {
            Tr["Новички и те, кто зашёл позже, не получали события, опросы и объявления о сборе групп."],
            Tr["Статистика онлайна по часам теряла часть часов."],
        },
    },
}

local W, H = 520, 440
local win

local function DB() -- of the account: not again on every character
    GuildCrownSync = type(GuildCrownSync) == "table" and GuildCrownSync or {}
    return GuildCrownSync
end

function N.IsOn() return not DB().noNews end
function N.SetOn(on) DB().noNews = not on or nil end

-- Entries up to our version and newer than `seen`; without it the last ones.
function N.Since(seen)
    local number = ns.Sync.VersionNumber
    local from, to, out = type(seen) == "string" and number(seen) or 0, number(ns.VERSION), {}
    for _, e in ipairs(N.list) do
        local n = number(e.ver)
        if n > from and n <= to and #out < N.MOST then out[#out + 1] = e end
    end
    return out
end

local function Build()
    win = CreateFrame("Frame", "GuildCrownNewsFrame", UIParent)
    tinsert(UISpecialFrames, "GuildCrownNewsFrame") -- Esc closes it
    win:SetSize(W, H)
    win:SetPoint("CENTER")
    win:SetFrameStrata("FULLSCREEN")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    UI.Solid(win, "BACKGROUND", 0.07, 0.055, 0.04, 0.98):SetAllPoints()
    UI.Border(win, C.gold[1], C.gold[2], C.gold[3], 0.8, 0)
    UI.Glyph(win, "crown", 20, C.gold):SetPoint("TOPLEFT", 14, -12)
    local title = Text(win, 16, C.gold)
    title:SetPoint("TOPLEFT", 44, -14)
    title:SetText(Tr["Что нового в GuildCrown"])
    win.close = UI.Button(win, 26, 26, nil, "dark", "close")
    win.close:SetPoint("TOPRIGHT", -8, -8)
    win.close:SetScript("OnClick", function() win:Hide() end)

    local scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -46)
    scroll:SetPoint("BOTTOMRIGHT", -34, 50)
    win.child = CreateFrame("Frame", nil, scroll)
    win.child:SetSize(W - 56, 10)
    scroll:SetScrollChild(win.child)
    win.scroll, win.lines = scroll, {}

    win.ok = UI.Button(win, 150, 28, Tr["Понятно"], "gold", "check", C.gold)
    win.ok:SetPoint("BOTTOMRIGHT", -14, 12)
    win.ok:SetScript("OnClick", function() win:Hide() end)
    win.never = UI.Button(win, 210, 28, Tr["Больше не показывать"], "dark")
    win.never:SetPoint("BOTTOMLEFT", 14, 12)
    win.never:SetScript("OnClick", function()
        N.SetOn(false)
        win:Hide()
        ns.Print(Tr["Список нового после обновлений больше не показываем. Включить снова: Настройки > Об аддоне."])
        ns.Fire("NEWS")
    end)
    UI.Tooltip(win.never, Tr["Больше не показывать"], Tr["И после следующих обновлений тоже. Включить снова: Настройки > Об аддоне."])
    win:Hide()
end

local function Fill(list)
    for _, l in ipairs(win.lines) do l:Hide() end
    local y, n = 0, 0
    local function Put(text, size, color, indent, gap)
        n = n + 1
        local l = win.lines[n]
        if not l then
            l = win.child:CreateFontString(nil, "OVERLAY")
            l:SetJustifyH("LEFT")
            l:SetWordWrap(true)
            l:SetSpacing(2)
            win.lines[n] = l
        end
        l:SetFont(UI.BODY_FONT, size, "")
        l:SetTextColor(UI.Unpack(color))
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", indent, -y)
        l:SetWidth(W - 56 - indent)
        l:SetText(text)
        l:Show()
        y = y + (l:GetStringHeight() or size) + gap
    end
    local function Part(head, color, lines)
        if not lines then return end
        Put(head, 13, color, 4, 4)
        for _, text in ipairs(lines) do Put("- " .. text, 13, C.text, 14, 5) end
        y = y + 4
    end
    for _, e in ipairs(list) do
        Put((Tr["Версия %s"]):format(e.ver), 15, C.gold, 0, 6)
        Part(Tr["Новое"], C.green, e.new)
        Part(Tr["Исправлено"], C.yellow, e.fixed)
        y = y + 8
    end
    win.child:SetHeight(math.max(10, y))
    win.scroll:SetVerticalScroll(0)
end

function N.Open(list)
    list = list or N.Since(nil)
    if not list[1] then return false end
    if not win then Build() end
    Fill(list)
    win:Show()
    return true
end

function N.Frame() return win end -- for tests

-- True when there is nothing left to do this session.
function N.Check()
    local db = DB()
    if db.newsSeen == ns.VERSION then return true end
    if N.IsOn() then
        if InCombatLockdown and InCombatLockdown() then return false end -- after the fight
        N.Open(N.Since(db.newsSeen))
    end
    db.newsSeen = ns.VERSION
    return true
end

local ready = false
ns.On("PLAYER_LOGIN", function()
    C_Timer.After(6, function()
        ready = true
        N.Check()
    end)
end)
ns.On("PLAYER_REGEN_ENABLED", function() if ready then N.Check() end end)
