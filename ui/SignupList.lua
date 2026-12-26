-- GuildCrown: the sign-up to an event, one block for every page that shows it: the
-- answer buttons, the counts, the search and the players. The "События" and "Рейды" pages
-- both put it in, so there is one list to look after.
--
-- UI.SignupList(parent, h, opts): a frame as wide as `parent`, h high.
--   opts.done(okText, ok, err)   the result of an answer
--   opts.menu(name, items)       adds items to a player's right-click menu
--   opts.tag(name)               a word before the last column, or nil
--   opts.needs                   say the event's limits next to the buttons
-- block:SetEvent(id) shows an event.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local E = ns.Events

local ROW_H = 22
local LIST_Y = 90

-- The answers to choose from for a player, added to `items`.
local function MarkItems(block, item, items)
    local id = block.id
    local function Mark(r)
        return function()
            block.opts.done(item.name .. ": " .. (E.ANSWER_NAMES[r] or Tr["Нет ответа"]) .. ".", E.Mark(id, item.name, r))
        end
    end
    for _, r in ipairs(E.ANSWERS) do
        items[#items + 1] = { text = E.ANSWER_NAMES[r], checked = item.r == r, color = E.ANSWER_COLORS[r], func = Mark(r) }
    end
    if item.r then items[#items + 1] = { text = Tr["Убрать ответ"], func = Mark(nil) } end
end

local function Menu(block, item)
    if not (block.id and E.Get(block.id)) then return end
    local items, m = {}, item.m
    local function Section(add)
        local more = {}
        add(more)
        if #items > 0 and #more > 0 then items[#items + 1] = { separator = true } end
        for _, it in ipairs(more) do items[#items + 1] = it end
    end
    if m and m.online and not ns.IsMe(item.name) then
        items[1] = { text = Tr["Написать в ЛС"], func = function() ns.GuildActions.Whisper(m) end }
    end
    if item.guild then
        items[#items + 1] = { text = Tr["Пригласить в группу"], func = function() ns.GuildActions.InviteToGroup(m) end }
    elseif E.CanMark(block.id) then Section(function(more) MarkItems(block, item, more) end) end
    if block.opts.menu then Section(function(more) block.opts.menu(item.name, more) end) end
    if #items > 0 then UI.ContextMenu(item.name, items) end
end

local function MakeRow(block, row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.level = Text(row, 12, C.dim)
    row.level:SetPoint("LEFT", 6, 0)
    row.level:SetWidth(20)
    row.level:SetWordWrap(false)
    row.name = Text(row, 12, C.text)
    row.name:SetPoint("LEFT", 28, 0)
    row.name:SetWidth(178)
    row.name:SetWordWrap(false)
    row.answer = Text(row, 12, C.dim)
    row.answer:SetPoint("LEFT", 210, 0)
    row.info = Text(row, 11, C.dim)
    row.info:SetPoint("LEFT", 320, 0)
    row.info:SetWordWrap(false)
    row.info:SetPoint("RIGHT", -4, 0)
    UI.Tooltip(row, function(self) return block.canMark and self.item and self.item.name end,
        function(self)
            if not block.canMark or not self.item then return nil end
            return self.item.guild and Tr["Игрок союзной гильдии. Правый клик: написать или пригласить в группу."]
                or Tr["Правый клик: поставить ответ за игрока."]
        end)
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" and self.item then Menu(block, self.item) end
    end)
end

local function FillRow(block, row, item)
    local m = item.m
    row.name:SetText(item.name)
    row.name:SetTextColor(UI.Unpack(UI.MemberColor(m)))
    row.answer:SetText(E.AnswerText(item.r))
    row.level:SetText(m.level)
    local info = ns.Sync.HasAddon(item.name) and Tr["с аддоном"]
        or (m.online and Tr["в сети"] or (m.lastOnlineText or ""))
    local tag = block.opts.tag and block.opts.tag(item.name)
    if item.guild then -- whether they are in the game is not known
        info = "«" .. item.guild .. "»" .. (item.score > 0 and Tr[", ГС "] .. item.score or "")
    end
    if item.outside then tag = Tr["не подходит по условиям"] end
    row.info:SetText(tag and (tag .. ", " .. info) or info)
end

-- The buttons, or why the player cannot sign up.
local function UpdateButtons(block, d)
    local me = ns.PlayerName()
    local past, mine = E.IsClosed(block.id), E.AnswerOf(block.id, me)
    local why = not past and E.WhyNot(block.id, me)
    for r, b in pairs(block.buttons) do
        b:SetShown(not past and (r == "Y" or not why))
        b.sel:SetShown(mine == r)
    end
    block.buttons.Y:SetActive(not why)
    local need = block.opts.needs and not past and ns.Audience.NeedText(d.aud)
    block.text:SetText(why and ("|c%s%s|r"):format(UI.Hex(C.red), (Tr["Вы не подходите: %s."]):format(why))
        or past and Tr["Событие прошло, ответы закрыты."]
        or need and (Tr["Требования: "] .. need) or "")
    block.text:ClearAllPoints()
    if past then block.text:SetPoint("TOPLEFT", block, "TOPLEFT", 12, -7) end
    if not past then block.text:SetPoint("LEFT", why and block.buttons.Y or block.buttons.N, "RIGHT", 10, 0) end
    block.text:SetPoint("RIGHT", block, "RIGHT", -12, 0)
end

-- Members the event is not for, found by name: whoever marks players may add them.
local function Outside(block, list)
    local seen, out = {}, {}
    for _, item in ipairs(list) do seen[item.name] = true end
    for _, m in ipairs(ns.Roster.list) do
        if not seen[m.name] then out[#out + 1] = { name = m.name, m = m, outside = true } end
    end
    return block.search:Filter(out)
end

local function Update(block)
    local d = block.id and E.Get(block.id)
    if not d then return end
    if block:IsVisible() then E.CatchUp(block.id) end
    UpdateButtons(block, d)
    local n, list = E.Signups(block.id, d)
    block.counts:SetText(E.CountsText(n))
    local wait = ns.Whisper.Waiting("event|" .. block.id)
    block.note:SetText(wait > 0 and (Tr["спрошены шёпотом: "] .. wait) or "")
    block.canMark = E.CanMark(block.id)
    local found = block.search:Filter(list)
    if block.canMark and block.search:Active() then
        for _, item in ipairs(Outside(block, list)) do found[#found + 1] = item end
    end
    block.list:SetItems(found)
    block.empty:SetShown(#found == 0 and block.search:Active())
end

function UI.SignupList(parent, h, opts)
    local block = CreateFrame("Frame", nil, parent)
    block:SetHeight(h)
    block.opts = opts
    block.buttons = {}
    local x = 12
    for _, r in ipairs(E.ANSWERS) do
        local b = UI.Button(block, 110, 28, E.ANSWER_NAMES[r], "dark")
        b:SetPoint("TOPLEFT", x, 0)
        b.text:SetTextColor(UI.Unpack(E.ANSWER_COLORS[r]))
        b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.25)
        b.sel:SetPoint("TOPLEFT", 2, -2)
        b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
        b:SetScript("OnClick", function()
            opts.done(Tr["Ваш ответ: "] .. E.ANSWER_NAMES[r] .. ".", E.Answer(block.id, ns.PlayerName(), r))
        end)
        block.buttons[r] = b
        x = x + 116
    end
    block.text = Text(block, 12, C.dim)
    block.text:SetJustifyH("LEFT")
    block.text:SetWordWrap(true)
    block.text:SetMaxLines(2)
    block.counts = Text(block, 13, C.text)
    block.counts:SetPoint("TOPLEFT", 12, -40)
    block.note = Text(block, 11, C.dim)
    block.note:SetPoint("LEFT", block.counts, "RIGHT", 12, 0)
    local rows = math.max(3, math.floor((h - LIST_Y) / ROW_H))
    block.list = UI.ScrollList(block, rows, ROW_H, function(row) MakeRow(block, row) end,
        function(row, item) FillRow(block, row, item) end)
    block.search = UI.NameSearch(block, 200, 22, function()
        block.list.offset = 0
        Update(block)
    end)
    block.search:SetPoint("TOPLEFT", 12, -62)
    block.empty = UI.EmptyText(block, Tr["Никого не найдено."], -LIST_Y - 6)
    block.list:SetPoint("TOPLEFT", 8, -LIST_Y)
    block.list:SetPoint("RIGHT", -8, 0)
    function block:SetEvent(id)
        self.id = id
        Update(self)
    end
    return block
end
