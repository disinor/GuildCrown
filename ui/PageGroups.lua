-- GuildCrown: "Группы" page — the guild's board for dungeon groups.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local G = ns.Groups

local RIGHT_W = 330
local ROW_H = 46
local REQ_H = 28
local MODE_COLORS = { L = { 1, 0.80, 0.26 }, S = { 0.45, 0.75, 1 } }
local MODE_TAGS = { L = Tr["Собирает"], S = Tr["Ищет"] }

local view = { filter = { mode = nil, fit = false }, form = { m = "L", cat = "low", d = "", roles = {} } }

-- Items of the place list for category `cat`.
local function PlaceItems(cat)
    if cat == "other" then return { { value = "", text = Tr["напишу в заметке"] } } end
    local items = { { value = "", text = Tr["выберите..."], disabled = true } }
    for _, d in ipairs(G.Places(cat)) do
        local extra = d.size and (d.kind == "bg" and (Tr["%d-%d, %d игр."]):format(d.lo, d.hi, d.size)
            or (Tr["%d игроков"]):format(d.size)) or ("%d-%d"):format(d.lo, d.hi)
        items[#items + 1] = { value = d.key, text = ("%s  |cffa39780%s|r"):format(d.name, extra) }
    end
    return items
end

local function Result(ok, err, okText)
    view.message = ok and okText or err
    view.Refresh()
end

-- Done("Готово.", Action(...)): the action's error text reaches the status line.
local function Done(okText, ok, err)
    Result(ok, err, okText)
end

local function LeftText(p)
    local left = math.max(0, p.e - ns.Now())
    return (Tr["ещё %d мин"]):format(math.ceil(left / 60))
end

---------------------------------------------------------------------------
-- Board
---------------------------------------------------------------------------

local function RowAction(row)
    local e = row.item
    if not e then return end
    if e.p.m == "S" then
        Done(Tr["Приглашение отправлено: "] .. e.name .. ".", G.Call(e.name))
        return
    end
    local items = {}
    for _, r in ipairs(G.ROLES) do
        if e.p.r:find(r, 1, true) then
            items[#items + 1] = { text = G.ROLE_NAMES[r], func = function()
                Done(Tr["Запрос отправлен: "] .. e.name .. "." .. (IsInGroup()
                    and Tr[" Чтобы вас пригласили, нужно будет выйти из своей группы."] or ""), G.Want(e.name, r))
            end }
        end
    end
    if #items == 1 then
        items[1].func()
    else
        UI.ContextMenu(Tr["Хочу в группу как..."], items)
    end
end

local function MakeRow(row)
    row.tag = Text(row, 11, C.gold)
    row.tag:SetPoint("TOPLEFT", 6, -7)
    row.tag:SetWidth(66)
    row.where = Text(row, 13, C.text)
    row.where:SetPoint("TOPLEFT", 74, -5)
    row.where:SetPoint("RIGHT", -106, 0)
    row.where:SetWordWrap(false)
    row.info = Text(row, 11, C.dim)
    row.info:SetPoint("TOPLEFT", 6, -26)
    row.info:SetPoint("RIGHT", -106, 0)
    row.info:SetWordWrap(false)
    row.action = UI.Button(row, 94, 24, Tr["Хочу"], "gold")
    row.action:SetPoint("RIGHT", -4, 0)
    row.action:SetScript("OnClick", function() RowAction(row) end)
    UI.Tooltip(row, function(self) return self.item and self.where:GetText() end,
        function(self) return self.item and self.info:GetText() end)
end

local function FillRow(row, e)
    local p, m = e.p, ns.Roster.Get(e.name)
    row.tag:SetText(MODE_TAGS[p.m])
    row.tag:SetTextColor(UI.Unpack(MODE_COLORS[p.m]))
    row.where:SetText(G.BY_KEY[p.d] and G.DungeonText(p) or (p.x ~= "" and p.x or Tr["Другое"]))
    local color = m and UI.ClassColor(m.classFile) or C.text
    local parts = { ("|c%s%s|r %s"):format(UI.Hex(color), e.name, p.lv or (m and m.level) or "") }
    if p.m == "L" then
        parts[#parts + 1] = ("%d/%d"):format(p.n or 1, G.Size(p))
        parts[#parts + 1] = Tr["нужны: "] .. G.RolesText(p.r)
    else
        parts[#parts + 1] = Tr["может: "] .. G.RolesText(p.r)
    end
    if G.BY_KEY[p.d] and p.x ~= "" then parts[#parts + 1] = p.x end
    parts[#parts + 1] = LeftText(p)
    row.info:SetText(table.concat(parts, "  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  "))

    local mine = ns.IsMe(e.name)
    row.action:SetShown(not mine)
    if mine then return end
    if p.m == "L" then
        local sent = G.sent[e.name]
        row.action:SetLabel(sent and Tr["Запрошено"] or Tr["Хочу"])
        row.action:SetActive(true) -- also while in a group: the leader sees that
    else
        row.action:SetLabel(Tr["Позвать"])
        row.action:SetActive(not IsInGroup() or UnitIsGroupLeader("player"))
    end
end

---------------------------------------------------------------------------
-- Own post and requests
---------------------------------------------------------------------------

local function FormRoles()
    local r = ""
    for _, role in ipairs(G.ROLES) do
        if view.form.roles[role] then r = r .. role end
    end
    return r
end

-- Fills the form from the player's post (or keeps the draft).
local function LoadForm()
    local p = G.Mine()
    if not p then return end
    view.form.m, view.form.d = p.m, p.d
    local place = G.BY_KEY[p.d]
    view.form.cat = place and place.cat or "other"
    view.form.roles = {}
    for _, r in ipairs(G.ROLES) do view.form.roles[r] = p.r:find(r, 1, true) ~= nil end
    view.note:SetText(p.x or "")
end

local function UpdateForm()
    local f = view.form
    view.mode:SetValue(f.m)
    if view.shownCat ~= f.cat then
        view.shownCat = f.cat
        view.dungeon:SetItems(PlaceItems(f.cat))
    end
    view.cat:SetValue(f.cat)
    view.dungeon:SetValue(f.d)
    view.rolesLabel:SetText(f.m == "L" and Tr["Нужны:"] or Tr["Могу:"])
    for _, r in ipairs(G.ROLES) do view.roleChecks[r]:SetChecked(f.roles[r]) end
    local p = G.Mine()
    view.post:SetLabel(p and Tr["Обновить"] or Tr["Разместить"])
    view.remove:SetActive(p ~= nil)
    view.extend:SetActive(p ~= nil)
    view.chat:SetActive(p ~= nil and p.m == "L")
    local status
    if view.message then
        status = view.message
    elseif p then
        status = (Tr["Ваше объявление на доске (%s). Снимется само: группа собрана, вы в группе или прошёл час."])
            :format(LeftText(p))
    else
        status = Tr["Объявление видят все в гильдии с GuildCrown. Игрокам без аддона — кнопка «В чат гильдии»."]
    end
    view.status:SetText(status)

    local reqs = G.RequestList()
    view.reqList:SetItems(reqs)
    view.reqEmpty:SetShown(#reqs == 0)
    view.reqEmpty:SetText(p and p.m == "L" and Tr["Запросов пока нет."] or Tr["Запросы приходят на объявление «Собираю группу»."])
end

local function MakeReqRow(row)
    row.name = Text(row, 13, C.text)
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetPoint("RIGHT", -96, 0)
    row.name:SetWordWrap(false)
    row.yes = UI.Button(row, 54, 22, nil, "green", "check")
    row.yes:SetPoint("RIGHT", -34, 0)
    row.yes:SetScript("OnClick", function()
        if not row.item then return end
        local name = row.item.name
        local ok, err, waiting = G.Accept(name)
        Result(ok, err, waiting and (name .. Tr[" в другой группе: я попросил выйти. Когда выйдет, пригласите ещё раз."])
            or (Tr["Приглашение отправлено: "] .. name .. "."))
    end)
    UI.Tooltip(row.yes, Tr["Пригласить в группу"])
    row.no = UI.Button(row, 26, 22, nil, "dark", "close")
    row.no:SetPoint("RIGHT", -4, 0)
    row.no:SetScript("OnClick", function()
        if row.item then Result(G.Decline(row.item.name)) end
    end)
    UI.Tooltip(row.no, Tr["Отклонить"])
end

local function FillReqRow(row, e)
    local m = ns.Roster.Get(e.name)
    local color = m and UI.ClassColor(m.classFile) or C.text
    row.name:SetText(("|c%s%s|r |cffa39780%s%s%s|r"):format(UI.Hex(color), e.name, m and m.level or "",
        e.r and (" |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t " .. G.ROLE_LOWER[e.r]) or "", e.g and Tr[" |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t в группе"] or e.whisper and Tr[" |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t «+» в шёпот"] or ""))
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

function view.Refresh()
    if not view.list then return end
    local level = UnitLevel and UnitLevel("player")
    local items = G.List({ mode = view.filter.mode, kind = view.filter.kind,
        level = view.filter.fit and level or nil })
    view.list:SetItems(items)
    view.empty:SetShown(#items == 0)
    UpdateForm()
end

local function BuildBoard(page, w, h)
    local p = UI.Panel(page, w, h)
    p:SetPoint("TOPLEFT", 0, -38)
    view.modeFilter = UI.Dropdown(p, 160, 24, function(v)
        view.filter.mode = v ~= "" and v or nil
        view.Refresh()
    end)
    view.modeFilter:SetPoint("TOPLEFT", 10, -10)
    view.modeFilter:SetItems({
        { value = "", text = Tr["Все объявления"] },
        { value = "L", text = Tr["Собирают группу"] },
        { value = "S", text = Tr["Ищут группу"] },
    })
    view.modeFilter:SetValue("")
    view.kindFilter = UI.Dropdown(p, 140, 24, function(v)
        view.filter.kind = v ~= "" and v or nil
        view.Refresh()
    end)
    view.kindFilter:SetPoint("LEFT", view.modeFilter, "RIGHT", 6, 0)
    view.kindFilter:SetItems({
        { value = "", text = Tr["Всё"] },
        { value = "dungeon", text = Tr["Подземелья"] },
        { value = "raid", text = Tr["Рейды"] },
        { value = "bg", text = Tr["Поля боя"] },
    })
    view.kindFilter:SetValue("")
    view.fit = UI.Check(p, 18, function(on)
        view.filter.fit = on
        view.Refresh()
    end)
    view.fit:SetPoint("LEFT", view.kindFilter, "RIGHT", 12, 0)
    local fitLabel = Text(p, 12, C.text)
    fitLabel:SetPoint("LEFT", view.fit, "RIGHT", 6, 0)
    fitLabel:SetText(Tr["По уровню"])
    UI.Tooltip(view.fit, Tr["По уровню"], Tr["Только подземелья, рейды и поля боя, куда подходит ваш уровень."])

    local rows = math.max(3, math.floor((h - 50) / ROW_H))
    view.list = UI.ScrollList(p, rows, ROW_H, MakeRow, FillRow)
    view.list:SetPoint("TOPLEFT", 6, -44)
    view.list:SetPoint("RIGHT", -6, 0)
    view.empty = UI.EmptyText(p, Tr["Объявлений нет. Разместите своё справа — его увидят все в гильдии с GuildCrown."], -52)
end

local function BuildMine(page, x, w, h)
    local p = UI.Panel(page, w, h)
    p:SetPoint("TOPLEFT", x, -38)
    UI.PanelHeader(p, "person_add", Tr["Моё объявление"])
    local iw = w - 24

    view.mode = UI.Dropdown(p, iw, 24, function(v)
        view.form.m = v
        view.message = nil
        UpdateForm()
    end)
    view.mode:SetPoint("TOPLEFT", 12, -46)
    view.mode:SetItems({ { value = "L", text = Tr["Собираю группу"] }, { value = "S", text = Tr["Ищу группу"] } })

    -- Place: a category, then a place of it.
    view.cat = UI.Dropdown(p, iw, 24, function(v)
        view.form.cat = v
        view.form.d = ""
        view.message = nil
        UpdateForm()
    end)
    view.cat:SetPoint("TOPLEFT", 12, -76)
    local citems = {}
    for _, c in ipairs(G.CATEGORIES) do citems[#citems + 1] = { value = c.key, text = c.text } end
    view.cat:SetItems(citems)
    view.dungeon = UI.Dropdown(p, iw, 24, function(v)
        view.form.d = v
        view.message = nil
    end)
    view.dungeon:SetPoint("TOPLEFT", 12, -106)

    view.rolesLabel = Text(p, 12, C.dim)
    view.rolesLabel:SetPoint("TOPLEFT", 12, -142)
    view.roleChecks = {}
    local rx = 70
    for _, r in ipairs(G.ROLES) do
        local c = UI.Check(p, 18, function(on)
            view.form.roles[r] = on
            view.message = nil
        end)
        c:SetPoint("TOPLEFT", rx, -138)
        local t = Text(p, 12, C.text)
        t:SetPoint("LEFT", c, "RIGHT", 5, 0)
        t:SetText(G.ROLE_NAMES[r])
        view.roleChecks[r] = c
        rx = rx + 84
    end

    view.note = UI.EditBox(p, iw, 24, Tr["заметка: квест, ключ, время..."])
    view.note:SetPoint("TOPLEFT", 12, -166)
    view.note:SetMaxLetters(80)

    local bw = math.floor((iw - 8) / 2)
    view.post = UI.Button(p, bw, 26, Tr["Разместить"], "gold", "check", C.gold)
    view.post:SetPoint("TOPLEFT", 12, -198)
    view.post:SetScript("OnClick", function()
        view.note:ClearFocus()
        local f = view.form
        Done(Tr["Объявление размещено."], G.Post({ m = f.m, d = f.d, r = FormRoles(), x = view.note:GetText() }))
    end)
    view.remove = UI.Button(p, bw, 26, Tr["Снять"], "dark", "trash")
    view.remove:SetPoint("LEFT", view.post, "RIGHT", 8, 0)
    view.remove:SetScript("OnClick", function() Done(Tr["Объявление снято."], G.Remove()) end)
    view.chat = UI.Button(p, bw, 26, Tr["В чат гильдии"], "dark", "megaphone", C.gold)
    view.chat:SetPoint("TOPLEFT", 12, -230)
    view.chat:SetScript("OnClick", function() Done(Tr["Написал в чат гильдии."], G.AnnounceToGuild()) end)
    UI.Tooltip(view.chat, Tr["В чат гильдии"], function()
        return (G.ChatText() or Tr["Сначала разместите объявление «Собираю группу»."])
            .. Tr["\n\nИгроки без аддона ответят «+» в шёпот — запрос появится ниже."]
    end)
    view.extend = UI.Button(p, bw, 26, Tr["Продлить на час"], "dark", "refresh")
    view.extend:SetPoint("LEFT", view.chat, "RIGHT", 8, 0)
    view.extend:SetScript("OnClick", function() Done(Tr["Объявление продлено на час."], G.Extend()) end)

    view.status = Text(p, 12, C.dim)
    view.status:SetPoint("TOPLEFT", 12, -264)
    view.status:SetPoint("RIGHT", -12, 0)
    view.status:SetWordWrap(true)
    view.status:SetJustifyH("LEFT")

    UI.Separator(p, -306, 8, 8)
    local reqTitle = Text(p, 15, C.gold, UI.TITLE_FONT)
    reqTitle:SetPoint("TOPLEFT", 12, -314)
    reqTitle:SetText(Tr["Запросы в группу"])
    local rows = math.max(2, math.floor((h - 340 - 8) / REQ_H))
    view.reqList = UI.ScrollList(p, rows, REQ_H, MakeReqRow, FillReqRow)
    view.reqList:SetPoint("TOPLEFT", 6, -338)
    view.reqList:SetPoint("RIGHT", -6, 0)
    view.reqEmpty = UI.EmptyText(p, "", -342)
end

ns.Pages.groups = {
    Build = function(page)
        UI.PageTitle(page, Tr["Группы"])
        local w, h = page:GetWidth(), page:GetHeight() - 38
        BuildBoard(page, w - RIGHT_W - 8, h)
        BuildMine(page, w - RIGHT_W, RIGHT_W, h)
        LoadForm()
        view.Refresh()
    end,
    OnShow = function()
        view.message = nil
        if not view.note:HasFocus() then LoadForm() end
        view.Refresh()
    end,
}

ns.Listen("LFG", function()
    if ns.IsPageShown("groups") then view.Refresh() end
end)
ns.On("GROUP_ROSTER_UPDATE", function()
    if ns.IsPageShown("groups") then view.Refresh() end
end)
-- The minute counters.
C_Timer.NewTicker(30, function()
    if ns.IsPageShown("groups") then view.Refresh() end
end)

ns.GroupsView = view -- for debugging
