-- GuildCrown: the chats on the "Сообщения" page: of the guild (core/GuildChat.lua) and of the
-- allied guilds (core/AllyChat.lua). A source, UI.CHATS[key]: { data, title, hint, empty, color, info, status }.
--   v = UI.ChatView(parent, w, h, source, { when = fn(time) -> text, write = fn(name) }); v:Open()

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local GREY = "|cff8a8070"

UI.CHATS = {
    guild = {
        data = ns.GuildChat, title = Tr["Чат гильдии"], color = { 0.25, 1, 0.25 }, -- as the game writes it
        hint = Tr["Сообщение в чат гильдии... Enter - отправить"],
        empty = Tr["Здесь появятся сообщения чата гильдии, пока вы в игре."],
        bytes = ns.GuildChat.MAX_BYTES,
        info = function() return (Tr["в сети %d из %d"]):format(ns.Roster.online or 0, ns.Roster.total or 0) end,
        status = function()
            local hidden = ns.GuildChat.hidden
            return hidden > 0 and (Tr["Игра скрыла от аддонов сообщений: %d. Они есть в обычном чате."]):format(hidden)
                or Tr["Это обычный чат игры: сообщение увидят все, кто в сети. Shift+клик по имени или предмету вставит их в текст."]
        end,
    },
    allies = {
        data = ns.AllyChat, title = Tr["Чат союзов"], color = { 0.55, 0.88, 1 },
        hint = Tr["Сообщение своей и союзным гильдиям... Enter - отправить"],
        empty = Tr["Сообщений пока нет. Напишите первым: увидят ваша гильдия и союзники, у кого есть GuildCrown."],
        info = function()
            local names = {}
            for _, g in ipairs(ns.AllyEvents.Guilds()) do names[#names + 1] = "«" .. g.name .. "»" end
            return Tr["Союзники: "] .. table.concat(names, ", ")
        end,
        status = function() return Tr["Видят только те, у кого есть GuildCrown: ваша гильдия и ваши союзники. В чате игры этих сообщений нет."] end,
    },
}

-- The icon of the game's chat window, or the word when there is no such icon.
local function DiscordMark()
    local atlas = "UI-ChatIcon-Discord"
    if CreateAtlasMarkup and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        return CreateAtlasMarkup(atlas, 14, 14) .. " "
    end
    return "|cff7289da[Discord]|r "
end

----------------------------------------------------------------------------
-- Search: every typed word is in the name of the author or in the text.
----------------------------------------------------------------------------
local function Fold(text) return (ns.Lower(text):gsub("\209\145", "\208\181")) end -- the Russian yo as ye; keeps the number of bytes

local function Words(text)
    local words = {}
    for word in Fold(text):gmatch("%S+") do words[#words + 1] = word end
    return words[1] and words or nil
end

-- What is seen of a text: a link is its words. A code of the game (|K) hides the words from us.
local function Plain(text)
    if type(text) ~= "string" or text:find("|K", 1, true) then return "" end
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|H.-|h", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|[hr]", ""))
end

local function Fits(l, words)
    if l.gap then return false end
    local name, text = Fold(Plain(l.n)), Fold(Plain(l.x))
    for _, word in ipairs(words) do
        if not name:find(word, 1, true) and not text:find(word, 1, true) then return false end
    end
    return true
end

