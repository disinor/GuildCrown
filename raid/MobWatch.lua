-- GuildCrown: a small window with the mobs around: name, health, mana / rage / energy, the debuffs you have
-- put on each of them and his own buffs. The mobs are those with a health bar in the world (nameplates).
-- An addon may not read the health, the power or the auras of a mob. It may hand them to the game: the bars
-- take hidden values as they are, the icons are drawn by the game's own aura containers.
-- No click on a row, both ways were tried in the game on 2026-12-27: the game's secure buttons and macros do
-- not know the units "nameplate1".. ([@nameplate1,exists] says no, type "target" does nothing), and the area
-- where a health bar feels the mouse (SetAllHitTestPoints) is accepted over a row but does not work there.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local M = {}
ns.MobWatch = M

local MOST, WIDTH, ROW, TOP = 8, 250, 50, 20
local ICON, MINE, HIS = 20, 6, 4 -- his buffs stand on the right
local EVERY = 0.1

local frame
local units = {} -- [nameplate unit] = the order it came in
local came = 0

local POWER = { MANA = { 0.2, 0.45, 1 }, RAGE = { 0.9, 0.15, 0.1 }, ENERGY = { 1, 0.9, 0.2 }, FOCUS = { 1, 0.5, 0.25 } }

function M.IsOn() return GuildCrownDB ~= nil and GuildCrownDB.mobWatch == true end

local function Fail(err) if GuildCrownDB then GuildCrownDB.mobWatchError = tostring(err) end end

-- The value of a game call; nil when it fails or the client hides it.
local function Plain(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

-- One icon: the time left at the bottom, the stacks at the top.
local function Icon(b)
    b:SetSize(ICON, ICON)
    b:EnableMouse(false)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    b:SetIcon(icon)
    local left = Text(b, 10, C.text, nil, "OUTLINE")
    left:SetPoint("BOTTOM", 0, -1)
    b:SetDurationText(left, {})
    local count = Text(b, 11, C.yellow, nil, "OUTLINE")
    count:SetPoint("TOPRIGHT", 2, 2)
    b:SetApplicationCount(count, {})
end

local function Container(row, filter, most, side)
    local ready, why
    local box = CreateFrame("AuraContainer", nil, row, "CustomAuraContainerTemplate")
    box:SetEnabled(false)
    box:SetSize(most * (ICON + 2), ICON)
    box:SetPoint("BOTTOM" .. side, 0, 4)
    box:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    box:SetFlowLayoutAnchorPoint("TOP" .. side)
    box:SetFlowLayoutGrowthDirection(side == "LEFT" and AnchorUtil.FlowDirection.Right or AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Down)
    box:AddAuraGroup("GuildCrownMob", filter, {
        maxFrameCount = most,
        layout = { elementWidth = ICON, elementHeight = ICON, elementSpacing = 2 },
        initializeFrame = function(b) ready, why = pcall(Icon, b) end, -- an error in here is swallowed by the game
    })
    assert(ready, why or "no icons")
    return box
end

local function Bar(row, y, h)
    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetPoint("TOPLEFT", 0, y)
    bar:SetPoint("TOPRIGHT", 0, y)
    bar:SetHeight(h)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    UI.Solid(bar, "BACKGROUND", 0, 0, 0, 0.6):SetAllPoints()
    return bar
end

local function Row(i)
    local r = CreateFrame("Frame", nil, frame)
    r:SetSize(WIDTH - 12, ROW)
    r.health = Bar(r, 0, 16)
    r.power = Bar(r, -17, 5)
    r.percent = Text(r.health, 11, C.text, nil, "OUTLINE")
    r.percent:SetPoint("RIGHT", -4, 0)
    r.name = Text(r.health, 12, C.text, nil, "OUTLINE")
    r.name:SetPoint("LEFT", 4, 0)
    r.name:SetPoint("RIGHT", -42, 0)
    r.mark = CreateFrame("Frame", nil, r.health) -- around your target
    r.mark:SetPoint("TOPLEFT", -2, 2)
    r.mark:SetPoint("BOTTOMRIGHT", 2, -2)
    UI.Border(r.mark, C.gold[1], C.gold[2], C.gold[3], 1, 0)
    r.mark:Hide()
    r:Hide()
    r.auras = {}
    local ok, err = pcall(function()
        r.auras[1] = Container(r, "HARMFUL|PLAYER", MINE, "LEFT")
        r.auras[2] = Container(r, "HELPFUL", HIS, "RIGHT")
    end)
    if not ok then Fail(err) end
    frame.rows[i] = r
end

local function Build()
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(WIDTH, TOP + 24)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    UI.Solid(frame, "BACKGROUND", 0.05, 0.04, 0.03, 0.7):SetAllPoints()
    UI.Border(frame, C.bronze[1], C.bronze[2], C.bronze[3], 0.8, 0)
    -- only the title takes the mouse: clicks elsewhere go to the world
    local head = CreateFrame("Frame", nil, frame)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(TOP)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function()
        frame.moved = true
        frame:StartMoving()
    end)
    head:SetScript("OnDragStop", M.Drop)
    frame.title = Text(head, 12, C.gold)
    frame.title:SetPoint("LEFT", 7, 0)
    frame.close = UI.Button(head, 18, 18, nil, "dark", "close")
    frame.close:SetPoint("RIGHT", -3, 0)
    frame.close:SetScript("OnClick", function()
        M.SetOn(false)
        ns.Print(Tr["Окно мобов выключено. Включить снова: /gcrown mobs."])
    end)
    frame.empty = Text(frame, 11, C.dim)
    frame.empty:SetPoint("TOPLEFT", 7, -TOP - 4)
    frame.rows = {}
    for i = 1, MOST do Row(i) end
    frame:Hide()
    M.Settle()
