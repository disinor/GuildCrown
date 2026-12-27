-- GuildCrown: tank swaps. For the tanks of the raid only.
--  1. Another tank gets the debuff after which the boss is to be taken from him: the game itself plays our
--     voice (rules with cotank={ids} in raid/BossCalls.lua, given to the game by A.Auras in BossAlerts.lua).
--  2. A small window in a boss fight: every tank, what enemies have put on him, how many stacks and for how
--     long. An addon may not read the debuffs of a fight; the game draws them into our window and writes the
--     number of stacks by our rule: from so many on, red and with a word.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local T = {}
ns.TankWatch = T

-- [encounter] = stacks at which to swap. The game does not let us pick the debuff, so the number stands for
-- any stacking one on the tank; elsewhere the number is only shown.
T.SWAP = {
    [3344] = 2,  -- Rotting Breath
    [3348] = 2,  -- Breath of Decay
    [3349] = 2,  -- Dire Laceration
    [3484] = 2,  -- Jagged Wounds
    [3343] = 2,  -- Chilling Blade
    [3491] = 10, -- Bitter Cold, one with every hit
}

local MOST, ICONS, SIZE, ROW = 3, 4, 36, 44
local frame
local boxes = {} -- [stacks] = { container of row 1, 2, 3 }

---------------------------------------------------------------------------
-- Who tanks: said by the leader, the static or the game; else by the guild's roles. The class alone says nothing.
---------------------------------------------------------------------------
local function IsTank(m)
    if m.roleFrom ~= Tr["класс"] then return m.role == "T" end
    if GetPartyAssignment then
        local ok, main = pcall(GetPartyAssignment, "MAINTANK", m.unit)
        if ok and main then return true end
    end
    local r = ns.Roster.Get and ns.Roster.Get(m.name)
    return r ~= nil and ns.Roles.Get(r) == "T"
end

-- { { unit, name } }, you first; nothing when you are no tank.
function T.Tanks()
    if not IsInGroup() then return {} end
    local me, list = nil, {}
    for _, m in ipairs(ns.Comp.Members()) do
        if IsTank(m) then
            if ns.IsMe(m.name) then me = { unit = "player", name = m.name }
            elseif #list < MOST - 1 then list[#list + 1] = { unit = m.unit, name = m.name } end
        end
    end
    if not me then return {} end
    table.insert(list, 1, me)
    return list
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function Fail(err) if GuildCrownDB then GuildCrownDB.tankWatchError = tostring(err) end end

-- "" for one, the number from two on, red with a word from `swap` on.
local function Formatter(swap)
    local make = C_StringUtil and C_StringUtil.CreateNumericRuleFormatter
    if not make or swap == 0 then return end
    local f = make()
    local rules = { { threshold = 0, format = "" } }
    if swap > 2 then rules[2] = { threshold = 2, format = "%d" } end
    rules[#rules + 1] = { threshold = swap, format = "|cffff2a1a%d " .. Tr["СМЕНА"] .. "|r" }
    f:SetBreakpoints(rules)
    return f
end

local function Button(b, swap)
    b:SetSize(SIZE, SIZE)
    b:EnableMouse(false)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    b:SetIcon(icon)
    local left = Text(b, 13, C.text, nil, "OUTLINE")
    left:SetPoint("BOTTOM", 0, 1)
    b:SetDurationText(left, {})
    local count = Text(b, 16, C.yellow, nil, "OUTLINE")
    count:SetPoint("TOP", 0, 3)
    -- without our rule the game still writes the number
    local ok, f = pcall(Formatter, swap)
    if not ok then Fail(f) f = nil end
    if not (f and pcall(b.SetApplicationCount, b, count, { formatter = f })) then b:SetApplicationCount(count, {}) end
end

local function Container(row, swap)
    local ready, why
    local box = CreateFrame("AuraContainer", nil, row, "CustomAuraContainerTemplate")
    box:SetEnabled(false)
    box:Hide()
    box:SetSize(ICONS * (SIZE + 34), SIZE)
    box:SetPoint("LEFT", row, "LEFT", 150, 0)
    box:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    box:SetFlowLayoutAnchorPoint("TOPLEFT")
    box:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Down)
    box:SetUnit("player")
    box:AddAuraGroup("GuildCrownTank", "HARMFUL", {
        maxFrameCount = ICONS,
        candidateFilters = { isFromPlayerOrPlayerPet = false },
        layout = { elementWidth = SIZE + 34, elementHeight = SIZE }, -- room for the word
        initializeFrame = function(b) ready, why = pcall(Button, b, swap) end, -- an error in here is swallowed by the game
    })
    assert(ready, why or "no icons")
    return box
end

