-- GuildCrown main window: frame, title bar, guild banner, side menu and pages.
-- Pages register themselves in ns.Pages[key] = { Build = fn(page), OnShow = fn(page) }.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text, Glyph, Solid, Gradient = UI.Text, UI.Glyph, UI.Solid, UI.Gradient

local WIDTH, HEIGHT = 1220, 680
local INSET = 7
local TITLE_H = 50
local SIDEBAR_W = 190
local PAD = 10

local FACTION_COLORS = {
    Horde = { 0.70, 0.07, 0.05 },
    Alliance = { 0.10, 0.24, 0.62 },
}

-- The window's look by faction: our own drawings, sources in dev/art.
local ART = { Horde = "bg_horde", Alliance = "bg_alliance" }
local SIDE_ART = { Horde = "side_horde", Alliance = "side_alliance" }
local ART_SIZE = 540
local ART_ALPHA = 0.14

local MENU = {
    { key = "home", glyph = "home", label = Tr["Главная"] },
    { key = "guild", glyph = "shield", label = Tr["Гильдия"] },
    { key = "messages", glyph = "mail", label = Tr["Сообщения"] },
    { key = "announce", glyph = "megaphone", label = Tr["Объявления"] },
    { key = "statics", glyph = "swords", label = Tr["Статики"] },
    { key = "raids", glyph = "crown", label = Tr["Рейды"] },
    { key = "groups", glyph = "search", label = Tr["Группы"] },
    { key = "polls", glyph = "poll", label = Tr["Опросы"] },
    { key = "events", glyph = "calendar", label = Tr["События"] },
    { key = "allies", glyph = "star", label = Tr["Союзы"] },
    { key = "recruit", glyph = "person_add", label = Tr["Набор"] },
    { key = "stats", glyph = "chart", label = Tr["Статистика"] },
    { key = "settings", glyph = "gear", label = Tr["Настройки"] },
}

local main
local pages, menuButtons = {}, {}
local badges = {}
local banner = {}
local currentPage
local guildTitle

---------------------------------------------------------------------------
-- Guild emblem on the banner
---------------------------------------------------------------------------

local function TabardInfo()
    if not IsInGuild() or type(C_GuildInfo) ~= "table"
        or type(C_GuildInfo.GetGuildTabardInfo) ~= "function" then
        return nil
    end
    local ok, info = pcall(C_GuildInfo.GetGuildTabardInfo, "player")
    if ok and type(info) == "table" and info.emblemFileID then return info end
end

local function ColorOf(color)
    if type(color) == "table" and type(color.GetRGB) == "function" then
        local ok, r, g, b = pcall(color.GetRGB, color)
        if ok and type(r) == "number" then return r, g, b end
    end
end

-- Draws the guild's emblem and cloth colour on the banner; without a tabard the
-- banner shows the GuildCrown crown on the faction's colour.
local function ApplyEmblem()
    if not banner.cloth then return end
    local info = TabardInfo()
    local drawn = false
    if info and type(SetLargeGuildTabardTextures) == "function" then
        drawn = pcall(SetLargeGuildTabardTextures, "player", banner.emblem, banner.bgProbe, banner.borderProbe, info)
            and pcall(SetLargeGuildTabardTextures, "player", banner.shadow, banner.bgProbe, banner.borderProbe, info)
    end
    if info and not drawn then
        drawn = true
        for _, tex in ipairs({ banner.emblem, banner.shadow }) do
            tex:SetTexCoord(0, 1, 0, 1)
            tex:SetTexture(info.emblemFileID)
            if tex:GetTexture() == nil then drawn = false end
        end
        local r, g, b = ColorOf(info.emblemColor)
        banner.emblem:SetVertexColor(r or 1, g or 0.82, b or 0.2)
    end
    if drawn then
        banner.shadow:SetVertexColor(0, 0, 0, 0.75)
        local r, g, b = ColorOf(info.backgroundColor)
        if not r then r, g, b = banner.bgProbe:GetVertexColor() end
        banner.cloth:SetVertexColor(r or 0.5, g or 0.5, b or 0.5)
    else
        local faction = UnitFactionGroup("player")
        banner.cloth:SetVertexColor(UI.Unpack(FACTION_COLORS[faction] or FACTION_COLORS.Horde))
    end
    banner.emblem:SetShown(drawn)
    banner.shadow:SetShown(drawn)
    banner.fallback:SetShown(not drawn)
