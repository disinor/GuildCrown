-- GuildCrown: "Статистика" > "Аддон": who has the addon (offline players too)
-- and the whisper with the link and how to install it.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local A = ns.AddonUsers

local V = { filter = "all" }
ns.StatsAddon = V

local ROW_H = 22
local COLS = {
    { Tr["Игрок"], 6, 170 }, { Tr["Ур."], 182, 28 }, { Tr["Ранг"], 216, 120 }, { Tr["В игре"], 342, 100 },
    { Tr["Аддон"], 448, 160 }, { Tr["Ссылка"], 614, 130 },
}

local function Status(ok, text)
    V.status:SetText(text or "")
    V.status:SetTextColor(UI.Unpack(ok and C.green or C.red))
end

local function OpenMenu(m)
    local can, why = A.CanGet(m.name, true)
    UI.ContextMenu(m.name, {
        { text = Tr["Написать в ЛС"], func = function() ns.GuildActions.Whisper(m) end },
        { text = can and Tr["Отправить ссылку на аддон"] or (Tr["Отправить ссылку: "] .. why),
            disabled = not can or not A.CanSend(),
            func = function()
                local ok, err = A.Send({ m.name }, true)
                Status(ok, ok and Tr["Ссылка отправляется."] or err)
            end },
    })
end

local function FillRow(row, item)
    local m, c = item.m, row.cells
    local color = UI.ClassColor(m.classFile)
    c[1]:SetText(m.name .. ns.Officer.Mark(m.name))
    c[1]:SetTextColor(UI.Unpack(color))
    c[2]:SetText(m.level)
    c[3]:SetText(m.rank)
    c[4]:SetText(m.online and Tr["|cff59eb4dв сети|r"] or m.lastOnlineText or "")
    if item.state == "online" then
        c[5]:SetText(Tr["|cff59eb4dвключён|r "] .. (item.ver or ""))
    elseif item.state == "silent" then
        c[5]:SetText(Tr["|cffff8c33не отвечает|r "] .. (item.ver or ""))
    elseif item.state then
        c[5]:SetText((Tr["|cffffcc2eесть|r %s"]):format(item.ver or (Tr["с "] .. date("%d.%m", item.at))))
    else
        c[5]:SetText(Tr["|cfff24030нет|r"])
    end
    local log, got = ns.Whisper.Log(m.name), ns.Sync.Get(A.SENT, m.name)
    c[6]:SetText(log and log.out and not item.state and Tr["просил не писать"]
        or got and (Tr["отправлена "] .. date("%d.%m", got.at)) or "")
end