-- The found words in gold. A text with links or colours of its own stays as it is.
local function Lit(text, words)
    if not words or text:find("|", 1, true) then return text end
    local low, out, at = Fold(text), {}, 1
    while true do
        local from, to
        for _, word in ipairs(words) do
            local a, b = low:find(word, at, true)
            if a and (not from or a < from or a == from and b > to) then from, to = a, b end
        end
        if not from then break end
        out[#out + 1] = text:sub(at, from - 1) .. "|cffffd100" .. text:sub(from, to) .. "|r"
        at = to + 1
    end
    return table.concat(out) .. text:sub(at)
end

local function LineText(l, when, words)
    local time = GREY .. when(l.t) .. "|r  "
    if l.gap and l.full then return time .. GREY .. Tr["Пока вас не было в игре:"] .. "|r" end
    if l.gap then return time .. GREY .. Tr["Вас не было в игре: часть сообщений могла пройти мимо."] .. "|r" end
    -- A name of a player is a link of our own, see OnLink. l.g: from Discord a name there
    -- (true), in the chat of the allies the guild.
    local class = l.c or (ns.Roster.Get(l.n) or {}).classFile
    local name = l.g == true and ("|cff7289da[%s]|r"):format((l.n:gsub("|", "||")))
        or ("|Hgcplayer:%s|h|c%s[%s]|r|h"):format(l.n, UI.Hex(UI.ClassColor(class)), l.n)
    if type(l.g) == "string" then name = name .. " |cff40ff40<" .. l.g .. ">|r" end
    return time .. (l.d and DiscordMark() or "") .. name .. ": " .. (l.x and Lit(l.x, words) or GREY .. Tr["текст ещё не загружен"] .. "|r")
end

local boxes = {}
local function InsertLink(link)
    if type(link) ~= "string" then return end
    for _, box in ipairs(boxes) do
        if box:IsVisible() and box:HasFocus() then return box:Insert(link) end
    end
end
if hooksecurefunc then
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", InsertLink)
    elseif ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", InsertLink) end
end

function UI.ChatView(parent, w, h, source, opts)
    local data = source.data
    local v = CreateFrame("Frame", nil, parent)
    v:SetAllPoints()
    v:Hide()
    v.title = Text(v, 16, C.gold, UI.TITLE_FONT)
    v.title:SetPoint("TOPLEFT", 12, -10)
    v.title:SetText(source.title)
    v.info = Text(v, 11, C.dim)
    v.info:SetPoint("TOPLEFT", 12, -34)
    v.search = UI.EditBox(v, 240, 26, Tr["Поиск: ник или слово"])
    v.search:SetPoint("TOPRIGHT", -12, -14)
    v.search:SetTextInsets(8, 24, 0, 0)
    UI.Tooltip(v.search, Tr["Поиск по чату"], Tr["По нику и по тексту. Несколько слов: найдутся строки, где есть все, например ник и слово. Esc - показать весь чат."])
    v.clear = UI.Button(v.search, 18, 18, nil, "dark", "close")
    v.clear:SetPoint("RIGHT", -3, 0)
    v.clear:Hide()
    v.info:SetPoint("RIGHT", v.search, "LEFT", -10, 0)
    local words, found -- while something is typed there; how many lines are shown
    v.info:SetJustifyH("LEFT")
    v.info:SetWordWrap(false)
    UI.Separator(v, -54, 8, 8)

    local log = CreateFrame("ScrollingMessageFrame", nil, v)
    log:SetPoint("TOPLEFT", 12, -60)
    log:SetPoint("BOTTOMRIGHT", -12, 72)
    log:SetSize(w - 24, h - 60 - 72)
    log:SetFont(UI.BODY_FONT, 13, "")
    log:SetJustifyH("LEFT")
    log:SetFading(false)
    log:SetMaxLines(400)
    log:SetIndentedWordWrap(true)
    log:SetSpacing(3)
    log:SetHyperlinksEnabled(true)
    log:EnableMouseWheel(true)
    v.log = log
    v.empty = UI.EmptyText(v, source.empty, -66)

    v.down = UI.Button(v, 150, 22, Tr["К последним"], "dark", "arrow_down", C.gold)
    v.down:SetPoint("BOTTOMRIGHT", -14, 76)
    v.down:SetFrameLevel(log:GetFrameLevel() + 5)
    local function UpdateDown() v.down:SetShown(log.AtBottom and log:AtBottom() == false) end
    v.down:SetScript("OnClick", function()
        log:ScrollToBottom()
        UpdateDown()
    end)
    log:SetScript("OnMouseWheel", function(_, delta)
        for _ = 1, IsShiftKeyDown() and 12 or 3 do
            if delta > 0 then log:ScrollUp() else log:ScrollDown() end
        end
        UpdateDown()
    end)
    -- Shift+click on a name: into the line being written, the game's own or ours.
    local function PutName(name)
        local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
        if not v.box:HasFocus() then
            if insert and insert(name) then return end
            v.box:SetFocus()
        end
        v.box:Insert(name)
    end
    local function OnLink(_, link, text, button)
        local name = link:match("^gcplayer:(.+)$")
        if not name then
            if SetItemRef then SetItemRef(link, text, button) end
            return
        end
        if IsShiftKeyDown() then return PutName(name) end
        if ns.IsMe(name) then return end
        local m, items = ns.Roster.Get(name), {}
        if not m and data ~= ns.AllyChat then return end
        if not m or m.online then
            items[1] = { text = Tr["Написать в ЛС"], func = function() ns.GuildActions.Whisper(m or { fullName = name }) end }
        end
        if m then items[#items + 1] = { text = Tr["Открыть переписку"], func = function() opts.write(name) end } end
        UI.ContextMenu(name, items)
    end
    log:SetScript("OnHyperlinkClick", OnLink)

    v.box = UI.EditBox(v, w - 24 - 130, 28, source.hint)
    v.box:SetPoint("BOTTOMLEFT", 12, 34)
    if source.bytes and v.box.SetMaxBytes then v.box:SetMaxBytes(source.bytes + 1) end -- counts the end of the text too
    boxes[#boxes + 1] = v.box
    v.send = UI.Button(v, 120, 28, Tr["Отправить"], "gold", "mail", C.gold)
    v.send:SetPoint("BOTTOMRIGHT", -12, 34)
    v.status = Text(v, 11, C.dim)
    v.status:SetPoint("BOTTOMLEFT", 12, 12)
    v.status:SetPoint("RIGHT", -12, 0)
    v.status:SetJustifyH("LEFT")
    v.status:SetWordWrap(false)

    local function UpdateStatus(err)
        v.status:SetText(err or words and Tr["Текст из Discord и из истории игры аддону не виден: такие строки ищутся только по нику."] or source.status())
        v.status:SetTextColor(UI.Unpack(err and C.red or C.dim))
    end
    local function Send()
        local ok, err = data.Send(v.box:GetText())
        if ok then
            v.box:SetText("")
            v.Search("") -- to see it among the others
            log:ScrollToBottom()
        end
        UpdateStatus(not ok and err or nil)
        UpdateDown()
    end
    v.send:SetScript("OnClick", Send)
    v.box:SetScript("OnEnterPressed", Send)

    local function Add(l)
        if l.mute then return end -- on the player's ignore list
        if words and not Fits(l, words) then return end
        found = found + 1
        log:AddMessage(LineText(l, opts.when, words), unpack(source.color))
    end
    local function UpdateInfo()
        v.info:SetText(words and (Tr["найдено: %d"]):format(found) or source.info())
        v.empty:SetText(words and Tr["Ничего не найдено."] or source.empty)
        v.empty:SetShown(words and found == 0 or #data.List() == 0)
    end

    -- line: a new one; nil when only the number of the hidden ones has changed.
    function v:Take(line)
        if line then Add(line) end
        UpdateInfo()
        UpdateStatus()
        UpdateDown()
    end
    v.UpdateInfo = UpdateInfo

    local function Fill()
        log:Clear()
        found = 0
        for _, l in ipairs(data.List()) do Add(l) end
    end
    -- The search box says it itself when typed into; from the code: v.Search(text).
    local function Typed()
        local new = Words(v.search:GetText() or "")
        v.clear:SetShown(new ~= nil)
        if not new and not words then return end
        words = new
        Fill()
        log:ScrollToBottom()
        v:Take()
    end
    function v.Search(text)
        if v.search:GetText() ~= text then v.search:SetText(text) end
        Typed()
    end
    v.search:HookScript("OnTextChanged", Typed)
    v.search:SetScript("OnEscapePressed", function(self)
        v.Search("")
        self:ClearFocus()
    end)
    v.clear:SetScript("OnClick", function()
        v.Search("")
        v.search:ClearFocus()
    end)

    function v:Open()
        if words then
            words = nil
            v.search:SetText("")
            v.clear:Hide()
        end
        Fill()
        log:ScrollToBottom()
        self:Show()
        self:Take()
        if data.Restore then data.Restore() end
    end
    -- Older lines have come, lost ones have got their text: the same place stays in view.
    function v:Again()
        local at = log.GetScrollOffset and log:GetScrollOffset() or 0
        Fill()
        if log.SetScrollOffset then log:SetScrollOffset(at) end
        self:Take()
    end
    return v
end
