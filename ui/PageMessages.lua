-- GuildCrown: "Сообщения" page — conversations with guild members, also
-- with those who are offline (see core/Messages.lua), and above them the chats of the guild and of its allies.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local M = ns.Messages

local LIST_W = 260
local ROW_H = 50
local BOX_H = 64
local DOT = "|TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t"

local CHATS = UI.CHATS
local view = { chats = {} } -- room: "guild" or "allies", that chat is open; with: a conversation

local function Status(text, good)
    view.status:SetText(text or "")
    view.status:SetTextColor(UI.Unpack(good and C.green or C.red))
end

local function Letters(text)
    local n = 0
    for _ in tostring(text or ""):gmatch("[^\128-\191]") do n = n + 1 end
    return n
end

local function WhenText(t)
    local now = ns.Now()
    local d, today = date("*t", t), date("*t", now)
    if d.year == today.year and d.yday == today.yday then return ("%02d:%02d"):format(d.hour, d.min) end
    if now - t < 6 * 86400 then return ns.Events.WhenText(t) end
    return ("%02d.%02d.%d %02d:%02d"):format(d.day, d.month, d.year, d.hour, d.min)
end

local STATE_TEXT = {
    wait = Tr["|cffa39780ждёт доставки|r"],
    done = Tr["|cff8fd16aдоставлено|r"],
    read = Tr["|cff59eb4dпрочитано|r"],
    lost = Tr["|cfff24030не доставлено|r"],
}

local function NameColor(name)
    return UI.Unpack(UI.MemberColor(ns.Roster.Get(name), C.text))
end

---------------------------------------------------------------------------
-- Conversation list (left)
---------------------------------------------------------------------------

local function MakeRow(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.sel = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.14, 1)
    row.sel:SetAllPoints()
    row.name = Text(row, 13, C.text)
    row.name:SetPoint("TOPLEFT", 10, -8)
    row.name:SetPoint("RIGHT", -70, 0)
    row.name:SetWordWrap(false)
    row.when = Text(row, 11, C.dim)
    row.when:SetPoint("TOPRIGHT", -8, -9)
    row.sub = Text(row, 11, C.dim)
    row.sub:SetPoint("TOPLEFT", 10, -28)
    row.sub:SetPoint("RIGHT", -40, 0)
    row.sub:SetWordWrap(false)
    row.badge = CreateFrame("Frame", nil, row)
    row.badge:SetSize(22, 16)
    row.badge:SetPoint("BOTTOMRIGHT", -8, 8)
    UI.Solid(row.badge, "ARTWORK", 0.78, 0.12, 0.06, 1):SetAllPoints()
    row.badge.text = Text(row.badge, 11, { 1, 0.95, 0.85 }, nil, "OUTLINE")
    row.badge.text:SetPoint("CENTER")
    row:SetScript("OnClick", function(self, button)
        if not self.item then return end
        if self.item.room then return view.OpenChat(self.item.room) end
        if button == "RightButton" then
            local with = self.item.with
            UI.ContextMenu(with, {
                { text = Tr["Удалить переписку"], func = function()
                    UI.Confirm((Tr["Удалить переписку с %s у себя? У собеседника она останется."]):format(with), Tr["Удалить"],
                        function()
                            M.DeleteConversation(with)
                            if view.with and ns.ShortName(view.with) == ns.ShortName(with) then view.with = nil end
                            view.Refresh()
                        end)
                end },
            })
            return
        end
        view.Open(self.item.with)
    end)
end

local function FillChatRow(row, room)
    local data = CHATS[room].data
    local last, unread = data.Last(), data.Unread()
    row.sel:SetShown(view.room == room)
    row.name:SetText(CHATS[room].title)
    row.name:SetTextColor(UI.Unpack(C.gold))
    row.when:SetText(last and WhenText(last.t) or "")
    -- Links and colours would be cut in the middle.
    local text = last and last.x and last.x:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|c[nN][^:]*:", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1")
    row.sub:SetText(text and (last.n .. ": " .. text) or "")
    row.sub:SetTextColor(UI.Unpack(unread > 0 and C.text or C.dim))
    row.badge:SetShown(unread > 0)
    row.badge.text:SetText(unread > 99 and "99+" or unread)