end

local function BuildBanner(parent, level)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameLevel(level)
    f:SetSize(100, 200)
    f:SetPoint("TOPLEFT", 12, 4)
    local cloth = f:CreateTexture(nil, "ARTWORK")
    cloth:SetTexture(UI.MEDIA .. "banner_cloth")
    cloth:SetAllPoints()
    local trim = f:CreateTexture(nil, "OVERLAY")
    trim:SetTexture(UI.MEDIA .. "banner_trim")
    trim:SetAllPoints()
    local fallback = f:CreateTexture(nil, "OVERLAY", nil, 1)
    fallback:SetTexture(UI.MEDIA .. "banner_emblem")
    fallback:SetAllPoints()
    local shadow = f:CreateTexture(nil, "OVERLAY", nil, 1)
    shadow:SetSize(84, 96)
    shadow:SetPoint("CENTER", f, "TOP", 2, -80)
    local emblem = f:CreateTexture(nil, "OVERLAY", nil, 2)
    emblem:SetSize(84, 96)
    emblem:SetPoint("CENTER", f, "TOP", 0, -78)
    -- SetLargeGuildTabardTextures also paints a background and a border:
    -- these hidden textures take them.
    local bgProbe = f:CreateTexture(nil, "BACKGROUND")
    bgProbe:Hide()
    local borderProbe = f:CreateTexture(nil, "BACKGROUND")
    borderProbe:Hide()
    banner.cloth, banner.fallback, banner.emblem, banner.shadow = cloth, fallback, emblem, shadow
    banner.bgProbe, banner.borderProbe = bgProbe, borderProbe
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------

local function SelectPage(key)
    if not pages[key] then key = "home" end
    currentPage = key
    for k, page in pairs(pages) do
        if k == key then
            local def = ns.Pages[k]
            if not page.built then
                page.built = true
                if def and def.Build then def.Build(page) end
            end
            page:Show()
            if def and def.OnShow then def.OnShow(page) end
        else
            page:Hide()
        end
    end
    for k, b in pairs(menuButtons) do b:SetSelected(k == key) end
    UI.PlaceArt()
end

local function MenuButton(parent, info)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SIDEBAR_W - 12, 34)
    local sel = b:CreateTexture(nil, "BACKGROUND")
    sel:SetAllPoints()
    Gradient(sel, "HORIZONTAL", 0.62, 0.08, 0.04, 0.85, 0.30, 0.04, 0.02, 0.15)
    local selBorder = UI.Border(b, 0.85, 0.25, 0.12, 0.8, 0)
    local bar = Solid(b, "ARTWORK", 1, 0.45, 0.2, 1)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(3)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture(UI.WHITE)
    hl:SetVertexColor(1, 0.85, 0.6, 0.07)
    hl:SetBlendMode("ADD")
    local icon = Glyph(b, info.glyph, 20, C.gold)
    icon:SetPoint("LEFT", 14, 0)
    local text = Text(b, 15, C.text)
    text:SetPoint("LEFT", icon, "RIGHT", 12, 0)
    text:SetText(info.label)
    -- Counter on the right (unread messages).
    local badge = CreateFrame("Frame", nil, b)
    badge:SetSize(24, 18)
    badge:SetPoint("RIGHT", -10, 0)
    local badgeBg = Solid(badge, "ARTWORK", 0.78, 0.12, 0.06, 1)
    badgeBg:SetAllPoints()
    UI.Border(badge, 1, 0.75, 0.35, 0.9, 0)
    badge.text = Text(badge, 12, { 1, 0.95, 0.85 }, nil, "OUTLINE")
    badge.text:SetPoint("CENTER", 0, 0)
    badge:Hide()
    function b:SetBadge(n)
        n = tonumber(n) or 0
        badge:SetShown(n > 0)
        badge.text:SetText(n > 99 and "99+" or tostring(n))
        badge:SetWidth(math.max(20, (badge.text:GetStringWidth() or 8) + 10))
    end
    function b:SetText(label) text:SetText(label) end
    function b:SetSelected(on)
        sel:SetShown(on)
        bar:SetShown(on)
        for _, l in ipairs(selBorder) do l:SetShown(on) end
        text:SetTextColor(UI.Unpack(on and { 1, 0.95, 0.85 } or C.text))
    end
    b:SetScript("OnClick", function()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB or 841)
        SelectPage(info.key)
    end)
    return b
