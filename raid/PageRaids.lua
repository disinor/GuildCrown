-- GuildCrown: "Рейды" page — raid sessions: plan, run, pause, finish; who was
-- there and for how long, boss kills, the reserve.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local R = ns.Raids

local view = {}
local form = {}
view.form = form -- for tests

local STATUS_COLOR = {
    plan = C.yellow, live = C.green, pause = { 1, 0.6, 0.2 }, done = C.dim, cancel = C.faint,
}
local WEEKDAYS = { Tr["Вс"], Tr["Пн"], Tr["Вт"], Tr["Ср"], Tr["Чт"], Tr["Пт"], Tr["Сб"] }

local function WhenText(at)
    local t = date("*t", at)
    return ("%s %02d.%02d %02d:%02d"):format(WEEKDAYS[t.wday], t.day, t.month, t.hour, t.min)
end

-- "1 ч 05 мин", "35 мин"
local function DurText(sec)
    local m = math.floor(sec / 60)
    if m < 60 then return m .. Tr[" мин"] end
    return (Tr["%d ч %02d мин"]):format(math.floor(m / 60), m % 60)
end

local function Colored(text, color)
    return ("|c%s%s|r"):format(UI.Hex(color), text)
end

local function Status(text, good)
    view.status:SetText(text or "")
    view.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

local function Result(ok, err, okText)
    if ok then Status(okText or "", true) else Status(err or Tr["Не получилось."]) end
    view.Refresh()
end

-- Done("Готово.", Action(...)): the action's error text reaches the status line.
local function Done(okText, ok, err)
    Result(ok, err, okText)
end

---------------------------------------------------------------------------
-- Raids made on the "События" page: an event of the kind "raid" that no raid record is
-- linked to. It is only shown here, nothing is stored; its id in the list is "ev:<event>".
---------------------------------------------------------------------------

local function EventRaid(id)
    local ev = type(id) == "string" and id:match("^ev:(.+)$")
    local e = ev and ns.Events.Get(ev)
    if not e or e.kind ~= "raid" or ns.Events.IsPast(e) then return nil end
    return { event = true, n = e.title, m = R.MapForName(e.title), z = "", st = "plan", ps = e.at, pe = e.at,
        by = e.by, lead = ns.Events.LeadOf(ev), note = e.note, ev = ev, p = {}, bench = {}, k = {} }
end

-- A raid of an allied guild (field ally): its id in the list is "al:<id>".
local function AllyRaid(id)
    local xid = type(id) == "string" and id:match("^al:(.+)$")
    local d, guild = ns.AllyEvents.Get(xid)
    if not d or d.k ~= "raid" then return nil end
    return { ally = xid, guild = guild, n = d.x, m = R.MapForName(d.x), z = "", st = "plan", ps = d.a, pe = d.a }
end

-- A raid record, or a raid that is only an event so far (field event).
local function Find(id)
    return R.Get(id) or EventRaid(id)
end

