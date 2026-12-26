-- GuildCrown: "Настройки" page — rank rights (edited by the guild master),
-- sync status and window options.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local LABEL_W = 250
local ROW_H = 20
local MAX_RANKS = 10

local view = { draft = {}, dirty = false }

local function LoadDraft()
    view.draft = {}
    for r = 0, MAX_RANKS - 1 do view.draft[r] = ns.Perms.Mask(r) end
    view.dirty = false
end

local function DraftHas(rankIndex, key)
    if rankIndex == 0 then return true end
    local bit = ns.Perms.BIT[key]
    return math.floor((view.draft[rankIndex] or 0) / bit) % 2 == 1
end

local function SetDraft(rankIndex, key, on)
    local bit = ns.Perms.BIT[key]
    local mask = view.draft[rankIndex] or 0
    local has = math.floor(mask / bit) % 2 == 1
    if on and not has then mask = mask + bit elseif not on and has then mask = mask - bit end
    view.draft[rankIndex] = mask
    view.dirty = true
end

---------------------------------------------------------------------------
-- Rights matrix
---------------------------------------------------------------------------

local function UpdateMatrix()
    if not view.matrix then return end
    local numRanks = math.min(MAX_RANKS, IsInGuild() and ns.Roster.NumRanks() or 0)
    local canEdit = ns.Perms.CanEditTable()
    local cellW = view.cellW
    for r = 0, MAX_RANKS - 1 do
        local header = view.rankHeaders[r]
        local shown = r < numRanks
        header:SetShown(shown)
        if shown then header:SetText(ns.Roster.RankName(r)) end
        for _, perm in ipairs(ns.Perms.LIST) do
            local cell = view.cells[r][perm.key]
            cell:SetShown(shown)
            if shown then
                cell:SetChecked(DraftHas(r, perm.key))
                cell:SetLocked(r == 0 or not canEdit)
            end
        end
    end
    view.myRow:ClearAllPoints()
    local myRank = ns.Roster.RankIndex(ns.PlayerName())
    if myRank and myRank < numRanks then
        view.myRow:SetPoint("TOP", view.rankHeaders[myRank], "TOP", 0, 4)
        view.myRow:SetPoint("BOTTOM", view.cells[myRank][ns.Perms.LIST[#ns.Perms.LIST].key], "BOTTOM", 0, -4)
        view.myRow:SetWidth(cellW - 2)
        view.myRow:Show()
    else
        view.myRow:Hide()
    end

    view.save:SetShown(canEdit)
    view.cancel:SetShown(canEdit)
    -- The defaults can be saved as they are, too.
    local none = canEdit and not ns.Perms.Source()
    view.save:SetActive(view.dirty or none)
    view.copy:SetShown(canEdit and ns.Perms.InfoLine() ~= nil)
    view.copy:SetActive(not view.dirty)
    view.cancel:SetActive(view.dirty)
    local from = ns.Perms.Source()
    local source = from == "info" and Tr["Действуют права из информации о гильдии."]
        or from == "kept" and Tr["Действуют последние сохранённые права."]
        or Tr["Действуют права по умолчанию: всё могут глава гильдии и следующий за ним ранг (кроме союзов: их решает глава)."]
    if not IsInGuild() then
        view.status:SetText(Tr["Персонаж не состоит в гильдии."])
    elseif view.message then
        view.status:SetText(view.message)
    elseif none and not view.dirty then
        view.status:SetText(source .. Tr[" Нажмите «Сохранить права», чтобы их закрепить."])
    elseif canEdit then
        view.status:SetText(source .. Tr[" Отметьте права и нажмите «Сохранить»."])
    else
        view.status:SetText(source .. Tr[" Изменять их может только глава гильдии."])
    end
end

local function BuildMatrix(page)
    local w = page:GetWidth()
    local p = UI.Panel(page, w, 70 + 40 + #ns.Perms.LIST * ROW_H + 50)
    p:SetPoint("TOPLEFT", 0, -34)
    UI.PanelHeader(p, "crown", Tr["Права по рангам"])
    local note = Text(p, 11, C.dim)
    note:SetPoint("TOPRIGHT", -12, -14)
    note:SetJustifyH("RIGHT")
    note:SetText(Tr["Ваш ранг подсвечен. Глава гильдии может всё."])

    view.cellW = math.floor((w - 24 - LABEL_W) / MAX_RANKS)
    local cellW = view.cellW
    local x0 = 12 + LABEL_W

    view.myRow = UI.Solid(p, "BACKGROUND", 1, 0.8, 0.3, 0.07, 2)

    view.rankHeaders = {}
    for r = 0, MAX_RANKS - 1 do
        local h = Text(p, 11, C.gold)
        h:SetPoint("TOP", p, "TOPLEFT", x0 + r * cellW + cellW / 2, -46)
        h:SetWidth(cellW - 4)
        h:SetHeight(28)
        h:SetJustifyH("CENTER")
        h:SetJustifyV("MIDDLE")
        h:SetWordWrap(true)
        view.rankHeaders[r] = h
    end

    view.cells = {}
    for r = 0, MAX_RANKS - 1 do view.cells[r] = {} end
    for i, perm in ipairs(ns.Perms.LIST) do
        local y = -80 - (i - 1) * ROW_H
        local row = CreateFrame("Frame", nil, p)
        row:SetPoint("TOPLEFT", 8, y)
        row:SetPoint("TOPRIGHT", -8, y)
        row:SetHeight(ROW_H - 2)
        UI.StripeRow(row, i)
        local label = Text(row, 13, C.text)
        label:SetPoint("LEFT", 8, 0)
        label:SetWidth(LABEL_W - 12)
        label:SetText(perm.label)
        for r = 0, MAX_RANKS - 1 do
            local cell = UI.Check(row, 18, function(checked)
                SetDraft(r, perm.key, checked)
                view.message = nil
                UpdateMatrix()
            end)
            cell:SetPoint("CENTER", row, "LEFT", x0 - 8 + r * cellW + cellW / 2, 0)
            view.cells[r][perm.key] = cell
        end
    end

    view.save = UI.Button(p, 170, 28, Tr["Сохранить права"], "green", "check")
    view.save:SetPoint("BOTTOMLEFT", 12, 12)
    view.save:SetScript("OnClick", function()
        local ok, err = ns.Perms.Save(view.draft)
        view.message = ok and Tr["Права сохранены у вас. Игроки с GuildCrown получат их, как только окажутся в сети вместе с вами."] or err
        if ok then LoadDraft() end
        UpdateMatrix()
    end)
    view.cancel = UI.Button(p, 170, 28, Tr["Отменить изменения"], "dark", "close")
    view.cancel:SetPoint("LEFT", view.save, "RIGHT", 8, 0)
    view.cancel:SetScript("OnClick", function()
        LoadDraft()
        view.message = nil
        UpdateMatrix()
    end)
    view.copy = UI.Button(p, 210, 28, Tr["Строка для инфо гильдии"], "dark", "shield", C.gold)
    view.copy:SetPoint("LEFT", view.cancel, "RIGHT", 8, 0)
    view.copy:SetScript("OnClick", function()
        local line = ns.Perms.InfoLine()
        if line then UI.CopyWindow(Tr["Права для информации о гильдии"], line) end
    end)
    UI.Tooltip(view.copy, Tr["Строка для информации о гильдии"], Tr["Необязательно. Скопируйте строку и сами вставьте её в «Информацию о гильдии» "]
        .. Tr["в окне игры: тогда права узнают все, даже когда вас нет в сети. Старую строку [GuildCrown...] замените новой. "]
        .. Tr["Аддон не может сделать это сам: игра запрещает."])
    view.status = Text(p, 12, C.dim)
    view.status:SetPoint("BOTTOMLEFT", 12, 50)
    view.status:SetPoint("RIGHT", -12, 0)
    view.status:SetWordWrap(true)
    view.matrix = p
    return p
end

---------------------------------------------------------------------------
-- Sync and window panels
---------------------------------------------------------------------------

local function UpdateSync()
    if not view.syncText then return end
    local lines = {
        (Tr["Версия аддона: |cffeee4cc%s|r"]):format(ns.VERSION),
        Tr["У кого есть аддон: Статистика > Аддон."],
    }
    local last = ns.Sync.lastSync
    if last then
        lines[#lines + 1] = (Tr["Последняя сверка: с %s, %s"]):format(last.with, date("%H:%M", last.at))
    else
        lines[#lines + 1] = Tr["Сверок пока не было: другие копии аддона не отвечали."]
    end
    view.syncText:SetText(table.concat(lines, "\n"))
end

local function BuildSyncPanel(page, y, w, h)
    local p = UI.Panel(page, w, h)
    p:SetPoint("TOPLEFT", 0, y)
    UI.PanelHeader(p, "refresh", Tr["Синхронизация"])
    view.syncText = Text(p, 13, C.dim)
    view.syncText:SetPoint("TOPLEFT", 14, -48)
    view.syncText:SetPoint("RIGHT", -14, 0)
    view.syncText:SetWordWrap(true)
    view.syncText:SetSpacing(6)
    local b = UI.Button(p, 170, 26, Tr["Сверить сейчас"], "dark", "refresh", C.gold)
    b:SetPoint("BOTTOMLEFT", 12, 12)
    b:SetScript("OnClick", function()
        ns.Roster.Request(true)
        ns.Sync.SendHello()
    end)
    UI.Tooltip(b, Tr["Сверить сейчас"], Tr["Спросить у игроков с аддоном, нет ли у них более свежих данных."])
    local carry = UI.Toggle(p, ns.Allies.CarryOn(), function(on) ns.Allies.SetCarry(on) end)
    carry:SetPoint("TOPRIGHT", -12, -9)
    local carryLabel = Text(p, 13, C.text)
    carryLabel:SetPoint("RIGHT", carry, "LEFT", -8, 0)
    carryLabel:SetText(Tr["Помогать гильдии со связью"])
    UI.Tooltip(carry, Tr["Помогать гильдии со связью"], Tr["Когда никого из послов нет в сети, ваш аддон может сам передавать другим гильдиям карточку вашей гильдии, предложения союза и заявки на вступление. Делать ничего не нужно. В каталоге вашего имени не будет, но другие аддоны его получают."])
    view.carry = carry
    local auto = UI.Toggle(p, ns.AutoInspect.IsOn(), function(on) ns.AutoInspect.SetOn(on) end)
    auto:SetPoint("BOTTOMRIGHT", -12, 14)
    local autoLabel = Text(p, 13, C.text)
    autoLabel:SetPoint("RIGHT", auto, "LEFT", -8, 0)
    autoLabel:SetText(Tr["Автоосмотр согильдейцев"])
    UI.Tooltip(auto, Tr["Автоосмотр"], Tr["Вне боя осматривать согильдейцев рядом, чтобы узнать ГС тех, у кого нет аддона: "]
        .. Tr["цель, игрок под курсором, группа, рейд и видимые индикаторы здоровья. Каждого не чаще раза в 3 часа. Результат виден всей гильдии."])
end

local function BuildWindowPanel(page, x, y, w, h)
    local p = UI.Panel(page, w, h)
    p:SetPoint("TOPLEFT", x, y)
    UI.PanelHeader(p, "gear", Tr["Окно"])
    local t = Text(p, 13, C.dim)
    t:SetPoint("TOPLEFT", 14, -48)
    t:SetPoint("RIGHT", -14, 0)
    t:SetWordWrap(true)
    t:SetSpacing(6)
    t:SetText(Tr["Масштаб: Ctrl + колесо мыши над окном.\nПеретаскивайте окно за заголовок.\nКоманды: /gcrown, /grecruit."])
    local b = UI.Button(p, 170, 26, Tr["Сбросить масштаб"], "dark", "refresh", C.gold)
    b:SetPoint("BOTTOMLEFT", 12, 12)
    b:SetScript("OnClick", function() ns.ResetScale() end)
    local lang = UI.Dropdown(p, 126, 26, function(v)
        ns.SetLanguage(v)
        UI.Confirm(Tr["Перезагрузить интерфейс, чтобы сменить язык аддона?"], Tr["Перезагрузить"], function() ReloadUI() end)
    end)
    lang:SetPoint("BOTTOMRIGHT", -12, 12)
    lang:SetItems({ { value = "auto", text = Tr["Как в игре"] }, { value = "ru", text = "Русский" }, { value = "en", text = "English" } })
    lang:SetValue(ns.LanguageChoice())
    UI.Tooltip(lang, Tr["Язык / Language"],
        Tr["Язык аддона. «Как в игре»: русский в русском клиенте, английский в остальных. Меняется после перезагрузки интерфейса."])
    local art = UI.Toggle(p, ns.ArtOn(), function(on) ns.SetArtOn(on) end)
    art:SetPoint("TOPRIGHT", -12, -9)
    local label = Text(p, 13, C.text)
    label:SetPoint("RIGHT", art, "LEFT", -8, 0)
    label:SetText(Tr["Эмблема за страницами"])
    UI.Tooltip(art, Tr["Эмблема за страницами"], Tr["Бледный рисунок вашей фракции за таблицами, вдобавок к боковому меню."])
    view.artToggle = art
end

---------------------------------------------------------------------------
-- Sub-pages: GuildCrown rights / game ranks / guild bank
---------------------------------------------------------------------------

local TABS = {
    { key = "addon", label = Tr["Права GuildCrown"] },
    { key = "whisper", label = Tr["Автошёпот"] },
    { key = "ranks", label = Tr["Ранги игры"] },
    { key = "about", label = Tr["Об аддоне"] },
}

local function ShowTab(key)
    view.tab = key
    for _, info in ipairs(TABS) do
        view.subs[info.key]:SetShown(info.key == key)
        local b = view.tabButtons[info.key]
        b.sel:SetShown(info.key == key)
        b.text:SetTextColor(UI.Unpack(info.key == key and C.gold or C.text))
    end
    if key == "addon" then
        UpdateMatrix()
        UpdateSync()
    elseif key == "whisper" then
        ns.SettingsWhisper.Update()
    elseif key == "ranks" then
        ns.SettingsGame.Reload()
    end
end

local function BuildTabs(page)
    view.subs, view.tabButtons = {}, {}
    local x = 0
    for i = #TABS, 1, -1 do
        local info = TABS[i]
        local sub = CreateFrame("Frame", nil, page)
        sub:SetPoint("TOPLEFT")
        sub:SetSize(page:GetWidth(), page:GetHeight())
        sub:Hide()
        view.subs[info.key] = sub
        local b = UI.Button(page, 150, 26, info.label, "dark")
        b:SetPoint("TOPRIGHT", -x, -2)
        b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.22)
        b.sel:SetPoint("TOPLEFT", 2, -2)
        b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
        b:SetScript("OnClick", function() ShowTab(info.key) end)
        view.tabButtons[info.key] = b
        x = x + 156
    end
end

local function BuildAddonTab(page)
        LoadDraft()
        local matrix = BuildMatrix(page)
        local y = -34 - matrix:GetHeight() - 8
        local h = page:GetHeight() + y
        local w = page:GetWidth()
        local leftW = math.floor((w - 8) * 0.6)
        BuildSyncPanel(page, y, leftW, h)
        BuildWindowPanel(page, leftW + 8, y, w - leftW - 8, h)
end

ns.Pages.settings = {
    Build = function(page)
        UI.PageTitle(page, Tr["Настройки"])
        BuildTabs(page)
        BuildAddonTab(view.subs.addon)
        ns.SettingsWhisper.Build(view.subs.whisper)
        ns.SettingsGame.BuildRanks(view.subs.ranks)
        ns.SettingsAbout.Build(view.subs.about)
        ShowTab("addon")
    end,
    OnShow = function()
        if not view.dirty then LoadDraft() end
        view.message = nil
        ShowTab(view.tab or "addon")
    end,
}

local function GameChanged()
    if ns.IsPageShown("settings") and view.tab == "ranks" then ns.SettingsGame.Reload() end
end
ns.Listen("GUILD_RANKS", GameChanged)

ns.Listen("PERMS", function()
    if not view.dirty then LoadDraft() end
    if ns.IsPageShown("settings") then UpdateMatrix() end
end)
ns.Listen("ROSTER", function()
    if ns.IsPageShown("settings") then
        UpdateMatrix()
        UpdateSync()
    end
end)
ns.Listen("PEERS", function()
    if ns.IsPageShown("settings") then UpdateSync() end
end)

ns.PageSettingsView = view -- for debugging