end

-- To its place, by the top left corner: the window grows downwards. Two rows are always on the screen.
function M.Settle()
    local at = GuildCrownDB.mobWatchAt
    local w, h = UIParent:GetWidth() or 1024, UIParent:GetHeight() or 768
    local x, y = w - 260 - WIDTH, math.floor(h / 2) + 60
    if type(at) == "table" and at[1] and at[2] then x, y = at[1], at[2] end
    x, y = math.max(0, math.min(x, w - WIDTH)), math.max(TOP + 2 * ROW, math.min(y, h))
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end

function M.Drop()
    if not frame or not frame.moved then return end
    frame.moved = nil
    frame:StopMovingOrSizing()
    local x, y = frame:GetLeft(), frame:GetTop()
    if x and y then GuildCrownDB.mobWatchAt = { math.floor(x + 0.5), math.floor(y + 0.5) } end
    M.Settle()
end

---------------------------------------------------------------------------
-- The mobs
---------------------------------------------------------------------------
local function IsMob(unit)
    return Plain(UnitExists, unit) == true and Plain(UnitCanAttack, "player", unit) == true
        and Plain(UnitIsPlayer, unit) == false and Plain(UnitIsDead, unit) ~= true
end

-- In a raid the game does not say whether two units are the same one, but the target's health bar is a frame.
local function TargetIs(unit)
    local same = Plain(UnitIsUnit, unit, "target")
    if same ~= nil then return same end
    local plate = C_NamePlate and Plain(C_NamePlate.GetNamePlateForUnit, "target")
    return plate ~= nil and plate == Plain(C_NamePlate.GetNamePlateForUnit, unit)
end

-- Those to show: the ones in a fight first, then as they came.
function M.List()
    local list, total = {}, 0
    for unit, n in pairs(units) do
        if IsMob(unit) then
            total = total + 1
            list[total] = { unit = unit, n = n + (Plain(UnitAffectingCombat, unit) == true and 0 or 1e6) }
        end
    end
    table.sort(list, function(a, b) return a.n < b.n end)
    for i = total, MOST + 1, -1 do list[i] = nil end
    return list, total
end

local function Drop(r)
    r.unit = nil
    r:Hide()
    for _, box in ipairs(r.auras) do pcall(box.SetEnabled, box, false) end
end

local function Take(r, unit)
    r.unit = unit
    r:Show()
    for _, box in ipairs(r.auras) do
        local ok, err = pcall(function()
            box:SetUnit(unit)
            box:SetEnabled(true)
            box:UpdateAllAuras() -- the same place in the world may be another mob now
        end)
        if not ok then Fail(err) end
    end
end

