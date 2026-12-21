-- GuildCrown glossary: what raid terms mean. Hovering a term for a moment
-- (HELP_DELAY) shows its explanation; quick passes of the mouse show nothing.

local _, ns = ...
local UI = ns.UI

UI.HELP_DELAY = 1.2

UI.GLOSSARY = {
    EP = { "EP - очки участия",
        "Effort Points. Начисляются за посещённые рейды, убитых боссов и вручную (например, за подготовку). Чем больше EP, тем выше приоритет на лут." },
    GP = { "GP - очки за лут",
        "Gear Points. Начисляются, когда вы получаете предмет. Чем больше GP, тем ниже приоритет: кто много взял, пропускает вперёд других." },
    PR = { "PR - приоритет на лут",
        "Priority = EP / (GP + Base GP). У кого PR выше, тот первым получает предмет среди ответивших одинаково (например, двое с MS)." },
    BASE = { "Base GP",
        "Постоянная добавка к GP при расчёте PR. Нужна, чтобы у новичка с парой EP и нулём GP приоритет не был огромным." },
    MINEP = { "Минимальный EP",
        "Пока у игрока EP меньше этого числа, он стоит в очереди на лут после всех остальных. Защита от тех, кто пришёл один раз и сразу за лутом." },
    DECAY = { "Decay - уменьшение очков",
        "Раз в неделю EP и GP всех игроков уменьшаются на заданный процент. Так старые заслуги и старый лут постепенно весят меньше новых." },
    POOL = { "Пул очков",
        "Отдельный счёт EP/GP. Может быть один на всю гильдию или свой у каждого статика: тогда очки одного статика не влияют на другой." },
    ALT = { "Альт",
        "Второй персонаж игрока. Если привязать альта к основному персонажу (мейну), их очки считаются вместе." },
    BIS = { "BiS - лучший в слоте",
        "Best in Slot: предмет, лучше которого для вашего класса и роли в этом слоте сейчас нет. Высший приоритет при розыгрыше." },
    MS = { "MS - основная роль",
        "Main Spec: предмет нужен для роли, которую вы играете в рейде (танк, лекарь, боец). Заметное улучшение." },
    UP = { "Ап - небольшое улучшение",
        "Предмет чуть лучше вашего, но не сильно. Идёт после BiS и MS, а GP за него меньше." },
    OS = { "OS - вторая роль",
        "Off Spec: предмет для другой роли или специализации (например, лекарю - вещь для боя). Идёт после основной роли, GP за него меньше всего." },
    PASS = { "Пас", "Предмет не нужен. Вы не участвуете в розыгрыше и ничего не платите." },
    ROLL = { "Ролл",
        "Бросок /roll от 1 до 100. Игроки без аддона могут кинуть его вместо ответа, а при равном ответе и PR бросок решает, кто выше." },
    ANSWER = { "Ответ",
        "Что игрок выбрал: BiS, MS, Ап (небольшое улучшение), OS (вторая роль) или Пас. Очередь строится сначала по ответу, потом по PR, потом по броску." },
    COST = { "GP за предмет",
        "Сколько GP получит игрок, если предмет отдадут ему. Зависит от цены предмета и ответа: за OS и Ап берётся меньшая доля." },
    PRICE = { "Цена GP",
        "Полная цена предмета. Считается по формуле от уровня предмета, слота и качества, или берётся своя цена гильдии." },
    ML = { "Мастер-лутер",
        "Способ добычи, при котором предметы с боссов раздаёт один человек. Розыгрыш в аддоне работает только при нём." },
    SHARE = { "Доля",
        "Какую часть времени рейда игрок был в группе. Паузы не считаются." },
}

-- Delayed help on `owner`. `key` is a glossary entry, or pass title and text.
function UI.Help(owner, key, text)
    local entry = UI.GLOSSARY[key]
    local title, body = entry and entry[1] or key, entry and entry[2] or text
    owner:EnableMouse(true)
    local token = 0
    owner:HookScript("OnEnter", function(self)
        token = token + 1
        local mine = token
        C_Timer.After(UI.HELP_DELAY, function()
            if mine ~= token then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(title, 1, 0.82, 0.2)
            GameTooltip:AddLine(body, 1, 1, 1, true)
            GameTooltip:Show()
        end)
    end)
    owner:HookScript("OnLeave", function()
        token = token + 1
        GameTooltip:Hide()
    end)
end

-- Delayed help on a piece of text (a column header): a hover area over it.
function UI.HelpText(fontString, key, text)
    local hit = CreateFrame("Frame", nil, fontString:GetParent())
    hit:SetAllPoints(fontString)
    UI.Help(hit, key, text)
    return hit
end

-- "Title: explanation" of a glossary entry, for tooltips that are already there.
function UI.Explain(key)
    local entry = UI.GLOSSARY[key]
    return entry and entry[2] or ""
end