end

-- Heading at the top of a page.
function UI.PageTitle(page, text)
    local heading = Text(page, 20, C.gold, UI.TITLE_FONT)
    heading:SetPoint("TOPLEFT", 4, -4)
    heading:SetText(text)
    return heading
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------

local function UpdateTitle()
    if not guildTitle then return end
    guildTitle:SetText(ns.GuildName() or Tr["Без гильдии"])
    main.voice:SetShown(IsInGuild())
    main.voice:Update()
end

-- The largest scale at which the whole width of the window is on the screen.
local function WidthFit()
    return (UIParent:GetWidth() - 10) / WIDTH
end

function ns.ScaleWheel(delta)
    if not main then return end
    local scale = math.max(0.5, math.min(1.3, WidthFit(), main:GetScale() + delta * 0.05))
    main:SetScale(scale)
    if GuildCrownDB then GuildCrownDB.uiScale = scale end
end

function ns.ResetScale()
    if GuildCrownDB then GuildCrownDB.uiScale = nil end
    if main then
        local fit = (UIParent:GetHeight() - 40) / HEIGHT
        main:SetScale(math.max(0.6, math.min(1, fit, WidthFit())))
    end
end

local function ApplyScale()
    local scale = GuildCrownDB and tonumber(GuildCrownDB.uiScale)
    if scale then main:SetScale(math.max(0.5, math.min(scale, WidthFit()))) else ns.ResetScale() end
end

local function TitleButton(parent, glyph, style, tip, body)
    local b = UI.Button(parent, 32, 32, nil, style, glyph, style == "danger" and C.text or C.gold)
    if tip then UI.Tooltip(b, tip, body) end
    return b
end

-- The faction's emblem is in the side menu; behind the pages too when the
-- player switches it on in the settings.
function ns.ArtOn()
    return GuildCrownDB ~= nil and GuildCrownDB.pageArt == true
end

function ns.SetArtOn(on)
    if GuildCrownDB then GuildCrownDB.noArt, GuildCrownDB.pageArt = nil, on or nil end
    UI.SetArt(ns.ArtOn() and ART[UnitFactionGroup("player")] or nil)
end

-- Without a guild: the search for one, the settings and what of the raids needs no guild
-- (raid/PageRaids.lua shows only those tabs).
local GUILDLESS = { raids = Tr["Рейды"], allies = Tr["Поиск гильдии"], settings = Tr["Настройки"] }
local MENU_TOP, MENU_STEP = 200 - TITLE_H + 4 - 22, 35
local function LayoutMenu()
    local y = -MENU_TOP
    for _, info in ipairs(MENU) do
        local b, shown = menuButtons[info.key], IsInGuild() or GUILDLESS[info.key] ~= nil
        b:SetShown(shown)
        b:SetText(not IsInGuild() and GUILDLESS[info.key] or info.label)
        if shown then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 6, y)
            y = y - MENU_STEP
        end
    end
end