-- Hidden values are only passed on, never compared.
local function Fill(r)
    local unit = r.unit
    r.name:SetText("")
    pcall(function() r.name:SetText((UnitName(unit))) end)
    local ok, err = pcall(function()
        r.health:SetMinMaxValues(0, UnitHealthMax(unit))
        r.health:SetValue(UnitHealth(unit))
    end)
    if not ok then Fail(err) end
    r.percent:SetText("")
    pcall(function() r.percent:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)) end)
    local taken = Plain(UnitIsTapDenied, unit) == true -- somebody else's
    local calm = (Plain(UnitReaction, unit, "player") or 2) >= 4
    if taken then r.health:SetStatusBarColor(0.45, 0.45, 0.45)
    elseif calm then r.health:SetStatusBarColor(0.75, 0.65, 0.1)
    else r.health:SetStatusBarColor(0.7, 0.13, 0.1) end
    -- a power he does not have is an open zero
    local kind, token = UnitPowerType(unit)
    local has = pcall(function()
        local most = UnitPowerMax(unit, kind)
        assert((issecretvalue and issecretvalue(most)) or most > 0)
        r.power:SetMinMaxValues(0, most)
        r.power:SetValue(UnitPower(unit, kind))
    end)
    r.power:SetShown(has)
    local color = POWER[not (issecretvalue and issecretvalue(token)) and token or "MANA"] or POWER.MANA
    r.power:SetStatusBarColor(color[1], color[2], color[3])
    r.mark:SetShown(TargetIs(unit))
end

function M.Update()
    if not frame then return end
    local list, total = M.List()
    local place, want, free = {}, {}, {}
    for i, e in ipairs(list) do place[e.unit], want[e.unit] = i, true end
    for _, r in ipairs(frame.rows) do
        if r.unit and not want[r.unit] then Drop(r) end
        if r.unit then want[r.unit] = nil else free[#free + 1] = r end
    end
    for unit in pairs(want) do Take(table.remove(free, 1), unit) end
    for _, r in ipairs(frame.rows) do
        if r.unit then
            local i = place[r.unit]
            if r.place ~= i then
                r.place = i
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 6, -TOP - 3 - (i - 1) * ROW)
            end
            Fill(r)
        end
    end
    frame.title:SetText(total > #list and (Tr["Мобы рядом: %d, показано %d"]):format(total, #list) or (Tr["Мобы рядом: %d"]):format(total))
    frame.empty:SetShown(total == 0)
    frame:SetHeight(TOP + (total == 0 and 24 or 4 + #list * ROW))
    -- empty it is seen only for a while after it was turned on: to drag it to its place
    if total == 0 and GetTime() > (M.stay or 0) then frame:Hide() end
end

---------------------------------------------------------------------------
-- On and off
---------------------------------------------------------------------------
local function Start()
    if not M.IsOn() then return end
    if not frame then
        if InCombatLockdown and InCombatLockdown() then return end -- after the fight
        Build()
        frame:SetScript("OnUpdate", function(self, elapsed)
            self.age = (self.age or 0) + elapsed
            if self.age >= EVERY then self.age = 0 M.Update() end
        end)
    end
    frame.empty:SetText(Plain(GetCVar, "nameplateShowEnemies") == "0" and Tr["Включите полоски здоровья врагов (клавиша V)."]
        or Tr["Пока никого. Перетащите за заголовок."])
    frame:Show()
    M.Update()
end

local function Off()
    for _, r in ipairs(frame.rows) do if r.unit then Drop(r) end end
    frame:Hide()
end

function M.SetOn(on)
    GuildCrownDB.mobWatch = on or nil
    if on then
        M.stay = GetTime() + 20
        Start()
    elseif frame then
        Off()
    end
    ns.Fire("MOB_WATCH")
end

function M.Frame() return frame end -- for tests

-- The mobs are counted while it is off too: it may be turned on among them.
ns.On("NAME_PLATE_UNIT_ADDED", function(unit)
    came = came + 1
    units[unit] = came
    if M.IsOn() and (not frame or not frame:IsShown()) and IsMob(unit) then Start() end
end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(unit)
    units[unit] = nil
    if frame then for _, r in ipairs(frame.rows) do if r.unit == unit then Drop(r) end end end
end)
ns.On("PLAYER_ENTERING_WORLD", function() if M.IsOn() and not frame then Start() end end)
ns.On("PLAYER_REGEN_ENABLED", function() if M.IsOn() and not frame then Start() end end)
