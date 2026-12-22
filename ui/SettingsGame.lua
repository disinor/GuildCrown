-- GuildCrown: "Настройки" > "Ранги игры": overview of the game's own rank
-- rights. Read-only: the game lets only its own guild window change ranks and
-- guild bank access (see core/GuildControl.lua).

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local G = ns.GuildControl

local S = {}
ns.SettingsGame = S

local LABEL_W = 250
local R = { rows = {} }

local function RankRow(i)
    local row = R.rows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, R.panel)
    UI.StripeRow(row, i)
    row.label = Text(row, 13, C.text)
    row.label:SetPoint("LEFT", 8, 0)
    row.label:SetWidth(LABEL_W - 12)
    row.cells = {}
    for order = 1, G.MAX_RANKS do
        local cell = UI.Check(row, 18)
        cell:SetLocked(true)
        cell:SetPoint("CENTER", row, "LEFT", LABEL_W + 4 + (order - 1) * R.cellW + R.cellW / 2, 0)
        row.cells[order] = cell
    end
    R.rows[i] = row
    return row
end

function S.UpdateRanks()
    if not R.panel then return end
    local n = G.NumRanks()
    local loaded = n > 0 and G.flagCount > 0
    local flags = loaded and G.FlagList(G.flagCount) or {}

    for order = 1, G.MAX_RANKS do
        local h = R.headers[order]
        local r = G.Rank(order)
        h:SetShown(loaded and order <= n and r ~= nil)
        if r then h:SetText(r.name ~= "" and r.name or (Tr["Ранг "] .. order)) end
    end

    local rowH = math.max(18, math.min(28, math.floor(R.avail / math.max(1, #flags))))
    for i, info in ipairs(flags) do
        local row = RankRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 8, -80 - (i - 1) * rowH)
        row:SetPoint("TOPRIGHT", -8, -80 - (i - 1) * rowH)
        row:SetHeight(rowH - 2)
        row.label:SetText(info.label)
        row:Show()
        for order = 1, G.MAX_RANKS do
            local cell = row.cells[order]
            local r = G.Rank(order)
            cell:SetShown(order <= n and r ~= nil)
            if r then cell:SetChecked(order == 1 or r.flags[info.index]) end
        end
    end
    for i = #flags + 1, #R.rows do R.rows[i]:Hide() end

    if not IsInGuild() then
        R.status:SetText(Tr["Персонаж не состоит в гильдии."])
    elseif not G.Available() then
        R.status:SetText(Tr["Этот клиент игры не даёт аддонам читать права рангов."])
    elseif not loaded then
        R.status:SetText(Tr["Игра ещё не прислала права рангов. Откройте вкладку через несколько секунд."])
    else
        R.status:SetText(Tr["Только просмотр: игра разрешает менять ранги, их права и доступ к банку гильдии "]
            .. Tr["лишь в своём окне гильдии. Аддонам это запрещено."])
    end
end

function S.BuildRanks(frame)
    local w, h = frame:GetWidth(), frame:GetHeight()
    local p = UI.Panel(frame, w, h - 34)
    p:SetPoint("TOPLEFT", 0, -34)
    UI.PanelHeader(p, "shield", Tr["Ранги игры"])
    local note = Text(p, 11, C.dim)
    note:SetPoint("TOPRIGHT", -12, -14)
    note:SetJustifyH("RIGHT")
    note:SetText(Tr["Права рангов в самой игре."])
    R.panel = p
    R.cellW = math.floor((w - 24 - LABEL_W) / G.MAX_RANKS)
    R.avail = p:GetHeight() - 80 - 96

    R.headers = {}
    for order = 1, G.MAX_RANKS do
        local t = Text(p, 11, C.gold)
        t:SetPoint("TOP", p, "TOPLEFT", 12 + LABEL_W + (order - 1) * R.cellW + R.cellW / 2, -42)
        t:SetSize(R.cellW - 2, 32)
        t:SetJustifyH("CENTER")
        t:SetJustifyV("MIDDLE")
        t:SetWordWrap(true)
        R.headers[order] = t
    end

    R.status = Text(p, 12, C.dim)
    R.status:SetPoint("BOTTOMLEFT", 12, 48)
    R.status:SetPoint("RIGHT", -12, 0)
    R.status:SetWordWrap(true)

    local open = UI.Button(p, 300, 28, Tr["Открыть окно гильдии игры"], "gold", "shield", C.gold)
    open:SetPoint("BOTTOMLEFT", 12, 12)
    open:SetScript("OnClick", function()
        if not G.OpenGameWindow() then
            R.status:SetText(Tr["Не удалось открыть окно гильдии: откройте его клавишей J или через меню."])
        end
    end)
    UI.Tooltip(open, Tr["Окно гильдии игры"],
        Tr["Ранги, их права и доступ к банку гильдии глава гильдии меняет там: «Управление гильдией»."])
end

function S.Reload()
    G.Load()
    S.UpdateRanks()
end
