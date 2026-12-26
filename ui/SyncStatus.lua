-- GuildCrown: what is still being loaded from the guild, in the title bar of the window.
-- A line and a bar while Sync.Loading() says so, nothing otherwise; the tooltip lists the
-- kinds of data and how much of each has come.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C

local Y = {}
ns.SyncStatus = Y

-- In the order of the tooltip; collections named nowhere go to "Прочее".
local KINDS = {
    { Tr["События и ответы"], "events", "signup", "evlead", "xans", "xin" },
    { Tr["Опросы и голоса"], "polls", "votes" },
    { Tr["Объявления"], "ann", "annread", "annpm" },
    { Tr["Сообщения"], "msg" },
    { Tr["Автошёпот"], "wlog", "wcfg" },
    { Tr["Статики"], "statics", "rsvp", "stapp" },
    { Tr["Рейды"], "rsess", "rcomp", "rnote", "rcfg" },
    { Tr["Добыча и EPGP"], "loot", "gpitem", "ledger", "alts" },
    { Tr["Группы"], "lfg", "xlfg" },
    { Tr["Гирскор"], "gs", "gsi" },
    { Tr["Профессии"], "prof" },
    { Tr["Статистика"], "visits", "members", "online", "raids", "ptime", "ptall", "played" },
    { Tr["Союзы и заявки"], "gcard", "envoy", "carry", "ally", "xev", "gapp" },
    { Tr["У кого есть аддон"], "addonu", "addonlink", "linksent" },
    { Tr["Прочее"] },
}
local KIND_OF = {}
for i, kind in ipairs(KINDS) do
    for k = 2, #kind do KIND_OF[kind[k]] = i end
end

-- { { name, total, left }, ... } for what Sync.Loading() counts by collection.
function Y.Kinds(colls)
    local sums, list = {}, {}
    for coll, n in pairs(colls) do
        local i = KIND_OF[coll] or #KINDS
        sums[i] = sums[i] or { name = KINDS[i][1], total = 0, left = 0 }
        sums[i].total, sums[i].left = sums[i].total + n.total, sums[i].left + n.left
    end
    for i = 1, #KINDS do list[#list + 1] = sums[i] end
    return list
end

function Y.TipText()
    local state, from, colls, total, left = ns.Sync.Loading()
    if not state then return nil end
    local lines = {}
    if state == "search" then
        lines[1] = Tr["Спрашиваем игроков с аддоном, есть ли у них что-то новое."]
    elseif state == "list" then
        lines[1] = (Tr["%s присылает список того, что есть у гильдии."]):format(UI.ColorName(from))
    else
        lines[1] = (Tr["Присылает %s. Осталось записей: %d из %d."]):format(UI.ColorName(from), left, total) .. "\n"
        for _, kind in ipairs(Y.Kinds(colls)) do
            lines[#lines + 1] = kind.name .. ": " .. (kind.left == 0 and "|cff59eb4d" .. Tr["готово"] .. "|r"
                or "|cffffcc2e" .. (Tr["%d из %d"]):format(kind.total - kind.left, kind.total) .. "|r")
        end
    end
    lines[#lines + 1] = "\n|cffa39780" .. Tr["Пока данные загружаются, ответы и списки могут быть неполными, а автошёпот ждёт."] .. "|r"
    return table.concat(lines, "\n")
end

function Y.Build(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(200, 32)
    f:EnableMouse(true)
    f.text = UI.Text(f, 12, C.dim)
    f.text:SetPoint("TOPRIGHT", 0, -4)
    f.bar = UI.Bar(f, 200, 6, 0, C.gold)
    f.bar:SetPoint("BOTTOMRIGHT", 0, 5)
    UI.Tooltip(f, function() return ns.Sync.Loading() and Tr["Загрузка данных гильдии"] end, Y.TipText)

    function f:Update()
        local state, _, _, total, left = ns.Sync.Loading()
        if not state then
            if self:IsShown() then self:Hide() end -- its tooltip goes with it (OnLeave)
            return
        end
        self:Show()
        local done = state == "records" and (total - left) / total or 0
        self.text:SetText(state == "search" and Tr["Ищем новые данные"] or state == "list" and Tr["Получаем список данных"]
            or (Tr["Загрузка данных: %d%%"]):format(math.floor(done * 100)))
        self.bar:SetValue(done)
        if GameTooltip:IsShown() and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then
            self:GetScript("OnEnter")(self) -- the numbers in an open tooltip move too
        end
    end

    f:Update()
    parent:HookScript("OnShow", function() f:Update() end)
    C_Timer.NewTicker(1, function()
        if parent:IsVisible() then f:Update() end
    end)
    return f
end
