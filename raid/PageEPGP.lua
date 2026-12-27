-- GuildCrown: the "EPGP" tab of the Рейды page — standings, the ledger,
-- awards, decay, alts and settings.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local E = ns.EPGP

ns.RaidTabs = ns.RaidTabs or {}

local v = { pool = "", picked = {} }

local function Colored(text, color)
    return ("|c%s%s|r"):format(UI.Hex(color), text)
end

local function Status(text, good)
    v.status:SetText(text or "")
    v.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

local function Result(ok, err, okText)
    if ok then Status(okText or "", true) else Status(err or Tr["Не получилось."]) end
    v.Refresh()
end

-- Done("Готово.", Action(...)): the action's error text reaches the status line.
local function Done(okText, ok, err)
    Result(ok, err, okText)
end

-- A guild member from typed text: full name, or a first name that matches
-- exactly one member.
local function Resolve(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local m = ns.Roster.Get(text)
    if m then return m.name end
    local low = ns.Lower(text)
    local found
    for _, mem in ipairs(ns.Roster.list or {}) do
        local n = ns.Lower(mem.name)
        if n == low or n:sub(1, #low + 1) == low .. " " then
            if found then return nil end
            found = mem.name
        end
    end
    return found
end

local function PickedList()
    local list = {}
    for name in pairs(v.picked) do list[#list + 1] = name end
    table.sort(list)
    return list
end

-- Guild members in the current group (raid or party), for "everyone in the group".
local function GroupMembers()
    local list = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local m = ns.Roster.FindUnit("raid" .. i)
            if m then list[#list + 1] = m.name end
        end
    elseif IsInGroup() then
        list[1] = ns.PlayerName()
        for i = 1, 4 do
            if UnitExists("party" .. i) then
                local m = ns.Roster.FindUnit("party" .. i)
                if m then list[#list + 1] = m.name end
            end
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Standings
---------------------------------------------------------------------------

local function FillRow(row, r)
    row.r = r
    local m = ns.Roster.Get(r.name)
    row.pick:SetShown(E.ICan())
    row.pick:SetChecked(v.picked[r.name] and true or false)
    row.rank:SetText(r.below and "-" or r.pos)
    row.name:SetText(r.name .. (#r.alts > 0 and Colored("  +" .. #r.alts .. Tr[" альт."], C.faint) or ""))
    row.name:SetTextColor(UI.Unpack(UI.MemberColor(m, C.dim)))
    row.ep:SetText(E.Num(r.ep))
    row.gp:SetText(E.Num(r.gp))
    row.pr:SetText(("%.2f"):format(r.pr))
    row.pr:SetTextColor(UI.Unpack(r.below and C.faint or C.gold))
    row.sel:SetShown(v.focus == r.name)
end

local function MakeRow(row)
    row.sel = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.16, 1)
    row.sel:SetAllPoints()
    row.pick = UI.Check(row, 16, function(on)
        if row.r then v.picked[row.r.name] = on or nil end
        v.UpdatePicked()
    end)
    row.pick:SetPoint("LEFT", 4, 0)
    row.rank = Text(row, 11, C.dim)
    row.rank:SetPoint("LEFT", 26, 0)
    row.name = Text(row, 13, C.text)
    row.name:SetPoint("LEFT", 50, 0)
    row.name:SetWidth(170)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    for key, x in pairs({ ep = 226, gp = 286, pr = 340 }) do
        local t = Text(row, 12, C.text)
        t:SetPoint("LEFT", x, 0)
        row[key] = t
    end
    row:SetScript("OnClick", function(self)
        if not self.r then return end
        v.focus = v.focus ~= self.r.name and self.r.name or nil
        v.Refresh()
    end)
    UI.Tooltip(row, function(self) return self.r and self.r.name end, function(self)
        local r = self.r
        if not r then return nil end
        local c = E.Config()
        local lines = { (Tr["EP %s, GP %s (с базой %s), PR %.3f"]):format(E.Num(r.ep), E.Num(r.gp), E.Num(r.gp + c.base), r.pr) }
        if r.below then lines[#lines + 1] = (Tr["EP ниже минимума (%d): в очереди на лут после остальных."]):format(c.minEP) end
        if #r.alts > 0 then
            local alts = {}
            for i, name in ipairs(r.alts) do alts[i] = name end
            table.sort(alts)
            for i, name in ipairs(alts) do alts[i] = UI.ColorName(name) end
            lines[#lines + 1] = Tr["Альты: "] .. table.concat(alts, ", ")
        end
        lines[#lines + 1] = Tr["Клик: история очков игрока."]
        return table.concat(lines, "\n")
    end)
end

---------------------------------------------------------------------------
-- Ledger
---------------------------------------------------------------------------

local function FillOp(row, op)
    row.op = op
    local d = op.d
    local undone = E.Undone(op.id)
    row.when:SetText(date("%d.%m %H:%M", d.t))
    local text = E.OpText(d, v.focus)
    if undone then text = Colored(text, C.faint) .. Colored(Tr["  отменено"], C.red)
    elseif E.Duplicate(op.id) then text = Colored(text, C.faint) .. Colored(Tr["  повтор, не засчитан"], C.gold) end
    row.text:SetText(text)
    row.text:SetTextColor(UI.Unpack(d.ty == "undo" and C.dim or C.text))
end

local function OpMenu(row)
    local op = row.op
    if not op or not E.ICan() then return end
    if op.d.ty == "undo" or E.Undone(op.id) then return end
    UI.ContextMenu(Tr["Операция"], {
        { text = Tr["Отменить операцию"], color = C.red, func = function()
            UI.Confirm((Tr["Отменить: %s? В журнале появится обратная запись."]):format(E.OpText(op.d)), ns.TrC("Отменить", "undo"),
                function() Done(Tr["Операция отменена."], E.Undo(op.id, Tr["отменил "] .. ns.PlayerName())) end)
        end },
    })
end

---------------------------------------------------------------------------
-- Overlays: award, decay, alts, settings
---------------------------------------------------------------------------

local function Overlay(parent, w, h, glyph, title)
    local f = UI.Panel(parent, w, h)
    f:SetPoint("TOP", 0, -50)
    f:SetFrameLevel(parent:GetFrameLevel() + 40)
    f:EnableMouse(true)
    f.title = UI.PanelHeader(f, glyph, title)
    f.status = Text(f, 12, C.red)
    f.status:SetPoint("BOTTOMLEFT", 16, 50)
    f.status:SetPoint("RIGHT", -16, 0)
    f.status:SetJustifyH("LEFT")
    f.cancel = UI.Button(f, 120, 28, Tr["Закрыть"], "dark", "close")
    f.cancel:SetPoint("BOTTOMRIGHT", -16, 14)
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    f:Hide()
    return f
end

local function Label(f, x, y, text)
    local t = Text(f, 13, C.dim)
    t:SetPoint("TOPLEFT", x, y - 5)
    t:SetText(text)
    return t
end

local function BuildAward(parent)
    local f = Overlay(parent, 460, 290, "plus", Tr["Начислить очки"])
    local a = { ty = "ep" }
    Label(f, 16, -50, Tr["Что"])
    f.ty = UI.Dropdown(f, 150, 26, function(val) a.ty = val end)
    f.ty:SetPoint("TOPLEFT", 120, -50)
    f.ty:SetItems({ { value = "ep", text = "EP" }, { value = "gp", text = "GP" } })
    Label(f, 16, -84, Tr["Сколько"])
    f.amount = UI.EditBox(f, 150, 26, Tr["10 или -10"])
    f.amount:SetPoint("TOPLEFT", 120, -84)
    Label(f, 16, -118, Tr["Причина"])
    f.reason = UI.EditBox(f, 320, 26, Tr["видна всем в журнале"])
    f.reason:SetPoint("TOPLEFT", 120, -118)
    f.reason:SetMaxLetters(120)
    Label(f, 16, -152, Tr["Кому"])
    f.who = Text(f, 12, C.text)
    f.who:SetPoint("TOPLEFT", 120, -157)
    f.who:SetPoint("RIGHT", -16, 0)
    f.who:SetJustifyH("LEFT")
    f.who:SetWordWrap(true)
    f.group = UI.Button(f, 170, 24, Tr["Взять из группы"], "dark", "person")
    f.group:SetPoint("TOPLEFT", 120, -190)
    f.group:SetScript("OnClick", function()
        local list = GroupMembers()
        if #list == 0 then f.status:SetText(Tr["Вы не в группе."]) return end
        for _, name in ipairs(list) do v.picked[name] = true end
        v.UpdatePicked()
        v.Refresh()
    end)
    f.save = UI.Button(f, 160, 28, Tr["Начислить"], "green", "check")
    f.save:SetPoint("BOTTOMLEFT", 16, 14)
    f.save:SetScript("OnClick", function()
        local ok, err = E.Award(a.ty, PickedList(), f.amount:GetText(), f.reason:GetText(), v.pool)
        if not ok then f.status:SetText(err or Tr["Не получилось."]) return end
        f:Hide()
        v.picked = {}
        Result(true, nil, Tr["Начислено."])
    end)
    function f:Open()
        f.status:SetText("")
        -- Filled in, so that one click is enough: EP for a raid to the current group.
        local default = E.Config().epRaid
        a.ty = "ep"
        f.ty:SetValue(a.ty)
        f.amount:SetText(default > 0 and E.Num(default) or "")
        f.reason:SetText(Tr["Рейд "] .. date("%d.%m"))
        if next(v.picked) == nil then
            for _, name in ipairs(GroupMembers()) do v.picked[name] = true end
            v.Refresh()
        end
        f:Update()
        f:Show()
    end
    function f:Update()
        local list = PickedList()
        f.who:SetText(#list == 0 and Colored(Tr["никто: отметьте игроков в таблице или возьмите из группы"], C.faint)
            or table.concat(list, ", "))
    end
    return f
end

local function BuildDecay(parent)
    local f = Overlay(parent, 460, 340, "refresh", "Decay")
    f.info = Text(f, 12, C.text)
    f.info:SetPoint("TOPLEFT", 16, -48)
    f.info:SetPoint("RIGHT", -16, 0)
    f.info:SetJustifyH("LEFT")
    f.info:SetWordWrap(true)
    f.list = Text(f, 12, C.text)
    f.list:SetPoint("TOPLEFT", 16, -96)
    f.list:SetPoint("RIGHT", -16, 0)
    f.list:SetJustifyH("LEFT")
    f.save = UI.Button(f, 200, 28, Tr["Применить decay"], "gold", "check")
    f.save:SetPoint("BOTTOMLEFT", 16, 14)
    f.save:SetScript("OnClick", function()
        local ok, err = E.Decay(v.pool)
        if not ok then f.status:SetText(err or Tr["Не получилось."]) return end
        f:Hide()
        Result(true, nil, Tr["Decay применён."])
    end)
    function f:Open()
        local pct = E.Config().decay
        local done = E.DecayDone(v.pool, E.Week())
        f.status:SetText(done and Tr["Decay за эту неделю в этом пуле уже был."] or "")
        f.save:SetShown(not done and pct > 0)
        f.info:SetText((Tr["EP и GP всех в пуле уменьшатся на %d%%. Один раз в неделю на пул, отменяется "]
            .. Tr["из журнала. Как изменятся очки:"]):format(pct))
        local lines = {}
        for i, r in ipairs(E.DecayPreview(v.pool, pct)) do
            if i > 10 then
                lines[#lines + 1] = "..."
                break
            end
            lines[#lines + 1] = ("%s: EP %s -> %s, GP %s -> %s"):format(r.name, E.Num(r.ep), E.Num(r.ep2), E.Num(r.gp), E.Num(r.gp2))
        end
        f.list:SetText(#lines > 0 and table.concat(lines, "\n") or Tr["В пуле ещё нет очков."])
        f:Show()
    end
    return f
end

local function BuildAlts(parent)
    local f = Overlay(parent, 460, 360, "person", Tr["Альты"])
    local hint = Text(f, 12, C.dim)
    hint:SetPoint("TOPLEFT", 16, -46)
    hint:SetPoint("RIGHT", -16, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    hint:SetText(Tr["Очки альта считаются очками мейна. Можно писать только имя, если оно в гильдии одно."])
    Label(f, 16, -80, Tr["Альт"])
    f.alt = UI.EditBox(f, 140, 26, Tr["имя"])
    f.alt:SetPoint("TOPLEFT", 70, -80)
    Label(f, 220, -80, Tr["Мейн"])
    f.main = UI.EditBox(f, 140, 26, Tr["имя"])
    f.main:SetPoint("TOPLEFT", 270, -80)
    f.link = UI.Button(f, 160, 24, Tr["Привязать"], "green", "check")
    f.link:SetPoint("TOPLEFT", 70, -114)
    f.link:SetScript("OnClick", function()
        local alt, main = Resolve(f.alt:GetText()), Resolve(f.main:GetText())
        if not alt or not main then f.status:SetText(Tr["Не нашёл в гильдии одного из игроков: напишите имя полностью."]) return end
        local ok, err = E.SetMain(alt, main)
        if not ok then f.status:SetText(err or Tr["Не получилось."]) return end
        f.status:SetText("")
        f.alt:SetText("")
        f:Update()
        v.Refresh()
    end)
    f.list = UI.ScrollList(f, 6, 22, function(row)
        row.text = Text(row, 12, C.text)
        row.text:SetPoint("LEFT", 6, 0)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if button ~= "RightButton" or not self.alt then return end
            UI.ContextMenu(self.alt, { { text = Tr["Отвязать от мейна"], func = function()
                E.SetMain(self.alt, nil)
                f:Update()
                v.Refresh()
            end } })
        end)
        UI.Tooltip(row, function(self) return self.alt end, Tr["Правый клик: отвязать."])
    end, function(row, item)
        row.alt = item.alt
        row.text:SetText(item.alt .. Colored(Tr["  альт игрока  "], C.dim) .. item.main)
    end)
    f.list:SetPoint("TOPLEFT", 12, -148)
    f.list:SetPoint("RIGHT", -12, 0)
    function f:Update()
        local items = {}
        for alt, d in ns.Sync.Each(E.ALTS) do items[#items + 1] = { alt = alt, main = d.main } end
        table.sort(items, function(a, b) return a.main .. a.alt < b.main .. b.alt end)
        f.list:SetItems(items)
    end
    function f:Open()
        f.status:SetText("")
        local canEdit = E.ICan()
        f.alt:SetShown(canEdit)
        f.main:SetShown(canEdit)
        f.link:SetShown(canEdit)
        f:Update()
        f:Show()
    end
    return f
end

local SETTINGS = {
    { key = "base", text = "Base GP", tip = Tr["Прибавляется к GP при расчёте PR, чтобы у новичков PR не был огромным."] },
    { key = "minEP", text = Tr["Минимальный EP"], tip = Tr["У кого EP меньше - стоит в очереди на лут после остальных."] },
    { key = "decay", text = "Decay, %", tip = Tr["На сколько процентов уменьшаются EP и GP при decay (0 - выключен)."] },
    { key = "epRaid", text = Tr["EP за рейд (по умолчанию)"], tip = Tr["Эта сумма подставляется, когда вы нажимаете «Начислить очки». "] .. Tr["За рейд, засчитанный по правилам посещаемости (резерв тоже, если засчитывается)."] },
    { key = "epBoss", text = Tr["EP за босса"], tip = Tr["За каждого убитого босса, при котором игрок был в рейде."] },
    { key = "late", text = Tr["Штраф за опоздание"], tip = Tr["EP. 0 - штрафа нет (по умолчанию)."] },
    { key = "early", text = Tr["Штраф за ранний уход"], tip = Tr["EP. 0 - штрафа нет (по умолчанию)."] },
}

local function BuildSettings(parent)
    local f = Overlay(parent, 460, 400, "gear", Tr["Настройки EPGP"])
    local c = {}
    f.boxes = {}
    for i, s in ipairs(SETTINGS) do
        local y = -48 - (i - 1) * 32
        local l = Label(f, 16, y, s.text)
        local hit = CreateFrame("Frame", nil, f)
        hit:SetAllPoints(l)
        UI.Tooltip(hit, s.text, s.tip)
        local box = UI.EditBox(f, 100, 26, "")
        box:SetPoint("TOPLEFT", 240, y)
        box:SetMaxLetters(6)
        f.boxes[s.key] = box
    end
    local y = -48 - #SETTINGS * 32
    Label(f, 16, y, Tr["Пулы очков"])
    f.pools = UI.Dropdown(f, 190, 26, function(val) c.pools = val end)
    f.pools:SetPoint("TOPLEFT", 240, y)
    f.pools:SetItems({ { value = "guild", text = Tr["Один на гильдию"] }, { value = "static", text = Tr["Свой у каждого статика"] } })
    f.save = UI.Button(f, 160, 28, Tr["Сохранить"], "green", "check")
    f.save:SetPoint("BOTTOMLEFT", 16, 14)
    f.save:SetScript("OnClick", function()
        for _, s in ipairs(SETTINGS) do c[s.key] = tonumber(f.boxes[s.key]:GetText()) end
        local ok, err = E.SaveConfig(c)
        if not ok then f.status:SetText(err or Tr["Не получилось."]) return end
        f:Hide()
        Result(true, nil, Tr["Настройки EPGP сохранены и разосланы гильдии."])
    end)
    function f:Open()
        c = E.Config()
        f.status:SetText("")
        for _, s in ipairs(SETTINGS) do
            f.boxes[s.key]:SetText(tostring(c[s.key]))
            f.boxes[s.key]:EnableMouse(E.ICan())
        end
        f.pools:SetValue(c.pools)
        f.save:SetShown(E.ICan())
        f:Show()
    end
    return f
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------

function v.UpdatePicked()
    local n = 0
    for _ in pairs(v.picked) do n = n + 1 end
    v.pickedText:SetText(n > 0 and (Tr["Отмечено: "] .. n) or "")
    v.clear:SetShown(n > 0)
    if v.award:IsShown() then v.award:Update() end
end

function v.Refresh()
    if not v.list then return end
    local pools = E.Pools()
    local known = false
    local items = {}
    for _, p in ipairs(pools) do
        items[#items + 1] = { value = p.id, text = p.name }
        if p.id == v.pool then known = true end
    end
    if not known then v.pool = "" end
    v.poolDrop:SetItems(items)
    v.poolDrop:SetValue(v.pool)
    v.poolDrop:SetShown(#pools > 1)
    local rows = E.Standings(v.pool)
    local pos = 0
    for _, r in ipairs(rows) do
        if not r.below then
            pos = pos + 1
            r.pos = pos
        end
    end
    v.rows = rows
    local found = v.search:Filter(rows) -- the places are counted over all players
    v.list:SetItems(found)
    v.empty:SetShown(#found == 0)
    v.empty:SetText(#rows > 0 and Tr["Никого не найдено."] or Tr["Очков пока ни у кого нет."])
    local can = E.ICan()
    v.awardBtn:SetShown(can)
    v.decayBtn:SetShown(can)
    v.UpdatePicked()
    if v.focus then
        v.ledgerTitle:SetText(Tr["История: "] .. v.focus)
        v.ops:SetItems(E.History({ pool = v.pool, name = v.focus }))
    else
        v.ledgerTitle:SetText(Tr["Журнал операций"])
        v.ops:SetItems(E.History({ pool = v.pool }))
    end
    v.opsEmpty:SetShown(#v.ops.items == 0)
    local c = E.Config()
    v.formula:SetText(("PR = EP / (GP + %d)%s"):format(c.base, c.minEP > 0 and (Tr[", мин. EP "] .. c.minEP) or ""))
end

ns.RaidTabs.epgp = {
    Build = function(page)
        local w, h = page:GetWidth(), page:GetHeight()
        local lw = 410
        local left = UI.Panel(page, lw, h - 38)
        left:SetPoint("TOPLEFT", 0, -38)
        v.poolDrop = UI.Dropdown(left, 200, 26, function(val)
            v.pool = val
            v.picked, v.focus = {}, nil
            v.Refresh()
        end)
        v.poolDrop:SetPoint("TOPLEFT", 10, -8)
        v.formula = Text(left, 11, C.dim)
        v.formula:SetPoint("TOPRIGHT", -10, -15)

        v.awardBtn = UI.Button(left, 120, 24, Tr["Начислить"], "gold", "plus", C.gold)
        v.awardBtn:SetPoint("TOPLEFT", 10, -40)
        v.awardBtn:SetScript("OnClick", function() v.award:Open() end)
        v.decayBtn = UI.Button(left, 90, 24, "Decay", "dark", "refresh")
        v.decayBtn:SetPoint("LEFT", v.awardBtn, "RIGHT", 6, 0)
        v.decayBtn:SetScript("OnClick", function() v.decay:Open() end)
        local alts = UI.Button(left, 80, 24, Tr["Альты"], "dark")
        alts:SetPoint("LEFT", v.decayBtn, "RIGHT", 6, 0)
        alts:SetScript("OnClick", function() v.alts:Open() end)
        local settings = UI.Button(left, 32, 24, "", "dark", "gear")
        settings:SetPoint("LEFT", alts, "RIGHT", 6, 0)
        settings:SetScript("OnClick", function() v.settings:Open() end)
        UI.Tooltip(settings, Tr["Настройки EPGP"], Tr["Base GP, минимум EP, decay, EP за рейд и боссов, штрафы, пулы."])
        local export = UI.Button(left, 32, 24, "", "dark", "mail")
        export:SetPoint("LEFT", settings, "RIGHT", 6, 0)
        export:SetScript("OnClick", function()
            UI.CopyWindow("EPGP", E.StandingsText(v.pool, "EPGP, " .. date("%d.%m.%Y")))
        end)
        UI.Tooltip(export, Tr["Экспорт"], Tr["Таблица очков текстом."])

        local cols = { { "#", 26 }, { Tr["Игрок"], 50 }, { "EP", 226, "EP" }, { "GP", 286, "GP" }, { "PR", 340, "PR" } }
        for _, col in ipairs(cols) do
            local t = Text(left, 11, C.gold)
            t:SetPoint("TOPLEFT", 4 + col[2], -74)
            t:SetText(col[1])
            if col[3] then UI.HelpText(t, col[3]) end
        end
        UI.HelpText(v.formula, "PR")
        UI.Help(v.decayBtn, "DECAY")
        UI.Help(alts, "ALT")
        UI.Help(v.poolDrop, "POOL")
        local rows = math.max(5, math.floor((h - 38 - 130) / 22))
        v.list = UI.ScrollList(left, rows, 22, MakeRow, FillRow)
        v.list:SetPoint("TOPLEFT", 4, -92)
        v.list:SetPoint("RIGHT", -4, 0)
        v.empty = UI.EmptyText(left, Tr["Очков пока ни у кого нет."], -120)
        v.search = UI.NameSearch(left, 140, 22, function()
            v.list.offset = 0
            v.Refresh()
        end)
        v.search:SetPoint("BOTTOMRIGHT", -10, 10)
        v.pickedText = Text(left, 12, C.text)
        v.pickedText:SetPoint("BOTTOMLEFT", 12, 12)
        v.clear = UI.Button(left, 100, 22, Tr["Снять все"], "dark")
        v.clear:SetPoint("LEFT", v.pickedText, "RIGHT", 10, 0)
        v.clear:SetScript("OnClick", function()
            v.picked = {}
            v.Refresh()
        end)

        local right = UI.Panel(page, w - lw - 8, h - 38)
        right:SetPoint("TOPLEFT", lw + 8, -38)
        v.ledgerTitle = UI.PanelHeader(right, "chart", Tr["Журнал операций"])
        local orows = math.max(5, math.floor((h - 38 - 80) / 22))
        v.ops = UI.ScrollList(right, orows, 22, function(row)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row.when = Text(row, 11, C.dim)
            row.when:SetPoint("LEFT", 6, 0)
            row.text = Text(row, 12, C.text)
            row.text:SetPoint("LEFT", 82, 0)
            row.text:SetPoint("RIGHT", -4, 0)
            row.text:SetJustifyH("LEFT")
            row.text:SetWordWrap(false)
            row:SetScript("OnClick", function(self, button) if button == "RightButton" then OpMenu(self) end end)
            UI.Tooltip(row, function(self) return self.op and date("%d.%m.%Y %H:%M", self.op.d.t) end, function(self)
                local d = self.op and self.op.d
                if not d then return nil end
                local lines = { E.OpText(d), Tr["Автор: "] .. d.by }
                if d.pts then
                    local names = {}
                    for name, val in pairs(d.pts) do names[#names + 1] = { name = name, note = " " .. E.Num(val) } end
                    lines[#lines + 1] = UI.PlayerList(names, 40)
                end
                if E.Undone(self.op.id) then lines[#lines + 1] = Colored(Tr["Отменено"], C.red) end
                local first = E.Duplicate(self.op.id)
                first = first and ns.Sync.Get(E.LEDGER, first)
                if first then
                    lines[#lines + 1] = Colored((Tr["Повтор: это уже начислил(а) %s %s. Эти очки не считаются."])
                        :format(first.by, date("%d.%m %H:%M", first.t)), C.gold)
                end
                if E.ICan() and d.ty ~= "undo" and not E.Undone(self.op.id) then lines[#lines + 1] = Tr["Правый клик: отменить."] end
                return table.concat(lines, "\n")
            end)
        end, FillOp)
        v.ops:SetPoint("TOPLEFT", 4, -44)
        v.ops:SetPoint("RIGHT", -4, 0)
        v.opsEmpty = UI.EmptyText(right, Tr["Операций пока нет."], -70)
        v.status = Text(right, 12, C.green)
        v.status:SetPoint("BOTTOMLEFT", 12, 10)
        v.status:SetPoint("RIGHT", -12, 0)
        v.status:SetJustifyH("LEFT")

        v.award = BuildAward(page)
        v.decay = BuildDecay(page)
        v.alts = BuildAlts(page)
        v.settings = BuildSettings(page)
    end,
    Refresh = function()
        Status("")
        v.Refresh()
    end,
}

ns.RaidEPGPView = v -- for debugging
