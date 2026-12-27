-- GuildCrown: the "Тактики" tab of the Рейды page: the boss's model, phases, spells and what
-- everyone does; a button plays the fight (BossSimWindow).

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local G = ns.BossGuides

ns.RaidTabs = ns.RaidTabs or {}

local v = { spells = {}, lines = {}, open = {} } -- open[raid]: its bosses are unfolded
ns.BossesView = v

local ROLE = {
    tank = { Tr["Танку"], C.blue or { 0.4, 0.65, 1 } },
    move = { Tr["Двигаться"], C.yellow },
    wipe = { Tr["Губит рейд"], C.red },
}
local DUTY = { { "tank", Tr["Танки"] }, { "healer", Tr["Лекари"] }, { "dps", Tr["Бойцы"] } }

local function Colored(text, color) return ("|c%s%s|r"):format(UI.Hex(color), text) end

local function Status(text, good)
    v.status:SetText(text or "")
    v.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

---------------------------------------------------------------------------
-- Model. A creature the client has not seen comes after a moment: asked again a few times.
---------------------------------------------------------------------------

local function ShowModel(boss)
    v.modelTurn = (v.modelTurn or 0) + 1
    local turn = v.modelTurn
    local m = v.model
    m:ClearModel()
    -- models share one depth buffer whatever their frame level: this one would cut its outline
    -- out of the 3D scene above it, so it is away while the fight window is open
    local sim = ns.BossSimWindow.win
    m:SetShown(not (sim and sim:IsShown()))
    local display = boss.guide and boss.guide.display
    local function Ask(left)
        if turn ~= v.modelTurn then return end
        if display and m.SetDisplayInfo then pcall(m.SetDisplayInfo, m, display) else pcall(m.SetCreature, m, boss.npc) end
        local ok, file = pcall(m.GetModelFileID, m)
        v.noModel:SetShown(not (ok and file))
        if not (ok and file) and left > 0 then C_Timer.After(0.6, function() Ask(left - 1) end) end
    end
    v.facing = 0.5
    m:SetFacing(v.facing)
    Ask(8)
end

---------------------------------------------------------------------------
-- The text: rows are made once and used again
---------------------------------------------------------------------------

local function Line(i)
    local l = v.lines[i]
    if not l then
        l = Text(v.child, 13, C.text)
        l:SetJustifyH("LEFT")
        l:SetWordWrap(true)
        l:SetSpacing(2)
        v.lines[i] = l
    end
    l:Show()
    return l
end

local function SpellRow(i)
    local r = v.spells[i]
    if r then r:Show() return r end
    r = CreateFrame("Frame", nil, v.child)
    r:SetWidth(v.textW)
    UI.Solid(r, "BACKGROUND", 1, 0.85, 0.6, 0.04):SetAllPoints()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(34, 34)
    r.icon:SetPoint("TOPLEFT", 6, -6)
    r.name = Text(r, 14, C.gold)
    r.name:SetPoint("TOPLEFT", 48, -5)
    r.tag = Text(r, 12, C.dim)
    r.tag:SetPoint("LEFT", r.name, "RIGHT", 10, 0)
    r.nums = Text(r, 12, C.dim)
    r.nums:SetPoint("TOPRIGHT", -8, -6)
    r.text = Text(r, 13, C.text)
    r.text:SetPoint("TOPLEFT", 48, -24)
    r.text:SetWidth(v.textW - 56)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(true)
    r.text:SetSpacing(2)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.id) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    v.spells[i] = r
    return r
end

