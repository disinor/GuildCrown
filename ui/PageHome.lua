-- GuildCrown: "Главная" page. Live guild numbers and summaries of the other
-- sections: events, statics, polls, announcements, the roster.

local _, ns = ...
local UI = ns.UI
local C = UI.C
local Text, Glyph = UI.Text, UI.Glyph

local GAP = 8

local home = {}

local function StatCard(parent, w, glyph, glyphColor, label, tip)
    local card = UI.Panel(parent, w, 62)
    local icon = Glyph(card, glyph, 32, glyphColor)
    icon:SetPoint("LEFT", 14, 0)
    local num = Text(card, 24, C.text, UI.TITLE_FONT)
    num:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, 6)
    num:SetText("—")
    local sub = Text(card, 12, C.dim)
    sub:SetPoint("TOPLEFT", num, "BOTTOMLEFT", 0, -1)
    sub:SetPoint("RIGHT", card, "RIGHT", -8, 0)
    sub:SetText(label)
    if tip then
        card:EnableMouse(true)
        UI.Tooltip(card, label, tip)
    end
    return num
end

---------------------------------------------------------------------------
-- List panel: a header, an optional button and clickable one-line rows.
---------------------------------------------------------------------------

local function ListPanel(parent, w, h, glyph, title, button, onButton, rowH)
    local p = UI.Panel(parent, w, h)
    UI.PanelHeader(p, glyph, title)
    if button then
        p.button = UI.Button(p, 150, 22, button, "gold", "plus", C.gold)
        p.button:SetPoint("TOPRIGHT", -10, -8)
        p.button:SetScript("OnClick", onButton)
    end
    rowH = rowH or 26
    p.rows = {}
    for i = 1, math.max(1, math.floor((h - 46) / rowH)) do
        local row = CreateFrame("Button", nil, p)
        row:SetPoint("TOPLEFT", 8, -42 - (i - 1) * rowH)
        row:SetPoint("TOPRIGHT", -8, -42 - (i - 1) * rowH)
        row:SetHeight(rowH - 2)
        UI.StripeRow(row, i)
        local hl = UI.Solid(row, "HIGHLIGHT", 1, 0.85, 0.6, 0.08)
        hl:SetAllPoints()
        row.icon = Glyph(row, "calendar", 13, C.gold)
        row.icon:SetPoint("LEFT", 6, 0)
        row.info = Text(row, 11, C.dim)
        row.info:SetPoint("RIGHT", -6, 0)
        row.info:SetJustifyH("RIGHT")
        row.info:SetWordWrap(false)
        row.name = Text(row, 13, C.text)
        row.name:SetPoint("RIGHT", row.info, "LEFT", -8, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row:SetScript("OnClick", function(self) if p.onClick and self.item then p.onClick(self.item) end end)
        UI.Tooltip(row, function(self) return self.tipTitle end, function(self) return self.tip end)
        p.rows[i] = row
    end
    p.empty = UI.EmptyText(p, "", -50)
    -- Shows `items`; fill(row, item) sets a row's texts and icon.
    function p:Fill(items, emptyText, fill)
        for i, row in ipairs(self.rows) do
            local item = items[i]
            row.item = item
            row:SetShown(item ~= nil)
            if item then
                row.tipTitle, row.tip = nil, nil
                row.info:SetText("")
                row.name:SetTextColor(UI.Unpack(C.text))
                row.icon:Hide()
                fill(row, item)
                row.name:ClearAllPoints()
                row.name:SetPoint("LEFT", row.icon:IsShown() and 26 or 8, 0)
                row.name:SetPoint("RIGHT", row.info, "LEFT", -8, 0)
            end
        end
        self.empty:SetShown(#items == 0)
        self.empty:SetText(emptyText)
    end
    return p
end

---------------------------------------------------------------------------
-- Statics panel: the player's statics first
---------------------------------------------------------------------------

local STATIC_ROWS = 3

local function BuildStaticsPanel(parent, w, h)
    local p = UI.Panel(parent, w, h)
    UI.PanelHeader(p, "swords", "Статики / Рейд-составы")
    home.staticCreate = UI.Button(p, 150, 22, "Создать статик", "gold", "plus", C.gold)
    home.staticCreate:SetPoint("TOPRIGHT", -10, -8)
    home.staticCreate:SetScript("OnClick", function() ns.OpenStatic(nil) end)
    home.staticRows = {}
    local rowH = math.floor((h - 46) / STATIC_ROWS)
    for i = 1, STATIC_ROWS do
        local row = CreateFrame("Button", nil, p)
        row:SetPoint("TOPLEFT", 8, -42 - (i - 1) * rowH)
        row:SetPoint("TOPRIGHT", -8, -42 - (i - 1) * rowH)
        row:SetHeight(rowH - 2)
        UI.StripeRow(row, i)
        local hl = UI.Solid(row, "HIGHLIGHT", 1, 0.85, 0.6, 0.08)
        hl:SetAllPoints()
        row.mine = Glyph(row, "crown", 12, C.gold)
        row.mine:SetPoint("LEFT", 6, 0)
        row.name = Text(row, 13, C.gold)
        row.name:SetPoint("LEFT", 24, 0)
        row.name:SetWidth(w * 0.42)
        row.name:SetWordWrap(false)
        row.info = Text(row, 11, C.dim)
        row.info:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
        row.info:SetPoint("RIGHT", -6, 0)
        row.info:SetJustifyH("RIGHT")
        row.info:SetWordWrap(false)
        row:SetScript("OnClick", function(self) if self.id then ns.OpenStatic(self.id) end end)
        home.staticRows[i] = row
    end
    home.staticEmpty = UI.EmptyText(p, "", -50)
    return p
end

local function UpdateStatics()
    local St = ns.Statics
    home.staticCreate:SetActive(St.CanCreate())
    local list = St.List()
    for i, row in ipairs(home.staticRows) do
        local item = list[i]
        row:SetShown(item ~= nil)
        if item then
            local d = item.d
            row.id = item.id
            row.mine:SetShown(item.mine)
            row.name:SetText(d.name)
            row.info:SetText(("%s%d/%d |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t в сети %d"):format(d.raid ~= "" and (d.raid .. " |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t ") or "",
                St.Filled(d), d.size, #St.OnlineMembers(d) + (St.Find(d, ns.PlayerName()) and 1 or 0)))
        end
    end
    home.staticEmpty:SetShown(#list == 0)
    home.staticEmpty:SetText(St.CanCreate() and "Статиков пока нет. Создайте первый: состав на 10, 20 или 40 человек."
        or "Статиков пока нет.")
end

local STAT_ROWS = {
    { "dot", "Онлайн сейчас", "online" },
    { "crown", "Персонажей 60 уровня", "maxLevel" },
    { "person", "Заходили за неделю", "week" },
    { "person_add", "Не заходили больше 30 дней", "away30" },
    { "refresh", "С аддоном GuildCrown онлайн", "addon" },
}

local function BuildRosterPanel(parent, w, h)
    local p = UI.Panel(parent, w, h)
    UI.PanelHeader(p, "chart", "Состав гильдии")
    home.statValues = {}
    for i, s in ipairs(STAT_ROWS) do
        local y = -44 - (i - 1) * 26
        local row = CreateFrame("Frame", nil, p)
        row:SetPoint("TOPLEFT", 10, y)
        row:SetPoint("TOPRIGHT", -10, y)
        row:SetHeight(24)
        UI.StripeRow(row, i)
        local icon = Glyph(row, s[1], 15, C.dim)
        icon:SetPoint("LEFT", 6, 0)
        local label = Text(row, 13, C.text)
        label:SetPoint("LEFT", 30, 0)
        label:SetText(s[2])
        local value = Text(row, 14, C.text)
        value:SetPoint("RIGHT", -8, 0)
        value:SetJustifyH("RIGHT")
        home.statValues[s[3]] = value
    end
    return p
end

---------------------------------------------------------------------------
-- Events, polls, announcements
---------------------------------------------------------------------------

local KIND_GLYPH = { raid = "crown", dungeon = "shield", pvp = "swords", other = "calendar" }
local ANSWER_COLOR = { Y = "|cff59eb4d", L = "|cffffcc2e", N = "|cfff24030" }

local function UpcomingEvents()
    local me = ns.PlayerName()
    local list = {}
    for _, item in ipairs(ns.Events.List()) do
        if not item.past and ns.Audience.Includes(item.d.aud, me) then list[#list + 1] = item end
    end
    return list
end

local function UpdateEvents()
    local E, me = ns.Events, ns.PlayerName()
    local p = home.events
    p.button:SetShown(E.CanCreate())
    p:Fill(UpcomingEvents(), E.CanCreate() and "Ближайших событий нет. Создайте рейд, поход или сбор."
        or "Ближайших событий нет.", function(row, item)
        local d = item.d
        row.icon:SetTexture(UI.MEDIA .. (KIND_GLYPH[d.kind] or "calendar"))
        row.icon:Show()
        row.name:SetText(d.title)
        row.name:SetTextColor(UI.Unpack(C.gold))
        local a = E.AnswerOf(item.id, me)
        local answer = a and (ANSWER_COLOR[a] .. E.ANSWER_NAMES[a] .. "|r") or "|cffa39780нет ответа|r"
        row.info:SetText(("%s |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t %s"):format(E.WhenText(d.at), answer))
        local n = E.Signups(item.id, d)
        row.tipTitle = d.title
        row.tip = ("%s (%s)\nБудут: %d |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t опоздают: %d |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t не смогут: %d%s\n\nНажмите, чтобы открыть."):format(
            E.WhenText(d.at), E.LeftText(d.at), n.Y, n.L, n.N, (d.note or "") ~= "" and ("\n" .. d.note) or "")
    end)
end

local function UpdatePolls()
    local P, me = ns.Polls, ns.PlayerName()
    local p = home.polls
    p.button:SetShown(P.CanCreate())
    local list = {}
    for _, item in ipairs(P.List()) do
        if item.open and ns.Audience.Includes(item.d.aud, me) then list[#list + 1] = item end
    end
    p:Fill(list, "Открытых опросов нет.", function(row, item)
        local d = item.d
        local _, _, total, size = P.Results(item.id, d)
        local voted = P.VoteOf(item.id, me)
        row.name:SetText(d.q)
        row.name:SetTextColor(UI.Unpack(voted and C.text or C.gold))
        row.info:SetText((voted and "|cff59eb4dвы ответили|r" or "|cffffcc2eждёт ответа|r")
            .. (" |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t %d/%d"):format(total, size))
        row.tipTitle = d.q
        row.tip = ("Проголосовали %d из %d.\n\nНажмите, чтобы открыть."):format(total, size)
    end)
end

local function Ago(t)
    local m = math.floor((ns.Now() - t) / 60)
    if m < 60 then return math.max(1, m) .. " мин." end
    if m < 1440 then return math.floor(m / 60) .. " ч." end
    return math.floor(m / 1440) .. " дн."
end

local function UpdateAnnouncements()
    local N, me = ns.Announce, ns.PlayerName()
    local p = home.ann
    p.button:SetShown(N.CanSend())
    local list = {}
    for _, item in ipairs(N.List()) do
        if item.d.f ~= "without" and ns.Audience.Includes(item.d.aud, me) then list[#list + 1] = item end
    end
    p:Fill(list, "Объявлений нет.", function(row, item)
        local d = item.d
        row.name:SetText(d.text)
        row.info:SetText(("%s |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t %s"):format(ns.ShortName(d.by) or "", Ago(d.t)))
        row.tipTitle = "Объявление |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t " .. (d.by or "")
        row.tip = d.text
    end)
end

local function OpenSection(page, viewName, id, create)
    ns.OpenMain(page)
    local v = ns[viewName]
    if not v then return end
    if create then
        v.OpenForm(nil)
    elseif id then
        v.selected = id
        v.Refresh()
    end
end

---------------------------------------------------------------------------
-- Update
---------------------------------------------------------------------------

function home.Update()
    if not home.built then return end
    local R = ns.Roster
    local inGuild = IsInGuild()
    home.guild:SetText(ns.GuildName() or "Без гильдии")
    home.online:SetText(inGuild and ("Онлайн: %d / %d"):format(R.online, R.total) or "")
    home.onlineDot:SetShown(inGuild)
    local peers = inGuild and ns.Sync.PeerCount() + 1 or 0
    home.cards.total:SetText(inGuild and R.total or "—")
    home.cards.online:SetText(inGuild and R.online or "—")
    home.cards.addon:SetText(inGuild and peers or "—")
    home.cards.statics:SetText(ns.Sync.Count("statics"))
    UpdateStatics()
    home.cards.events:SetText(#UpcomingEvents())

    local s = R.Summary()
    home.statValues.online:SetText(R.online)
    home.statValues.maxLevel:SetText(s.maxLevel)
    home.statValues.week:SetText(s.week)
    home.statValues.away30:SetText(s.away30)
    home.statValues.addon:SetText(peers)

    UpdateEvents()
    UpdatePolls()
    UpdateAnnouncements()
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

ns.Pages.home = {
    Build = function(page)
        local w = page:GetWidth()
        UI.PageTitle(page, "Главная панель")

        home.online = Text(page, 14, C.green)
        home.online:SetPoint("TOPRIGHT", -4, -8)
        home.online:SetJustifyH("RIGHT")
        home.onlineDot = Glyph(page, "dot", 10, C.green)
        home.onlineDot:SetPoint("RIGHT", home.online, "LEFT", -5, 0)
        home.guild = Text(page, 17, C.guild, UI.TITLE_FONT)
        home.guild:SetPoint("RIGHT", home.onlineDot, "LEFT", -18, 0)

        local cardW = (w - 4 * GAP) / 5
        local cards = {
            { "total", "person", C.gold, "Участников" },
            { "online", "dot", C.green, "Онлайн" },
            { "addon", "refresh", C.gold, "С аддоном",
                "Сколько игроков гильдии сейчас в игре с GuildCrown, включая вас." },
            { "statics", "swords", C.gold, "Статиков", "Рейдовые составы гильдии." },
            { "events", "calendar", C.gold, "Событий впереди", "Предстоящие события, на которые вы приглашены." },
        }
        home.cards = {}
        for i, c in ipairs(cards) do
            local num = StatCard(page, cardW, c[2], c[3], c[4], c[5])
            num:GetParent():SetPoint("TOPLEFT", (i - 1) * (cardW + GAP), -34)
            home.cards[c[1]] = num
        end

        local top = -34 - 62 - GAP
        local leftW = math.floor((w - GAP) * 0.494)
        local rightW = w - GAP - leftW
        local midH = 306
        local rightH = (midH - GAP) / 2
        local bottomH = page:GetHeight() + top - midH - GAP

        home.events = ListPanel(page, leftW, midH, "calendar", "Ближайшие события", "Создать событие",
            function() OpenSection("events", "EventsView", nil, true) end)
        home.events:SetPoint("TOPLEFT", 0, top)
        home.events.onClick = function(item) OpenSection("events", "EventsView", item.id) end
        BuildStaticsPanel(page, rightW, rightH):SetPoint("TOPLEFT", leftW + GAP, top)
        home.polls = ListPanel(page, rightW, rightH, "poll", "Опросы", "Создать опрос",
            function() OpenSection("polls", "PollsView", nil, true) end)
        home.polls:SetPoint("TOPLEFT", leftW + GAP, top - rightH - GAP)
        home.polls.onClick = function(item) OpenSection("polls", "PollsView", item.id) end
        BuildRosterPanel(page, leftW, bottomH):SetPoint("TOPLEFT", 0, top - midH - GAP)
        home.ann = ListPanel(page, rightW, bottomH, "megaphone", "Объявления", "Объявить",
            function() ns.OpenMain("events") end)
        home.ann:SetPoint("TOPLEFT", leftW + GAP, top - midH - GAP)

        home.built = true
        local elapsed = 0
        page:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= 1 then
                elapsed = 0
                home.Update()
            end
        end)
    end,
    OnShow = function() home.Update() end,
}

local function Changed()
    if ns.IsPageShown("home") then home.Update() end
end
ns.Listen("ROSTER", Changed)
ns.Listen("PEERS", Changed)
ns.Listen("PERMS", Changed)
ns.Listen("SYNC_CHANGED", Changed)
ns.HomeView = home -- for debugging