-- The raids, and among the planned ones the events without a record.
local function Items()
    local items, linked = R.List(), {}
    for _, d in ns.Sync.Each(R.COLL) do
        if d.ev then linked[d.ev] = true end
    end
    local more = {}
    for _, it in ipairs(ns.Events.List()) do
        if not linked[it.id] then more[#more + 1] = "ev:" .. it.id end
    end
    for _, it in ipairs(ns.AllyEvents.List("raid")) do more[#more + 1] = "al:" .. it.id end
    for _, id in ipairs(more) do
        local d = EventRaid(id) or AllyRaid(id)
        if d then
            local pos = 1
            while items[pos] and (items[pos].d.st == "live" or items[pos].d.st == "pause"
                or items[pos].d.st == "plan" and items[pos].d.ps <= d.ps) do pos = pos + 1 end
            table.insert(items, pos, { id = id, d = d })
        end
    end
    return items
end

---------------------------------------------------------------------------
-- List of raids
---------------------------------------------------------------------------

local function FillListRow(row, item)
    local d = item.d
    row.item = item
    row.sel:SetShown(item.id == view.selected)
    row.name:SetText(d.n)
    row.sub:SetText(("%s  %s"):format(WhenText(d.t0 or d.ps), ns.Data.PlaceName(d.z or "")))
    row.state:SetText(R.STATUS[d.st])
    row.state:SetTextColor(UI.Unpack(STATUS_COLOR[d.st]))
    if d.ally then
        row.sub:SetText(WhenText(d.ps) .. "  «" .. d.guild .. "»")
        row.state:SetText("|cff40ff40" .. Tr["союз"] .. "|r")
    end
    local tactics = ns.BossesView.FirstOf(d.m) ~= nil
    row.tactics:SetShown(tactics)
    row.sub:SetPoint("RIGHT", tactics and -82 or -6, 0)
end

local function MakeListRow(row)
    row.sel = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.16, 1)
    row.sel:SetAllPoints()
    row.name = Text(row, 13, C.gold)
    row.name:SetPoint("TOPLEFT", 8, -4)
    row.name:SetPoint("RIGHT", -80, 0)
    row.name:SetWordWrap(false)
    row.state = Text(row, 11, C.dim)
    row.state:SetPoint("TOPRIGHT", -6, -5)
    row.sub = Text(row, 11, C.dim)
    row.sub:SetPoint("BOTTOMLEFT", 8, 5)
    row.sub:SetWordWrap(false)
    row.tactics = UI.Button(row, 72, 18, Tr["Тактики"], "dark")
    row.tactics:SetPoint("BOTTOMRIGHT", -4, 3)
    row.tactics:SetScript("OnClick", function() ns.BossesView.OpenMap(row.item.d.m) end)
    UI.Tooltip(row.tactics, Tr["Посмотреть тактики"], Tr["Открыть вкладку «Тактики» на боссах этого рейда."])
    row:SetScript("OnClick", function(self)
        view.selected = self.item.id
        Status("")
        view.Refresh()
    end)
end

---------------------------------------------------------------------------
-- Participants of the selected raid
---------------------------------------------------------------------------

-- Rows: everyone in the record, plus static members who never came.
local function People(id, d)
    local list = {}
    local seen = {}
    local total = R.Duration(d)
    local facts = d.st == "done" and ns.Attendance.RaidFacts(d) or {}
    for _, name in ipairs(R.People(d)) do
        seen[name] = true
        local sec = R.Presence(d, name)
        local state
        if R.InRaidNow(d, name) then state = "in"
        elseif R.IsBench(d, name) and sec == 0 then state = "bench"
        elseif sec > 0 then state = (d.st == "done") and "was" or "left"
        else state = "none" end
        if state == "none" and R.IsExcused(d, name) then state = "excused" end
        local f = facts[name] or {}
        list[#list + 1] = { name = name, sec = sec, share = total > 0 and sec / total or 0, state = state,
            bench = R.IsBench(d, name), late = f.late and not f.bench, early = f.early and not f.bench }
    end
    local st = d.s and ns.Statics.Get(d.s)
    if st then
        for _, slot in pairs(st.slots) do
            if slot.n and not seen[slot.n] then
                seen[slot.n] = true
                list[#list + 1] = { name = slot.n, sec = 0, share = 0, state = "none", static = true }
            end
        end
    end
    -- The plan: who signed up to the event or answered the static's call.
    local plan = ns.RaidReport.Plan(d)
    for name in pairs(plan) do
        if not seen[name] then
            seen[name] = true
            list[#list + 1] = { name = name, sec = 0, share = 0,
                state = R.IsExcused(d, name) and "excused" or "none" }
        end
    end
    local planned = next(plan) ~= nil
    for _, p in ipairs(list) do
        p.plan = plan[p.name]
        p.planned = planned
        p.upcoming = d.st == "plan"
    end
    local order = { ["in"] = 0, was = 1, left = 1, bench = 2, excused = 3, none = 4 }
    -- Coming, late, not sure, refused, static members without an answer, no answer: the
    -- order of the "События" page.
    local answer = { Y = 0, L = 1, M = 2, N = 3, S = 4 }
    table.sort(list, function(a, b)
        local pa, pb = answer[a.plan] or 5, answer[b.plan] or 5
        if a.upcoming and pa ~= pb then return pa < pb end
        if order[a.state] ~= order[b.state] then return order[a.state] < order[b.state] end
        if a.sec ~= b.sec then return a.sec > b.sec end
        if pa ~= pb then return pa < pb end
        return a.name < b.name
    end)
    return list
end

local STATE_TEXT = {
    ["in"] = Colored(Tr["в рейде"], C.green), left = Colored(Tr["вышел"], C.yellow), was = Colored(Tr["был"], C.green),
    bench = Colored(Tr["резерв"], C.text), none = Colored(Tr["не пришёл"], C.red),
    excused = Colored(Tr["уважительно"], C.dim),
}

local PLAN_TAG = { N = Tr["предупредил"], L = Tr["обещал опоздать"], M = Tr["не был уверен"] }

-- The status with what the plan said, e.g. "не пришёл, предупредил".
local function StateText(p)
    if p.upcoming then
        if p.plan == "S" then return Colored(Tr["в составе"], C.dim) end
        if p.bench and not p.plan then return STATE_TEXT.bench end
        return ns.Events.AnswerText(p.plan)
    end
    local text = STATE_TEXT[p.state]
    if p.state == "none" and p.plan == "N" then
        return Colored(Tr["не пришёл, предупредил"], C.dim)
    end
    if (p.state == "in" or p.state == "was" or p.state == "left") then
        if p.planned and not p.plan and not p.bench then text = text .. Colored(Tr[", вне плана"], C.yellow) end
        if p.plan == "N" then text = text .. Colored(Tr[", хотя отказался"], C.yellow) end
    elseif p.plan and PLAN_TAG[p.plan] then
        text = text .. Colored(", " .. PLAN_TAG[p.plan], C.dim)
    end
    return text
end

local function FillPerson(row, p)
    row.p = p
    local m = ns.Roster.Get(p.name)
    row.name:SetText(p.name .. (m and "" or Colored(Tr["  не из гильдии"], C.faint)))
    row.name:SetTextColor(UI.Unpack(UI.MemberColor(m, C.text)))
    row.time:SetText((p.sec > 0 or p.state == "in") and DurText(p.sec) or "—")
    row.share:SetText(p.sec > 0 and (math.floor(p.share * 100 + 0.5) .. "%") or "")
    local tags = {}
    if p.bench and p.state ~= "bench" then tags[#tags + 1] = Tr["резерв"] end
    if p.late then tags[#tags + 1] = Tr["опоздал"] end
    if p.early then tags[#tags + 1] = Tr["ушёл раньше"] end
    row.state:SetText(StateText(p) .. (#tags > 0 and Colored(", " .. table.concat(tags, ", "), C.dim) or ""))
end

-- What the lead can do with a player of the raid, added to `items`.
local function PersonItems(name, items)
    local id, d = view.selected, view.selected and R.Get(view.selected)
    if not (d and R.CanRun(d)) then return end
    if R.IsBench(d, name) then
        items[#items + 1] = { text = Tr["Убрать из резерва"], func = function()
            Done(name .. Tr[" убран из резерва."], R.SetBench(id, name, false))
        end }
    else
        items[#items + 1] = { text = Tr["В резерв"], func = function()
            Done(name .. Tr[" в резерве."], R.SetBench(id, name, true))
        end }
    end
    if R.IsExcused(d, name) then
        items[#items + 1] = { text = Tr["Снять уважительную причину"], func = function()
            Done(Tr["Отметка снята: "] .. name .. ".", R.SetExcused(id, name, false))
        end }
    elseif R.Presence(d, name) == 0 then
        items[#items + 1] = { text = Tr["Отсутствует по уважительной причине"], func = function()
            Done(name .. Tr[": уважительная причина."], R.SetExcused(id, name, true))
        end }
    end
    if name ~= d.lead and ns.Perms.Can(name, "raids") then
        items[#items + 1] = { text = Tr["Передать рейд этому игроку"], func = function()
            UI.Confirm((Tr["Передать рейд «%s» игроку %s? Вести учёт будет его клиент."]):format(d.n, name),
                Tr["Передать"], function() Done(Tr["Рейд передан: "] .. name .. ".", R.SetLead(id, name)) end)
        end }
    end
end

local function PersonMenu(row)
    if not row.p then return end
    local items = {}
    PersonItems(row.p.name, items)
    if #items > 0 then UI.ContextMenu(row.p.name, items) end
end

---------------------------------------------------------------------------
-- Detail of the selected raid
---------------------------------------------------------------------------

local function BossText(d)
    if #d.k == 0 then return Tr["Боссы: пока никого."] end
    local parts = {}
    local kills, wipes = 0, 0
    for _, k in ipairs(d.k) do
        if k[3] == 1 then
            kills = kills + 1
            parts[#parts + 1] = Colored(ns.Data.BossName(k[1], k[4]), C.green) .. " " .. date("%H:%M", d.t0 + k[2])
        else
            wipes = wipes + 1
        end
    end
    local raid = d.m ~= 0 and ns.Data.Raid(d.m)
    local head = raid and (Tr["Боссы %d/%d"]):format(kills, #raid.bosses) or (Tr["Боссы: "] .. kills)
    return head .. (wipes > 0 and (Tr[", вайпов "] .. wipes) or "") .. (#parts > 0 and (": " .. table.concat(parts, ", ")) or "")
end

local function UpdateButtons(id, d)
    local can = d and not d.event and R.CanRun(d)
    local st = d and d.st
    local show = {
        -- The named lead; anybody with the right while nobody is named.
        run = d and d.event and R.CanCreate() and (d.lead or ns.PlayerName()) == ns.PlayerName(),
        start = can and st == "plan", pause = can and st == "live", resume = can and st == "pause",
        finish = can and (st == "live" or st == "pause"), cancel = can and st == "plan",
        edit = can and (st == "plan" or st == "live" or st == "pause"),
        delete = d and d.event and ns.Events.CanManage(ns.Events.Get(d.ev))
            or can and (st == "plan" or st == "done" or st == "cancel"),
        reopen = can and st == "done",
        export = st == "done",
        chat = st == "done" and can,
        event = can and st == "plan" and not (d.ev and ns.Events.Get(d.ev)) and ns.Events.CanCreate(),
        award = st == "done" and ns.EPGP.ICan() and not ns.EPGP.RaidAwarded(id),
    }
    local x = 0
    for _, key in ipairs({ "run", "start", "pause", "resume", "finish", "edit", "event", "cancel", "reopen", "award", "export", "chat", "delete" }) do
        local b = view.buttons[key]
        b:SetShown(show[key] and true or false)
        if show[key] then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", view.under, "TOPLEFT", 12 + x, 0)
            x = x + b:GetWidth() + 6
        end
    end
end

-- A planned raid with a sign-up shows the block of the "События" page (ui/SignupList.lua)
-- in place of the raid's own list, which is about who came. Returns true when it does.
local function UpdateSignup(d)
    local plan = d.st == "plan"
    local open = plan and d.ev ~= nil and ns.Events.Get(d.ev) ~= nil
    view.signup:SetShown(open)
    view.facts:SetShown(not open)
    view.search:SetShown(not open)
    view.counts:SetShown(not plan)
    view.signText:SetText(plan and not open and not R.CanRun(d) and Tr["Запись на этот рейд не открыта."] or "")
    -- A planned raid has no bosses and nobody in it yet: the note takes the place of the counts.
    view.note:ClearAllPoints()
    if plan then
        view.bosses:SetText("")
        view.note:SetPoint("TOPLEFT", view.detailBody, "TOPLEFT", 12, -76)
    else
        view.note:SetPoint("TOPLEFT", view.bosses, "BOTTOMLEFT", 0, -4)
    end
    view.note:SetPoint("RIGHT", view.detailBody, "RIGHT", plan and not open and -160 or -12, 0)
    if open then view.signup:SetEvent(d.ev) end
    return open
end

local NOTE_LINES, NOTE_LINE_H, NOTE_EXTRA = 3, 14, 30

local function UpdateDetail()
    local id = view.selected
    local d = id and Find(id)
    if view.award:IsShown() and (view.award.id ~= id or not d or ns.EPGP.RaidAwarded(id)) then view.award:Hide() end
    view.detailBody:SetShown(d ~= nil)
    local theirs = AllyRaid(id)
    view.ally:SetEvent(theirs and theirs.ally)
    view.detailEmpty:SetShown(d == nil and not theirs)
    UpdateButtons(id, d)
    if not d then return end
    view.title:SetText(d.n)
    local gather
    if d.event then gather = R.CanCreate() and (d.lead or ns.PlayerName()) == ns.PlayerName()
    else gather = (d.st == "plan" or d.st == "live" or d.st == "pause") and R.CanRun(d) end
    view.gather:SetShown(gather and true or false)
    view.title:SetPoint("RIGHT", gather and -156 or -12, 0)
    local st = d.s and ns.Statics.Get(d.s)
    view.sub:SetText((Tr["%s%s  |  лидер: %s"]):format(d.z ~= "" and ns.Data.PlaceName(d.z) or Tr["Рейд не выбран"],
        st and (Tr["  |  статик «"] .. st.name .. "»") or "", d.lead or ""))
    local allies = d.ev and ns.Events.Get(d.ev)
    allies = allies and ns.AllyEvents.Text(allies.al)
    if d.event then view.sub:SetText(Tr["Из событий  |  создал: "] .. d.by .. Tr["  |  лидер: "] .. (d.lead or Tr["не назначен"])) end
    if allies then view.sub:SetText(view.sub:GetText() .. Tr["  |  союзники: "] .. allies) end
    local change = (d.st == "plan" or d.st == "live" or d.st == "pause")
    if d.event then change = ns.Events.CanSetLead(d.ev) else change = change and R.CanSetLead(d) end
    view.setLead:SetShown(change)
    view.sub:SetPoint("RIGHT", change and -130 or -12, 0)
    local stateText = Colored(R.STATUS[d.st], STATUS_COLOR[d.st])
    local timing
    if d.st == "plan" or d.st == "cancel" then
        timing = (Tr["план: %s - %s"]):format(WhenText(d.ps), date("%H:%M", d.pe))
        if d.event then timing = WhenText(d.ps) end
    else
        timing = (Tr["начат %s, идёт %s"]):format(WhenText(d.t0), DurText(R.Duration(d)))
        if d.t1 then timing = ("%s - %s, %s"):format(WhenText(d.t0), date("%H:%M", d.t1), DurText(R.Duration(d))) end
    end
    view.state:SetText(stateText .. "   " .. timing)
    local people = People(id, d)
    local inNow, ever, guests = 0, 0, 0
    for _, p in ipairs(people) do
        if p.state == "in" then inNow = inNow + 1 end
        if p.sec > 0 or p.state == "in" then
            ever = ever + 1
            if not ns.EPGP.InGuild(p.name) then guests = guests + 1 end
        end
    end
    if d.st == "done" then
        -- A finished raid is where points are given: guild members only, the
        -- others are just counted.
        local own = {}
        for _, p in ipairs(people) do
            if ns.EPGP.InGuild(p.name) then own[#own + 1] = p end
        end
        people = own
        view.counts:SetText((Tr["Было всего: %d   Не из гильдии: %d   В резерве: %d"]):format(ever, guests, #d.bench))
    else
        view.counts:SetText((Tr["В рейде сейчас: %d   Было всего: %d   В резерве: %d"]):format(inNow, ever, #d.bench))
    end
    view.bosses:SetText(BossText(d))
    local open = UpdateSignup(d)
    view.note:SetText((d.note or "") ~= "" and (Tr["Заметка: "] .. d.note) or "")
    -- The note of a planned raid takes up to three lines and moves what is under it.
    local planned = d.st == "plan"
    view.note:SetWordWrap(planned)
    view.note:SetMaxLines(planned and NOTE_LINES or 1)
    local extra = planned and d.note and d.note ~= "" and (view.note:GetStringHeight() or 0) - NOTE_LINE_H or 0
    view.under:SetPoint("TOPLEFT", 0, -96 - math.max(0, math.min(extra, NOTE_EXTRA)))
    view.people:SetItems(view.search:Filter(people))
    view.peopleEmpty:SetShown(not open and #view.people.items == 0 and view.search:Active())
    local planLine = d.st ~= "plan" and ns.RaidReport.PlanLine(d)
    view.plan:SetText(planLine or (d.st == "plan" and not open and R.CanRun(d) and ns.Events.CanCreate() and Colored(Tr["Записи нет: нажмите «Открыть запись», чтобы игроки отметились."], C.dim) or ""))
    local live = d.st == "live" and d.lead == ns.PlayerName()
    view.hint:SetText(live and Tr["Учёт ведёт ваш клиент: держите игру открытой до конца рейда."]
        or (d.st == "live" and (Tr["Учёт ведёт клиент "] .. d.lead .. ".") or ""))
end

function view.Refresh()
    if not view.list then return end
    local items = Items()
    -- Somebody has taken the event's raid: its record takes the place of the event.
    local ev = view.selected and view.selected:match("^ev:(.+)$")
    view.selected = ev and R.OfEvent(ev) or view.selected
    if view.selected and not Find(view.selected) and not AllyRaid(view.selected) then view.selected = nil end
    if not view.selected and items[1] then view.selected = items[1].id end
    view.list:SetItems(items)
    view.listEmpty:SetShown(#items == 0)
    view.create:SetShown(R.CanCreate())
    UpdateDetail()
end

---------------------------------------------------------------------------
-- Form: new raid / edit
---------------------------------------------------------------------------

local function DayStart(offset)
    local t = date("*t")
    return time({ year = t.year, month = t.month, day = t.day + offset, hour = 12 })
end

local function DayItems()
    local items = {}
    for offset = 0, 20 do
        local t = date("*t", DayStart(offset))
        local name = ("%s %02d.%02d"):format(WEEKDAYS[t.wday], t.day, t.month)
        if offset == 0 then name = Tr["Сегодня, "] .. name elseif offset == 1 then name = Tr["Завтра, "] .. name end
        items[#items + 1] = { value = offset, text = name }
    end
    return items
end

local function FormStart()
    local t = date("*t", DayStart(form.day or 0))
    return time({ year = t.year, month = t.month, day = t.day, hour = form.hour or 20, min = form.min or 0, sec = 0 })
end

local function RaidItems()
    local items = {}
    for _, r in ipairs(ns.Data.LiveRaids()) do
        items[#items + 1] = { value = r.id, text = r.name .. " (" .. r.size .. ")" }
    end
    items[#items + 1] = { value = 0, text = Tr["Другое"] }
    return items
end

local function StaticItems()
    local items = { { value = "", text = Tr["Без статика"] } }
    for _, item in ipairs(ns.Statics.List()) do
        items[#items + 1] = { value = item.id, text = item.d.name }
    end
    return items
end

-- The event whose limits the form shows: the linked one if the player may change it.
local function FormEvent()
    local ev = form.eventValue
    local d = ev and ev ~= "" and ev ~= "new" and ns.Events.Get(ev) or nil
    return d and ns.Events.CanManage(d) and not ns.Events.IsPast(d) and d or nil
end

-- A new sign-up starts with "level 60 and above"; the leader may change it.
local NEW_LIMITS = { lo = 60 }

-- Level and gear score belong to the sign-up: without one there is nothing to limit.
local function UpdateLimits(load)
    local d = FormEvent()
    if load then
        -- A new sign-up is for the raid's static, until something else is chosen.
        form.audValue = ns.Audience.ToValue(d and d.aud
            or ns.RaidReport.EventAudience(form.staticValue ~= "" and form.staticValue or nil))
        form.aud:SetItems(ns.Audience.Items())
        form.aud:SetValue(form.audValue)
        form.allies:Set(d and d.al)
    end
    if load then form.level:Set(d and d.aud or form.eventValue == "new" and NEW_LIMITS or nil) else form.level:Update() end
    local on = d ~= nil or form.eventValue == "new"
    form.level:SetShown(on)
    form.aud:SetShown(on)
    form.allies:SetShown(on)
    for _, t in ipairs(form.limitLabels) do t:SetShown(on) end
end

local function BuildForm(parent)
    local f = UI.Panel(parent, parent:GetWidth(), parent:GetHeight())
    f:SetPoint("TOPLEFT")
    f:SetFrameLevel(parent:GetFrameLevel() + 30)
    f:EnableMouse(true)
    form.frame = f
    form.header = UI.PanelHeader(f, "swords", Tr["Новый рейд"])
    local x, w = 130, parent:GetWidth() - 130 - 16
    local function Label(y, text)
        local t = Text(f, 13, C.dim)
        t:SetPoint("TOPLEFT", 16, y - 5)
        t:SetText(text)
        return t
    end
    Label(-52, Tr["Статик"])
    form.static = UI.Dropdown(f, w, 26, function(v)
        form.staticValue = v
        local st = v ~= "" and ns.Statics.Get(v)
        if st and form.name:GetText() == "" then form.name:SetText(st.name) end
        if st and st.raid ~= "" then
            local map = R.MapForName(st.raid)
            if map ~= 0 then
                form.mapValue = map
                form.map:SetValue(map)
            end
        end
        if form.eventValue == "new" then
            form.audValue = ns.Audience.ToValue(ns.RaidReport.EventAudience(st and v or nil))
            form.aud:SetValue(form.audValue)
        end
        UpdateLimits()
    end)
    form.static:SetPoint("TOPLEFT", x, -52)

    Label(-88, Tr["Название"])
    form.name = UI.EditBox(f, w, 26, Tr["например, «Обитель, полный клир»"])
    form.name:SetPoint("TOPLEFT", x, -88)
    form.name:SetMaxLetters(50)

    Label(-124, Tr["Рейд"])
    form.map = UI.Dropdown(f, w, 26, function(v) form.mapValue = v end)
    form.map:SetPoint("TOPLEFT", x, -124)

    Label(-160, Tr["Начало"])
    form.dayPick = UI.Dropdown(f, 190, 26, function(v) form.day = v end)
    form.dayPick:SetPoint("TOPLEFT", x, -160)
    form.hourPick = UI.Dropdown(f, 70, 26, function(v) form.hour = v end)
    form.hourPick:SetPoint("LEFT", form.dayPick, "RIGHT", 6, 0)
    local hours = {}
    for h = 0, 23 do hours[#hours + 1] = { value = h, text = ("%02d"):format(h) } end
    form.hourPick:SetItems(hours)
    form.minPick = UI.Dropdown(f, 70, 26, function(v) form.min = v end)
    form.minPick:SetPoint("LEFT", form.hourPick, "RIGHT", 6, 0)
    form.minPick:SetItems({ { value = 0, text = ":00" }, { value = 15, text = ":15" },
        { value = 30, text = ":30" }, { value = 45, text = ":45" } })

    Label(-196, Tr["Длительность"])
    form.durPick = UI.Dropdown(f, 190, 26, function(v) form.dur = v end)
    form.durPick:SetPoint("TOPLEFT", x, -196)
    local durs = {}
    for h = 1, 6 do durs[#durs + 1] = { value = h * 3600, text = h .. Tr[" ч"] } end
    form.durPick:SetItems(durs)

    Label(-232, Tr["Заметка"])
    form.note = UI.EditBox(f, w, 26, Tr["сбор, требования, тактика..."])
    form.note:SetPoint("TOPLEFT", x, -232)
    form.note:SetMaxLetters(200)

    Label(-268, Tr["Запись"])
    form.event = UI.Dropdown(f, w, 26, function(v)
        form.eventValue = v
        UpdateLimits(true)
    end)
    form.event:SetPoint("TOPLEFT", x, -268)
    UI.Tooltip(form.event, Tr["Запись"], Tr["Событие, на которое игроки отмечаются «Буду / Опоздаю / Не уверен / Не смогу». "]
        .. Tr["По ответам и составу статика после рейда видно, кто обещал и не пришёл."])

    form.limitLabels = { Label(-304, Tr["Кому"]), Label(-340, Tr["Союзникам"]), Label(-376, Tr["Уровень"]), Label(-412, Tr["ГС"]) }
    form.aud = UI.Dropdown(f, w, 26, function(v)
        form.audValue = v
        form.level:Update()
    end)
    form.aud:SetPoint("TOPLEFT", x, -304)
    form.allies = UI.AllyPick(f, w, 26)
    form.allies:SetPoint("TOPLEFT", x, -340)
    form.level = UI.LevelLimit(f, x, -376, function()
        local d, aud = FormEvent(), ns.Audience.FromValue(form.audValue)
        aud.c = d and d.aud.c
        return aud
    end, true)

    local about = Text(f, 11, C.dim)
    about:SetPoint("TOPLEFT", 16, -450)
    about:SetPoint("RIGHT", -16, 0)
    about:SetWordWrap(true)
    about:SetJustifyH("LEFT")
    about:SetText(Tr["Когда нажмёте «Начать», ваш клиент будет записывать, кто и сколько времени был в рейдовой "]
        .. Tr["группе, и убитых боссов. Запас статика попадёт в резерв рейда."])

    form.status = Text(f, 12, C.red)
    form.status:SetPoint("TOPLEFT", 16, -486)
    form.status:SetPoint("RIGHT", -16, 0)
    form.save = UI.Button(f, 180, 30, Tr["Сохранить"], "green", "check")
    form.save:SetPoint("TOPLEFT", 16, -506)
    form.cancel = UI.Button(f, 140, 30, Tr["Отмена"], "dark", "close")
    form.cancel:SetPoint("LEFT", form.save, "RIGHT", 8, 0)
    form.cancel:SetScript("OnClick", function() f:Hide() end)
    form.save:SetScript("OnClick", function()
        local ps = FormStart()
        local newEvent = form.eventValue == "new"
        local linked = FormEvent()
        local aud
        if newEvent or linked then
            local audErr
            aud, audErr = form.level:Audience()
            if not aud then
                form.status:SetText(audErr)
                return
            end
        end
        local ok, err, id = R.Save(form.id, {
            name = form.name:GetText(), map = form.mapValue or 0, static = form.staticValue ~= "" and form.staticValue or nil,
            ps = ps, pe = ps + (form.dur or 3 * 3600), note = form.note:GetText(),
            event = newEvent and "" or (form.eventValue or ""),
        })
        if not ok then
            form.status:SetText(err or Tr["Не получилось сохранить."])
            return
        end
        if newEvent then
            local eok, eerr = ns.RaidReport.CreateEvent(id, aud, form.allies:Get())
            if not eok then
                f:Hide()
                view.selected = id
                Result(false, Tr["Рейд сохранён, но событие не создано: "] .. (eerr or Tr["ошибка"]) .. ".")
                return
            end
        end
        local Same, Choice = ns.Audience.ToValue, ns.AllyEvents.Choice
        if linked and (aud.lo ~= linked.aud.lo or aud.hi ~= linked.aud.hi or aud.gs ~= linked.aud.gs
            or Same(aud) ~= Same(linked.aud) or Choice(form.allies:Get()) ~= Choice(linked.al)) then
            local eok, eerr = ns.Events.Save(form.eventValue, { title = linked.title, kind = linked.kind,
                at = linked.at, note = linked.note, aud = aud, allies = form.allies:Get() or "" })
            if not eok then
                form.status:SetText(eerr or Tr["Не получилось сохранить."])
                return
            end
        end
        f:Hide()
        view.selected = id
        Result(true, nil, form.id and Tr["Рейд сохранён."] or Tr["Рейд создан. Нажмите «Начать», когда соберётесь."])
    end)
    f:Hide()
end

function view.OpenForm(id)
    local d = id and R.Get(id)
    form.id = d and id or nil
    form.header:SetText(d and Tr["Изменить рейд"] or Tr["Новый рейд"])
    form.status:SetText("")
    form.map:SetItems(RaidItems())
    form.static:SetItems(StaticItems())
    form.dayPick:SetItems(DayItems())
    local ps = d and d.ps or (DayStart(0) + 8 * 3600) -- today 20:00
    local t = date("*t", ps)
    local today = date("*t")
    local offset = math.floor((time({ year = t.year, month = t.month, day = t.day, hour = 12 })
        - time({ year = today.year, month = today.month, day = today.day, hour = 12 })) / 86400 + 0.5)
    form.day, form.hour, form.min = math.max(0, math.min(20, offset)), t.hour, t.min - t.min % 15
    form.dayPick:SetValue(form.day)
    form.hourPick:SetValue(form.hour)
    form.minPick:SetValue(form.min)
    form.dur = d and math.max(3600, math.floor((d.pe - d.ps) / 3600 + 0.5) * 3600) or 3 * 3600
    form.durPick:SetValue(form.dur)
    form.mapValue = d and d.m or (ns.Data.LiveRaids()[1] and ns.Data.LiveRaids()[1].id or 0)
    form.map:SetValue(form.mapValue)
    form.staticValue = d and d.s or ""
    form.static:SetValue(form.staticValue)
    local events = { { value = "", text = Tr["Без записи"] } }
    if ns.Events.CanCreate() and not (d and d.ev and ns.Events.Get(d.ev)) then
        events[#events + 1] = { value = "new", text = Tr["Создать событие для записи"] }
    end
    for _, it in ipairs(ns.RaidReport.EventItems()) do events[#events + 1] = it end
    form.event:SetItems(events)
    form.eventValue = d and d.ev or (ns.Events.CanCreate() and "new" or "")
    if d and d.ev and not ns.Events.Get(d.ev) then form.eventValue = "" end
    form.event:SetValue(form.eventValue)
    UpdateLimits(true)
    form.name:SetText(d and d.n or "")
    form.note:SetText(d and d.note or "")
    form.frame:Show()
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

local function ActionButton(key, w, label, style, glyph, fn)
    local b = UI.Button(view.detail, w, 26, label, style, glyph)
    b:SetScript("OnClick", fn)
    view.buttons[key] = b
end

-- "Начислить очки": one amount for the raid, filled in from the settings.
local function BuildAward(parent)
    local E = ns.EPGP
    local f = UI.Panel(parent, 460, 220)
    f:SetPoint("TOP", 0, -90)
    f:SetFrameLevel(parent:GetFrameLevel() + 40)
    f:EnableMouse(true)
    UI.PanelHeader(f, "plus", Tr["Начислить очки за рейд"])
    local label = Text(f, 13, C.dim)
    label:SetPoint("TOPLEFT", 16, -55)
    label:SetText(Tr["Каждому, EP"])
    f.amount = UI.EditBox(f, 100, 26, "")
    f.amount:SetPoint("TOPLEFT", 120, -50)
    f.amount:SetMaxLetters(8)
    f.setup = UI.Button(f, 190, 26, Tr["Сумма по умолчанию"], "dark", "gear")
    f.setup:SetPoint("LEFT", f.amount, "RIGHT", 8, 0)
    f.setup:SetScript("OnClick", function()
        f:Hide()
        view.ShowTab("epgp")
        ns.RaidEPGPView.settings:Open()
    end)
    UI.Tooltip(f.setup, Tr["Сумма по умолчанию"], Tr["Открыть настройки EPGP: «EP за рейд» и «EP за босса». Из них складывается сумма, которая подставляется сюда."])
    f.info = Text(f, 12, C.text)
    f.info:SetPoint("TOPLEFT", 16, -90)
    f.info:SetPoint("RIGHT", -16, 0)
    f.info:SetJustifyH("LEFT")
    f.info:SetWordWrap(true)
    f.status = Text(f, 12, C.red)
    f.status:SetPoint("BOTTOMLEFT", 16, 50)
    f.status:SetPoint("RIGHT", -16, 0)
    f.status:SetJustifyH("LEFT")
    f.save = UI.Button(f, 160, 28, Tr["Начислить"], "green", "check")
    f.save:SetPoint("BOTTOMLEFT", 16, 14)
    f.cancel = UI.Button(f, 120, 28, Tr["Закрыть"], "dark", "close")
    f.cancel:SetPoint("BOTTOMRIGHT", -16, 14)
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    function f:Update()
        local rd = self.id and R.Get(self.id)
        if not rd then return end
        local amount = E.ParseAmount(self.amount:GetText())
        if not amount then
            self.info:SetText(Colored(Tr["Введите сумму больше нуля."], C.dim))
            return
        end
        local n, sum, less = 0, 0, {}
        for name, a in pairs(E.RaidAward(rd, amount)) do
            n, sum = n + 1, sum + a.ep
            if a.ep < amount then less[#less + 1] = name .. " " .. E.Num(a.ep) end
        end
        table.sort(less)
        local text = (Tr["Получат: %d, всего %s EP."]):format(n, E.Num(sum))
        if #less > 0 then
            local more = #less - 5
            text = text .. "\n" .. Colored(Tr["Меньше (пропустили боссов или штраф): "]
                .. table.concat(less, ", ", 1, math.min(#less, 5)) .. (more > 0 and " +" .. more or ""), C.dim)
        end
        self.info:SetText(text)
    end
    local function Save()
        local amount = E.ParseAmount(f.amount:GetText())
        if not amount then f.status:SetText(Tr["Введите сумму больше нуля."]) return end
        local ok, err = E.AwardRaid(f.id, amount)
        if not ok then f.status:SetText(err or Tr["Не получилось."]) return end
        f:Hide()
        Done((Tr["Начислено по %s EP за рейд."]):format(E.Num(amount)), true)
    end
    f.save:SetScript("OnClick", Save)
    f.amount:SetScript("OnEnterPressed", Save)
    f.amount:SetScript("OnEscapePressed", function() f:Hide() end)
    f.amount:HookScript("OnTextChanged", function()
        f.status:SetText("")
        f:Update()
    end)
    function f:Open(id)
        local rd = id and R.Get(id)
        if not rd then return end
        self.id = id
        self.status:SetText("")
        local default = E.DefaultAmount(rd)
        self.amount:SetText(default > 0 and E.Num(default) or "")
        self:Show()
        self:Update()
        self.amount:SetFocus()
        self.amount:HighlightText()
    end
    f:Hide()
    return f
end

-- free: works without a guild too.
local TABS = {
    { key = "sessions", label = Tr["Рейды"] },
    { key = "attendance", label = Tr["Посещаемость"] },
    { key = "epgp", label = "EPGP" },
    { key = "loot", label = Tr["Лут"] },
    { key = "prep", label = Tr["Подготовка"], free = true },
    { key = "supplies", label = Tr["Закупка"], free = true },
    { key = "comp", label = Tr["Состав"], free = true },
    { key = "bosses", label = Tr["Тактики"], free = true },
    { key = "notes", label = Tr["Заметки"] },
    { key = "history", label = Tr["История"] },
}
view.tabs = {}
-- Other files add tabs: ns.RaidTabs[key] = { Build = fn(frame), Refresh = fn() }
ns.RaidTabs = ns.RaidTabs or {}

-- The tabs of now, from the right edge. Returns the one to show instead of a hidden one.
local function LayoutTabs(key)
    local x, guild, allowed = 0, IsInGuild(), false
    for i = #TABS, 1, -1 do
        local info = TABS[i]
        local b, shown = view.tabButtons[info.key], guild or info.free or false
        b:SetShown(shown)
        if shown then
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", -x, -2)
            x = x + b.w + 3
            allowed = allowed or info.key == key
        end
    end
    return allowed and key or guild and "sessions" or "supplies"
end

function view.ShowTab(key)
    key = LayoutTabs(key)
    view.tab = key
    for _, info in ipairs(TABS) do
        view.subs[info.key]:SetShown(info.key == key)
        local b = view.tabButtons[info.key]
        b.sel:SetShown(info.key == key)
        b.text:SetTextColor(UI.Unpack(info.key == key and C.gold or C.text))
    end
    if key == "sessions" then
        view.Refresh()
    elseif ns.RaidTabs[key] then
        ns.RaidTabs[key].Refresh()
    end
end

-- Opens a raid's card on the first tab.
function view.OpenRaid(id)
    view.selected = id
    view.ShowTab("sessions")
end

local function BuildSessions(page)
        local w, h = page:GetWidth(), page:GetHeight()
        local top = 38
        local lw = 270

        -- List
        local lp = UI.Panel(page, lw, h - top)
        lp:SetPoint("TOPLEFT", 0, -top)
        UI.PanelHeader(lp, "swords", Tr["Рейды"])
        view.create = UI.Button(lp, 120, 22, Tr["Новый рейд"], "gold", "plus", C.gold)
        view.create:SetPoint("TOPRIGHT", -10, -8)
        view.create:SetScript("OnClick", function() view.OpenForm(nil) end)
        local rows = math.max(4, math.floor((h - top - 50) / 40))
        view.list = UI.ScrollList(lp, rows, 40, MakeListRow, FillListRow)
        view.list:SetPoint("TOPLEFT", 6, -44)
        view.list:SetPoint("RIGHT", -6, 0)
        view.listEmpty = UI.EmptyText(lp, Tr["Рейдов пока нет."], -60)

        -- Detail
        local dw = w - lw - 8
        local d = UI.Panel(page, dw, h - top)
        d:SetPoint("TOPLEFT", lw + 8, -top)
        view.detail = d
        view.detailEmpty = UI.EmptyText(d, R.CanCreate() and Tr["Создайте рейд кнопкой «Новый рейд»."]
            or Tr["Рейды создают игроки с правом «Проводить рейды»."], -60)
        local body = CreateFrame("Frame", nil, d)
        body:SetAllPoints()
        view.detailBody = body
        view.ally = UI.AllyEvent(d, Done)
        view.title = Text(body, 18, C.gold, UI.TITLE_FONT)
        view.title:SetPoint("TOPLEFT", 12, -10)
        view.title:SetPoint("RIGHT", -12, 0)
        view.title:SetWordWrap(false)
        view.sub = Text(body, 12, C.dim)
        view.sub:SetPoint("TOPLEFT", 12, -36)
        view.sub:SetPoint("RIGHT", -12, 0)
        view.sub:SetWordWrap(false)
        view.setLead = UI.Button(body, 112, 22, Tr["Сменить РЛ"], "dark")
        view.setLead:SetPoint("TOPRIGHT", -12, -32)
        UI.Tooltip(view.setLead, Tr["Рейд-лидер"], Tr["Выбрать другого лидера из тех, у кого есть право «Проводить рейды»."])
        view.setLead:SetScript("OnClick", function()
            local id = view.selected
            local rd = id and Find(id)
            if not rd then return end
            if rd.event then return UI.PickLead(rd.ev, Done) end
            UI.PickPlayer(Tr["Рейд-лидер"], UI.PlayerItems(function(name) return ns.Events.CanLead("raid", name) end), function(name)
                if name ~= rd.lead then Done(Tr["Рейд передан: "] .. name .. ".", R.SetLead(id, name)) end
            end)
        end)
        view.gather = UI.Button(body, 136, 22, ns.TrC("Объявить сбор", "raid"), "green", "megaphone")
        view.gather:SetPoint("TOPRIGHT", -12, -7)
        UI.Tooltip(view.gather, ns.TrC("Объявить сбор", "raid"), Tr["Пригласить в рейд всех из списка, кто в сети: ответили «Буду» или «Опоздаю» либо стоят в составе статика. Объявление для чата гильдии появится в строке чата: Enter - отправить, Esc - не надо."])
        view.gather:SetScript("OnClick", function()
            local rd = view.selected and Find(view.selected)
            if not rd then return end
            local names, offline, unsure = ns.RaidGather.List(rd)
            if #names == 0 then return Done(nil, ns.RaidGather.Start(rd)) end
            local text = (Tr["Пригласить в рейд: %d?"]):format(#names) .. "\n\n" .. table.concat(names, ", ")
            if offline > 0 then text = text .. "\n\n" .. (Tr["Не в сети: %d."]):format(offline) end
            if unsure > 0 then text = text .. "\n" .. (Tr["Не уверены, их не зовём: %d."]):format(unsure) end
            UI.Confirm(text, Tr["Пригласить"], function()
                local ok, result = ns.RaidGather.Start(rd)
                Done(ok and (Tr["Зову игроков: %d. Первых четверых сразу, остальных - когда кто-нибудь войдёт в группу."]):format(result), ok, result)
                if ok and IsInGuild() then
                    ns.TypeGuildChat((Tr["[GuildCrown] Сбор в рейд «%s»! Рассылаю приглашения всем, кто записался."]):format(rd.n))
                end
            end)
        end)
        view.state = Text(body, 13, C.text)
        view.state:SetPoint("TOPLEFT", 12, -56)
        view.counts = Text(body, 12, C.text)
        view.counts:SetPoint("TOPLEFT", 12, -76)
        view.search = UI.NameSearch(body, 140, 20, function()
            view.people.offset = 0
            UpdateDetail()
        end)
        view.search:SetPoint("TOPRIGHT", -12, -72)
        view.peopleEmpty = UI.EmptyText(body, Tr["Никого не найдено."], -200)

        view.under = CreateFrame("Frame", nil, body) -- the buttons and the sign-up hang on it
        view.under:SetSize(1, 1)
        view.under:SetPoint("TOPLEFT", 0, -96)
        view.award = BuildAward(d)
        view.buttons = {}
        ActionButton("run", 150, Tr["Провести рейд"], "green", "check", function()
            local rd = EventRaid(view.selected)
            local e = rd and ns.Events.Get(rd.ev)
            if not e then return end
            local ok, err, id = R.Save(nil, { name = rd.n, map = rd.m, ps = rd.ps, pe = rd.ps + 3 * 3600, note = rd.note,
                static = e.aud.k == "static" and e.aud.s or nil, event = rd.ev })
            if ok then view.selected = id end
            Done(Tr["Вы лидер рейда. Подземелье и длительность: кнопка «Изменить»."], ok, err)
        end)
        ActionButton("start", 110, Tr["Начать"], "green", "check", function()
            Done(Tr["Рейд начат: учёт присутствия идёт."], R.Start(view.selected))
        end)
        ActionButton("pause", 100, Tr["Пауза"], "dark", nil, function()
            Done(Tr["Рейд на паузе: время не считается."], R.Pause(view.selected))
        end)
        ActionButton("resume", 130, Tr["Продолжить"], "green", "check", function()
            Done(Tr["Рейд продолжается."], R.Resume(view.selected))
        end)
        ActionButton("reopen", 130, Tr["Продолжить"], "green", "check", function()
            local rd = R.Get(view.selected)
            UI.Confirm((Tr["Продолжить рейд «%s»? Боссы, лут и посещаемость сохранятся, перерыв не засчитается."]):format(rd and rd.n or ""), Tr["Продолжить"],
                function() Done(Tr["Рейд продолжается."], R.Reopen(view.selected)) end)
        end)
        ActionButton("finish", 120, Tr["Завершить"], "gold", "check", function()
            local rd = R.Get(view.selected)
            UI.Confirm((Tr["Завершить рейд «%s»? Учёт присутствия остановится."]):format(rd and rd.n or ""), Tr["Завершить"],
                function() Done(Tr["Рейд завершён. Итоги - кнопка «Отчёт»."], R.Finish(view.selected)) end)
        end)
        ActionButton("edit", 110, Tr["Изменить"], "dark", "pencil", function() view.OpenForm(view.selected) end)
        ActionButton("cancel", 110, Tr["Отменить"], "danger", "close", function()
            UI.Confirm(Tr["Отменить запланированный рейд?"], Tr["Отменить рейд"],
                function() Done(Tr["Рейд отменён."], R.Cancel(view.selected)) end)
        end)
        ActionButton("award", 150, Tr["Начислить очки"], "gold", "plus", function() view.award:Open(view.selected) end)
        ActionButton("export", 100, Tr["Отчёт"], "dark", nil, function()
            local rd = R.Get(view.selected)
            if rd then UI.CopyWindow(Tr["Отчёт: "] .. rd.n, ns.RaidReport.Text(view.selected)) end
        end)
        ActionButton("chat", 100, Tr["В чат"], "dark", "megaphone", function()
            local lines = ns.RaidReport.ChatLines(view.selected)
            if #lines == 0 then return end
            UI.Confirm(Tr["Написать итоги рейда в чат гильдии?\n\n"] .. table.concat(lines, "\n"), Tr["Написать"], function()
                local n = ns.TypeGuildChat(table.concat(lines, " "))
                if not n then return Status(Tr["Не удалось открыть строку чата."]) end
                Status(n == 1 and Tr["Текст в строке чата: нажмите Enter."]
                    or (Tr["Текст в строке чата. Сообщений: %d, после каждого нажмите Enter."]):format(n), true)
            end)
        end)
        ActionButton("event", 150, Tr["Открыть запись"], "gold", "calendar", function()
            view.OpenForm(view.selected) -- for whom the sign-up is, is chosen there
            form.eventValue = "new"
            form.event:SetValue("new")
            UpdateLimits(true)
        end)
        ActionButton("delete", 110, Tr["Удалить"], "danger", "trash", function()
            local id = view.selected
            local rd = id and Find(id)
            if not rd then return end
            local ev, may = R.OpenEvent(id)
            if rd.event then ev, may = rd.ev, true end
            UI.Confirm(ev and may and Tr["Удалить рейд, его событие и записи игроков у всех? Это не отменить."]
                or Tr["Удалить рейд из истории у всех? Это не отменить."], Tr["Удалить"], function()
                local text = ev and not may and Tr["Рейд удалён, но его событие осталось: удалить его может автор или глава гильдии."]
                    or Tr["Рейд удалён."]
                if rd.event then Done(text, ns.Events.Delete(ev)) else Done(text, R.Delete(id)) end
            end)
        end)

        view.bosses = Text(body, 12, C.text)
        view.bosses:SetPoint("TOPLEFT", 12, -130)
        view.bosses:SetPoint("RIGHT", -12, 0)
        view.bosses:SetJustifyH("LEFT")
        view.bosses:SetWordWrap(true)
        view.note = Text(body, 12, C.dim)
        view.note:SetPoint("TOPLEFT", view.bosses, "BOTTOMLEFT", 0, -4)
        view.note:SetPoint("RIGHT", -12, 0)
        view.note:SetWordWrap(false)
        view.note:SetJustifyH("LEFT")
        local noteTip = CreateFrame("Frame", nil, body) -- all of it, when it is cut
        noteTip:SetAllPoints(view.note)
        noteTip:EnableMouse(true)
        UI.Tooltip(noteTip, function()
            local rd = view.selected and Find(view.selected)
            return rd and (rd.note or "") ~= "" and Tr["Заметка"] or nil
        end, function()
            local rd = view.selected and Find(view.selected)
            return rd and rd.note
        end)

        view.signup = UI.SignupList(body, h - top - 132 - 30 - NOTE_EXTRA, {
            done = Done, menu = PersonItems, needs = true,
            tag = function(name)
                local rd = view.selected and R.Get(view.selected)
                if not rd then return nil end
                return R.IsBench(rd, name) and Tr["резерв"] or R.IsExcused(rd, name) and Tr["уважительно"] or nil
            end,
        })
        view.signup:SetPoint("TOPLEFT", view.under, "TOPLEFT", 0, -36)
        view.signup:SetPoint("RIGHT")
        view.signText = Text(body, 12, C.text)
        view.signText:SetJustifyH("LEFT")
        view.signText:SetWordWrap(true)
        view.signText:SetPoint("TOPLEFT", view.under, "TOPLEFT", 12, -36)

        -- Who came: the column titles and the list.
        view.facts = CreateFrame("Frame", nil, body)
        view.facts:SetAllPoints()

        local cols = { { Tr["Игрок"], 8 }, { Tr["Время"], 205 }, { Tr["Доля"], 285 }, { Tr["Статус"], 335 } }
        for _, c in ipairs(cols) do
            local t = Text(view.facts, 11, C.gold)
            t:SetPoint("TOPLEFT", 6 + c[2], -176)
            t:SetText(c[1])
            if c[1] == Tr["Доля"] then UI.HelpText(t, "SHARE") end
        end
        local prow = math.max(4, math.floor((h - top - 194 - 60) / 22))
        view.people = UI.ScrollList(view.facts, prow, 22, function(row)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row.name = Text(row, 13, C.text)
            row.name:SetPoint("LEFT", 6, 0)
            row.name:SetWidth(195)
            row.name:SetWordWrap(false)
            row.time = Text(row, 12, C.text)
            row.time:SetPoint("LEFT", 205, 0)
            row.share = Text(row, 12, C.dim)
            row.share:SetPoint("LEFT", 285, 0)
            row.state = Text(row, 12, C.text)
            row.state:SetPoint("LEFT", 335, 0)
            row.state:SetPoint("RIGHT", -4, 0)
            row.state:SetJustifyH("LEFT")
            row.state:SetWordWrap(false) -- a long status is cut; the tooltip has all of it
            row:SetScript("OnClick", function(self, button)
                if button == "RightButton" then PersonMenu(self) end
            end)
            UI.Tooltip(row, function(self) return self.p and self.p.name end, function(self)
                local rd = view.selected and R.Get(view.selected)
                if not (self.p and rd) then return nil end
                local spans = R.ParseSpans(rd.p[self.p.name])
                local lines = {}
                for _, s in ipairs(spans) do
                    lines[#lines + 1] = date("%H:%M", rd.t0 + s[1]) .. " - " .. (s[2] and date("%H:%M", rd.t0 + s[2]) or Tr["сейчас"])
                end
                local tip = #lines > 0 and (Tr["В рейде: "] .. table.concat(lines, ", ")) or Tr["В рейде не был."]
                tip = (self.state:GetText() or "") .. "\n" .. tip
                if rd.st == "done" then
                    -- What was given, else what the settings would give.
                    local given = ns.EPGP.RaidAwarded(view.selected)
                    local op = given and ns.Sync.Get(ns.EPGP.LEDGER, given)
                    local a = not op and ns.EPGP.RaidAward(rd)[self.p.name]
                    if op and op.pts[self.p.name] then
                        tip = tip .. (Tr["\nНачислено за рейд: %s EP"]):format(ns.EPGP.Num(op.pts[self.p.name]))
                    end
                    if a then tip = tip .. (Tr["\nEP за рейд: %s (%s)"]):format(ns.EPGP.Num(a.ep), a.why) end
                end
                if R.CanRun(rd) then tip = tip .. Tr["\nПравый клик: резерв, уважительная причина, передать рейд."] end
                return tip
            end)
        end, FillPerson)
        view.people:SetPoint("TOPLEFT", 4, -194)
        view.people:SetPoint("RIGHT", -4, 0)

        view.hint = Text(body, 11, C.dim)
        view.hint:SetPoint("BOTTOMLEFT", 12, 30)
        view.plan = Text(body, 12, C.text)
        view.plan:SetPoint("BOTTOMLEFT", 12, 48)
        view.plan:SetPoint("RIGHT", -12, 0)
        view.plan:SetJustifyH("LEFT")
        view.plan:SetWordWrap(false)
        view.status = Text(d, 12, C.green)
        view.status:SetPoint("BOTTOMLEFT", 12, 10)
        view.status:SetPoint("RIGHT", -12, 0)

        BuildForm(d)
        local elapsed = 0
        page:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= 5 then
                elapsed = 0
                UpdateDetail()
            end
        end)
end

ns.Pages.raids = {
    Build = function(page)
        UI.PageTitle(page, Tr["Рейды"])
        view.subs, view.tabButtons = {}, {}
        for _, info in ipairs(TABS) do
            local sub = CreateFrame("Frame", nil, page)
            sub:SetPoint("TOPLEFT")
            sub:SetSize(page:GetWidth(), page:GetHeight())
            sub:Hide()
            view.subs[info.key] = sub
            local b = UI.Button(page, 104, 26, info.label, "dark")
            -- Ten tabs: each as wide as its label.
            b.w = math.max(54, math.floor((b.text:GetStringWidth() or 80) + 18))
            b:SetWidth(b.w)
            b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.22)
            b.sel:SetPoint("TOPLEFT", 2, -2)
            b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
            b:SetScript("OnClick", function() view.ShowTab(info.key) end)
            view.tabButtons[info.key] = b
        end
        BuildSessions(view.subs.sessions)
        for key, tab in pairs(ns.RaidTabs) do tab.Build(view.subs[key]) end
        view.ShowTab("sessions")
    end,
    OnShow = function()
        Status("")
        view.ShowTab(view.tab or "sessions")
    end,
}

local function Changed(coll)
    if coll and coll ~= R.COLL and coll ~= ns.Statics.COLL and coll ~= ns.Attendance.CFG
        and coll ~= ns.EPGP.LEDGER and coll ~= ns.EPGP.ALTS and coll ~= ns.Events.COLL
        and coll ~= ns.Events.SIGNUP and coll ~= ns.Events.LEAD
        and coll ~= ns.AllyEvents.COLL and coll ~= ns.AllyEvents.ANSWERS and coll ~= ns.AllyEvents.GUESTS and coll ~= ns.Allies.COLL and coll ~= ns.Statics.RSVP and coll ~= ns.GS.COLL then return end
    if not ns.IsPageShown("raids") or not view.subs then return end
    if view.tab == "sessions" or not view.tab then
        view.Refresh()
    elseif ns.RaidTabs[view.tab] then
        ns.RaidTabs[view.tab].Refresh()
    end
end
ns.Listen("SYNC_CHANGED", Changed)
-- Joined or left a guild while the page is open.
ns.On("PLAYER_GUILD_UPDATE", function(unit)
    if (unit == nil or unit == "player") and view.subs and ns.IsPageShown("raids") then view.ShowTab(view.tab) end
end)
ns.Listen("RAID_CHANGED", function() Changed() end)
ns.Listen("ROSTER", function() Changed() end)
ns.Listen("PERMS", function() Changed() end)

ns.RaidsView = view -- for debugging
