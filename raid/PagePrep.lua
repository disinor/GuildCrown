-- GuildCrown: the "Подготовка" tab of the Рейды page — who is ready for the raid.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local Prep = ns.Prep

ns.RaidTabs = ns.RaidTabs or {}

local v = {}

local function Colored(text, color)
    return ("|c%s%s|r"):format(UI.Hex(color), text)
end

local function Status(text, good)
    v.status:SetText(text or "")
    v.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

local STATE = {
    ok = Colored(Tr["есть"], C.green), missing = Colored(Tr["нет"], C.red), unknown = Colored("?", C.faint),
}

-- A requirement cell; when not required, just what is seen.
local function Cell(state, have)
    if state then return STATE[state] end
    if have == nil then return Colored("-", C.faint) end
    return have and Colored(Tr["есть"], C.dim) or Colored("-", C.faint)
end

local function CanStart()
    return Prep.CanEdit() or (UnitIsGroupLeader and UnitIsGroupLeader("player"))
        or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))
end

---------------------------------------------------------------------------
-- Table
---------------------------------------------------------------------------

local COLS = {
    { key = "name", text = Tr["Игрок"], x = 8, w = 150 },
    { key = "ench", text = Tr["Чары"], x = 160, w = 54, help = "ENCH" },
    { key = "flask", text = Tr["Фласка"], x = 218, w = 54, help = "FLASK" },
    { key = "elixirs", text = Tr["Эликсиры"], x = 276, w = 64, help = "ELIXIR" },
    { key = "food", text = Tr["Еда"], x = 344, w = 40, help = "FOOD" },
    { key = "world", text = Tr["Мир. бафы"], x = 388, w = 66, help = "WORLD" },
    { key = "dur", text = Tr["Прочн."], x = 458, w = 58, help = "DUR" },
    { key = "bags", text = Tr["В сумках"], x = 520, w = 146, help = "BAGS" },
    { key = "from", text = Tr["Данные"], x = 668, w = 96, help = "SOURCE" },
}

