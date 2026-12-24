-- GuildCrown: a row of filters over guild members, for "Гильдия" and "Статистика":
-- level, classes (several at once), role, time in the game for 30 days (with the right to see the
-- statistics), favourites and officers' notes (officers only).
--
--   f = UI.MemberFilter(parent, onChange, noLevel)
--   f:Refresh()   shows what the player's rights allow; call before filtering
--   f:Match(m)    does this roster member pass?
--   f:Reset()     also clears f.extra, another filter shown beside it, if set

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C

local H = 24

local function Letters(text)
    local n = 0
    for _ in text:gmatch("[^\128-\191]") do n = n + 1 end
    return n
end

-- A list of classes with ticks. SetValue("") — all of them, SetValue("MAGE") — only
-- this one; Has(classFile) — does the class pass?
local function ClassPick(parent, width, classes, onChange)
    local chosen = {}
    local d
    local function Names()
        local names = {}
        for _, c in ipairs(classes) do if chosen[c.value] then names[#names + 1] = c.text end end
        return names
    end
    local function Show()
        local names = Names()
        d.value = #names == 0 and "" or nil -- marks "all classes" in the open list
        for _, b in ipairs(d.buttons) do
            local item = b.item
            if item and item.checked ~= nil then
                item.checked = chosen[item.value] == true
                b.box:SetChecked(item.checked)
            end
        end
        local text = table.concat(names, ", ")
        if #names == 0 then text = Tr["Все классы"]
        elseif #names > 1 and Letters(text) > 15 then text = (Tr["Классов: %d"]):format(#names) end
        d.text:SetText(text)
    end
    d = UI.Dropdown(parent, width, H, function(value, on)
        if value ~= "" then
            chosen[value] = on or nil
            Show()
        end
        onChange()
    end)
    local items = { { value = "", text = Tr["Все классы"] } }
    for _, c in ipairs(classes) do items[#items + 1] = { value = c.value, text = c.text, checked = false } end
    d:SetItems(items)
    function d:SetValue(value)
        chosen = {}
        if value ~= "" then chosen[value] = true end
        Show()
    end
    function d:Has(classFile)
        return next(chosen) == nil or chosen[classFile] == true
    end
    d:SetValue("")
    UI.Tooltip(d, function() return #Names() > 1 and Tr["Класс"] or nil end, function()
        local names = Names()
        return #names > 1 and table.concat(names, ", ") or nil
    end)
    return d
end

function UI.MemberFilter(parent, onChange, noLevel)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(parent:GetWidth(), H)

    local function Changed()
        if not f.quiet then onChange() end
    end
    -- "label [from] - [to]": a range of numbers
    local function Range(label, letters, width)
        local r = CreateFrame("Frame", nil, f)
        r.label = UI.Text(r, 12, C.dim)
        r.label:SetPoint("LEFT")
        r.label:SetText(label)
        local function Box(hint, x)
            local b = UI.EditBox(r, 40, H, hint)
            b:SetPoint("LEFT", x, 0)
            b:SetNumeric(true)
            b:SetMaxLetters(letters)
            b:HookScript("OnTextChanged", Changed)
            return b
        end
        r.from, r.to = Box(Tr["от"], width), Box(Tr["до"], width + 44)
        r:SetSize(width + 84, H)
        function r:Has(n)
            local from, to = tonumber(self.from:GetText()), tonumber(self.to:GetText())
            if from and to and from > to then from, to = to, from end
            return (not from or n >= from) and (not to or n <= to)
        end
        return r
    end
    local function Pick(width, items)
        local d = UI.Dropdown(f, width, H, Changed)
        d:SetItems(items)
        d:SetValue("")
        return d
    end

    f.level = Range(Tr["Уровень"], 2, 60)
    local classes = {}
    for _, cf in ipairs(ns.Audience.CLASSES) do classes[#classes + 1] = { value = cf, text = ns.Audience.ClassName(cf) } end
    table.sort(classes, function(a, b) return ns.Lower(a.text) < ns.Lower(b.text) end)
    f.class = ClassPick(f, 136, classes, Changed)
    local roles = { { value = "", text = Tr["Все роли"] } }
    for _, r in ipairs(ns.Statics.ROLES) do roles[#roles + 1] = { value = r, text = ns.Statics.ROLE_NAMES[r] } end
    roles[#roles + 1] = { value = "none", text = Tr["Без роли"] }
    f.role = Pick(110, roles)
    f.time = Range(Tr["За 30 дней, часов"], 3, 122)
    f.time:EnableMouse(true)
    UI.Tooltip(f.time, Tr["За 30 дней, часов"],
        Tr["Сколько часов игрок провёл в игре за последние 30 дней (записанное время). Например: до 5 — почти не играют."])
    f.marks = Pick(164, {
        { value = "", text = Tr["Все игроки"] },
        { value = "fav", text = Tr["Избранные"] },
        { value = "note", text = Tr["С заметкой офицеров"] },
    })
    f.reset = UI.Button(f, 90, H, Tr["Сбросить"], "dark")

    function f:Refresh()
        local time, marks = ns.Stats.CanSee(), ns.Officer.CanSee()
        local key = tostring(time) .. tostring(marks)
        if self.shownFor == key then return end
        self.shownFor = key
        self.time:SetShown(time)
        self.marks:SetShown(marks)
        self.level:SetShown(not noLevel)
        local x = 0
        for _, part in ipairs({ self.level, self.class, self.role, self.time, self.marks, self.reset }) do
            if (part ~= self.level or not noLevel) and (part ~= self.time or time) and (part ~= self.marks or marks) then
                part:ClearAllPoints()
                part:SetPoint("LEFT", x, 0)
                x = x + part:GetWidth() + 10
            end
        end
    end

    function f:Match(m)
        if not self.level:Has(m.level) then return false end
        local role, mark = self.role.value, self.marks.value
        if not self.class:Has(m.classFile) then return false end
        if role ~= "" and (ns.Roles.Get(m) or "none") ~= role then return false end
        if ns.Stats.CanSee() and not self.time:Has(ns.Playtime.Minutes(m) / 60) then return false end
        if ns.Officer.CanSee() then
            if mark == "fav" and not ns.Officer.IsFavorite(m.name) then return false end
            if mark == "note" and not ns.Officer.Note(m.name) then return false end
        end
        return true
    end

    function f:Reset()
        self.quiet = true -- one redraw, not one per field
        for _, r in ipairs({ self.level, self.time }) do
            for _, b in ipairs({ r.from, r.to }) do
                b:SetText("")
                b:ClearFocus()
            end
        end
        for _, d in ipairs({ self.class, self.role, self.marks }) do d:SetValue("") end
        if self.extra then self.extra:Clear() end
        self.quiet = false
        onChange()
    end
    f.reset:SetScript("OnClick", function() f:Reset() end)
    f:Refresh()
    return f
end