local function Numbers(s)
    local t = {}
    if s.cast then t[#t + 1] = (Tr["каст %s с"]):format(s.cast) end
    if s.every then t[#t + 1] = (Tr["раз в ~%d с"]):format(s.every) end
    if s.r then t[#t + 1] = (Tr["%d м"]):format(s.r) end
    if s.hit then t[#t + 1] = (Tr["урон ~%d"]):format(s.hit) end
    return table.concat(t, "  ")
end

local function Fill(boss)
    local g = boss.guide
    for _, r in ipairs(v.spells) do r:Hide() end
    for _, l in ipairs(v.lines) do l:Hide() end
    local y, n = 0, 0
    local function Put(text, color, gap, indent)
        n = n + 1
        local l = Line(n)
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", indent or 4, -y)
        l:SetWidth(v.textW - (indent or 4) - 4)
        l:SetTextColor(UI.Unpack(color or C.text))
        l:SetText(text)
        y = y + (l:GetStringHeight() or 14) + (gap or 6)
    end
    if not g then
        Put(Tr["Тактика этого босса пока не написана. Модель можно рассмотреть уже сейчас."], C.dim)
    else
        for i, p in ipairs(g.phases) do
            Put(("%d. %s  %s"):format(i, p.name, Colored(p.hp, C.dim)), C.gold, 2)
            Put(p.text, C.text, 8, 18)
        end
        Put(Tr["Что губит рейд"], C.red, 2)
        for _, text in ipairs(g.danger) do Put("- " .. text, C.text, 3, 18) end
        y = y + 8
        for _, d in ipairs(DUTY) do
            Put(d[2], C.gold, 2)
            for _, text in ipairs(g.roles[d[1]]) do Put("- " .. text, C.text, 3, 18) end
            y = y + 6
        end
        Put(Tr["Способности"], C.gold, 4)
        for i, s in ipairs(g.spells) do
            local r = SpellRow(i)
            local name, icon = G.Spell(s.id)
            r.id = s.id
            r.icon:SetTexture(icon)
            r.name:SetText(name)
            local tag = ROLE[s.role]
            r.tag:SetText(tag and Colored(tag[1], tag[2]) or "")
            r.nums:SetText(Numbers(s))
            r.text:SetText(s.does .. "\n" .. Colored(Tr["Что делать: "], C.green) .. s.todo)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            local h = math.max(46, 32 + (r.text:GetStringHeight() or 30))
            r:SetHeight(h)
            y = y + h + 4
        end
        y = y + 4
        Put(Tr["Время, радиус и урон примерные, по данным Raid Guides Forever. Точное описание заклинания из игры — при наведении."], C.dim)
    end
    v.child:SetHeight(math.max(10, y))
    v.scroll:SetVerticalScroll(0)
end

-- The list: raids are folded until clicked.
local function FillList()
    local items = {}
    for _, item in ipairs(G.Bosses()) do
        if item.head or v.open[item.raid] then items[#items + 1] = item end
    end
    v.list:SetItems(items)
end

function v.Select(boss)
    v.boss = boss
    v.list:Update()
    v.name:SetText(boss.name)
    v.short:SetText(boss.guide and boss.guide.short or boss.raid)
    v.simButton:SetShown(boss.guide ~= nil and boss.guide.sim ~= nil)
    v.chat:SetShown(boss.guide ~= nil)
    local marked = ns.Markers.list[boss.id] ~= nil
    v.markers:SetShown(marked)
    v.simButton:SetWidth(marked and v.mw - 96 or v.mw)
    Status("")
    ShowModel(boss)
    Fill(boss)
end

local function SendTactic()
    local lines = G.ChatLines(v.boss)
    local where = IsInRaid() and "RAID" or IsInGroup() and "PARTY"
    if not where then Status(Tr["Вы не в группе и не в рейде."]) return end
    UI.Confirm(Tr["Написать тактику в чат группы?\n\n"] .. table.concat(lines, "\n"), Tr["Написать"], function()
        local ok = true
        for _, l in ipairs(lines) do ok = ns.TrySendChat(l, where) and ok end
        Status(ok and Tr["Тактика написана в чат."] or Tr["Игра не дала написать в чат. Попробуйте вне боя."], ok)
    end)
end

local function Build(page)
    local w, h, top, lw, mw = page:GetWidth(), page:GetHeight(), 38, 200, 260
    local lp = UI.Panel(page, lw, h - top)
    lp:SetPoint("TOPLEFT", 0, -top)
    UI.PanelHeader(lp, "crown", Tr["Боссы"])
    v.list = UI.ScrollList(lp, math.max(4, math.floor((h - top - 52 - 142) / 24)), 24, function(row)
        row.name = Text(row, 13, C.text)
        row.name:SetPoint("LEFT", 8, 0)
        row.name:SetPoint("RIGHT", -6, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            local item = self.item
            if not item then return end
            if item.id then return v.Select(item) end
            v.open[item.head] = not v.open[item.head] or nil
            FillList()
        end)
    end, function(row, item)
        if item.head then
            row.name:SetText(("%s %s (%d)"):format(v.open[item.head] and "-" or "+", item.head, item.size))
            row.name:SetTextColor(UI.Unpack(C.gold))
        else
            row.name:SetText("    " .. item.name)
            row.name:SetTextColor(UI.Unpack(v.boss and v.boss.id == item.id and C.yellow or item.guide and C.text or C.dim))
        end
    end)
    v.list:SetPoint("TOPLEFT", 6, -44)
    v.list:SetPoint("RIGHT", -6, 0)
    v.mobs = UI.Toggle(lp, ns.MobWatch.IsOn(), function(on) ns.MobWatch.SetOn(on) end)
    v.mobs:SetPoint("BOTTOMRIGHT", -8, 86)
    local label = Text(lp, 12, C.text)
    label:SetPoint("RIGHT", v.mobs, "LEFT", -6, 0)
    label:SetText(Tr["Окно мобов рядом"])
    UI.Tooltip(v.mobs, Tr["Окно мобов рядом"], Tr["Маленькое окно: здоровье мобов, их мана, ярость или энергия, ваши дебаффы на них и их баффы. Видны мобы, у которых над головой есть полоска здоровья. Команда: /gcrown mobs."])
    v.legend = UI.Toggle(lp, ns.Markers.IsOn(), function(on) ns.Markers.SetOn(on) end)
    v.legend:SetPoint("BOTTOMRIGHT", -8, 60)
    label = Text(lp, 12, C.text)
    label:SetPoint("RIGHT", v.legend, "LEFT", -6, 0)
    label:SetText(Tr["Легенда меток"])
    UI.Tooltip(v.legend, Tr["Легенда меток"], Tr["Когда начинается бой с боссом, для которого есть метки на полу, показать, какой цвет что значит. Сами метки ставит рейд-лидер."])
    v.tell = UI.Toggle(lp, ns.BossAlerts.TellsRaid(), function(on) ns.BossAlerts.SetTellsRaid(on) end)
    v.tell:SetPoint("BOTTOMRIGHT", -8, 34)
    label = Text(lp, 12, C.text)
    label:SetPoint("RIGHT", v.tell, "LEFT", -6, 0)
    label:SetText(Tr["Писать в чат рейда"])
    UI.Tooltip(v.tell, Tr["Писать в чат рейда"], Tr["Для лидера рейда и помощников: важные подсказки уходят и в чат рейда, а на помеченных боссом появляются метки. Включить могут несколько: пишет один, лидер или первый из помощников. Нужны «Подсказки в бою». Если игра не разрешит, аддон скажет после боя."])
    v.alerts = UI.Toggle(lp, ns.BossAlerts.IsOn(), function(on) ns.BossAlerts.SetOn(on) end)
    v.alerts:SetPoint("BOTTOMRIGHT", -8, 8)
    label = Text(lp, 12, C.text)
    label:SetPoint("RIGHT", v.alerts, "LEFT", -6, 0)
    label:SetText(Tr["Подсказки в бою"])
    UI.Tooltip(v.alerts, Tr["Подсказки в бою"], Tr["Когда босс начинает опасную способность, показать, что делать, и сказать это вслух. Если лужа или метка на вас самих, голос скажет и об этом, а красным появится название (если нет DBM). "]
        .. Tr["Танкам голос говорит, когда забрать босса, а в окошке видны заряды на каждом танке. "]
        .. Tr["Способности, которых игра не показывает аддонам, пропускаются. Включите, чтобы увидеть образец, его можно перетащить мышью."])

    v.move = UI.Button(lp, lw - 16, 24, Tr["Передвинуть предупреждения"], "dark")
    v.move:SetPoint("BOTTOM", 0, 112)
    UI.Tooltip(v.move, Tr["Передвинуть предупреждения"], Tr["Показать окно с предупреждениями, чтобы перетащить его мышью. Танкам видно и окно с зарядами на танках. Место запомнится. В бою его тоже можно тащить за верхнюю полоску, а клики проходят сквозь окно. Команда: /gcrown move."])
    v.move:SetScript("OnClick", function()
        local ok, err = ns.BossAlerts.Move()
        if not ok then return Status(err) end
        ns.ToggleMain() -- it would lie over the warnings
    end)

    local d = UI.Panel(page, w - lw - 8, h - top)
    d:SetPoint("TOPLEFT", lw + 8, -top)
    v.name = Text(d, 18, C.gold)
    v.name:SetPoint("TOPLEFT", 12, -12)
    v.short = Text(d, 13, C.text)
    v.short:SetPoint("TOPLEFT", 12, -38)
    v.short:SetPoint("RIGHT", -12, 0)
    v.short:SetJustifyH("LEFT")
    v.short:SetWordWrap(true)

    local plate = CreateFrame("Frame", nil, d)
    plate:SetPoint("TOPLEFT", 10, -78)
    plate:SetSize(mw, math.max(120, h - top - 78 - 84))
    UI.Solid(plate, "BACKGROUND", 0, 0, 0, 0.45):SetAllPoints()
    UI.Border(plate, C.bronze[1], C.bronze[2], C.bronze[3], 0.6, 0)
    v.noModel = Text(plate, 12, C.dim)
    v.noModel:SetPoint("CENTER")
    v.noModel:SetText(Tr["Модель загружается..."])
    local m = CreateFrame("PlayerModel", nil, plate)
    v.model = m
    m:SetPoint("TOPLEFT", 2, -2)
    m:SetPoint("BOTTOMRIGHT", -2, 2)
    m:EnableMouse(true)
    m:EnableMouseWheel(true)
    m:SetScript("OnMouseDown", function(self) self.grab = GetCursorPosition() end)
    m:SetScript("OnMouseUp", function(self) self.grab = nil end)
    m:SetScript("OnHide", function(self) self.grab = nil end)
    m:SetScript("OnUpdate", function(self)
        if not self.grab then return end
        local x = GetCursorPosition()
        v.facing = (v.facing or 0) + (x - self.grab) * 0.012
        self.grab = x
        self:SetFacing(v.facing)
    end)
    m:SetScript("OnMouseWheel", function(self, delta)
        v.dist = math.max(0.4, math.min(2.5, (v.dist or 1) - delta * 0.1))
        if self.SetCamDistanceScale then self:SetCamDistanceScale(v.dist) end
    end)

    v.simButton = UI.Button(d, mw, 28, Tr["Симуляция боя"], "gold", "swords", C.gold)
    v.simButton:SetPoint("BOTTOMLEFT", 10, 44)
    v.simButton:SetScript("OnClick", function() ns.BossSimWindow.Open(v.boss.id, v.boss.name) end)
    v.mw = mw
    v.markers = UI.Button(d, 90, 28, Tr["Метки"], "dark")
    v.markers:SetPoint("BOTTOMLEFT", 10 + mw - 90, 44)
    v.markers:SetScript("OnClick", function()
        local ok, err = ns.Markers.Open(v.boss.id)
        Status(not ok and err or "", ok)
    end)
    UI.Tooltip(v.markers, Tr["Метки на полу"], Tr["Панель для рейд-лидера: цветные метки на полу для этого босса. Что значит каждая, увидит весь рейд с GuildCrown."])
    v.chat = UI.Button(d, mw, 26, Tr["Тактика в чат рейда"], "dark", "megaphone")
    v.chat:SetPoint("BOTTOMLEFT", 10, 12)
    v.chat:SetScript("OnClick", SendTactic)
    v.status = Text(d, 12, C.dim)
    v.status:SetPoint("TOPRIGHT", -12, -14)

    v.textW = w - lw - 8 - mw - 56
    v.scroll = CreateFrame("ScrollFrame", nil, d, "UIPanelScrollFrameTemplate")
    v.scroll:SetPoint("TOPLEFT", mw + 22, -78)
    v.scroll:SetPoint("BOTTOMRIGHT", -32, 10)
    v.child = CreateFrame("Frame", nil, v.scroll)
    v.child:SetSize(v.textW, 10)
    v.scroll:SetScrollChild(v.child)
end

ns.RaidTabs.bosses = {
    Build = Build,
    Refresh = function()
        if v.boss then return end
        FillList()
        for _, item in ipairs(G.Bosses()) do
            if item.guide then v.Select(item) break end
        end
    end,
}

-- Opens the window at the tactics of a boss.
function v.OpenBoss(id)
    for _, item in ipairs(G.Bosses()) do
        if item.id == id then
            ns.OpenMain("raids")
            ns.RaidsView.ShowTab("bosses")
            v.open[item.raid] = true
            FillList()
            v.Select(item)
            return true
        end
    end
end

-- The first boss of a raid with written tactics, by the raid's map; nil when there is none.
function v.FirstOf(map)
    for _, item in ipairs(G.Bosses()) do
        if item.map == map and item.guide then return item end
    end
end

-- Opens the tab at a raid: only this one unfolded, its first boss chosen.
function v.OpenMap(map)
    local first = v.FirstOf(map)
    if not first then return false end
    wipe(v.open)
    if v.list then v.list.offset = 0 end
    return v.OpenBoss(first.id)
end

ns.Listen("BOSS_SIM", function() if v.model and v.boss then ShowModel(v.boss) end end)
ns.Listen("MOB_WATCH", function() if v.mobs then v.mobs:SetOn(ns.MobWatch.IsOn()) end end)

-- /gcrown scene: the fight at once.
function ns.SceneCommand()
    local W = ns.BossSimWindow
    for _, item in ipairs(G.Bosses()) do
        if item.guide then
            W.Open(item.id, item.name)
            if not W.deep then ns.Print(Tr["3D-сцена не открылась: "] .. (W.why or "?")) end
            return
        end
    end
end