end

local function FillRow(row, c)
    if c.room then return FillChatRow(row, c.room) end
    row.sel:SetShown(view.with ~= nil and ns.ShortName(view.with) == ns.ShortName(c.with))
    row.name:SetText(c.with)
    row.name:SetTextColor(NameColor(c.with))
    row.when:SetText(c.last and WhenText(c.last.t) or "")
    local text = c.last and c.last.text:gsub("\n", " ") or ""
    row.sub:SetText(c.last and ((c.last.out and Tr["Вы: "] or "") .. text) or "")
    row.sub:SetTextColor(UI.Unpack(c.unread > 0 and C.text or C.dim))
    row.badge:SetShown(c.unread > 0)
    row.badge.text:SetText(c.unread)
end

---------------------------------------------------------------------------
-- Thread (right): message bubbles in a scroll frame
---------------------------------------------------------------------------

local bubbles = {}

local function Bubble(i)
    local b = bubbles[i]
    if b then return b end
    b = CreateFrame("Frame", nil, view.content)
    b:EnableMouse(true)
    b.bg = UI.Solid(b, "BACKGROUND", 0.2, 0.15, 0.1, 0.6)
    b.bg:SetAllPoints()
    b.meta = Text(b, 10, C.dim)
    b.meta:SetPoint("TOPLEFT", 8, -6)
    b.text = Text(b, 13, C.text)
    b.text:SetPoint("TOPLEFT", 8, -20)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(true)
    b:SetScript("OnMouseUp", function(self, button)
        local m = self.msg
        if button ~= "RightButton" or not m or not (m.out and m.st == "wait") then return end
        UI.ContextMenu(Tr["Сообщение"], {
            { text = Tr["Отозвать (ещё не доставлено)"], func = function()
                local ok, err = M.Recall(m.id)
                if ok then Status(Tr["Сообщение отозвано."], true) else Status(err) end
                view.Refresh()
            end },
        })
    end)
    bubbles[i] = b
    return b
end