local function Build()
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(440, 22 + MOST * ROW)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    local at = GuildCrownDB and GuildCrownDB.tankWatchAt
    if type(at) == "table" and at[1] and at[2] then frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at[1], at[2]) else frame:SetPoint("CENTER", 0, -190) end
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetLeft(), self:GetTop()
        if x and y and GuildCrownDB then GuildCrownDB.tankWatchAt = { math.floor(x + 0.5), math.floor(y + 0.5) } end
    end)
    UI.Solid(frame, "BACKGROUND", 0.05, 0.04, 0.03, 0.75):SetAllPoints()
    UI.Border(frame, C.bronze[1], C.bronze[2], C.bronze[3], 0.8, 0)
    frame.title = Text(frame, 12, C.gold)
    frame.title:SetPoint("TOPLEFT", 8, -5)
    frame.rows = {}
    for i = 1, MOST do
        local r = CreateFrame("Frame", nil, frame)
        r:SetSize(430, ROW)
        r:SetPoint("TOPLEFT", 5, -20 - (i - 1) * ROW)
        r.name = Text(r, 15, C.text)
        r.name:SetPoint("LEFT", 5, 0)
        r.name:SetWidth(138)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        frame.rows[i] = r
    end
    frame:Hide()
end

-- Out of a fight: the containers this raid may need, and whom each of them shows.
local made = {} -- [stacks] = true: tried
function T.Prepare(list)
    T.list = list
    if #list < 2 then return end
    if not frame then Build() end
    for _, swap in ipairs({ 0, 2, 10 }) do
        if not made[swap] then
            made[swap] = true
            local ok, err = pcall(function()
                if not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then C_AddOns.LoadAddOn("Blizzard_AuraContainer") end
                local set = {}
                for i = 1, MOST do set[i] = Container(frame.rows[i], swap) end
                boxes[swap] = set
            end)
            if not ok then Fail(err) end
        end
        for i, t in ipairs(list) do
            local box = boxes[swap] and boxes[swap][i]
            if box then
                local ok, err = pcall(box.SetUnit, box, t.unit)
                if not ok then Fail(err) end
            end
        end
    end
end

local function Names(list)
    for i, r in ipairs(frame.rows) do
        r:SetShown(list[i] ~= nil)
        r.name:SetText(list[i] and (i == 1 and Tr["Вы"] or list[i].name) or "")
    end
    frame:SetHeight(24 + #list * ROW)
end

local on
function T.Start(id)
    T.Stop()
    if not T.list or #T.list < 2 or not ns.BossAlerts.IsOn() or not ns.BossGuides.NPC[id] then return false end
    local swap = T.SWAP[id] or 0
    local set = boxes[swap]
    if not set then return false end
    on = set
    T.EndSample()
    Names(T.list)
    frame:EnableMouse(false) -- clicks go through it in a fight
    frame.title:SetText(swap > 0 and (Tr["Танки: смена на %d"]):format(swap) or Tr["Танки"])
    for i in ipairs(T.list) do
        local ok, err = pcall(function() set[i]:Show() set[i]:SetEnabled(true) end)
        if not ok then Fail(err) end
    end
    frame:Show()
    return true
end

function T.Stop()
    if not on then return end
    for _, box in ipairs(on) do
        local ok, err = pcall(function() box:SetEnabled(false) box:Hide() end)
        if not ok then Fail(err) end
    end
    on = nil
    frame:Hide()
end

-- With the sample of the warnings (raid/BossAlerts.lua): to see the window and to drag it to its place.
function T.Sample()
    if on or not ns.BossAlerts.ForMe("tank") then return end
    if not frame then Build() end
    if not frame.sample then
        local s = CreateFrame("Frame", nil, frame.rows[2])
        s:SetSize(SIZE, SIZE)
        s:SetPoint("LEFT", 150, 0)
        local icon = s:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexture((select(2, ns.BossGuides.Spell(1258572))))
        local count = Text(s, 16, { 1, 0.16, 0.1 }, nil, "OUTLINE")
        count:SetPoint("TOP", 0, 3)
        count:SetText("2 " .. Tr["СМЕНА"])
        frame.sample = s
    end
    frame.title:SetText((Tr["Танки: смена на %d"]):format(2))
    Names({ { name = "" }, { name = Tr["Второй танк"] } })
    frame.sample:Show()
    frame:EnableMouse(true)
    frame:Show()
end

function T.EndSample()
    if not (frame and frame.sample and frame.sample:IsShown()) then return end
    frame.sample:Hide()
    if not on then frame:Hide() end
end

function T.Frame() return frame, boxes end -- for tests

ns.On("ENCOUNTER_START", function(id)
    if (issecretvalue and issecretvalue(id)) or type(id) ~= "number" then return end
    T.Start(id)
end)
ns.On("ENCOUNTER_END", T.Stop)