local function BuildMain()
    main = CreateFrame("Frame", "GuildCrownMainFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    main:SetSize(WIDTH, HEIGHT)
    main:SetPoint("CENTER")
    main:SetFrameStrata("HIGH")
    main:SetToplevel(true)
    main:SetClampedToScreen(true)
    main:SetMovable(true)
    main:EnableMouse(true)
    main:EnableMouseWheel(true)
    main:SetBackdrop({
        bgFile = UI.WHITE,
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = false, edgeSize = 26,
        insets = { left = INSET, right = INSET, top = INSET, bottom = INSET },
    })
    main:SetBackdropColor(0.03, 0.025, 0.02, 0.97)
    main:SetBackdropBorderColor(0.85, 0.66, 0.42)
    tinsert(UISpecialFrames, "GuildCrownMainFrame")
    main:Hide()

    local inner = CreateFrame("Frame", nil, main)
    inner:SetPoint("TOPLEFT", INSET, -INSET)
    inner:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    inner:SetSize(WIDTH - 2 * INSET, HEIGHT - 2 * INSET)
    UI.Noise(inner, 0.08)
    local place = CreateFrame("Frame", nil, inner)
    place:SetSize(ART_SIZE, ART_SIZE)
    place:SetPoint("CENTER", inner, "CENTER", SIDEBAR_W / 2, -TITLE_H / 2)
    UI.SetArtPlace(inner, place, ART_ALPHA)
    UI.AddArt(inner)
    ns.SetArtOn(ns.ArtOn())
    local passed = 0
    inner:SetScript("OnUpdate", function(_, delta)
        passed = passed + delta
        if passed >= 0.3 then
            passed = 0
            UI.PlaceArt()
        end
    end)

    -- Title bar
    local titleBar = CreateFrame("Frame", nil, inner)
    titleBar:SetPoint("TOPLEFT")
    titleBar:SetPoint("TOPRIGHT")
    titleBar:SetHeight(TITLE_H)
    local tbg = titleBar:CreateTexture(nil, "BACKGROUND")
    tbg:SetAllPoints()
    Gradient(tbg, "VERTICAL", 0.06, 0.045, 0.03, 1, 0.13, 0.095, 0.06, 1)
    local tline = Solid(titleBar, "BORDER", C.bronze[1], C.bronze[2], C.bronze[3], 1)
    tline:SetHeight(1)
    tline:SetPoint("BOTTOMLEFT")
    tline:SetPoint("BOTTOMRIGHT")
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function() main:StartMoving() end)
    titleBar:SetScript("OnDragStop", function() main:StopMovingOrSizing() end)

    local title = Text(titleBar, 28, C.gold, UI.TITLE_FONT)
    title:SetPoint("LEFT", 124, 0)
    title:SetText("GuildCrown")
    local dash = Text(titleBar, 22, C.dim, UI.TITLE_FONT)
    dash:SetPoint("LEFT", title, "RIGHT", 10, -1)
    dash:SetText("—")
    guildTitle = Text(titleBar, 22, C.text, UI.TITLE_FONT)
    guildTitle:SetPoint("LEFT", dash, "RIGHT", 10, 0)

    local close = TitleButton(titleBar, "close", "danger")
    close:SetPoint("RIGHT", -10, 0)
    close:SetScript("OnClick", function() main:Hide() end)
    local refresh = TitleButton(titleBar, "refresh", "dark", Tr["Обновить"],
        Tr["Запросить свежий состав гильдии и сверить данные с другими игроками."])
    refresh:SetPoint("RIGHT", close, "LEFT", -6, 0)
    refresh:SetScript("OnClick", function()
        ns.Roster.Request(true)
        ns.Sync.SendHello()
    end)
    local ann = TitleButton(titleBar, "megaphone", "dark", Tr["Объявления"])
    ann:SetPoint("RIGHT", refresh, "LEFT", -6, 0)
    ann:SetScript("OnClick", function() SelectPage("announce") end)
    if ns.BugReport.URL ~= "" then
        local bug = TitleButton(titleBar, "bug", "dark", Tr["Сообщить об ошибке"],
            Tr["Ссылка на Discord автора аддона."])
        bug:SetPoint("RIGHT", ann, "LEFT", -6, 0)
        bug:SetScript("OnClick", ns.BugReport.Open)
        main.bug = bug
    end
    main.sync = ns.SyncStatus.Build(titleBar)
    main.voice = UI.VoiceButton(titleBar, 200, 32)
    main.voice:SetPoint("RIGHT", main.bug or ann, "LEFT", -6, 0)
    main.sync:SetPoint("RIGHT", main.voice, "LEFT", -14, 0)
    guildTitle:SetPoint("RIGHT", main.sync, "LEFT", -10, 0)
    guildTitle:SetJustifyH("LEFT")
    guildTitle:SetWordWrap(false)

    -- Sidebar
    local sidebar = CreateFrame("Frame", nil, inner)
    sidebar:SetPoint("TOPLEFT", 0, -TITLE_H)
    sidebar:SetPoint("BOTTOMLEFT")
    sidebar:SetWidth(SIDEBAR_W)
    local sbg = sidebar:CreateTexture(nil, "BACKGROUND")
    sbg:SetAllPoints()
    Gradient(sbg, "VERTICAL", 0.10, 0.03, 0.02, 1, 0.05, 0.035, 0.025, 1)
    local art = sidebar:CreateTexture(nil, "BACKGROUND", nil, 2)
    local side = SIDE_ART[UnitFactionGroup("player")]
    art:SetTexture(UI.MEDIA .. (side or "sidebar_art"))
    if side then
        art:SetAllPoints()
    else -- no faction yet: the flags at the bottom
        art:SetPoint("BOTTOMLEFT")
        art:SetPoint("BOTTOMRIGHT")
        art:SetHeight(SIDEBAR_W * 2)
    end
    local sline = Solid(sidebar, "BORDER", C.bronze[1], C.bronze[2], C.bronze[3], 1)
    sline:SetWidth(1)
    sline:SetPoint("TOPRIGHT")
    sline:SetPoint("BOTTOMRIGHT")
    local version = Text(sidebar, 10, C.faint)
    version:SetPoint("BOTTOMLEFT", 10, 6)
    local function ShowVersion(newer)
        version:SetText("v" .. ns.VERSION .. (newer and (Tr["  |cffffcc44есть "] .. newer .. "|r") or ""))
    end
    ShowVersion(ns.Updates.Newest())
    ns.Listen("UPDATE_KNOWN", ShowVersion)

    BuildBanner(inner, titleBar:GetFrameLevel() + 5)
    ApplyEmblem()

    for _, info in ipairs(MENU) do
        local b = MenuButton(sidebar, info)
        menuButtons[info.key] = b
        b:SetBadge(badges[info.key])
    end
    LayoutMenu()

    -- Page frames (content is built the first time a page opens)
    local contentW = WIDTH - 2 * INSET - SIDEBAR_W - 2 * PAD
    local contentH = HEIGHT - 2 * INSET - TITLE_H - 2 * PAD
    for _, info in ipairs(MENU) do
        local page = CreateFrame("Frame", nil, inner)
        page:SetPoint("TOPLEFT", SIDEBAR_W + PAD, -TITLE_H - PAD)
        page:SetSize(contentW, contentH)
        page.key, page.label, page.glyph = info.key, info.label, info.glyph
        page:Hide()
        pages[info.key] = page
    end

    main:SetScript("OnMouseWheel", function(_, delta)
        if IsControlKeyDown() then ns.ScaleWheel(delta) end
    end)
    main:SetScript("OnShow", function()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN or 839)
        ns.Roster.Request()
        UpdateTitle()
        ApplyEmblem()
    end)
    main:SetScript("OnHide", function()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE or 840)
    end)

    ApplyScale()