function V.Update()
    if not V.list then return end
    local n = A.Counts()
    local function Of(a, b) return (Tr["%d |cffa39780из %d|r"]):format(a, b) end
    V.cards.online:SetText(Of(n.usersOnline, n.online))
    V.cards.all:SetText(Of(n.users, n.total))
    V.cards.without:SetText(Of(n.total - n.users, n.total))

    local items = {}
    V.members:Refresh()
    for _, m in ipairs(ns.Roster.list) do
        local state, ver, at = A.State(m.name)
        if (V.filter == "all" or (V.filter == "with") == (state ~= nil))
            and (m.online or not V.online.checked) and V.members:Match(m) then
            items[#items + 1] = { name = m.name, m = m, state = state, ver = ver, at = at }
        end
    end
    table.sort(items, function(a, b)
        if a.m.online ~= b.m.online then return a.m.online end
        if (a.state ~= nil) ~= (b.state ~= nil) then return a.state ~= nil end
        return a.m.name < b.m.name
    end)
    items = V.search:Filter(items)
    V.list:SetItems(items)
    V.empty:SetShown(#items == 0)
    V.shown:SetText((Tr["Показано: %d"]):format(#items))
    for key, b in pairs(V.filters) do b.sel:SetShown(key == V.filter) end

    local can = A.CanSend()
    V.link:SetShown(can)
    if not can then return end
    local cfg = A.Config()
    if not V.dirty then
        V.url:SetText(cfg.url)
        V.text:SetText(cfg.text)
        V.auto:SetChecked(cfg.auto)
    end
    V.save:SetActive(V.dirty and true or false)
    local waiting, targets = A.Waiting(), #A.Targets()
    V.send:SetLabel(waiting > 0 and (Tr["В очереди: %d"]):format(waiting) or (Tr["Отправить всем в сети (%d)"]):format(targets))
    V.send:SetActive(waiting == 0 and targets > 0 and cfg.url ~= "" and not V.dirty)
    V.sender:SetText(cfg.auto and not ns.Whisper.ActiveSender()
        and Tr["Новичкам сейчас никто не отправит: включите Настройки > Автошёпот."] or "")
end

function V.Build(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, -38)
    f:SetSize(w, h - 38)
    V.frame = f

    V.cards = {}
    local cw = math.floor((w - 16) / 3)
    for i, c in ipairs({
        { "online", Tr["Сейчас в сети с аддоном"], Tr["Сколько игроков из тех, кто в игре, запустили GuildCrown (включая вас)."] },
        { "all", Tr["С аддоном во всей гильдии"], Tr["Вместе с теми, кто не в сети: у кого GuildCrown хоть раз запускался. Список пополняется, когда игроки заходят в игру."] },
        { "without", Tr["Без аддона"], Tr["Игроки, у которых GuildCrown ещё ни разу не видели."] },
    }) do
        local p = UI.Panel(f, cw, 62)
        p:SetPoint("TOPLEFT", (i - 1) * (cw + 8), 0)
        local value = Text(p, 22, C.gold, UI.TITLE_FONT)
        value:SetPoint("TOPLEFT", 12, -8)
        local label = Text(p, 11, C.dim)
        label:SetPoint("BOTTOMLEFT", 12, 9)
        label:SetText(c[2])
        p:EnableMouse(true)
        UI.Tooltip(p, c[2], c[3])
        V.cards[c[1]] = value
    end

    local linkH = 146
    V.members = UI.MemberFilter(f, function()
        V.list.offset = 0
        V.Update()
    end)
    V.members:SetPoint("TOPLEFT", 0, -70)
    local top = 102
    local lh = h - 38 - top - linkH - 8
    local lp = UI.Panel(f, w, lh)
    lp:SetPoint("TOPLEFT", 0, -top)
    V.filters = {}
    local x = 8
    for _, t in ipairs({ { "all", Tr["Все"] }, { "with", Tr["С аддоном"] }, { "without", Tr["Без аддона"] } }) do
        local b = UI.Button(lp, 110, 22, t[2], "dark")
        b:SetPoint("TOPLEFT", x, -8)
        b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.22)
        b.sel:SetPoint("TOPLEFT", 2, -2)
        b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
        b:SetScript("OnClick", function()
            V.filter = t[1]
            V.list.offset = 0
            V.Update()
        end)
        V.filters[t[1]] = b
        x = x + 116
    end
    V.online = UI.Check(lp, 18, function() V.Update() end)
    V.online:SetPoint("TOPLEFT", x + 8, -10)
    local ol = Text(lp, 13, C.text)
    ol:SetPoint("LEFT", V.online, "RIGHT", 8, 0)
    ol:SetText(Tr["Только в сети"])
    V.search = UI.NameSearch(lp, 150, 22, function() V.list.offset = 0 V.Update() end)
    V.search:SetPoint("TOPRIGHT", -120, -8)
    V.shown = Text(lp, 11, C.dim)
    V.shown:SetPoint("TOPRIGHT", -12, -14)
    for _, c in ipairs(COLS) do
        local t = Text(lp, 11, C.gold)
        t:SetPoint("TOPLEFT", 6 + c[2], -38)
        t:SetText(c[1])
    end
    V.list = UI.ScrollList(lp, math.max(3, math.floor((lh - 62) / ROW_H)), ROW_H, function(row)
        row.cells = {}
        for i, c in ipairs(COLS) do
            local t = Text(row, 12, i == 1 and C.text or C.dim)
            t:SetPoint("LEFT", c[2], 0)
            t:SetWidth(c[3])
            t:SetWordWrap(false)
            row.cells[i] = t
        end
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" and self.item then OpenMenu(self.item.m) end
        end)
        UI.Tooltip(row, function(self) return self.item and self.item.m.name end, function(self)
            local state = self.item and self.item.state
            local what = state == "online" and Tr["Аддон включён и отвечает."]
                or state == "silent" and Tr["Игрок в сети, аддон у него был, но сейчас не отвечает: выключен, удалён или сломался."]
                or state and Tr["Аддон у игрока есть, но сейчас игрок не в сети или только что зашёл."]
                or Tr["GuildCrown у этого игрока ещё ни разу не видели."]
            return what .. Tr["\n|cff999999Правый клик — написать в ЛС или отправить ссылку на аддон.|r"]
        end)
    end, FillRow)
    V.list:SetPoint("TOPLEFT", 6, -54)
    V.list:SetPoint("RIGHT", -6, 0)
    V.empty = UI.EmptyText(lp, Tr["Таких игроков нет."], -58)

    local p = UI.Panel(f, w, linkH)
    p:SetPoint("TOPLEFT", 0, -top - lh - 8)
    V.link = p
    local function Label(y, text)
        local t = Text(p, 13, C.dim)
        t:SetPoint("TOPLEFT", 14, y - 5)
        t:SetText(text)
    end
    local function Dirty(_, user)
        if not user then return end
        V.dirty = true
        V.save:SetActive(true)
        V.send:SetActive(false)
    end
    Label(-10, Tr["Ссылка"])
    V.url = UI.EditBox(p, w - 112, 26, Tr["где лежит аддон, например приглашение в голосовой чат гильдии"])
    V.url:SetPoint("TOPLEFT", 100, -10)
    V.url:HookScript("OnTextChanged", Dirty)
    UI.Tooltip(V.url, Tr["Ссылка"], Tr["В чате игры ссылку нельзя нажать, её перепечатывают вручную: чем она короче, тем лучше."])
    Label(-42, Tr["Пояснение"])
    V.text = UI.EditBox(p, w - 112, 26, Tr["как поставить аддон"])
    V.text:SetPoint("TOPLEFT", 100, -42)
    V.text:SetMaxLetters(A.TEXT_MAX)
    V.text:HookScript("OnTextChanged", Dirty)
    V.auto = UI.Check(p, 18, function() Dirty(nil, true) end)
    V.auto:SetPoint("TOPLEFT", 14, -78)
    local al = Text(p, 13, C.text)
    al:SetPoint("LEFT", V.auto, "RIGHT", 8, 0)
    al:SetText(Tr["Сразу писать новичкам без аддона"])
    V.sender = Text(p, 11, C.red)
    V.sender:SetPoint("LEFT", al, "RIGHT", 12, 0)
    V.save = UI.Button(p, 130, 28, Tr["Сохранить"], "green", "check")
    V.save:SetPoint("TOPLEFT", 12, -108)
    V.save:SetScript("OnClick", function()
        local ok, err = A.SaveConfig(V.url:GetText(), V.text:GetText(), V.auto.checked)
        if ok then V.dirty = nil end
        Status(ok, ok and Tr["Сохранено для всей гильдии."] or err)
        V.Update()
    end)
    V.send = UI.Button(p, 230, 28, Tr["Отправить всем в сети"], "gold", "mail", C.gold)
    V.send:SetPoint("LEFT", V.save, "RIGHT", 6, 0)
    V.send:SetScript("OnClick", function()
        local names = A.Targets()
        UI.Confirm((Tr["Отправить ссылку на аддон в ЛС игрокам без аддона, которые сейчас в сети? Игроков: %d."]):format(#names),
            Tr["Отправить"], function()
                local ok, err, n = A.Send(names)
                Status(ok, ok and (Tr["Отправляем, игроков: %d."]):format(n) or err)
                V.Update()
            end)
    end)
    UI.Tooltip(V.send, Tr["Отправить всем в сети"],
        Tr["ЛС получат игроки без аддона, которые сейчас в игре. Кому ссылку уже отправляли или кто просил не писать — пропускаем."])
    V.status = Text(p, 12, C.green)
    V.status:SetPoint("LEFT", V.send, "RIGHT", 12, 0)
    V.status:SetPoint("RIGHT", -10, 0)
    V.status:SetWordWrap(false)
    f:Hide()
end

local function Changed()
    if ns.IsPageShown("stats") and V.frame and V.frame:IsShown() then V.Update() end
end
ns.Listen("ADDON_USERS", Changed)