local function FillRow(row, item)
    row.item = item
    local r = item.r
    local m = ns.Roster.Get(item.name)
    local c = row.cells
    c.name:SetText(item.name)
    c.name:SetTextColor(UI.Unpack(UI.MemberColor(m, C.text)))
    local e = r.ench
    if e.need == 0 then
        c.ench:SetText(Colored("-", C.faint))
    elseif e.unknown == e.need then
        c.ench:SetText(STATE.unknown)
    else
        local color = e.ok == e.need and C.green or (e.ok + e.unknown == e.need and C.faint or C.red)
        c.ench:SetText(Colored(("%d/%d"):format(e.ok, e.need), color) .. (e.unknown > 0 and Colored(" ?", C.faint) or ""))
    end
    local k = r.kinds
    c.flask:SetText(Cell(r.flask, k and k.flask ~= nil))
    c.elixirs:SetText(r.elixirs and STATE[r.elixirs] .. (k and #k.elixirs > 0 and Colored(" " .. #k.elixirs, C.dim) or "")
        or (k and (#k.elixirs > 0 and Colored(tostring(#k.elixirs), C.dim) or Colored("-", C.faint)) or STATE.unknown))
    c.food:SetText(Cell(r.food, k and k.food ~= nil))
    c.world:SetText(k and (#k.world > 0 and tostring(#k.world) or Colored("-", C.faint)) or STATE.unknown)
    local wear = r.wear
    if wear then
        local color = r.dur == "missing" and C.red or r.dur == "ok" and C.green or C.dim
        c.dur:SetText(Colored(wear.p .. "%" .. (wear.b > 0 and (" (" .. wear.b .. ")") or ""), color))
    else
        c.dur:SetText(STATE.unknown)
    end
    local b = r.bags
    if b then
        local parts = {}
        local function Add(n, word)
            parts[#parts + 1] = n > 0 and (word .. " " .. n) or Colored(word .. " 0", C.faint)
        end
        Add(b.flask, Tr["фл"])
        Add(b.elixir, Tr["эл"])
        Add(b.potion, Tr["зел"])
        Add(b.food, Tr["еда"])
        c.bags:SetText(table.concat(parts, "  "))
    else
        c.bags:SetText(Colored("?", C.faint))
    end
    local f = Prep.facts[item.name]
    local from
    if f and f.inspect and f.inspect.err and not f.gear then
        from = Colored(f.inspect.err, C.red)
    elseif r.from == "inspect" then
        from = Tr["осмотр "] .. date("%H:%M", f.gearAt)
    elseif r.from == "self" then
        from = Colored(Tr["аддон "], C.dim) .. date("%H:%M", f.gearAt)
    elseif item.queued then
        from = Colored(Tr["в очереди"], C.dim)
    else
        from = Colored(Tr["нет данных"], C.faint)
    end
    c.from:SetText(from)
end

local ENCH_STATE = {
    ok = function(e) return Colored(e.name or Tr["есть"], C.green) end,
    missing = function() return Colored(Tr["нет чары"], C.red) end,
    unknown = function() return Colored(Tr["не известно"], C.faint) end,
    empty = function() return Colored(Tr["слот пуст"], C.dim) end,
    na = function() return Colored(Tr["не зачаровывается"], C.dim) end,
}

local function RowTip(self)
    local item = self.item
    if not item then return nil end
    local r = item.r
    local lines = {}
    for _, e in ipairs(r.enchants) do
        lines[#lines + 1] = Prep.SLOT_NAME[e.slot] .. ": " .. ENCH_STATE[e.state](e)
    end
    local k = r.kinds
    if k then
        lines[#lines + 1] = " "
        lines[#lines + 1] = Tr["Фласка: "] .. (k.flask or Tr["нет"])
        lines[#lines + 1] = Tr["Эликсиры: "] .. (#k.elixirs > 0 and table.concat(k.elixirs, ", ") or Tr["нет"])
        lines[#lines + 1] = Tr["Еда: "] .. (k.food or Tr["нет"])
        if #k.scrolls > 0 then lines[#lines + 1] = Tr["Свитки: "] .. table.concat(k.scrolls, ", ") end
        if #k.world > 0 then lines[#lines + 1] = Tr["Мировые бафы: "] .. table.concat(k.world, ", ") end
    else
        lines[#lines + 1] = Tr["Бафы не видно: игрок далеко или не в сети."]
    end
    local wear = r.wear
    if wear then
        lines[#lines + 1] = (Tr["Прочность вещей: %d%% (в %s)"]):format(wear.p, date("%H:%M", r.wearAt))
            .. (wear.b > 0 and Colored((Tr[", сломано: %d"]):format(wear.b), C.red) or "")
        local worn = {}
        for slot, share in pairs(wear.s or {}) do worn[#worn + 1] = { slot = slot, share = share } end
        table.sort(worn, function(x, y)
            if x.share ~= y.share then return x.share < y.share end
            return x.slot < y.slot
        end)
        for i, w in ipairs(worn) do worn[i] = Prep.DURABLE[w.slot] .. " " .. w.share .. "%" end
        if #worn > 0 then lines[#lines + 1] = Tr["Изношены: "] .. table.concat(worn, ", ") end
    else
        lines[#lines + 1] = Tr["Прочность не известна: её сообщают только GuildCrown и DBM самого игрока."]
    end
    local b = r.bags
    if b then
        lines[#lines + 1] = (Tr["В сумках: фласок %d, эликсиров %d, зелий %d, еды %d, свитков %d"]):format(
            b.flask, b.elixir, b.potion, b.food, b.scroll)
    end
    if r.from == "self" then lines[#lines + 1] = Colored(Tr["Чары со слов аддона игрока. Правый клик: осмотреть самому."], C.dim) end
    return table.concat(lines, "\n")
end

function v.Refresh()
    if not v.list then return end
    local q = Prep.QueueState()
    local items = {}
    local ready, unknown = 0, 0
    for name in pairs(ns.Loot.GroupNames()) do
        local r = Prep.Check(name)
        items[#items + 1] = { name = name, r = r, queued = Prep.IsQueued(name) }
        if r.ready then ready = ready + 1 end
        if r.ench.unknown > 0 or r.flask == "unknown" or r.food == "unknown" or r.elixirs == "unknown" then
            unknown = unknown + 1
        end
    end
    table.sort(items, function(a, b)
        if a.r.problems ~= b.r.problems then return a.r.problems > b.r.problems end
        return a.name < b.name
    end)
    v.list:SetItems(items)
    v.empty:SetShown(#items <= 1 and not IsInGroup())
    local queueText = ""
    if q.paused and (q.queued > 0 or q.pending) then
        queueText = (Tr["  Осмотр на паузе: %s."]):format(q.paused)
    elseif q.pending or q.queued > 0 then
        queueText = (Tr["  Осматриваю: %s, в очереди %d."]):format(q.pending or "-", q.queued)
    end
    v.summary:SetText((Tr["Готовы %d из %d. Есть неизвестное: %d.%s"]):format(ready, #items, unknown, queueText))
    v.start:SetShown(CanStart())
    v.report:SetShown(CanStart() and IsInGroup())
    v.reqBtn:SetShown(IsInGuild() and true or false) -- the guild sets them
    local c = Prep.Config()
    local slots = {}
    for _, s in ipairs(c.slots) do slots[#slots + 1] = ns.Lower(Prep.SLOT_NAME[s]) end
    local req = { Tr["чары: "] .. (#slots > 0 and table.concat(slots, ", ") or Tr["не нужны"]) }
    if c.flask then req[#req + 1] = Tr["фласка"] end
    if c.elixirs > 0 then req[#req + 1] = Tr["эликсиров "] .. c.elixirs end
    if c.food then req[#req + 1] = Tr["еда"] end
    if c.dur > 0 then req[#req + 1] = (Tr["прочность от %d%%"]):format(c.dur) end
    v.req:SetText(Tr["Требования: "] .. table.concat(req, "; ") .. ".")
end

---------------------------------------------------------------------------
-- Requirements
---------------------------------------------------------------------------

local function BuildReq(parent)
    local f = UI.Panel(parent, 460, 380)
    f:SetPoint("TOP", 0, -50)
    f:SetFrameLevel(parent:GetFrameLevel() + 40)
    f:EnableMouse(true)
    UI.PanelHeader(f, "gear", Tr["Требования к рейду"])
    local c = {}
    local checks = {}
    local hint = Text(f, 12, C.dim)
    hint:SetPoint("TOPLEFT", 16, -46)
    hint:SetText(Tr["Какие вещи должны быть зачарованы:"])
    for i, s in ipairs(Prep.SLOTS) do
        local col, rowN = (i - 1) % 3, math.floor((i - 1) / 3)
        local ch = UI.Check(f, 20)
        ch:SetPoint("TOPLEFT", 16 + col * 145, -70 - rowN * 28)
        local t = Text(f, 13, C.text)
        t:SetPoint("LEFT", ch, "RIGHT", 6, 0)
        t:SetText(s.name)
        checks[s.id] = ch
    end
    local y = -70 - 4 * 28 - 10
    local flask = UI.Check(f, 20, function(on) c.flask = on end)
    flask:SetPoint("TOPLEFT", 16, y)
    local ft = Text(f, 13, C.text)
    ft:SetPoint("LEFT", flask, "RIGHT", 6, 0)
    ft:SetText(Tr["Фласка"])
    local food = UI.Check(f, 20, function(on) c.food = on end)
    food:SetPoint("TOPLEFT", 161, y)
    local fdt = Text(f, 13, C.text)
    fdt:SetPoint("LEFT", food, "RIGHT", 6, 0)
    fdt:SetText(Tr["Еда (сытость)"])
    local et = Text(f, 13, C.text)
    et:SetPoint("TOPLEFT", 16, y - 38)
    et:SetText(Tr["Эликсиров не меньше"])
    local elix = UI.EditBox(f, 60, 24, "0")
    elix:SetPoint("LEFT", et, "RIGHT", 10, 0)
    elix:SetMaxLetters(2)
    elix:SetNumeric(true)
    f.elix = elix
    local dt = Text(f, 13, C.text)
    dt:SetPoint("LEFT", elix, "RIGHT", 16, 0)
    dt:SetText(Tr["Прочность от, %"])
    local dur = UI.EditBox(f, 50, 24, "0")
    dur:SetPoint("LEFT", dt, "RIGHT", 10, 0)
    dur:SetMaxLetters(3)
    dur:SetNumeric(true)
    f.dur = dur
    local note = Text(f, 11, C.dim)
    note:SetPoint("TOPLEFT", 16, y - 70)
    note:SetPoint("RIGHT", -16, 0)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(true)
    note:SetText(Tr["Фласка засчитывается вместо эликсиров. Мировые бафы показываются, но не требуются. Прочность 0 - не проверять."])
    f.status = Text(f, 12, C.red)
    f.status:SetPoint("BOTTOMLEFT", 16, 50)
    local save = UI.Button(f, 150, 28, Tr["Сохранить"], "green", "check")
    save:SetPoint("BOTTOMLEFT", 16, 14)
    f.save = save
    save:SetScript("OnClick", function()
        local n = tonumber(elix:GetText() ~= "" and elix:GetText() or "0")
        if not n or n < 0 or n > 10 then
            f.status:SetText(Tr["Эликсиров - число от 0 до 10."])
            return
        end
        local low = tonumber(dur:GetText() ~= "" and dur:GetText() or "0")
        if not low or low < 0 or low > 100 then
            f.status:SetText(Tr["Прочность - число от 0 до 100."])
            return
        end
        c.elixirs, c.dur = n, low
        c.slots = {}
        for _, s in ipairs(Prep.SLOTS) do
            if checks[s.id].checked then c.slots[#c.slots + 1] = s.id end
        end
        local ok, err = Prep.SaveConfig(c)
        if not ok then f.status:SetText(err or Tr["Не получилось."]) return end
        f:Hide()
        Status(Tr["Требования сохранены и разосланы гильдии."], true)
        v.Refresh()
    end)
    local close = UI.Button(f, 120, 28, Tr["Закрыть"], "dark", "close")
    close:SetPoint("BOTTOMRIGHT", -16, 14)
    close:SetScript("OnClick", function() f:Hide() end)
    function f:Open()
        c = Prep.Config()
        local set = {}
        for _, s in ipairs(c.slots) do set[s] = true end
        local can = Prep.CanEdit()
        for id, ch in pairs(checks) do
            ch:SetChecked(set[id])
            ch:SetLocked(not can)
        end
        flask:SetChecked(c.flask)
        flask:SetLocked(not can)
        food:SetChecked(c.food)
        food:SetLocked(not can)
        elix:SetText(tostring(c.elixirs))
        elix:EnableMouse(can)
        dur:SetText(tostring(c.dur))
        dur:EnableMouse(can)
        save:SetShown(can)
        f.status:SetText(can and "" or Tr["Менять требования могут глава и те, кто проводит рейды."])
        f:Show()
    end
    f:Hide()
    return f
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

ns.RaidTabs.prep = {
    Build = function(page)
        local w, h = page:GetWidth(), page:GetHeight()
        local panel = UI.Panel(page, w, h - 38)
        panel:SetPoint("TOPLEFT", 0, -38)
        v.start = UI.Button(panel, 170, 26, Tr["Проверить рейд"], "gold", "search", C.gold)
        v.start:SetPoint("TOPLEFT", 10, -8)
        v.start:SetScript("OnClick", function()
            if not IsInGroup() then
                Prep.ReadSelf()
                Prep.UpdateBuffs()
                Status(Tr["Вы не в группе: проверены только вы."], true)
            else
                Prep.Start()
                Status(Tr["Спросил аддоны игроков, остальных осмотрю по очереди. Держитесь рядом с рейдом."], true)
            end
            v.Refresh()
        end)
        UI.Tooltip(v.start, Tr["Проверить рейд"], Tr["Игроки с аддоном сами пришлют свои чары, прочность вещей и запасы. "]
            .. Tr["Остальных аддон осмотрит по одному (нужно быть рядом, не в бою). Бафы видно у всех, кто рядом."])
        v.reqBtn = UI.Button(panel, 130, 26, Tr["Требования"], "dark", "gear")
        v.reqBtn:SetPoint("LEFT", v.start, "RIGHT", 6, 0)
        v.reqBtn:SetScript("OnClick", function() v.reqFrame:Open() end)
        v.report = UI.Button(panel, 140, 26, Tr["В чат рейда"], "dark", "megaphone")
        v.report:SetPoint("TOPRIGHT", -10, -8)
        v.report:SetScript("OnClick", function()
            local lines = Prep.ReportLines()
            if #lines == 0 then
                Status(Tr["Писать нечего: у всех всё есть (или не известно)."], true)
                return
            end
            UI.Confirm((Tr["Написать в чат рейда, чего не хватает (%d строк)?"]):format(#lines), Tr["Написать"], function()
                local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
                local chan = IsInRaid() and "RAID" or "PARTY"
                pcall(send, Tr["[GuildCrown] Подготовка к рейду, чего не хватает:"], chan)
                for i = 1, math.min(#lines, 15) do pcall(send, ns.FitChat(lines[i]), chan) end
                Status(Tr["Написал в чат."], true)
            end)
        end)
        v.summary = Text(panel, 12, C.text)
        v.summary:SetPoint("TOPLEFT", 12, -42)
        v.summary:SetPoint("RIGHT", -12, 0)
        v.summary:SetJustifyH("LEFT")
        v.req = Text(panel, 11, C.dim)
        v.req:SetPoint("TOPLEFT", 12, -60)
        v.req:SetPoint("RIGHT", -12, 0)
        v.req:SetJustifyH("LEFT")
        v.req:SetWordWrap(false)

        for _, col in ipairs(COLS) do
            local t = Text(panel, 11, C.gold)
            t:SetPoint("TOPLEFT", col.x, -84)
            t:SetText(col.text)
            if col.help then UI.HelpText(t, col.help) end
        end
        local rows = math.max(5, math.floor((h - 38 - 140) / 22))
        v.list = UI.ScrollList(panel, rows, 22, function(row)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row.cells = {}
            for _, col in ipairs(COLS) do
                local t = Text(row, col.key == "name" and 13 or 12, C.text)
                t:SetPoint("LEFT", col.x - 4, 0)
                t:SetWidth(col.w)
                t:SetJustifyH("LEFT")
                t:SetWordWrap(false)
                row.cells[col.key] = t
            end
            row:SetScript("OnClick", function(self, button)
                if button ~= "RightButton" or not self.item then return end
                local name = self.item.name
                UI.ContextMenu(name, { { text = Tr["Осмотреть снова"], func = function()
                    Prep.Enqueue(name, true)
                    Status(Tr["Поставил в очередь на осмотр: "] .. name .. ".", true)
                    v.Refresh()
                end } })
            end)
            UI.Tooltip(row, function(self) return self.item and self.item.name end, RowTip)
        end, FillRow)
        v.list:SetPoint("TOPLEFT", 4, -102)
        v.list:SetPoint("RIGHT", -4, 0)
        v.empty = UI.EmptyText(panel, Tr["Соберите группу или рейд и нажмите «Проверить рейд»."], -140)
        v.status = Text(panel, 12, C.green)
        v.status:SetPoint("BOTTOMLEFT", 12, 10)
        v.status:SetPoint("RIGHT", -12, 0)
        v.status:SetJustifyH("LEFT")
        v.reqFrame = BuildReq(page)
        -- Buffs change all the time: look again every few seconds.
        local elapsed = 0
        panel:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= 5 then
                elapsed = 0
                Prep.UpdateBuffs()
            end
        end)
    end,
    Refresh = function()
        Status("")
        Prep.UpdateBuffs()
        v.Refresh()
    end,
}

local pendingRefresh = false
ns.Listen("PREP_CHANGED", function()
    if pendingRefresh or not (v.list and v.list:IsVisible()) then return end
    pendingRefresh = true
    C_Timer.After(0.3, function()
        pendingRefresh = false
        v.Refresh()
    end)
end)
ns.Listen("SYNC_CHANGED", function(coll)
    if coll == ns.Attendance.CFG and v.list and v.list:IsVisible() then v.Refresh() end
end)

ns.RaidPrepView = v -- for debugging
