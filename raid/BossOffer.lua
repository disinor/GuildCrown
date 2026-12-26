-- GuildCrown: a raid boss comes into view (its health bar, the target or the unit under the
-- cursor) - a small notice offers to open his tactics. Out of combat only, once per boss until
-- the next login; "Больше не спрашивать" turns it off, the switch is on the "Тактики" tab.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local G = ns.BossGuides

local O = {}
ns.BossOffer = O

O.SHOW_FOR = 30

local answered = {} -- [encounterID] = true: offered already
local notice

function O.IsOn() return not (GuildCrownDB and GuildCrownDB.noBossOffer) end

function O.SetOn(on)
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.noBossOffer = not on or nil
    if not on and notice then notice:Hide() end
end

-- The value of a game call; nil when it fails or the client hides it.
local function Plain(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end

local byNpc
local function BossOf(unit)
    local guid = Plain(UnitGUID, unit)
    local npc = type(guid) == "string" and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    if not npc then return nil end
    if not byNpc then
        byNpc = {}
        for id, n in pairs(G.NPC) do byNpc[n] = id end
        for n, id in pairs(G.ALSO) do byNpc[n] = id end
    end
    local id = byNpc[npc]
    if not id or not G.list[id] then return nil end
    for _, boss in ipairs(G.Bosses()) do if boss.id == id then return boss end end
end

local function Build()
    local f = CreateFrame("Frame", "GuildCrownBossOffer", UIParent)
    notice = f
    f.age = 0
    tinsert(UISpecialFrames, "GuildCrownBossOffer") -- Esc closes it
    f:SetSize(380, 82)
    f:SetPoint("TOP", 0, -145)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    UI.Solid(f, "BACKGROUND", 0.05, 0.04, 0.03, 0.9):SetAllPoints()
    UI.Border(f, C.bronze[1], C.bronze[2], C.bronze[3], 0.8, 0)
    UI.Glyph(f, "crown", 20, C.gold):SetPoint("TOPLEFT", 12, -12)
    f.title = Text(f, 14, C.gold)
    f.title:SetPoint("TOPLEFT", 42, -8)
    f.title:SetPoint("RIGHT", -36, 0)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)
    local text = Text(f, 12, C.text)
    text:SetPoint("TOPLEFT", 42, -27)
    text:SetText(Tr["Рядом босс. Посмотреть тактику?"])
    f.look = UI.Button(f, 150, 26, Tr["Посмотреть"], "gold", "search", C.gold)
    f.look:SetPoint("BOTTOMLEFT", 10, 8)
    f.look:SetScript("OnClick", function()
        f:Hide()
        ns.BossesView.OpenBoss(f.boss.id)
    end)
    f.markers = UI.Button(f, 90, 26, Tr["Метки"], "dark")
    f.markers:SetPoint("LEFT", f.look, "RIGHT", 6, 0)
    f.markers:SetScript("OnClick", function()
        f:Hide()
        ns.Markers.Open(f.boss.id)
    end)
    UI.Tooltip(f.markers, Tr["Метки на полу"], Tr["Панель для рейд-лидера: цветные метки на полу для этого босса. Что значит каждая, увидит весь рейд с GuildCrown."])
    f.never = UI.Button(f, 200, 26, Tr["Больше не спрашивать"], "dark")
    f.never:SetPoint("BOTTOMRIGHT", -10, 8)
    f.never:SetScript("OnClick", function()
        O.SetOn(false)
        ns.Print(Tr["Тактику боссов больше не предлагаем. Включить снова: Рейды > Тактики, под списком боссов."])
        ns.Fire("BOSS_OFFER")
    end)
    UI.Tooltip(f.never, Tr["Больше не спрашивать"], Tr["Ни про одного босса. Включить снова: Рейды > Тактики, под списком боссов."])
    f.close = UI.Button(f, 22, 22, nil, "dark", "close")
    f.close:SetPoint("TOPRIGHT", -6, -6)
    f.close:SetScript("OnClick", function() f:Hide() end)
    f:SetScript("OnUpdate", function(self, elapsed)
        self.age = self.age + elapsed
        if self.age >= O.SHOW_FOR then self:Hide() end
    end)
    f:Hide()
end

function O.Frame() return notice end -- for tests

function O.Try(unit)
    local boss = BossOf(unit)
    if not boss or Plain(UnitIsDead, unit) then return end
    ns.Markers.Near(boss.id)
    if not O.IsOn() or answered[boss.id] or (InCombatLockdown and InCombatLockdown()) or (notice and notice:IsShown()) then return end
    answered[boss.id] = true
    -- he is being read about already
    if ns.IsPageShown("raids") and ns.RaidsView.tab == "bosses" and ns.BossesView.boss and ns.BossesView.boss.id == boss.id then return end
    if not notice then Build() end
    notice.boss, notice.age = boss, 0
    notice.title:SetText(boss.name)
    local marked = ns.Markers.list[boss.id] ~= nil and ns.Markers.MayPlace()
    notice.markers:SetShown(marked)
    notice:SetWidth(marked and 476 or 380)
    notice:Show()
end

ns.On("NAME_PLATE_UNIT_ADDED", function(unit) O.Try(unit) end)
ns.On("PLAYER_TARGET_CHANGED", function() O.Try("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() O.Try("mouseover") end)
-- A fight began before an answer: away now, and it may be offered again later.
ns.On("PLAYER_REGEN_DISABLED", function()
    if notice and notice:IsShown() then
        answered[notice.boss.id] = nil
        notice:Hide()
    end
end)
ns.On("PLAYER_REGEN_ENABLED", function() O.Try("target") end)
