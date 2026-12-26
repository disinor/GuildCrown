-- GuildCrown: which allies an event is shown to (a field of the forms), and an event of an
-- ally (the "События" and "Рейды" pages). Data: core/AllyEvents.lua.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local E, X = ns.Events, ns.AllyEvents

-- pick = UI.AllyPick(parent, w, h, tip): a list with ticks; tip: what the allies see. pick:Set(al), pick:Get() -> nil, "all" or { keys }
function UI.AllyPick(parent, w, h, tip)
    local pick
    local al
    local function Update()
        local guilds = X.Guilds()
        local items = { { value = "", text = Tr["Только наша гильдия"], checked = al == nil } }
        if #guilds == 0 then
            items[2] = { value = "none", text = Tr["Союзов пока нет: их заключают во вкладке «Союзы»"], disabled = true }
        else
            items[2] = { value = "all", text = Tr["Все союзные гильдии"], checked = al == "all" }
            for _, g in ipairs(guilds) do
                items[#items + 1] = { value = g.key, text = g.name, checked = X.Reaches(al, g.key) }
            end
        end
        pick:SetItems(items)
        pick.text:SetText(al == "all" and Tr["Все союзные гильдии"] or X.Text(al) or Tr["Только наша гильдия"])
    end
    pick = UI.Dropdown(parent, w, h, function(value, on)
        if value == "" then
            al = nil
        elseif value == "all" then
            al = on and "all" or nil
        else
            local keys = {}
            for _, g in ipairs(X.Guilds()) do -- one taken out of "all" leaves the others
                local has = X.Reaches(al, g.key)
                if g.key == value then has = on end
                if has then keys[#keys + 1] = g.key end
            end
            al = #keys > 0 and keys or nil
        end
        Update()
    end)
    UI.Tooltip(pick, Tr["Показать союзникам"],
        tip or Tr["Союзники увидят название, время, требования, заметку, лидера и сколько игроков записалось. Имён они не увидят. Записаться они смогут сами."])
    function pick:Set(value)
        al = value
        Update()
    end
    function pick:Get() return al end
    return pick
end

-- block = UI.AllyEvent(parent, done): over the whole parent; done(okText, ok, err) gets the
-- result of an answer. block:SetEvent(id) -> false when there is none
function UI.AllyEvent(parent, done)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    f.title = Text(f, 18, C.gold, UI.TITLE_FONT)
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetPoint("RIGHT", -12, 0)
    f.title:SetWordWrap(false)
    local function Line(y, size, color)
        local t = Text(f, size, color)
        t:SetPoint("TOPLEFT", 12, y)
        t:SetPoint("RIGHT", -12, 0)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        return t
    end
    f.when = Line(-38, 13, C.text)
    f.from = Line(-60, 13, C.green)
    f.lead = Line(-82, 13, C.text)
    f.count = Line(-104, 13, C.text)
    f.need = Line(-126, 13, C.dim)
    f.buttons = {}
    local x = 12
    for _, r in ipairs(E.ANSWERS) do
        local b = UI.Button(f, 110, 28, E.ANSWER_NAMES[r], "dark")
        b:SetPoint("TOPLEFT", x, -152)
        b.text:SetTextColor(UI.Unpack(E.ANSWER_COLORS[r]))
        b.sel = UI.Solid(b, "BORDER", 1, 0.75, 0.3, 0.25)
        b.sel:SetPoint("TOPLEFT", 2, -2)
        b.sel:SetPoint("BOTTOMRIGHT", -2, 2)
        b:SetScript("OnClick", function()
            local ok, err = X.Answer(f.id, r)
            done(Tr["Ваш ответ: "] .. E.ANSWER_NAMES[r] .. ".", ok, err)
        end)
        f.buttons[r] = b
        x = x + 116
    end
    f.tell = UI.Button(f, 170, 28, Tr["Написать лидеру"], "gold", "mail", C.gold)
    f.tell:SetPoint("TOPLEFT", x + 8, -152)
    f.tell:SetScript("OnClick", function()
        if not f.who then return end
        if ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(f.who)
        elseif ChatFrame_SendTell then ChatFrame_SendTell(f.who) end
    end)
    f.hint = Line(-190, 12, C.dim)
    f.hint:SetWordWrap(true)
    local function Under(above)
        local t = Text(f, 13, C.text)
        t:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -14)
        t:SetPoint("RIGHT", -12, 0)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(true)
        return t
    end
    f.note = Under(f.hint)
    f.ours = Under(f.note)
    f:Hide()

    -- "Буду: Имя, Имя", a line for every answer given.
    local function OursText(id)
        local by, lines = {}, {}
        for _, p in ipairs(X.Answers(id)) do
            by[p.r] = by[p.r] or {}
            table.insert(by[p.r], p.n)
        end
        for _, r in ipairs({ "Y", "L", "M", "N" }) do
            if by[r] then lines[#lines + 1] = ("|c%s%s|r: %s"):format(UI.Hex(E.ANSWER_COLORS[r]), E.ANSWER_NAMES[r], table.concat(by[r], ", ")) end
        end
        return #lines > 0 and Tr["Из нашей гильдии:"] .. "\n" .. table.concat(lines, "\n") or ""
    end

    function f:SetEvent(id)
        local d, guild = X.Get(id)
        self:SetShown(d ~= nil)
        if not d then return false end
        self.id = id
        self.who = d.b ~= "" and d.b or nil
        self.title:SetText(d.x)
        self.when:SetText(E.KIND_NAMES[d.k] .. ", " .. E.DateText(d.a) .. " (" .. E.LeftText(d.a) .. ")")
        self.from:SetText((Tr["Союзная гильдия «%s»"]):format(guild))
        self.lead:SetText(E.LeadTitle(d.k) .. ": " .. d.b)
        self.count:SetText(X.CountText(d))
        local need = { ns.Audience.NeedText(d) }
        if d.c then need[#need + 1] = (Tr["нужны классы: %s"]):format(ns.Audience.ClassText(d.c)) end
        self.need:SetText(#need > 0 and Tr["Требования: "] .. table.concat(need, ", ") or "")
        local why, mine = X.WhyNot(id), X.AnswerOf(id, ns.PlayerName())
        for r, b in pairs(self.buttons) do
            b:SetActive(not why)
            b.sel:SetShown(mine == r)
        end
        self.hint:SetText(why and ("|c%s%s|r"):format(UI.Hex(C.red), (Tr["Вы не подходите: %s."]):format(why))
            or (Tr["Гильдия «%s» получит ваше имя, класс, уровень, ГС и ответ. Обычно это занимает минуту, но кто-то из неё должен быть в сети."]):format(guild))
        self.note:SetText(d.z ~= "" and Tr["Заметка: "] .. d.z or "")
        self.ours:SetText(OursText(id))
        self.tell:SetShown(self.who ~= nil)
        return true
    end
    return f
end
