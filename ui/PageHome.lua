-- GuildCrown: "Главная" page. Live guild numbers and summaries of the other
-- sections: events, statics, polls, announcements, the roster.

local _, ns = ...
local Tr = ns.Tr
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

-- The guild by class, for the tooltips of the cards; the names too.
local function Classes(online)
    local names = {}
    for _, m in ipairs(ns.Roster.list or {}) do
        if m.online or not online then names[#names + 1] = m.name end
    end
    return UI.PlayerList(names)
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
    p.rows, p.count = {}, math.max(1, math.floor((h - 46) / rowH))
    -- Another height, not above the first one: fewer rows.
    function p:SetPanelHeight(height)
        self:SetHeight(height)
        self.count = math.min(#self.rows, math.max(1, math.floor((height - 46) / rowH)))
    end
    for i = 1, p.count do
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
            local item = i <= self.count and items[i] or nil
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
    UI.PanelHeader(p, "swords", Tr["Статики / Рейд-составы"])
    home.staticCreate = UI.Button(p, 150, 22, Tr["Создать статик"], "gold", "plus", C.gold)
    home.staticCreate:SetPoint("TOPRIGHT", -10, -8)
    home.staticCreate:SetScript("OnClick", function() ns.OpenStatic(nil) end)
    home.staticRows = {}
    function p:SetPanelHeight(height)
        self:SetHeight(height)
        local rowH = math.floor((height - 46) / STATIC_ROWS)
        for i, row in ipairs(home.staticRows) do
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 8, -42 - (i - 1) * rowH)
            row:SetPoint("TOPRIGHT", -8, -42 - (i - 1) * rowH)
            row:SetHeight(rowH - 2)
        end
    end
    for i = 1, STATIC_ROWS do
        local row = CreateFrame("Button", nil, p)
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
    p:SetPanelHeight(h)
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
            row.info:SetText((Tr["%s%d/%d |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t в сети %d"]):format(d.raid ~= "" and (ns.Data.PlaceName(d.raid) .. " |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t ") or "",
                St.Filled(d), d.size, #St.OnlineMembers(d) + (St.Find(d, ns.PlayerName()) and 1 or 0)))
        end
    end
    home.staticEmpty:SetShown(#list == 0)
    home.staticEmpty:SetText(St.CanCreate() and Tr["Статиков пока нет. Создайте первый: состав на 10, 20 или 40 человек."]
        or Tr["Статиков пока нет."])
end

local STAT_ROWS = {
    { "dot", Tr["Онлайн сейчас"], "online" },
    { "crown", Tr["Персонажей 60 уровня"], "maxLevel" },
    { "person", Tr["Заходили за неделю"], "week" },
    { "person_add", Tr["Не заходили больше 30 дней"], "away30" },
}

local function BuildRosterPanel(parent, w, h)
    local p = UI.Panel(parent, w, h)
    UI.PanelHeader(p, "chart", Tr["Состав гильдии"])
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
local ANSWER_COLOR = { Y = "|cff59eb4d", L = "|cffffcc2e", M = "|cff73bfff", N = "|cfff24030" }

-- Only what has not started yet: E.IsPast keeps an event open for three more
-- hours (late answers on the events page), here it would just be in the way.
local function UpcomingEvents()
    local me, now = ns.PlayerName(), ns.Now()
    local list = {}
    for _, item in ipairs(ns.Events.List()) do
        if item.d.at > now and ns.Audience.Includes(item.d.aud, me) then list[#list + 1] = item end
    end
    return list
end

local function UpdateEvents()
    local E, me = ns.Events, ns.PlayerName()
    local p = home.events
    p.button:SetShown(E.CanCreate())
    p:Fill(UpcomingEvents(), E.CanCreate() and Tr["Ближайших событий нет. Создайте рейд, поход или сбор."]
        or Tr["Ближайших событий нет."], function(row, item)
        local d = item.d
        row.icon:SetTexture(UI.MEDIA .. (KIND_GLYPH[d.kind] or "calendar"))
        row.icon:Show()
        row.name:SetText(d.title)
        row.name:SetTextColor(UI.Unpack(C.gold))
        local a = E.AnswerOf(item.id, me)
        local answer = a and (ANSWER_COLOR[a] .. E.ANSWER_NAMES[a] .. "|r") or Tr["|cffa39780нет ответа|r"]
        row.info:SetText(("%s |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t %s"):format(E.WhenText(d.at), answer))
        local n, answers = E.Signups(item.id, d)
        local coming = {}
        for _, s in ipairs(answers) do if s.r == "Y" then coming[#coming + 1] = s.name end end
        row.tipTitle = d.title
        row.tip = (Tr["%s (%s)\nБудут: %d |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t опоздают: %d |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t не уверены: %d |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t не смогут: %d%s\n\nНажмите, чтобы открыть."]):format(
            E.DateText(d.at), E.LeftText(d.at), n.Y, n.L, n.M, n.N, (d.note or "") ~= "" and ("\n" .. d.note) or "")
        if #coming > 0 then row.tip = row.tip .. "\n\n" .. ns.TrC("Буду", "column") .. ". " .. UI.PlayerList(coming) end
    end)
end

local function UpdatePolls()
    local P, me = ns.Polls, ns.PlayerName()
    local p = home.polls
    p.button:SetShown(P.CanCreate())
    local list = {}
    for _, item in ipairs(P.List()) do
        if item.open and ns.Polls.IsFor(item.d, me) then list[#list + 1] = item end
    end
    p:Fill(list, Tr["Открытых опросов нет."], function(row, item)
        local d = item.d
        local _, _, total, size = P.Results(item.id, d)
        local voted = P.VoteOf(item.id, me)
        row.name:SetText(d.q)
        row.name:SetTextColor(UI.Unpack(voted and C.text or C.gold))
        row.info:SetText((voted and Tr["|cff59eb4dвы ответили|r"] or Tr["|cffffcc2eждёт ответа|r"])
            .. (" |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t %d/%d"):format(total, size))
        row.tipTitle = d.q
        row.tip = (Tr["Проголосовали %d из %d.\n\nНажмите, чтобы открыть."]):format(total, size)
    end)
end

local function Ago(t)
    local m = math.floor((ns.Now() - t) / 60)
    if m < 60 then return math.max(1, m) .. Tr[" мин."] end
    if m < 1440 then return math.floor(m / 60) .. Tr[" ч."] end
    return math.floor(m / 1440) .. Tr[" дн."]
end

local function UpdateAnnouncements()
    local N, me = ns.Announce, ns.PlayerName()
    local p = home.ann
    p.button:SetShown(N.CanSend())
    local list = {}
    for _, item in ipairs(N.List()) do
        if item.d.f ~= "without" and ns.Audience.Includes(item.d.aud, me) then list[#list + 1] = item end
    end
    p:Fill(list, Tr["Объявлений нет."], function(row, item)
        local d = item.d
        row.name:SetText(d.text)
        row.info:SetText(("%s |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t %s"):format(ns.ShortName(d.by) or "", Ago(d.t)))
        row.tipTitle = N.CategoryText(d) .. " |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t " .. (d.by or "")
        row.tip = d.text .. Tr["\n\nНажмите, чтобы открыть."]
    end)
end

---------------------------------------------------------------------------
-- The links of "О гильдии" (core/GuildInfo.lua), Discord first. The strip is there when
-- the guild has links, and for those who can add them; without it the panels are higher.
---------------------------------------------------------------------------

local LINKS_H, LINKS_SHOWN = 56, 3

local function HomeLinks()
    local first, rest = {}, {}
    for _, l in ipairs(ns.GuildInfo.Links()) do
        local text = ns.Lower(l.n .. " " .. l.u)
        local list = (text:find("discord", 1, true) or text:find(Tr["дискорд"], 1, true)) and first or rest
        list[#list + 1] = l
    end
    for _, l in ipairs(rest) do first[#first + 1] = l end
    return first
end

local function OpenLinks()
    ns.OpenMain("guild")
    ns.GuildView.ShowTab("info")
end

local function BuildLinks(page, w)
    local p = UI.Panel(page, w, LINKS_H)
    local buttonW = 150
    p.all = UI.Button(p, buttonW, 26, Tr["Все ссылки"], "dark", "search", C.gold)
    p.all:SetPoint("BOTTOMRIGHT", -10, 6)
    p.all:SetScript("OnClick", OpenLinks)
    UI.Tooltip(p.all, Tr["Ссылки гильдии"], Tr["Открыть «Гильдия» > «О гильдии»: там все ссылки, там же их добавляют."])
    local fieldW = math.floor((w - buttonW - 20) / LINKS_SHOWN) - 10
    p.fields = {}
    for i = 1, LINKS_SHOWN do
        local f = UI.CopyField(p, fieldW, "", 10 + (i - 1) * (fieldW + 10), -6)
        f.label:SetTextColor(UI.Unpack(C.gold))
        f.label:SetWidth(fieldW)
        f.label:SetJustifyH("LEFT")
        f.label:SetWordWrap(false)
        UI.Tooltip(f, function(self) return self.link and self.link.n end,
            function(self) return self.link and self.link.u .. "\n" .. Tr["Клик выделит ссылку, затем Ctrl+C. Вставьте её в браузер: сама игра ссылки не открывает."] end)
        p.fields[i] = f
    end
    p.empty = Text(p, 13, C.dim)
    p.empty:SetPoint("LEFT", 14, 0)
    p.empty:SetText(Tr["Добавьте ссылку на Discord гильдии: её увидят здесь все."])
    return p
end

local function UpdateLinks()
    local list, p = HomeLinks(), home.links
    local shown = IsInGuild() and (#list > 0 or ns.GuildInfo.CanEdit()) or false
    for i, f in ipairs(p.fields) do
        local l = list[i]
        f.link = l
        f:SetShown(l ~= nil)
        f.label:SetShown(l ~= nil)
        if l then
            f.label:SetText(l.n)
            if f.value ~= l.u then -- else what is selected would be lost every second
                f:ClearFocus()
                f:Put(l.u)
            end
        end
    end
    p.empty:SetShown(#list == 0)
    p.all:SetLabel(#list == 0 and Tr["Добавить ссылку"]
        or #list > LINKS_SHOWN and (Tr["Все ссылки (%d)"]):format(#list) or Tr["Все ссылки"])
    if home.linksShown ~= shown then
        home.linksShown = shown
        home.Layout(shown)
    end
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
    home.guild:SetText(ns.GuildName() or Tr["Без гильдии"])
    home.online:SetText(inGuild and (Tr["Онлайн: %d / %d"]):format(R.online, R.total) or "")
    home.onlineDot:SetShown(inGuild)
    home.cards.total:SetText(inGuild and R.total or "—")
    home.cards.online:SetText(inGuild and R.online or "—")
    home.cards.statics:SetText(ns.Sync.Count("statics"))
    UpdateLinks() -- before the lists: it changes how many rows they have
    UpdateStatics()
    home.cards.events:SetText(#UpcomingEvents())

    local s = R.Summary()
    home.statValues.online:SetText(R.online)
    home.statValues.maxLevel:SetText(s.maxLevel)
    home.statValues.week:SetText(s.week)
    home.statValues.away30:SetText(s.away30)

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
        UI.PageTitle(page, Tr["Главная панель"])

        home.online = Text(page, 14, C.green)
        home.online:SetPoint("TOPRIGHT", -4, -8)
        home.online:SetJustifyH("RIGHT")
        home.onlineDot = Glyph(page, "dot", 10, C.green)
        home.onlineDot:SetPoint("RIGHT", home.online, "LEFT", -5, 0)
        home.guild = Text(page, 17, C.guild, UI.TITLE_FONT)
        home.guild:SetPoint("RIGHT", home.onlineDot, "LEFT", -18, 0)

        local cardW = (w - 3 * GAP) / 4
        local cards = {
            { "total", "person", C.gold, Tr["Участников"], function() return Classes(false) end },
            { "online", "dot", C.green, Tr["Онлайн"], function() return Classes(true) end },
            { "statics", "swords", C.gold, Tr["Статиков"], Tr["Рейдовые составы гильдии."] },
            { "events", "calendar", C.gold, Tr["Событий впереди"], Tr["Предстоящие события, на которые вы приглашены."] },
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
        local bottomH = page:GetHeight() + top - midH - GAP

        home.links = BuildLinks(page, w)
        home.links:SetPoint("TOPLEFT", 0, top)
        home.events = ListPanel(page, leftW, midH, "calendar", Tr["Ближайшие события"], Tr["Создать событие"],
            function() OpenSection("events", "EventsView", nil, true) end)
        home.events.onClick = function(item) OpenSection("events", "EventsView", item.id) end
        home.statics = BuildStaticsPanel(page, rightW, (midH - GAP) / 2)
        home.polls = ListPanel(page, rightW, (midH - GAP) / 2, "poll", Tr["Опросы"], Tr["Создать опрос"],
            function() OpenSection("polls", "PollsView", nil, true) end)
        home.polls.onClick = function(item) OpenSection("polls", "PollsView", item.id) end
        home.roster = BuildRosterPanel(page, leftW, bottomH)
        home.ann = ListPanel(page, rightW, bottomH, "megaphone", Tr["Объявления"], Tr["Объявить"],
            function() ns.OpenAnnounceForm() end)
        home.ann.onClick = function(item) ns.OpenAnnouncement(item.id) end

        -- The strip of links takes its height from both rows of panels; the numbers of
        -- the roster need 148.
        function home.Layout(links)
            local taken = links and LINKS_H + GAP or 0
            local bottom = links and math.max(148, bottomH - taken) or bottomH
            local y, mid = top - taken, midH + bottomH - bottom - taken
            local half = math.floor((mid - GAP) / 2)
            home.links:SetShown(links)
            local function Place(panel, x, py, height)
                panel:ClearAllPoints()
                panel:SetPoint("TOPLEFT", x, py)
                if panel.SetPanelHeight then panel:SetPanelHeight(height) else panel:SetHeight(height) end
            end
            Place(home.events, 0, y, mid)
            Place(home.statics, leftW + GAP, y, half)
            Place(home.polls, leftW + GAP, y - half - GAP, half)
            Place(home.roster, 0, y - mid - GAP, bottom)
            Place(home.ann, leftW + GAP, y - mid - GAP, bottom)
        end
        home.Layout(false)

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
