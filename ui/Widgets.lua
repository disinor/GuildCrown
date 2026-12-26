-- GuildCrown UI kit: colours, fonts and themed widgets shared by every page.

local _, ns = ...
local Tr = ns.Tr

local UI = {}
ns.UI = UI

UI.MEDIA = "Interface\\AddOns\\GuildCrown\\media\\"
UI.WHITE = "Interface\\Buttons\\WHITE8X8"
UI.BODY_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT___CYR.TTF"
UI.TITLE_FONT = "Fonts\\MORPHEUS_CYR.TTF"

local MEDIA, WHITE = UI.MEDIA, UI.WHITE

UI.C = {
    gold = { 1, 0.80, 0.26 },
    text = { 0.93, 0.89, 0.80 },
    dim = { 0.64, 0.59, 0.50 },
    faint = { 0.45, 0.41, 0.35 },
    bronze = { 0.45, 0.34, 0.20 },
    green = { 0.35, 0.92, 0.30 },
    yellow = { 1, 0.80, 0.18 },
    red = { 0.95, 0.25, 0.18 },
    guild = { 0.95, 0.28, 0.20 },
}
local C = UI.C

function UI.Unpack(color, alpha)
    return color[1], color[2], color[3], alpha or 1
end
local Unpack = UI.Unpack

function UI.Hex(color)
    local f = math.floor
    return ("ff%02x%02x%02x"):format(f(color[1] * 255 + 0.5), f(color[2] * 255 + 0.5), f(color[3] * 255 + 0.5))
end

---------------------------------------------------------------------------
-- Primitives
---------------------------------------------------------------------------