local function FillThread()
    local list = view.with and M.Thread(view.with) or {}
    local width = view.scroll:GetWidth() - 16
    local bw = math.floor(width * 0.78)
    local y = 6
    for i, m in ipairs(list) do
        local b = Bubble(i)
        b.msg = m
        b:SetWidth(bw)
        b.text:SetWidth(bw - 16)
        b.text:SetText(m.text)
        local meta = WhenText(m.t)
        if m.out then meta = meta .. "  " .. DOT .. "  " .. (STATE_TEXT[m.st] or "") end
        b.meta:SetText(meta)
        if m.out then
            b.bg:SetVertexColor(0.42, 0.30, 0.10, 0.55)
        else
            b.bg:SetVertexColor(0.16, 0.13, 0.11, 0.85)
        end
        local h = 28 + math.max(14, b.text:GetStringHeight() or 14)
        b:SetHeight(h)
        b:ClearAllPoints()
        if m.out then
            b:SetPoint("TOPRIGHT", view.content, "TOPRIGHT", -6, -y)
        else
            b:SetPoint("TOPLEFT", view.content, "TOPLEFT", 6, -y)
        end
        b:Show()
        y = y + h + 8
    end
    for i = #list + 1, #bubbles do bubbles[i]:Hide() end
    view.content:SetWidth(width + 12)
    view.content:SetHeight(math.max(y, 10))
    view.threadEmpty:SetShown(view.with ~= nil and #list == 0)
    -- newest at the bottom: scroll down
    C_Timer.After(0, function()
        local range = view.scroll.GetVerticalScrollRange and view.scroll:GetVerticalScrollRange() or 0
        view.scroll:SetVerticalScroll(range or 0)
    end)
end

local function UpdateHeader()
    local with = view.with
    local m = with and ns.Roster.Get(with)
    view.who:SetText(with or "")
    if with then view.who:SetTextColor(NameColor(with)) end
    local parts = {}
    if not m then
        parts[#parts + 1] = Tr["|cfff24030не в гильдии|r"]
    elseif m.online then
        parts[#parts + 1] = Tr["|cff59eb4dв сети|r"]
    else
        parts[#parts + 1] = Tr["не в сети, был "] .. (m.lastOnlineText or "?")
    end
    if m and not M.HasAddon(with) then
        parts[#parts + 1] = Tr["|cffffcc2eGuildCrown у игрока не замечен: сообщение дойдёт, только если он его поставит (ждёт 30 дней).|r"]
    end
    view.whoInfo:SetText(table.concat(parts, "  " .. DOT .. "  "))
    view.send:SetActive(m ~= nil)
    view.box:EnableMouse(m ~= nil)
end

local function UpdateCounter()
    local n = Letters(view.box:GetText())
    view.counter:SetText(("%d/%d"):format(n, M.MAX))
    view.counter:SetTextColor(UI.Unpack(n > M.MAX and C.red or C.dim))
end

---------------------------------------------------------------------------
-- New conversation: pick a member
---------------------------------------------------------------------------

local function PickerItems()
    local q = ns.Lower(view.pickSearch:GetText() or "")
    local list = {}
    for _, m in ipairs(ns.Roster.list or {}) do
        if not ns.IsMe(m.name) and (q == "" or ns.Lower(m.name):find(q, 1, true)) then
            list[#list + 1] = m
        end
    end
    table.sort(list, function(a, b)
        if a.online ~= b.online then return a.online end
        return a.name < b.name
    end)
    return list
end

local function OpenPicker()
    view.picker:Show()
    view.thread:Hide()
    view.noSelection:Hide()
    for _, chat in pairs(view.chats) do chat:Hide() end
    view.pickSearch:SetText("")
    view.pickList:SetItems(PickerItems())
    view.pickSearch:SetFocus()
end

---------------------------------------------------------------------------

function view.OpenChat(room)
    view.with, view.room = nil, room
    for other, chat in pairs(view.chats) do if other ~= room then chat:Hide() end end
    if view.picker then view.picker:Hide() end
    CHATS[room].data.MarkRead()
    view.chats[room]:Open()
    view.Refresh()
end

function view.Open(with)
    view.with, view.room = with, nil
    if view.picker then view.picker:Hide() end
    M.MarkRead(with)
    view.Refresh()
    if view.box and ns.Roster.Get(with) then view.box:SetFocus() end
end

local function RefreshList()
    local convs = M.Conversations()
    if view.with then
        local found = false
        for _, c in ipairs(convs) do
            if ns.ShortName(c.with) == ns.ShortName(view.with) then found = true end
        end
        -- a fresh conversation without messages yet stays on top of the list
        if not found then table.insert(convs, 1, { with = view.with, unread = 0, count = 0 }) end
    end
    local none = #convs == 0
    if ns.AllyChat.On() then
        table.insert(convs, 1, { room = "allies" })
    elseif view.room == "allies" then -- the last alliance is over
        view.room = "guild"
        view.chats.allies:Hide()
        CHATS.guild.data.MarkRead()
        view.chats.guild:Open()
    end
    table.insert(convs, 1, { room = "guild" })
    view.list:SetItems(convs)
    view.listEmpty:SetText(none and Tr["Сообщений пока нет.\nНажмите «Новое сообщение»."] or "")
end

function view.Refresh()
    if not view.list then return end
    RefreshList()
    local picking = view.picker:IsShown()
    view.thread:SetShown(view.with ~= nil and not picking)
    view.noSelection:SetShown(view.with == nil and not view.room and not picking)
    for room, chat in pairs(view.chats) do chat:SetShown(view.room == room and not picking) end
    if view.room then view.chats[view.room].UpdateInfo() end
    if view.with and not picking then
        UpdateHeader()
        FillThread()
    end
end

local function SendNow()
    if not view.with then return end
    local text = view.box:GetText()
    if Letters(text) > M.MAX then
        Status((Tr["Слишком длинно: не больше %d букв."]):format(M.MAX))
        return
    end
    local ok, err = M.Send(view.with, text)
    if ok then
        view.box:SetText("")
        local m = ns.Roster.Get(view.with)
        Status(m and m.online and M.HasAddon(view.with) and Tr["Отправлено."] or Tr["Отправлено: дойдёт, когда игрок зайдёт."], true)
    else
        Status(err or Tr["Не получилось."])
    end
    view.Refresh()
end

ns.Pages.messages = {
    Build = function(page)
        UI.PageTitle(page, Tr["Сообщения"])
        local w, h = page:GetWidth(), page:GetHeight()

        view.new = UI.Button(page, 200, 28, Tr["Новое сообщение"], "gold", "plus", C.gold)
        view.new:SetPoint("TOPRIGHT", 0, -2)
        view.new:SetScript("OnClick", OpenPicker)
        view.status = Text(page, 12, C.green)
        view.status:SetPoint("RIGHT", view.new, "LEFT", -12, 0)
        view.status:SetJustifyH("RIGHT")

        local left = UI.Panel(page, LIST_W, h - 38)
        left:SetPoint("TOPLEFT", 0, -38)
        view.list = UI.ScrollList(left, math.floor((h - 38 - 12) / ROW_H), ROW_H, MakeRow, FillRow)
        view.list:SetPoint("TOPLEFT", 4, -6)
        view.list:SetPoint("TOPRIGHT", -4, -6)
        view.listEmpty = UI.EmptyText(left, "", -14 - 2 * ROW_H)

        local rw = w - LIST_W - 8
        local right = UI.Panel(page, rw, h - 38)
        right:SetPoint("TOPLEFT", LIST_W + 8, -38)
        view.noSelection = UI.EmptyText(right,
            Tr["Выберите переписку слева или нажмите «Новое сообщение».\n\n"]
            .. Tr["Писать можно и тем, кто не в сети: сообщение дойдёт, когда игрок зайдёт."], -20)

        for room, source in pairs(CHATS) do
            view.chats[room] = UI.ChatView(right, rw, h - 38, source, { when = WhenText, write = function(name) view.Open(name) end })
        end

        -- thread
        local t = CreateFrame("Frame", nil, right)
        t:SetAllPoints()
        view.thread = t
        view.who = Text(t, 16, C.gold, UI.TITLE_FONT)
        view.who:SetPoint("TOPLEFT", 12, -10)
        view.whoInfo = Text(t, 11, C.dim)
        view.whoInfo:SetPoint("TOPLEFT", 12, -32)
        view.whoInfo:SetPoint("RIGHT", -12, 0)
        view.whoInfo:SetJustifyH("LEFT")
        view.whoInfo:SetWordWrap(true)
        UI.Separator(t, -58, 8, 8)

        local scroll = CreateFrame("ScrollFrame", nil, t, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 8, -62)
        scroll:SetPoint("BOTTOMRIGHT", -28, BOX_H + 44)
        scroll:SetSize(rw - 36, h - 38 - 62 - BOX_H - 44)
        local content = CreateFrame("Frame", nil, scroll)
        content:SetSize(rw - 36, 10)
        scroll:SetScrollChild(content)
        view.scroll, view.content = scroll, content
        view.threadEmpty = UI.EmptyText(t, Tr["Напишите первое сообщение."], -90)

        local boxFrame = CreateFrame("Frame", nil, t)
        boxFrame:SetPoint("BOTTOMLEFT", 10, 34)
        boxFrame:SetPoint("BOTTOMRIGHT", -140, 34)
        boxFrame:SetHeight(BOX_H)
        UI.Solid(boxFrame, "BACKGROUND", 0.015, 0.012, 0.01, 0.95):SetAllPoints()
        UI.Border(boxFrame, C.bronze[1], C.bronze[2], C.bronze[3], 0.8, 0)
        local box = CreateFrame("EditBox", nil, boxFrame)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFont(UI.BODY_FONT, 13, "")
        box:SetTextColor(UI.Unpack(C.text))
        box:SetPoint("TOPLEFT", 8, -6)
        box:SetPoint("BOTTOMRIGHT", -8, 6)
        box:SetWidth(rw - 140 - 10 - 16)
        box:SetMaxLetters(M.MAX + 50)
        box:SetScript("OnEscapePressed", box.ClearFocus)
        box:SetScript("OnEnterPressed", function(self)
            if IsShiftKeyDown() then self:Insert("\n") else SendNow() end
        end)
        box:SetScript("OnTextChanged", function() UpdateCounter() end)
        boxFrame:EnableMouse(true)
        boxFrame:SetScript("OnMouseDown", function() box:SetFocus() end)
        view.box = box
        local hint = Text(boxFrame, 12, C.faint)
        hint:SetPoint("TOPLEFT", 10, -8)
        hint:SetText(Tr["Сообщение... Enter - отправить, Shift+Enter - новая строка"])
        box:HookScript("OnTextChanged", function(self) hint:SetShown(self:GetText() == "") end)

        view.send = UI.Button(t, 120, 30, Tr["Отправить"], "gold", "mail", C.gold)
        view.send:SetPoint("BOTTOMRIGHT", -10, 34 + BOX_H - 30)
        view.send:SetScript("OnClick", SendNow)
        view.counter = Text(t, 11, C.dim)
        view.counter:SetPoint("TOP", view.send, "BOTTOM", 0, -8)
        local warn = Text(t, 11, C.faint)
        warn:SetPoint("BOTTOMLEFT", 12, 12)
        warn:SetPoint("RIGHT", -12, 0)
        warn:SetJustifyH("LEFT")
        warn:SetWordWrap(false)
        warn:SetText(Tr["Пока сообщение не доставлено, оно хранится у игроков гильдии с GuildCrown: не пишите сюда пароли и секреты."])

        -- member picker
        local p = CreateFrame("Frame", nil, right)
        p:SetAllPoints()
        p:Hide()
        view.picker = p
        local ptitle = Text(p, 16, C.gold, UI.TITLE_FONT)
        ptitle:SetPoint("TOPLEFT", 12, -10)
        ptitle:SetText(Tr["Кому написать?"])
        local pclose = UI.Button(p, 28, 28, nil, "dark", "close")
        pclose:SetPoint("TOPRIGHT", -8, -8)
        view.pclose = pclose
        pclose:SetScript("OnClick", function()
            p:Hide()
            if view.room then CHATS[view.room].data.MarkRead() end
            view.Refresh()
        end)
        view.pickSearch = UI.EditBox(p, rw - 24, 26, Tr["Имя игрока"])
        view.pickSearch:SetPoint("TOPLEFT", 12, -42)
        view.pickSearch:HookScript("OnTextChanged", function() view.pickList:SetItems(PickerItems()) end)
        view.pickSearch:SetScript("OnEnterPressed", function()
            local first = PickerItems()[1]
            if first then view.Open(first.name) end
        end)
        local prows = math.floor((h - 38 - 80) / 28)
        view.pickList = UI.ScrollList(p, prows, 28, function(row)
            row:RegisterForClicks("LeftButtonUp")
            row.icon = UI.ClassIcon(row, nil, 18)
            row.icon:SetPoint("LEFT", 6, 0)
            row.name = Text(row, 13, C.text)
            row.name:SetPoint("LEFT", 30, 0)
            row.name:SetWidth(220)
            row.name:SetWordWrap(false)
            row.info = Text(row, 11, C.dim)
            row.info:SetPoint("LEFT", 256, 0)
            row.info:SetPoint("RIGHT", -6, 0)
            row.info:SetWordWrap(false)
            row:SetScript("OnClick", function(self) if self.item then view.Open(self.item.name) end end)
        end, function(row, m)
            row.icon:SetClass(m.classFile)
            row.icon:SetDesaturated(not m.online)
            row.name:SetText(m.name)
            row.name:SetTextColor(NameColor(m.name))
            local info = m.online and Tr["в сети"] or (Tr["был "] .. (m.lastOnlineText or "?"))
            if not M.HasAddon(m.name) then info = info .. "  " .. DOT .. Tr["  без GuildCrown"] end
            row.info:SetText(info)
        end)
        view.pickList:SetPoint("TOPLEFT", 8, -76)
        view.pickList:SetPoint("TOPRIGHT", -8, -76)

        view.Refresh()
    end,
    OnShow = function()
        Status("")
        if view.with then M.MarkRead(view.with) end
        -- Nothing chosen: the guild chat, except when a conversation waits to be read.
        if view.room or not view.with and M.Unread() == 0 then return view.OpenChat(view.room or "guild") end
        view.Refresh()
    end,
}

-- Opens the page on a conversation (from the member card, the notice).
function ns.OpenMessages(with)
    ns.OpenMain("messages")
    if with then view.Open(with) end
end

---------------------------------------------------------------------------
-- Notices (the unread counters are in ui/Alerts.lua)
---------------------------------------------------------------------------

local function OnChat(room, fn)
    return function(line)
        if not ns.IsPageShown("messages") or not view.chats[room] then return end
        if view.room == room then
            if not view.picker:IsShown() then CHATS[room].data.MarkRead() end
            fn(view.chats[room], line)
        end
        RefreshList() -- not the open conversation: it would jump to its end
    end
end
for room, event in pairs({ guild = "GUILD_CHAT", allies = "ALLY_CHAT" }) do
    ns.Listen(event, OnChat(room, function(chat, line) chat:Take(line) end))
    -- Older lines have come, or lost ones have got their text.
    ns.Listen(event .. "_BACK", OnChat(room, function(chat) chat:Again() end))
end
ns.Listen("SYNC_CHANGED", function(coll)
    if coll == ns.Allies.COLL and ns.IsPageShown("messages") and view.list then view.Refresh() end
end)
ns.Listen("MESSAGES_CHANGED", function()
    if ns.IsPageShown("messages") then view.Refresh() end
end)
ns.Listen("ROSTER", function()
    if ns.IsPageShown("messages") then view.Refresh() end
end)
ns.Listen("PEERS", function()
    if ns.IsPageShown("messages") and view.with then UpdateHeader() end
end)

ns.Listen("MESSAGES_NEW", function(fresh)
    -- the open conversation: read at once, no notice
    local rest = {}
    for _, m in ipairs(fresh) do
        if ns.IsPageShown("messages") and view.with and ns.ShortName(view.with) == ns.ShortName(m.with)
            and not view.picker:IsShown() then
            M.MarkRead(m.with)
        else
            rest[#rest + 1] = m
        end
    end
    if #rest == 0 then
        PlaySound(SOUNDKIT and SOUNDKIT.TELL_MESSAGE or 3081)
        return
    end
    local froms, seen = {}, {}
    for _, m in ipairs(rest) do
        local key = ns.ShortName(m.with)
        if not seen[key] then
            seen[key] = true
            froms[#froms + 1] = m.with
        end
    end
    if #rest == 1 then
        local m = rest[1]
        local text = m.text
        if Letters(text) > 200 then text = ns.FitChat(text, 360) .. "..." end
        ns.Notice.Banner(Tr["Сообщение от "] .. m.with, text, true,
            { label = Tr["Ответить"], func = function() ns.OpenMessages(m.with) end })
    else
        ns.Notice.Banner((Tr["Новые сообщения: %d"]):format(#rest), Tr["От: "] .. table.concat(froms, ", "), true,
            { label = Tr["Прочитать"], func = function() ns.OpenMessages(#froms == 1 and froms[1] or nil) end })
    end
end)

ns.MessagesView = view -- for debugging and tests