end

local function Refreshed()
    if main and main:IsShown() then
        UpdateTitle()
        ApplyEmblem()
        LayoutMenu()
    end
end
ns.Listen("ROSTER", Refreshed)
ns.On("PLAYER_GUILD_UPDATE", Refreshed)

-- A number on a menu item (0 hides it).
function ns.SetMenuBadge(key, n)
    badges[key] = n
    if menuButtons[key] then menuButtons[key]:SetBadge(n) end
end

function ns.OpenMain(key)
    if not main then BuildMain() end
    LayoutMenu()
    main:Show()
    if not IsInGuild() and not GUILDLESS[key or currentPage or ""] then key = "allies" end
    SelectPage(key or currentPage or "home")
    ns.ScheduleForm.Ask()
    ns.Allies.AskConsent()
end

function ns.ToggleMain()
    if main and main:IsShown() then
        main:Hide()
    else
        ns.OpenMain()
    end
end

function ns.IsPageShown(key)
    return main and main:IsShown() and currentPage == key
end

---------------------------------------------------------------------------
-- Slash sub-commands: /gcrown mobs, /gcrown move, /gcrown discord, /gcrown sync, /gcrown synctest <text>, /gcrown traffic, /gcrown reset
---------------------------------------------------------------------------

-- What the sync sent and received since login; "before" is the size without compression.
local function PrintTraffic()
    local wire = ns.Wire
    local function Side(title, side)
        local kinds, sum = {}, { parts = 0, bytes = 0, raw = 0 }
        for kind, row in pairs(side) do
            kinds[#kinds + 1] = kind
            for k in pairs(sum) do sum[k] = sum[k] + row[k] end
        end
        table.sort(kinds, function(a, b) return side[a].bytes > side[b].bytes end)
        ns.Print((Tr["%s: %.1f КБ (без сжатия %.1f КБ), частей: %d"]):format(title, sum.bytes / 1024, sum.raw / 1024, sum.parts))
        for _, kind in ipairs(kinds) do
            local row = side[kind]
            ns.Print((Tr["  %s x%d: %.1f КБ (без сжатия %.1f КБ), частей: %d"]):format(kind, row.n, row.bytes / 1024, row.raw / 1024, row.parts))
        end
    end
    Side(Tr["отправлено"], wire.traffic.out)
    Side(Tr["получено"], wire.traffic.got)
    ns.Print((Tr["сжатие: %s, ждут отправки: %d, повторов: %d"]):format(
        wire.CanCompress() and Tr["работает"] or Tr["недоступно"], #wire.held, wire.traffic.retried))
end

function ns.SlashCommand(input)
    if input and input:lower():match("^%s*blocked") then
        local log = GuildCrownSync and GuildCrownSync.blocked or {}
        if #log == 0 then ns.Print(Tr["заблокированных действий не было."]) end
        for _, e in ipairs(log) do
            ns.Print(("%s %s: %s %s%s"):format(e.at, e.kind, e.addon or "GuildCrown", e.fn, e.combat and Tr[" (в бою)"] or ""))
        end
        return true
    end
    local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "api" then
        ns.ApiProbe()
        return true
    end
    if cmd == "discord" then
        ns.DiscordProbe(rest:lower())
        return true
    end
    if cmd == "scene" then
        ns.SceneCommand()
        return true
    end
    if cmd == "realm" then
        local R, A = ns.Realm, ns.Allies
        ns.Print((Tr["канал %s: %s, гильдий в каталоге: %d, за нашу гильдию говорит: %s"]):format(R.ChannelName() or "?", R.State(), #R.Guilds(),
            IsInGuild() and A.Speaker() or Tr["никто"]))
        return true
    end
    if cmd == "mobs" then
        ns.MobWatch.SetOn(not ns.MobWatch.IsOn())
        ns.Print(ns.MobWatch.IsOn() and Tr["окно мобов включено."] or Tr["окно мобов выключено."])
        return true
    end
    if cmd == "move" then
        local ok, err = ns.BossAlerts.Move()
        if not ok then ns.Print(err) end
        return true
    end
    if cmd == "bug" then
        ns.BugReport.Open()
        return true
    end
    if cmd == "recipes" then
        ns.Professions.Report()
        return true
    end
    if cmd == "loot" then
        ns.Loot.OpenLooter()
        return true
    end
    if cmd == "roll" then
        ns.Roll.OpenWindow(rest)
        return true
    end
    if cmd == "sync" then
        local peers = {}
        for name, p in pairs(ns.Sync.peers) do peers[#peers + 1] = name .. " (" .. p.ver .. ")" end
        table.sort(peers)
        ns.Print((Tr["версия %s, с аддоном онлайн: %d%s"]):format(ns.VERSION, #peers,
            #peers > 0 and (" — " .. table.concat(peers, ", ")) or ""))
        local last = ns.Sync.lastSync
        if last then
            ns.Print((Tr["последняя сверка с %s: получено %d, отправлено %d"]):format(last.with, last.got or 0, last.sent or 0))
        end
        local n = 0
        for _, data, rec in ns.Sync.Each("test") do
            n = n + 1
            ns.Print((Tr["  тест: «%s» от %s"]):format(tostring(data.text), rec.a))
        end
        if n == 0 then ns.Print(Tr["  тестовых записей нет"]) end
        return true
    elseif cmd == "traffic" then
        PrintTraffic()
        return true
    elseif cmd == "synctest" then
        if rest == "" then
            ns.Print(Tr["напишите текст: /gcrown synctest привет"])
            return true
        end
        local ok, err = ns.Sync.Put("test", "note-" .. (ns.PlayerName() or "?"), { text = rest:sub(1, 120) })
        ns.Print(ok and Tr["тестовая запись отправлена гильдии"] or (Tr["не получилось: "] .. tostring(err)))
        return true
    elseif cmd == "lang" then
        if rest ~= "auto" and rest ~= "ru" and rest ~= "en" then
            ns.Print(Tr["языки: /gcrown lang auto, ru или en"])
            return true
        end
        ns.SetLanguage(rest)
        ns.Print(Tr["язык сменится после перезагрузки интерфейса: /reload"])
        return true
    elseif cmd == "reset" then
        ns.ResetScale()
        ns.Print(Tr["масштаб окна сброшен"])
        return true
    end
    return false
end