function UI.Gradient(tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    tex:SetTexture(WHITE)
    if CreateColor and pcall(tex.SetGradient, tex, orientation,
        CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2)) then
        return
    end
    if tex.SetGradientAlpha then
        tex:SetGradientAlpha(orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    else
        tex:SetVertexColor(r2, g2, b2, a2)
    end
end
local Gradient = UI.Gradient

function UI.Solid(parent, layer, r, g, b, a, sublevel)
    local tex = parent:CreateTexture(nil, layer, nil, sublevel)
    tex:SetTexture(WHITE)
    tex:SetVertexColor(r, g, b, a or 1)
    return tex
end
local Solid = UI.Solid

function UI.Glyph(parent, name, size, color, layer)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK")
    tex:SetTexture(MEDIA .. name)
    tex:SetSize(size, size)
    if color then tex:SetVertexColor(Unpack(color)) end
    return tex
end
local Glyph = UI.Glyph

function UI.Text(parent, size, color, font, flags, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    pcall(fs.SetFont, fs, font or UI.BODY_FONT, size, flags or "")
    if not fs:GetFont() then fs:SetFont(UI.BODY_FONT, size, flags or "") end
    fs:SetTextColor(Unpack(color or C.text))
    fs:SetShadowColor(0, 0, 0, 0.9)
    fs:SetShadowOffset(1, -1)
    fs:SetWordWrap(false)
    fs:SetJustifyH("LEFT")
    return fs
end
local Text = UI.Text

-- Four one-pixel lines around a frame, `inset` pixels inside its edge.
function UI.Border(frame, r, g, b, a, inset, layer)
    inset = inset or 0
    local lines = {}
    for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = Solid(frame, layer or "BORDER", r, g, b, a)
        if side == "TOP" or side == "BOTTOM" then
            t:SetHeight(1)
            t:SetPoint(side .. "LEFT", inset, side == "TOP" and -inset or inset)
            t:SetPoint(side .. "RIGHT", -inset, side == "TOP" and -inset or inset)
        else
            t:SetWidth(1)
            t:SetPoint("TOP" .. side, side == "LEFT" and inset or -inset, -inset)
            t:SetPoint("BOTTOM" .. side, side == "LEFT" and inset or -inset, inset)
        end
        lines[i] = t
    end
    return lines
end
local Border = UI.Border

function UI.Noise(frame, alpha, layer, sublevel)
    local tex = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 1)
    tex:SetTexture(MEDIA .. "noise", "REPEAT", "REPEAT")
    tex:SetAllPoints()
    tex:SetVertexColor(0.55, 0.45, 0.35, alpha or 0.10)
    local function Fit(w, h)
        if w and h and w > 0 and h > 0 then tex:SetTexCoord(0, w / 128, 0, h / 128) end
    end
    Fit(frame:GetSize())
    frame:HookScript("OnSizeChanged", function(_, w, h) Fit(w, h) end)
    return tex
end

-- Tooltip side: right of the owner, or left when that would leave the screen.
function UI.TipAnchor(owner)
    local right = owner.GetRight and owner:GetRight()
    local scale = owner.GetEffectiveScale and owner:GetEffectiveScale() or 1
    local screen = (UIParent and UIParent.GetWidth and UIParent:GetWidth() or 0) * ((UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1)
    if right and screen > 0 and right * scale > screen - 330 then return "ANCHOR_LEFT" end
    return "ANCHOR_RIGHT"
end

-- A guild member's name in the colour of the class; other names stay as they are.
function UI.ColorName(name)
    local m = name and ns.Roster.Get(name)
    return m and m.classFile and ("|c%s%s|r"):format(UI.Hex(UI.MemberColor(m)), name) or name
end

-- Players for a tooltip: how many, then a line for each class, the largest first:
-- "Маг 3: ...", names in the colour of the class, by the alphabet. list: names or
-- { name = ..., note = text after the name }. At most about `limit` names are written
-- out, the numbers count everyone. Nil for an empty list.
function UI.PlayerList(list, limit)
    if #list == 0 then return nil end
    limit = limit or 60
    local groups, order = {}, {}
    for _, item in ipairs(list) do
        if type(item) == "string" then item = { name = item } end
        local m = ns.Roster.Get(item.name)
        local key = m and m.classFile or ""
        if not groups[key] then
            groups[key] = { key = key }
            order[#order + 1] = groups[key]
        end
        table.insert(groups[key], item)
    end
    table.sort(order, function(a, b)
        if #a ~= #b then return #a > #b end
        return a.key < b.key
    end)
    local lines = { (Tr["Всего игроков: %d"]):format(#list) }
    for _, g in ipairs(order) do
        table.sort(g, function(a, b) return a.name < b.name end)
        -- Every class gets its share of the names, and at least a few.
        local show = #list <= limit and #g or math.min(#g, math.max(3, math.floor(limit * #g / #list)))
        local names = {}
        for i = 1, show do names[i] = UI.ColorName(g[i].name) .. (g[i].note or "") end
        local class = g.key ~= "" and ("|c%s%s|r"):format(UI.Hex(UI.ClassColor(g.key)), ns.Audience.ClassName(g.key))
            or Tr["Класс не известен"]
        lines[#lines + 1] = ("%s %d: %s"):format(class, #g, table.concat(names, ", "))
            .. (show < #g and (Tr[" и ещё %d"]):format(#g - show) or "")
    end
    return table.concat(lines, "\n")
end

-- Tooltip: `title` and `text` may be functions returning the strings. A title that is
-- a guild member's name takes the colour of the class.
function UI.Tooltip(owner, title, text)
    owner:HookScript("OnEnter", function(self)
        -- Not "a and f() or f": an empty answer would leave the function itself as the text.
        local t, body = title, text
        if type(t) == "function" then t = t(self) end
        if type(body) == "function" then body = body(self) end
        if not t and not body then return end
        GameTooltip:SetOwner(self, UI.TipAnchor(self))
        GameTooltip:SetText(t and UI.ColorName(t) or "GuildCrown", 1, 0.82, 0.2)
        if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

function UI.Separator(parent, y, x1, x2)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", x1 or 10, y)
    line:SetPoint("TOPRIGHT", -(x2 or 10), y)
    Gradient(line, "HORIZONTAL", 0.55, 0.42, 0.24, 0.8, 0.55, 0.42, 0.24, 0.05)
    return line
end

---------------------------------------------------------------------------
-- Panels and buttons
---------------------------------------------------------------------------

-- The picture behind the pages. Panels are opaque (see below), so each one
-- draws the piece of the picture that lies under it; together they look whole.
--   art = { frame = the picture's place, root = the window, file, alpha }
local art
local artPanels = {}

local function PlaceArt(panel)
    local tex = panel.artPiece
    local l, r, t, b, L, R, T, B
    if art and art.file then
        l, r, t, b = panel:GetLeft(), panel:GetRight(), panel:GetTop(), panel:GetBottom()
        L, R, T, B = art.frame:GetLeft(), art.frame:GetRight(), art.frame:GetTop(), art.frame:GetBottom()
    end
    if not (l and r and t and b and L and R and T and B) then
        tex:Hide()
        return
    end
    local x1, x2, y1, y2 = math.max(l, L), math.min(r, R), math.min(t, T), math.max(b, B)
    if x1 >= x2 or y1 <= y2 then
        tex:Hide()
        return
    end
    -- Dragging the window moves everything together: nothing to redo then.
    local key = ("%s|%.1f|%.1f|%.1f|%.1f|%.1f|%.1f"):format(art.file, x1 - L, x2 - L, T - y1, T - y2, x1 - l, t - y1)
    if tex.key ~= key then
        tex.key = key
        tex:SetTexture(MEDIA .. art.file)
        tex:SetVertexColor(1, 1, 1, art.alpha)
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", panel, "TOPLEFT", x1 - l, y1 - t)
        tex:SetSize(x2 - x1, y1 - y2)
        tex:SetTexCoord((x1 - L) / (R - L), (x2 - L) / (R - L), (T - y1) / (T - B), (T - y2) / (T - B))
    end
    tex:Show()
end

local function InWindow(frame)
    while frame do
        if frame == art.root then return true end
        frame = frame.GetParent and frame:GetParent()
    end
    return false
end

-- Gives a frame its piece of the picture; frames outside the window have none.
function UI.AddArt(frame)
    if not art or not InWindow(frame) then return end
    frame.artPiece = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    artPanels[#artPanels + 1] = frame
    frame:HookScript("OnShow", PlaceArt)
    frame:HookScript("OnSizeChanged", PlaceArt)
    PlaceArt(frame)
end

function UI.SetArtPlace(root, frame, alpha)
    art = { root = root, frame = frame, alpha = alpha }
end

-- file: a picture in media, or nil for none.
function UI.SetArt(file)
    if not art then return end
    art.file = file
    UI.PlaceArt()
end

-- Panels move when a page changes its layout.
function UI.PlaceArt()
    for _, panel in ipairs(artPanels) do
        if panel:IsVisible() then PlaceArt(panel) end
    end
end

function UI.Panel(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    if w and h then f:SetSize(w, h) end
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    -- opaque: a form laid over another panel must hide what is under it
    Gradient(bg, "VERTICAL", 0.035, 0.03, 0.025, 1, 0.085, 0.07, 0.055, 1)
    UI.Noise(f, 0.10)
    UI.AddArt(f)
    Border(f, 0, 0, 0, 0.9, 0)
    Border(f, C.bronze[1], C.bronze[2], C.bronze[3], 0.85, 1)
    local shine = Solid(f, "BORDER", 1, 0.85, 0.5, 0.12)
    shine:SetHeight(1)
    shine:SetPoint("TOPLEFT", 2, -2)
    shine:SetPoint("TOPRIGHT", -2, -2)
    return f
end

function UI.PanelHeader(panel, glyph, title)
    local icon = Glyph(panel, glyph, 20, C.gold)
    icon:SetPoint("TOPLEFT", 12, -9)
    local text = Text(panel, 16, C.gold, UI.TITLE_FONT)
    text:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    text:SetText(title)
    UI.Separator(panel, -36, 8, 8)
    return text
end

-- Grey hint text centred in an empty panel area.
function UI.EmptyText(parent, text, yOffset)
    local fs = Text(parent, 13, C.dim)
    fs:SetPoint("TOPLEFT", 14, yOffset or -50)
    fs:SetPoint("RIGHT", -14, 0)
    fs:SetWordWrap(true)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return fs
end

local BUTTON_STYLES = {
    red = { { 0.36, 0.05, 0.03 }, { 0.66, 0.12, 0.06 }, { 0.80, 0.30, 0.15 } },
    dark = { { 0.08, 0.065, 0.05 }, { 0.17, 0.14, 0.10 }, C.bronze },
    gold = { { 0.20, 0.13, 0.04 }, { 0.36, 0.25, 0.08 }, { 0.80, 0.60, 0.25 } },
    green = { { 0.07, 0.25, 0.05 }, { 0.16, 0.45, 0.10 }, { 0.35, 0.60, 0.25 } },
    danger = { { 0.30, 0.04, 0.03 }, { 0.50, 0.08, 0.05 }, { 0.70, 0.22, 0.14 } },
}

function UI.Button(parent, w, h, label, style, glyph, glyphColor)
    local s = BUTTON_STYLES[style or "dark"]
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    Gradient(bg, "VERTICAL", s[1][1], s[1][2], s[1][3], 1, s[2][1], s[2][2], s[2][3], 1)
    Border(b, 0, 0, 0, 0.9, 0)
    Border(b, s[3][1], s[3][2], s[3][3], 0.9, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 2, -2)
    hl:SetPoint("BOTTOMRIGHT", -2, 2)
    hl:SetTexture(WHITE)
    hl:SetVertexColor(1, 0.9, 0.7, 0.10)
    hl:SetBlendMode("ADD")

    local content = CreateFrame("Frame", nil, b)
    content:SetAllPoints()
    local icon, text
    if glyph then
        icon = Glyph(content, glyph, math.min(h - 10, 18), glyphColor or C.text)
    end
    if label then
        text = Text(content, 13, C.text)
        text:SetText(label)
    end
    local function Layout()
        if icon and text then
            local total = icon:GetWidth() + 8 + text:GetStringWidth()
            icon:ClearAllPoints()
            icon:SetPoint("LEFT", content, "CENTER", -total / 2, 0)
            text:ClearAllPoints()
            text:SetPoint("LEFT", icon, "RIGHT", 8, 0)
        elseif icon then
            icon:SetPoint("CENTER")
        elseif text then
            text:ClearAllPoints()
            text:SetPoint("CENTER")
        end
    end
    Layout()
    b:SetScript("OnMouseDown", function(self)
        if not self:IsEnabled() then return end
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT", 1, -1)
        content:SetPoint("BOTTOMRIGHT", 1, -1)
    end)
    b:SetScript("OnMouseUp", function()
        content:ClearAllPoints()
        content:SetAllPoints()
    end)
    function b:SetLabel(newLabel)
        if text then
            text:SetText(newLabel)
            Layout()
        end
    end
    -- Enables or greys out the button.
    function b:SetActive(active)
        self:SetEnabled(active and true or false)
        self:SetAlpha(active and 1 or 0.4)
    end
    b.text, b.icon = text, icon
    return b
end

-- On/off switch. onChange(on) is called after a click.
function UI.Toggle(parent, on, onChange)
    local t = CreateFrame("Button", nil, parent)
    t:SetSize(40, 20)
    local tex = t:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    function t:SetOn(value)
        self.on = value and true or false
        tex:SetTexture(MEDIA .. (self.on and "toggle_on" or "toggle_off"))
    end
    t:SetOn(on)
    t:SetScript("OnClick", function(self)
        self:SetOn(not self.on)
        PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
        if onChange then onChange(self.on) end
    end)
    return t
end

-- Square check box. onChange(checked) after a click.
function UI.Check(parent, size, onChange)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(size or 20, size or 20)
    Solid(c, "BACKGROUND", 0.02, 0.02, 0.015, 0.95):SetAllPoints()
    Border(c, C.bronze[1], C.bronze[2], C.bronze[3], 0.9, 0)
    local mark = Glyph(c, "check", (size or 20) - 4, C.green)
    mark:SetPoint("CENTER")
    local hl = c:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture(WHITE)
    hl:SetVertexColor(1, 0.9, 0.7, 0.12)
    hl:SetBlendMode("ADD")
    function c:SetChecked(value)
        self.checked = value and true or false
        mark:SetShown(self.checked)
    end
    function c:SetLocked(locked)
        self.locked = locked
        mark:SetVertexColor(Unpack(locked and C.dim or C.green))
    end
    c:SetChecked(false)
    c:SetScript("OnClick", function(self)
        if self.locked then return end
        self:SetChecked(not self.checked)
        PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
        if onChange then onChange(self.checked) end
    end)
    return c
end

function UI.Bar(parent, w, h, fraction, color)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    Solid(f, "BACKGROUND", 0.02, 0.02, 0.02, 0.9):SetAllPoints()
    Border(f, 0.25, 0.2, 0.14, 0.9, 0)
    local fill = f:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", 1, 1)
    function f:SetValue(frac, col)
        col = col or color
        fill:SetWidth(math.max(1, (w - 2) * math.max(0, math.min(1, frac))))
        Gradient(fill, "VERTICAL", col[1] * 0.55, col[2] * 0.55, col[3] * 0.55, 1, col[1], col[2], col[3], 1)
    end
    f:SetValue(fraction or 0)
    return f
end

-- Single-line text field in the window's style.
function UI.EditBox(parent, w, h, placeholder)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(w, h or 24)
    box:SetAutoFocus(false)
    box:SetFont(UI.BODY_FONT, 13, "")
    box:SetTextColor(Unpack(C.text))
    box:SetTextInsets(8, 8, 0, 0)
    Solid(box, "BACKGROUND", 0.015, 0.012, 0.01, 0.95):SetAllPoints()
    Border(box, C.bronze[1], C.bronze[2], C.bronze[3], 0.8, 0)
    local hint = Text(box, 12, C.faint)
    hint:SetPoint("LEFT", 8, 0)
    hint:SetPoint("RIGHT", -6, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    hint:SetText(placeholder or "")
    box:HookScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
    end)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    return box
end

-- Search by player name over a list of { name = ... } items.
--   s = UI.NameSearch(parent, w, h, onChange, hint)   hint: a shorter one for a narrow box
--   items = s:Filter(items)   nothing typed: the same items
--   s:Active()                something is typed
function UI.NameSearch(parent, w, h, onChange, hint)
    local box = UI.EditBox(parent, w, h, hint or Tr["Поиск по имени"])
    local function Needle()
        return (ns.Lower(box:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    function box:Active() return Needle() ~= "" end
    function box:Filter(items)
        local needle = Needle()
        if needle == "" then return items end
        local found = {}
        for _, item in ipairs(items) do
            if ns.Lower(item.name):find(needle, 1, true) then found[#found + 1] = item end
        end
        return found
    end
    box:HookScript("OnTextChanged", onChange)
    return box
end

function UI.ClassIcon(parent, classFile, size)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetSize(size, size)
    function tex:SetClass(file)
        local coords = CLASS_ICON_TCOORDS and file and CLASS_ICON_TCOORDS[file]
        if coords then
            self:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            self:SetTexCoord(unpack(coords))
        else
            self:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            self:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
    end
    tex:SetClass(classFile)
    return tex
end

function UI.ClassColor(classFile)
    local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
    if c then return { c.r, c.g, c.b } end
    return C.text
end

-- The colour of a guild member's name: the class, darker while the player is offline.
-- m: a roster entry; `fallback` is for a name that is not in the roster.
local OFFLINE = 0.55
function UI.MemberColor(m, fallback)
    if not m then return fallback or C.text end
    local c = UI.ClassColor(m.classFile)
    if m.online then return c end
    return { c[1] * OFFLINE, c[2] * OFFLINE, c[3] * OFFLINE }
end

function UI.GameIcon(parent, path, size)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetSize(size, size)
    tex:SetTexture(path)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return tex
end

function UI.StripeRow(row, index)
    Solid(row, "BACKGROUND", 1, 0.9, 0.7, index % 2 == 1 and 0.035 or 0.012):SetAllPoints()
end

---------------------------------------------------------------------------
-- Scrolling list: a fixed number of rows over any number of items.
--   list = UI.ScrollList(parent, rowCount, rowHeight, makeRow, fillRow)
--   makeRow(rowFrame, index); fillRow(rowFrame, item)
--   list:SetItems(items)
--   list:SetRowCount(n): change how many rows are shown (for lists whose place varies)
---------------------------------------------------------------------------

function UI.ScrollList(parent, rowCount, rowHeight, makeRow, fillRow)
    local list = CreateFrame("Frame", nil, parent)
    list:SetHeight(rowCount * rowHeight)
    list.items, list.offset, list.rows = {}, 0, {}
    local function AddRow(i)
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(rowHeight)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
        row:SetPoint("TOPRIGHT", -12, -(i - 1) * rowHeight)
        UI.StripeRow(row, i)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetTexture(WHITE)
        hl:SetVertexColor(1, 0.85, 0.6, 0.07)
        hl:SetBlendMode("ADD")
        makeRow(row, i)
        list.rows[i] = row
    end
    for i = 1, rowCount do AddRow(i) end

    -- Scroll bar
    local track = CreateFrame("Slider", nil, list)
    track:SetPoint("TOPRIGHT", 0, 0)
    track:SetPoint("BOTTOMRIGHT", 0, 0)
    track:SetWidth(8)
    track:SetOrientation("VERTICAL")
    track:SetValueStep(1)
    track:SetObeyStepOnDrag(true)
    Solid(track, "BACKGROUND", 0, 0, 0, 0.5):SetAllPoints()
    local thumb = track:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(C.bronze[1] * 1.4, C.bronze[2] * 1.4, C.bronze[3] * 1.4, 1)
    thumb:SetSize(8, 40)
    track:SetThumbTexture(thumb)

    local updating = false
    function list:Update()
        local maxOffset = math.max(0, #self.items - rowCount)
        self.offset = math.max(0, math.min(self.offset, maxOffset))
        for i, row in ipairs(self.rows) do
            local item = i <= rowCount and self.items[self.offset + i] or nil
            row.item = item
            row:SetShown(item ~= nil)
            if item then fillRow(row, item) end
        end
        updating = true
        track:SetMinMaxValues(0, maxOffset)
        track:SetValue(self.offset)
        updating = false
        track:SetShown(maxOffset > 0)
        thumb:SetHeight(math.max(24, self:GetHeight() * rowCount / math.max(rowCount, #self.items)))
    end
    function list:SetItems(items)
        self.items = items or {}
        self:Update()
    end
    function list:SetRowCount(n)
        n = math.max(1, math.floor(n))
        if n == rowCount then return end
        rowCount = n
        for i = #self.rows + 1, n do AddRow(i) end
        self:SetHeight(n * rowHeight)
        self:Update()
    end
    track:SetScript("OnValueChanged", function(_, value)
        if updating then return end
        list.offset = math.floor(value + 0.5)
        list:Update()
    end)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta)
        if IsControlKeyDown() and ns.ScaleWheel then
            ns.ScaleWheel(delta)
            return
        end
        self.offset = self.offset - delta * 3
        self:Update()
    end)
    return list
end

---------------------------------------------------------------------------
-- Drop-down list. onSelect(value) after the player picks an item.
-- d:SetItems({ { value = v, text = "...", disabled = bool, tip = "..." }, ... })
-- An item may also have `right`: dim text at the right edge; and `checked`
-- (true / false): it has a tick box, a click changes it and calls
-- onSelect(value, checked), and the list stays open.
---------------------------------------------------------------------------

local openDropdown

local catcher -- full-screen click-catcher that closes an open list
local function Catcher()
    if catcher then return catcher end
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:SetFrameLevel(1)
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", function() if openDropdown then openDropdown:Close() end end)
    catcher:Hide()
    return catcher
end

function UI.Dropdown(parent, w, h, onSelect)
    local d = CreateFrame("Button", nil, parent)
    d:SetSize(w, h)
    Solid(d, "BACKGROUND", 0.015, 0.012, 0.01, 0.95):SetAllPoints()
    Border(d, C.bronze[1], C.bronze[2], C.bronze[3], 0.9, 0)
    local hl = Solid(d, "HIGHLIGHT", 1, 0.9, 0.7, 0.08)
    hl:SetAllPoints()
    d.text = Text(d, 13, C.text)
    d.text:SetPoint("LEFT", 8, 0)
    d.text:SetPoint("RIGHT", -24, 0)
    d.text:SetJustifyH("LEFT")
    d.text:SetWordWrap(false)
    local arrow = Glyph(d, "arrow_down", 12, C.gold)
    arrow:SetPoint("RIGHT", -8, 0)
    d.items, d.buttons = {}, {}

    -- The list lives on UIParent above everything, so no frame of the window
    -- can sit over it and eat the clicks.
    local list = CreateFrame("Frame", nil, UIParent)
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetFrameLevel(10)
    list:SetClampedToScreen(true)
    list:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -2)
    list:SetWidth(w)
    Solid(list, "BACKGROUND", 0.04, 0.03, 0.02, 0.98):SetAllPoints()
    Border(list, C.bronze[1], C.bronze[2], C.bronze[3], 1, 0)
    list:Hide()

    function d:Close()
        list:Hide()
        Catcher():Hide()
        if openDropdown == self then openDropdown = nil end
    end

    function d:SetValue(value)
        self.value = value
        local label = ""
        for _, item in ipairs(self.items) do
            if item.value == value then label = item.text end
        end
        self.text:SetText(label)
    end

    function d:SetItems(items)
        self.items = items or {}
        for i, item in ipairs(self.items) do
            local b = self.buttons[i]
            if not b then
                b = CreateFrame("Button", nil, list)
                b:SetHeight(22)
                b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 22)
                b:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * 22)
                local bhl = Solid(b, "HIGHLIGHT", 1, 0.8, 0.35, 0.18)
                bhl:SetAllPoints()
                b.sel = Solid(b, "BACKGROUND", 1, 0.75, 0.3, 0.14)
                b.sel:SetAllPoints()
                b.text = Text(b, 13, C.text)
                b.text:SetJustifyH("LEFT")
                b.text:SetWordWrap(false)
                b.right = Text(b, 12, C.dim)
                b.right:SetPoint("RIGHT", -8, 0)
                b:SetScript("OnClick", function(btn)
                    local it = btn.item
                    if not it or it.disabled then return end
                    if it.checked ~= nil then
                        it.checked = not it.checked
                        btn.box:SetChecked(it.checked)
                        btn.sel:SetShown(it.checked)
                        if onSelect then onSelect(it.value, it.checked) end
                        return
                    end
                    d:Close()
                    d:SetValue(it.value)
                    if onSelect then onSelect(it.value) end
                end)
                UI.Tooltip(b, function(btn) return btn.item and btn.item.tip and btn.item.text end,
                    function(btn) return btn.item and btn.item.tip end)
                self.buttons[i] = b
            end
            b.item = item
            b.text:SetText(item.text)
            b.text:SetTextColor(Unpack(item.disabled and C.faint or C.text))
            local ticks = item.checked ~= nil
            if ticks and not b.box then
                b.box = UI.Check(b, 14)
                b.box:SetPoint("LEFT", 8, 0)
                b.box:EnableMouse(false) -- the whole row is clicked
            end
            if b.box then
                b.box:SetShown(ticks)
                b.box:SetChecked(item.checked)
            end
            b.right:SetText(item.right or "")
            b.text:ClearAllPoints()
            b.text:SetPoint("LEFT", ticks and 30 or 8, 0)
            if item.right then b.text:SetPoint("RIGHT", b.right, "LEFT", -8, 0)
            else b.text:SetPoint("RIGHT", -6, 0) end
            b:Show()
        end
        for i = #self.items + 1, #self.buttons do self.buttons[i]:Hide() end
        list:SetHeight(4 + #self.items * 22)
        self:SetValue(self.value)
    end

    function d:SetActive(active)
        self:SetEnabled(active and true or false)
        self:SetAlpha(active and 1 or 0.5)
        arrow:SetShown(active and true or false)
        if not active then self:Close() end
    end

    d:SetScript("OnClick", function(self)
        if list:IsShown() then
            self:Close()
            return
        end
        if openDropdown then openDropdown:Close() end
        for _, b in ipairs(self.buttons) do
            local it = b.item
            b.sel:SetShown(it and (it.checked or it.checked == nil and it.value == self.value) and true or false)
        end
        list:SetScale(self:GetEffectiveScale() / UIParent:GetEffectiveScale())
        Catcher():Show()
        list:Show()
        openDropdown = self
    end)
    d:SetScript("OnHide", function(self) self:Close() end)
    return d
end

---------------------------------------------------------------------------
-- Confirmation inside the main window (the game's StaticPopup is not used:
-- touching its tables from an addon taints the Esc key).
---------------------------------------------------------------------------

local confirm
function UI.ConfirmFrame() return confirm end
function UI.Confirm(text, yesLabel, onYes)
    if not confirm then
        -- Its own frame above everything: it is used from the main window and
        -- from the loot window, which may be open alone.
        confirm = CreateFrame("Frame", "GuildCrownConfirmFrame", UIParent)
        confirm:SetAllPoints(UIParent)
        confirm:SetFrameStrata("FULLSCREEN_DIALOG")
        confirm:SetToplevel(true)
        confirm:EnableMouse(true)
        Solid(confirm, "BACKGROUND", 0, 0, 0, 0.45):SetAllPoints()
        tinsert(UISpecialFrames, "GuildCrownConfirmFrame")
        local box = CreateFrame("Frame", nil, confirm)
        box:SetSize(420, 150)
        box:SetPoint("CENTER")
        Solid(box, "BACKGROUND", 0.07, 0.055, 0.04, 1):SetAllPoints()
        Border(box, C.gold[1], C.gold[2], C.gold[3], 0.8, 0)
        confirm.box = box
        confirm.text = Text(box, 15, C.text)
        confirm.text:SetPoint("TOPLEFT", 20, -22)
        confirm.text:SetPoint("TOPRIGHT", -20, -22)
        confirm.text:SetJustifyH("CENTER")
        confirm.text:SetWordWrap(true)
        confirm.yes = UI.Button(box, 180, 30, Tr["Да"], "danger", "check")
        confirm.yes:SetPoint("BOTTOMRIGHT", box, "BOTTOM", -6, 18)
        confirm.no = UI.Button(box, 180, 30, Tr["Отмена"], "dark", "close")
        confirm.no:SetPoint("BOTTOMLEFT", box, "BOTTOM", 6, 18)
        confirm.no:SetScript("OnClick", function() confirm:Hide() end)
        confirm.yes:SetScript("OnClick", function()
            local fn = confirm.onYes
            confirm:Hide() -- clears confirm.onYes
            if fn then fn() end
        end)
        confirm:SetScript("OnHide", function() confirm.onYes = nil end)
    end
    confirm.text:SetText(text)
    confirm.yes:SetLabel(yesLabel or Tr["Да"])
    confirm.onYes = onYes
    confirm:Show()
    confirm.box:SetHeight(math.max(150, (confirm.text:GetStringHeight() or 0) + 92))
end

---------------------------------------------------------------------------
-- A line that cannot be changed, under its label: a click selects all of it for Ctrl+C.
-- box:Put(text) fills it.
function UI.CopyField(parent, w, label, x, y)
    local name = Text(parent, 12, C.dim)
    name:SetPoint("TOPLEFT", x, y)
    name:SetText(label)
    local box = UI.EditBox(parent, w, 26)
    box.label = name
    box:SetPoint("TOPLEFT", x, y - 18)
    box:HookScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        self:SetText(self.value or "")
        self:HighlightText()
    end)
    box:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:HookScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
    box:HookScript("OnMouseUp", function(self) self:HighlightText() end)
    function box:Put(text)
        self.value = text
        self:SetText(text)
        self:SetCursorPosition(0)
    end
    return box
end

-- Window with read-only text to copy: UI.CopyWindow(title, text).
-- The text is selected; Ctrl+C copies it.
---------------------------------------------------------------------------

local copyWin
function UI.CopyWindow(title, text)
    if not copyWin then
        copyWin = CreateFrame("Frame", "GuildCrownCopyFrame", UIParent)
        copyWin:SetSize(640, 460)
        copyWin:SetPoint("CENTER")
        copyWin:SetFrameStrata("FULLSCREEN")
        copyWin:SetToplevel(true)
        copyWin:EnableMouse(true)
        copyWin:SetMovable(true)
        copyWin:RegisterForDrag("LeftButton")
        copyWin:SetScript("OnDragStart", copyWin.StartMoving)
        copyWin:SetScript("OnDragStop", copyWin.StopMovingOrSizing)
        Solid(copyWin, "BACKGROUND", 0.07, 0.055, 0.04, 0.98):SetAllPoints()
        Border(copyWin, C.gold[1], C.gold[2], C.gold[3], 0.8, 0)
        copyWin.title = Text(copyWin, 15, C.gold)
        copyWin.title:SetPoint("TOPLEFT", 14, -12)
        local hint = Text(copyWin, 11, C.dim)
        hint:SetPoint("TOPRIGHT", -44, -14)
        hint:SetText(Tr["Ctrl+A, затем Ctrl+C"])
        local close = UI.Button(copyWin, 26, 26, nil, "dark", "close")
        close:SetPoint("TOPRIGHT", -8, -8)
        close:SetScript("OnClick", function() copyWin:Hide() end)
        local scroll = CreateFrame("ScrollFrame", nil, copyWin, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -42)
        scroll:SetPoint("BOTTOMRIGHT", -32, 12)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFont(UI.BODY_FONT, 12, "")
        edit:SetTextColor(Unpack(C.text))
        edit:SetWidth(590)
        edit:SetScript("OnEscapePressed", function() copyWin:Hide() end)
        edit:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                self:SetText(copyWin.value)
                self:HighlightText()
            end
        end)
        scroll:SetScrollChild(edit)
        copyWin.edit = edit
        tinsert(UISpecialFrames, "GuildCrownCopyFrame")
    end
    copyWin.title:SetText(title or "")
    copyWin.value = text or ""
    copyWin.edit:SetText(copyWin.value)
    copyWin:Show()
    copyWin.edit:SetFocus()
    copyWin.edit:HighlightText()
end

---------------------------------------------------------------------------
-- Context menu at the cursor.
--   UI.ContextMenu(title, { { text = , func = , disabled = , checked = }, ... })
-- An item with `separator = true` draws a line. An item with `keepOpen = true`
-- does not close the menu; its func redraws it with inPlace = true, so the
-- open menu stays where it is instead of jumping to the cursor.
---------------------------------------------------------------------------

local menu
function UI.ContextMenu(title, items, inPlace)
    if not menu then
        menu = CreateFrame("Frame", nil, UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetFrameLevel(20)
        menu:SetClampedToScreen(true)
        Solid(menu, "BACKGROUND", 0.04, 0.03, 0.02, 0.98):SetAllPoints()
        Border(menu, C.bronze[1], C.bronze[2], C.bronze[3], 1, 0)
        menu.title = Text(menu, 12, C.gold)
        menu.title:SetPoint("TOPLEFT", 10, -7)
        menu.buttons = {}
        menu.lines = {}
        menu:Hide()
        menu:SetScript("OnHide", function() Catcher():Hide() end)
    end
    if openDropdown then openDropdown:Close() end
    menu:SetScale(_G.GuildCrownMainFrame and _G.GuildCrownMainFrame:GetEffectiveScale() / UIParent:GetEffectiveScale() or 1)
    menu.title:SetText(title or "")
    local y = title and -24 or -4
    local width = math.max(160, (menu.title:GetStringWidth() or 0) + 24)
    for _, b in ipairs(menu.buttons) do b:Hide() end
    for _, l in ipairs(menu.lines) do l:Hide() end
    local nb, nl = 0, 0
    for _, item in ipairs(items) do
        if item.separator then
            nl = nl + 1
            local line = menu.lines[nl]
            if not line then
                line = Solid(menu, "ARTWORK", C.bronze[1], C.bronze[2], C.bronze[3], 0.6)
                line:SetHeight(1)
                menu.lines[nl] = line
            end
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", 8, y - 4)
            line:SetPoint("TOPRIGHT", -8, y - 4)
            line:Show()
            y = y - 9
        else
            nb = nb + 1
            local b = menu.buttons[nb]
            if not b then
                b = CreateFrame("Button", nil, menu)
                b:SetHeight(22)
                local bhl = Solid(b, "HIGHLIGHT", 1, 0.8, 0.35, 0.18)
                bhl:SetAllPoints()
                b.check = Glyph(b, "check", 12, C.green)
                b.check:SetPoint("LEFT", 6, 0)
                b.text = Text(b, 13, C.text)
                b.text:SetPoint("LEFT", 24, 0)
                b:SetScript("OnClick", function(btn)
                    if btn.item.disabled then return end
                    if not btn.item.keepOpen then menu:Hide() end
                    if btn.item.func then btn.item.func() end
                end)
                menu.buttons[nb] = b
            end
            b.item = item
            b.text:SetText(item.text)
            b.text:SetTextColor(Unpack(item.disabled and C.faint or (item.color or C.text)))
            b.check:SetShown(item.checked and true or false)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 2, y)
            b:SetPoint("TOPRIGHT", -2, y)
            b:Show()
            width = math.max(width, b.text:GetStringWidth() + 40)
            y = y - 22
        end
    end
    menu:SetSize(width, -y + 4)
    if not (inPlace and menu:IsShown()) then
        local scale = menu:GetEffectiveScale()
        local x, cy = GetCursorPosition()
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 2, cy / scale - 2)
    end
    local c = Catcher()
    c:SetScript("OnClick", function()
        if openDropdown then openDropdown:Close() end
        menu:Hide()
    end)
    c:Show()
    menu:Show()
end

function UI.CloseMenus()
    if menu then menu:Hide() end
    if openDropdown then openDropdown:Close() end
end

---------------------------------------------------------------------------
-- Level limit of an audience (core/Audience.lua): "any / this level and higher /
-- this level and lower", with the number of players it fits.
--   l = UI.LevelLimit(parent, x, y, function() return audience without levels end, withGS)
--   withGS: also a box for the lowest gear score, 36 below; l:SetShown(on)
--   l:Set(audience or nil); l:Audience() -> audience, or nil and what is missing
--   l:Update(): recount, after the audience itself has changed
---------------------------------------------------------------------------

function UI.LevelLimit(parent, x, y, getAudience, withGS)
    local l = { value = "" }
    l.pick = UI.Dropdown(parent, 180, 26, function(v)
        l.value = v
        l:Update()
        if v ~= "" then l.box:SetFocus() end
    end)
    l.pick:SetPoint("TOPLEFT", x, y)
    l.pick:SetItems({
        { value = "", text = Tr["Любой уровень"] },
        { value = "lo", text = Tr["Этот уровень и выше"] },
        { value = "hi", text = Tr["Этот уровень и ниже"] },
    })
    l.box = UI.EditBox(parent, 44, 26, Tr["ур."])
    l.box:SetPoint("LEFT", l.pick, "RIGHT", 6, 0)
    l.box:SetNumeric(true)
    l.box:SetMaxLetters(2)
    l.count = Text(parent, 11, C.dim)
    l.count:SetPoint("LEFT", l.box, "RIGHT", 10, 0)
    l.count:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
    l.count:SetJustifyH("LEFT")
    l.count:SetWordWrap(false)

    if withGS then
        l.gs = UI.EditBox(parent, 70, 26, Tr["любой"])
        l.gs:SetPoint("TOPLEFT", x, y - 36)
        l.gs:SetNumeric(true)
        l.gs:SetMaxLetters(5)
        l.gsNote = Text(parent, 11, C.dim)
        l.gsNote:SetPoint("LEFT", l.gs, "RIGHT", 10, 0)
        l.gsNote:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
        l.gsNote:SetJustifyH("LEFT")
        l.gsNote:SetWordWrap(false)
        l.gsNote:SetText(Tr["и выше; у кого ГС неизвестен, тоже спросим"])
    end

    function l:Audience()
        local aud = getAudience()
        if self.value ~= "" then
            local level = tonumber(self.box:GetText())
            if not level or level < 1 then return nil, Tr["Укажите уровень числом."] end
            aud[self.value] = level
        end
        local score = self.gs and tonumber(self.gs:GetText())
        if score and score > 0 then aud.gs = score end
        return aud
    end
    function l:Update()
        self.box:SetShown(self.value ~= "")
        local aud = self:Audience()
        self.count:SetText(aud and (Tr["игроков: %d"]):format(#ns.Audience.Members(aud)) or "")
    end
    function l:Set(aud)
        self.value = aud and (aud.lo and "lo" or aud.hi and "hi") or ""
        self.pick:SetValue(self.value)
        self.box:SetText(self.value ~= "" and tostring(aud[self.value]) or "")
        if self.gs then self.gs:SetText(aud and aud.gs and tostring(aud.gs) or "") end
        self:Update()
    end
    function l:SetShown(on)
        self.pick:SetShown(on)
        self.count:SetShown(on)
        self.box:SetShown(on and self.value ~= "")
        if self.gs then
            self.gs:SetShown(on)
            self.gsNote:SetShown(on)
        end
    end
    l.box:HookScript("OnTextChanged", function() l:Update() end)
    if l.gs then l.gs:HookScript("OnTextChanged", function() l:Update() end) end
    return l
end
