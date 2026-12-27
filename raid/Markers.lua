-- GuildCrown: ground markers (the coloured pillars) for a boss, each with a meaning. The leader or
-- an assistant places them one by one: a click on a button, then a click on the ground; the game
-- lets an addon do no more than that. Everyone in the raid with the addon gets the legend: which
-- colour means what. Inside a raid the game holds addon messages back, so the legend comes up by
-- itself when the fight begins; a message serves the raid that gathers outside. The same places are drawn in the fight simulation, no text can stand in the world.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local G = ns.BossGuides

local M = {}
ns.Markers = M

-- [encounter] = rows: what it means, a short word for the arena, and { marker, x, y } in the places
-- of the simulation. Markers: 1 blue, 2 green, 3 purple, 4 red, 5 yellow, 6 orange, 7 silver, 8 white.
M.list = {
    [3337] = {
        { Tr["Главный танк, босс мордой от рейда"], Tr["Танк"], { 1, 11.7, 11.7 } },
        { Tr["Все остальные: плотно за спиной босса"], Tr["Рейд"], { 2, -1.5, -1.5 } },
        { Tr["Гнев небес: помеченные сюда, по одному к метке"], Tr["Помеченный"], { 3, -17, -17 }, { 4, -4.5, 25 }, { 5, 21.5, -6 } },
    },
    [3342] = {
        { Tr["Силандрис: держать здесь, её бьют первой"], Tr["Силандрис"], { 1, 14, -13 } },
        { Tr["Эландра: держать здесь"], Tr["Эландра"], { 3, -16, -2 } },
        { Tr["Стрелки и лекари: не стоять кучей"], Tr["Стрелки и лекари"], { 2, 2, 16 } },
        { Tr["Стражи с востока: танк собирает здесь"], Tr["Стражи"], { 4, 28.5, -11 } },
        { Tr["Друид-медведь: охотник уводит сюда"], Tr["Друид-медведь"], { 5, -30, -24 } },
    },
    [3343] = { -- the gust throws 30 yards back: from these places by the bird - to the middle, not off the ridge
        { Tr["Танк, босс мордой от рейда. Ближе 5 метров никого"], Tr["Танк"], { 1, 0, 5.5 } },
        { Tr["Ближний бой: за спиной босса"], Tr["Ближний бой"], { 2, 0, -7 } },
        { Tr["Стрелки и лекари: 12–18 метров сбоку, не кучей"], Tr["Стрелки и лекари"], { 3, 14, -9 } },
        { Tr["Ветер: бегите к метке, у которой птица"], Tr["К птице"], { 4, 0, 30 }, { 5, 30, 0 }, { 6, -30, 0 } },
    },
    [1084] = {
        { Tr["Главный танк: мордой к северной стене"], Tr["Танк"], { 1, 0, 43 } },
        { Tr["Рейд: слева, между передними и задними лапами"], Tr["Рейд"], { 2, -20, 27 } },
        { Tr["Рёв: стрелки и лекари сюда, дальше 35 метров"], Tr["Рёв"], { 3, -37, 28 } },
        { Tr["В воздухе: второй и третий танк, по стражу на каждого"], Tr["Страж"], { 4, -20, -30 }, { 5, 20, -30 } },
    },
    [3344] = {
        { Tr["Босс здесь с начала, мордой от рейда"], Tr["Начало"], { 1, 13, 24 } },
        { Tr["Грибы: все к следующей метке, по часовой стрелке"], Tr["Дальше"], { 2, 26, -8 }, { 3, -13, -24 }, { 4, -26, 8 } },
    },
    [3338] = {
        { Tr["Главный танк: спиной к склону"], Tr["Танк"], { 1, -20, 29 } },
        { Tr["Рейд: вплотную за спиной босса"], Tr["Рейд"], { 2, -8, 11 } },
        { Tr["Второй танк держит здесь второго зверя"], Tr["Второй зверь"], { 3, -30, 11 } },
        { Tr["Ужас рядом с боссом: увести босса сюда"], Tr["Увести босса"], { 5, 2, 29 } },
    },
    [3345] = {
        { Tr["Босс у воды, мордой вдоль берега"], Tr["Босс"], { 1, -19, 11 } },
        { Tr["Стрелки и лекари: порознь"], Tr["Стрелки и лекари"], { 2, 0, 9 } },
        { Tr["Зараза на вас: здесь в воду, до крика выйти"], Tr["В воду"], { 4, -29, -6 }, { 5, 4, 29 } },
        { Tr["Ниже 10%: босса сюда, здесь выйдет Катрис"], Tr["Катрис"], { 3, -5, -4 } },
    },
    [3346] = {
        { Tr["Танк: держать её здесь, рядом никого"], Tr["Танк"], { 1, 0, -22 } },
        { Tr["Рейд: ближе к кольцу"], Tr["Рейд"], { 2, 0, 1 } },
        { Tr["Метка на вас: за кольцо, каждый раз к следующей метке"], Tr["За кольцо"], { 3, 23, 14 }, { 4, 0, 25 }, { 5, -24, 13 } },
    },
    [3339] = {
        { Tr["Танк: каждого командира держать здесь, мордой от рейда"], Tr["Танк"], { 1, -20, 3 } },
        { Tr["Клеймо: танк уводит огонь сюда, на север"], Tr["Огонь"], { 4, -29, 16 } },
        { Tr["Стрелки и лекари: в 25 метрах от босса, свободно"], Tr["Стрелки и лекари"], { 2, 10, 0 } },
        { Tr["Бомба на вас: сюда, дальше от всех"], Tr["Бомба"], { 5, 25, 14 } },
    },
    [3340] = {
        { Tr["Оба танка: она мордой от рейда"], Tr["Танки"], { 1, -1, -1 } },
        { Tr["Стрелки и лекари: в 10 метрах друг от друга весь бой"], Tr["Стрелки и лекари"], { 2, -29, 1 } },
        { Tr["С 60%: танки держат обоих здесь"], Tr["С 60%"], { 3, 13, 0 } },
    },
    [3341] = {
        { Tr["Анара: от метки к метке по часовой стрелке"], Tr["Анара"], { 1, 14, 14 }, { 2, 20, 0 }, { 3, -5, -20 }, { 8, -30, -6 } },
        { Tr["Метка на вас: к ближнему краю, рядом, но не вплотную"], Tr["К краю"], { 5, 1, 40 }, { 6, 33, 28 }, { 7, 18, -39 } },
        { Tr["Огонь на танке: отойти сюда"], Tr["Огонь"], { 4, -12, 26 } },
    },
    [3347] = {
        { Tr["Сендариэль и древни: паладин водит по кругу здесь"], Tr["Сендариэль"], { 1, 2, -32 } },
        { Tr["Бэйлин и Мейв: держать рядом, бить обоих"], Tr["Бэйлин и Мейв"], { 2, -4, 25 } },
        { Tr["Чернокнижник: держит Звёздную Песнь отсюда"], Tr["Чернокнижник"], { 3, 17, 22 } },
        { Tr["Звёздная Песнь: не ближе 20 метров"], Tr["Звёздная Песнь"], { 4, 11, 0 } },
    },
    [3348] = {
        { Tr["Танк один: дыхание только на него"], Tr["Танк"], { 1, -12, -25 } },
        { Tr["Все остальные: тесной кучкой, здесь и второй танк"], Tr["Кучка"], { 2, -11, 21 } },
        { Tr["Приманка: двое стрелков, по одному у метки"], Tr["Приманка"], { 3, 13, -6 }, { 5, 26, 8 } },
    },
    [3349] = {
        { Tr["Танк: босс в середине, мордой от рейда"], Tr["Танк"], { 1, 0, 11 } },
        { Tr["Паук: все сюда в кучу, рвать коконы"], Tr["Паук: в кучу"], { 2, 0, -3 } },
        { Tr["Ящер: стрелки и лекари по сторонам, 10 метров друг от друга"], Tr["Ящер: порознь"], { 3, -17, -12 }, { 5, 17, -12 } },
    },
    [3491] = {
        { Tr["Босс: после прыжка к следующей метке, со льда"], Tr["Босс"], { 1, 14, 20 }, { 2, -25, 9 }, { 3, 4, -27 } },
        { Tr["Стрелки и лекари: в 5 метрах друг от друга"], Tr["Стрелки и лекари"], { 4, -3, 2 } },
    },
    [3486] = {
        { Tr["Танк: держать босса на месте"], Tr["Танк"], { 1, 12, 14 } },
        { Tr["Стрелки и лекари: в 12 метрах друг от друга"], Tr["Стрелки и лекари"], { 2, -9, -5 } },
    },
    [3484] = {
        { Tr["Танк спиной к стене, после кристалла к следующей метке"], Tr["Танк"], { 1, -26, 25 }, { 2, 7, 35 }, { 3, 34, 6 }, { 4, 23, -28 } },
    },
    [3489] = {
        { Tr["Танк: держать Арракса на месте"], Tr["Танк"], { 1, -2, 21 } },
        { Tr["Погоня за вами: по кругу и через ближний бой здесь"], Tr["Погоня"], { 3, -2, 8 } },
        { Tr["Стрелки и лекари: свободно"], Tr["Стрелки и лекари"], { 2, -4, -11 } },
    },
    [3483] = {
        { Tr["Танк: рядом с купелью, слёзы собирать сюда"], Tr["Танк"], { 1, 11, -2 } },
        { Tr["Слёзы убивать порознь, силу снимать в их лужах"], Tr["Слеза"], { 4, 9, -12 }, { 5, -4, -5 }, { 6, -7, 10 } },
        { Tr["Стрелки и лекари: свободно, за купель не заходить"], Tr["Стрелки и лекари"], { 2, -20, 2 } },
    },
    [3487] = {
        { Tr["Две группы рядом с боссом"], Tr["Группа"], { 2, -9, -4 }, { 3, 8, -4 } },
        { Tr["Сфера на танке: через свою группу сюда, 20 метров"], Tr["Сфера"], { 4, -26, -5 }, { 5, 25, -5 } },
        { Tr["Он ушёл к стене: бегите к дальней"], Tr["Дальняя стена"], { 6, -38, -9 }, { 7, 38, -9 } },
    },
    [3485] = {
        { Tr["Танки: по боссу на помост, между ними 40 метров"], Tr["Танк"], { 1, -34, 0 }, { 3, 34, 0 } },
        { Tr["Лекари: посередине, чуть в стороне"], Tr["Лекари"], { 2, 0, -18 } },
        { Tr["Бомба на вас: к краю, лужи вместе"], Tr["Бомба"], { 4, -26, -25 }, { 5, 26, -25 } },
    },
    [3490] = {
        { Tr["Танк: спиной к стене"], Tr["Танк"], { 1, -31, 13 } },
        { Tr["Далеко только двое стрелков, 13 метров от всех"], Tr["Стрелок"], { 3, -3, 21 }, { 5, -12, -10 } },
        { Tr["Тьма: кучкой вместе вдоль стены сюда"], Tr["Тьма"], { 2, -22, -20 } },
        { Tr["Аватара: оглушить и убить здесь"], Tr["Аватара"], { 4, -8, -29 } },
    },
    [3488] = {
        { Tr["Танк: босс здесь, перед общим ударом мордой к рейду"], Tr["Танк"], { 1, -2, 35 } },
        { Tr["Рейд: кучкой с шагом 5 метров"], Tr["Рейд"], { 2, 4, 17 } },
        { Tr["Метка хаоса на вас: сюда, к стене"], Tr["К стене"], { 4, 25, 24 }, { 5, -27, 22 } },
        { Tr["После бесов: босса в середину"], Tr["Середина"], { 3, 0, 5 } },
    },
}
M.COLOR = { { 0.25, 0.6, 1 }, { 0.2, 0.9, 0.3 }, { 0.75, 0.35, 1 }, { 1, 0.2, 0.15 }, { 1, 0.9, 0.2 }, { 1, 0.55, 0.1 }, { 0.75, 0.8, 0.9 }, { 1, 1, 1 } }
-- The sign on the pillar is the raid icon, numbered in another order.
local ICON = { 6, 4, 3, 7, 1, 2, 5, 8 }
function M.Icon(marker) return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. ICON[marker] end

local PREFIX = "GCrownMark"
local AGAIN = 60 -- placing markers one after another sends the legend once
local ROWS, PER_ROW = 5, 4
local SIGN = 22 -- a sign in the legend

local panel, legend
local near = {} -- [encounter] = true: his legend came up by itself already

local function Name(id)
    for _, b in ipairs(G.Bosses()) do if b.id == id then return b.name end end
    return "?"
end

local function MayPlace() return IsInGroup() and (not IsInRaid() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) end
M.MayPlace = MayPlace

----------------------------------------------------------------------------
-- The words may be changed. Who runs raids changes them for the whole guild (collection "mark":
-- { w = words, by }), anybody else for himself; the raid gets the leader's words with his legend.
-- words = { [first marker of the row] = text }, only what differs from ours.
----------------------------------------------------------------------------
M.COLL = "mark"
M.LONG = 60 -- letters
local raidWords = {} -- [encounter] = words of the raid leader, until we leave the group

local function Words(w)
    if type(w) ~= "table" then return false end
    for k, text in pairs(w) do
        if type(k) ~= "number" or not M.COLOR[k] or type(text) ~= "string" or text == "" or #text > 4 * M.LONG or text:find("[|%c]") then return false end
    end
    return true
end

ns.Sync.Register(M.COLL, {
    canWrite = function(author, d, _, id)
        if not ns.Notes.CanEdit(author) then return false end
        return d == nil or type(d) == "table" and d.by == author and M.list[tonumber(id) or 0] ~= nil and Words(d.w)
    end,
})

local function Own() return GuildCrownDB and type(GuildCrownDB.markerWords) == "table" and GuildCrownDB.markerWords or {} end

local function Changed(id)
    local shared = ns.Sync.Get(M.COLL, tostring(id))
    return raidWords[id] or Own()[id] or shared and shared.w or {}
end

-- What the row means; and the word for the arena.
function M.Text(id, row) return Changed(id)[row[3][1]] or row[1] end
function M.Short(id, row) return Changed(id)[row[3][1]] or row[2] end

local Refresh, Arrange -- below
local pad -- the buttons over the signs of the legend, see Arrange

-- texts = { [row] = text }; an empty one or our own words: as it was. Returns true, for the guild or not.
function M.SetTexts(id, texts)
    local w = {}
    for i, row in ipairs(M.list[id]) do
        local text = (texts[i] or ""):gsub("[|%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if text ~= "" and text ~= row[1] then w[row[3][1]] = text end
    end
    if not Words(w) then return false, Tr["Слишком длинный текст метки."] end
    raidWords[id] = nil
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    local own, key, guild = Own(), tostring(id), false
    if ns.Notes.CanEdit() then
        if next(w) then guild = ns.Sync.Put(M.COLL, key, { w = w, by = ns.PlayerName() })
        else guild = not ns.Sync.Get(M.COLL, key) or ns.Sync.Delete(M.COLL, key) end
    end
    own[id] = not guild and w or nil
    GuildCrownDB.markerWords = next(own) and own or nil
    Refresh()
    return true, guild
end

local function Window(name, w, h)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(w, h)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    UI.Solid(f, "BACKGROUND", 0.05, 0.04, 0.03, 0.88):SetAllPoints()
    UI.Border(f, C.bronze[1], C.bronze[2], C.bronze[3], 0.8, 0)
    f.title = Text(f, 14, C.gold)
    f.title:SetPoint("TOPLEFT", 10, -8)
    f.title:SetPoint("RIGHT", -34, 0)
    f.close = UI.Button(f, 20, 20, nil, "dark", "close")
    f.close:SetPoint("TOPRIGHT", -5, -5)
    return f
end

----------------------------------------------------------------------------
-- The legend: everyone sees it
----------------------------------------------------------------------------
local WIDE = 330
local function Tall(id) return 36 + #M.list[id] * 32 end

-- Its top left corner, from the bottom left one of the screen, so that `tall` below it is still on the
-- screen: the game would push the legend back by itself, but not the buttons over it.
local function Home(tall)
    local at = GuildCrownDB and GuildCrownDB.markersAt
    local w, h = UIParent:GetWidth() or 1024, UIParent:GetHeight() or 768
    local x, y = 20, math.floor(h / 2) + 130
    if type(at) == "table" and at[1] and at[2] then x, y = at[1], at[2] end
    return math.max(0, math.min(x, w - WIDE)), math.max(tall, math.min(y, h))
end

local function BuildLegend()
    legend = Window(nil, WIDE, 60)
    legend:SetScript("OnDragStart", function(self)
        if pad and pad.mode and InCombatLockdown() then return end -- the buttons could not follow
        self.moved = true
        self:StartMoving()
        Arrange()
    end)
    legend:SetScript("OnHide", function() Arrange() end)
    legend:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if not self.moved then return end
        self.moved = nil
        local x, y = self:GetLeft(), self:GetTop()
        if x and y and GuildCrownDB then GuildCrownDB.markersAt = { math.floor(x + 0.5), math.floor(y + 0.5) } end
        Arrange()
    end)
    legend.close:SetScript("OnClick", function() legend:Hide() end)
    legend.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, legend)
        r:SetSize(316, 30)
        r:SetPoint("TOPLEFT", 10, -30 - (i - 1) * 32)
        r.icons = {}
        for k = 1, PER_ROW do
            r.icons[k] = r:CreateTexture(nil, "ARTWORK")
            r.icons[k]:SetSize(SIGN, SIGN)
            r.icons[k]:SetPoint("LEFT", (k - 1) * (SIGN + 2), 0)
        end
        r.text = Text(r, 12, C.text)
        r.text:SetPoint("RIGHT", -4, 0)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(true)
        legend.rows[i] = r
    end
    legend:Hide()
end

function M.ShowLegend(id)
    local list = M.list[id]
    if not list then return false end
    if not legend then BuildLegend() end
    legend.id = id
    legend.title:SetText((Tr["Метки: %s"]):format(Name(id)))
    for i, r in ipairs(legend.rows) do
        local d = list[i]
        r:SetShown(d ~= nil)
        if d then
            for k, icon in ipairs(r.icons) do
                local m = d[2 + k]
                icon:SetShown(m ~= nil)
                if m then icon:SetTexture(M.Icon(m[1])) end
            end
            r.text:SetPoint("LEFT", (#d - 2) * (SIGN + 2) + 6, 0)
            r.text:SetText(M.Text(id, d))
        end
    end
    legend:SetHeight(Tall(id))
    if not legend.moved then
        local x, y = Home(Tall(id))
        -- in a fight the buttons stay where they are: under them, unless they are the ones of this legend
        if pad and pad.mode and pad.mode ~= id and InCombatLockdown() then x, y = pad.x, pad.y - pad.tall end
        legend:ClearAllPoints()
        legend:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    end
    legend:Show()
    Arrange()
    return true
end

function M.IsOn() return not (GuildCrownDB and GuildCrownDB.noMarkerLegend) end

function M.SetOn(on)
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.noMarkerLegend = not on or nil
    if not on and legend then legend:Hide() end
    Arrange()
end

-- The fight has begun: once until the next login.
function M.Near(id)
    if near[id] or not M.list[id] or not M.IsOn() or not IsInGroup() then return end
    near[id] = true
    M.ShowLegend(id)
end

----------------------------------------------------------------------------
-- To the raid. Only the number of the boss is sent, the words are everyone's own.
----------------------------------------------------------------------------
local Serializer = LibStub("AceSerializer-3.0")
local comm = {}
LibStub("AceComm-3.0"):Embed(comm)

function M.Send(msg) -- replaced in tests
    local ok, payload = pcall(Serializer.Serialize, Serializer, msg)
    if ok then comm:SendCommMessage(PREFIX, payload, IsInRaid() and "RAID" or "PARTY", nil, "NORMAL") end
end

local sent, sentAt
function M.Share(id, auto)
    if not M.list[id] then return false end
    if not IsInGroup() then return false, Tr["Вы не в группе и не в рейде."] end
    if not MayPlace() then return false, Tr["Метки ставят лидер рейда и помощники."] end
    if auto and sent == id and GetTime() - sentAt < AGAIN then return true end
    sent, sentAt = id, GetTime()
    M.ShowLegend(id)
    if ns.Wire.Locked() then return true, Tr["Здесь игра не пропускает сообщения аддонов: легенда появится у каждого с началом боя."] end
    M.Send({ t = "L", id = id, w = Changed(id) })
    return true
end

function M.Receive(msg, sender)
    sender = ns.ShortName(sender)
    if type(msg) ~= "table" or msg.t ~= "L" or type(msg.id) ~= "number" or not sender or ns.IsMe(sender) then return end
    if not M.list[msg.id] or not ns.Notes.IsGroupLead(sender) then return end
    raidWords[msg.id] = Words(msg.w) and msg.w or nil
    if M.IsOn() then M.ShowLegend(msg.id) end
    Refresh()
end

comm:RegisterComm(PREFIX, function(_, payload, distribution, sender)
    if distribution ~= "RAID" and distribution ~= "PARTY" then return end
    local ok, msg = Serializer:Deserialize(payload)
    if ok then M.Receive(msg, sender) end
end)

ns.On("ENCOUNTER_START", function(id)
    if not (issecretvalue and issecretvalue(id)) and type(id) == "number" then M.Near(id) end
end)
ns.On("ENCOUNTER_END", function(id, _, _, _, success)
    if legend and legend:IsShown() and not (issecretvalue and (issecretvalue(id) or issecretvalue(success))) and id == legend.id and success == 1 then legend:Hide() end
end)
ns.On("GROUP_ROSTER_UPDATE", function()
    if not IsInGroup() then
        wipe(raidWords)
        if legend then legend:Hide() end
    end
    Arrange()
end)
ns.On("PLAYER_ENTERING_WORLD", function() Arrange() end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if legend and legend:IsShown() then M.ShowLegend(legend.id) else Arrange() end
end)

----------------------------------------------------------------------------
-- The panel of the one who places them. Its buttons are the game's secure ones: in a fight
-- the game itself hides the panel, and nothing of it may be changed.
----------------------------------------------------------------------------
local function Status(text, ok)
    panel.status:SetText(text or "")
    panel.status:SetTextColor(UI.Unpack(ok and C.green or C.red))
end

local function Secure(w, h, action, parent)
    local b = CreateFrame("Button", nil, parent or panel, "SecureActionButtonTemplate")
    b:SetSize(w, h)
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type", "worldmarker")
    b:SetAttribute("action1", action)
    b:SetAttribute("action2", "clear")
    if not parent then
        UI.Solid(b, "BACKGROUND", 0.16, 0.12, 0.08, 1):SetAllPoints()
        UI.Border(b, C.bronze[1], C.bronze[2], C.bronze[3], 0.7, 0)
    end
    local glow = UI.Solid(b, "HIGHLIGHT", 1, 0.8, 0.3, 0.2)
    glow:SetAllPoints()
    return b
end

-- The signs of the legend are buttons for those who may place markers. In a fight secure buttons can be
-- neither moved nor shown by us, and inside a raid the legend comes with the fight. So, set out of a fight:
--   the legend is on the screen: a button over each of its signs (pad.mode = the encounter);
--   it is not: a strip of all eight in its place, which the game shows when a boss is fought ("strip"),
--   the legend then opens under it.
-- They hang on the screen, not on the legend: else the legend itself could not be shown in a fight.
local BOSS_FIGHT = "[@boss1,exists] show; hide"

local function BuildPad()
    pad = CreateFrame("Frame", nil, UIParent)
    pad:SetFrameStrata("HIGH")
    pad:SetFrameLevel(50)
    pad.back = UI.Solid(pad, "BACKGROUND", 0.05, 0.04, 0.03, 0.88)
    pad.back:SetAllPoints()
    pad.buttons = {}
    for m = 1, #M.COLOR do
        local b = Secure(SIGN, SIGN, "set", pad)
        b:SetAttribute("marker", m)
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexture(M.Icon(m))
        UI.Tooltip(b, Tr["Переставить метку"], Tr["Щелчок по метке, затем по полу. Правый щелчок снимает."])
        pad.buttons[m] = b
    end
    pad:Hide()
end

Arrange = function()
    if InCombatLockdown() then return end
    local shown = legend and legend:IsShown() and not legend.moved
    local _, kind = GetInstanceInfo()
    local mode = MayPlace() and (shown and legend.id or M.IsOn() and IsInRaid() and kind == "raid" and not (legend and legend.moved) and "strip") or nil
    if not pad then
        if not mode then return end
        BuildPad()
    end
    pad.mode = mode
    if UnregisterStateDriver then UnregisterStateDriver(pad, "visibility") end
    if not mode then pad:Hide() return end
    local x, y = Home(mode == "strip" and SIGN + 14 + 36 + ROWS * 32 or Tall(mode)) -- with the legend under the strip
    pad.x, pad.y = x, y
    pad:ClearAllPoints()
    pad:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    pad.back:SetShown(mode == "strip")
    for _, b in ipairs(pad.buttons) do
        b:Hide()
        b:ClearAllPoints()
    end
    if mode == "strip" then
        pad:SetSize(12 + #pad.buttons * (SIGN + 6), SIGN + 10)
        for m, b in ipairs(pad.buttons) do
            b:SetPoint("TOPLEFT", 8 + (m - 1) * (SIGN + 6), -5)
            b:Show()
        end
        pad:Hide()
        if RegisterStateDriver then RegisterStateDriver(pad, "visibility", BOSS_FIGHT) end
    else
        pad:SetSize(WIDE, Tall(mode))
        for i, row in ipairs(M.list[mode]) do
            for k = 3, #row do
                local b = pad.buttons[row[k][1]]
                b:SetPoint("TOPLEFT", 10 + (k - 3) * (SIGN + 2), -30 - (i - 1) * 32 - (30 - SIGN) / 2)
                b:Show()
            end
        end
        pad:Show()
    end
    pad.tall = pad:GetHeight() + 4
end

local function Close()
    if InCombatLockdown() then return end
    if UnregisterStateDriver then UnregisterStateDriver(panel, "visibility") end
    panel:Hide()
end

-- Dragged when a fight begins: let go before the game forbids it.
ns.On("PLAYER_REGEN_DISABLED", function() if panel then panel:StopMovingOrSizing() end end)

local function BuildPanel()
    panel = Window(nil, 430, 100)
    panel:SetPoint("RIGHT", -60, 60)
    panel:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    panel:SetScript("OnDragStop", function(self) if not InCombatLockdown() then self:StopMovingOrSizing() end end)
    panel.close:SetScript("OnClick", Close)
    panel.title:SetPoint("RIGHT", -156, 0)
    panel.title:SetWordWrap(false)
    panel.edit = UI.Button(panel, 116, 20, Tr["Изменить текст"], "dark")
    panel.edit:SetPoint("RIGHT", panel.close, "LEFT", -5, 0)
    panel.edit:SetScript("OnClick", function() if panel.editing then M.SaveTexts() else M.Edit(true) end end)
    UI.Tooltip(panel.edit, Tr["Изменить текст"], Tr["Свои подписи к меткам. Если вы проводите рейды гильдии, их увидит вся гильдия, иначе вы и ваш рейд."])
    panel.reset = UI.Button(panel, 116, 20, Tr["Как было"], "dark")
    panel.reset:SetPoint("TOP", panel.edit, "BOTTOM", 0, -1)
    panel.reset:SetScript("OnClick", function() for i, r in ipairs(panel.rows) do r.box:SetText((M.list[panel.id][i] or { "" })[1]) end end)
    panel.reset:Hide()
    local how = Text(panel, 12, C.dim)
    panel.how = how
    how:SetPoint("TOPLEFT", 10, -28)
    how:SetText(Tr["Щелчок по метке, затем по полу. Правый щелчок снимает."])
    panel.rows = {}
    for i = 1, ROWS do
        local r = { buttons = {} }
        for k = 1, PER_ROW do
            local b = Secure(30, 30, "set")
            b:SetPoint("TOPLEFT", 10 + (k - 1) * 34, -48 - (i - 1) * 35)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetSize(22, 22)
            b.icon:SetPoint("CENTER")
            b:SetScript("PostClick", function(_, button)
                if button ~= "LeftButton" then return end
                local ok, err = M.Share(panel.id, true)
                Status(err, ok)
            end)
            r.buttons[k] = b
        end
        r.text = Text(panel, 12, C.text)
        r.text:SetWordWrap(true)
        r.text:SetJustifyH("LEFT")
        r.box = UI.EditBox(panel, 200, 26)
        r.box:SetMaxLetters(M.LONG)
        r.box:SetScript("OnEnterPressed", function() M.SaveTexts() end)
        r.box:SetScript("OnEscapePressed", function() M.Edit(false) end)
        r.box:Hide()
        panel.rows[i] = r
    end
    panel.clear = Secure(100, 26, "clear") -- no number: all of them
    panel.clear:SetPoint("BOTTOMLEFT", 10, 10)
    local t = Text(panel.clear, 12, C.text)
    t:SetPoint("CENTER")
    t:SetText(Tr["Снять все"])
    panel.share = UI.Button(panel, 150, 26, Tr["Легенда рейду"], "gold", "megaphone")
    panel.share:SetPoint("LEFT", panel.clear, "RIGHT", 6, 0)
    panel.share:SetScript("OnClick", function()
        local ok, err = M.Share(panel.id)
        Status(err or Tr["Легенда показана рейду."], ok)
    end)
    UI.Tooltip(panel.share, Tr["Легенда рейду"], Tr["Показать всем в рейде, у кого есть GuildCrown, какой цвет что значит. После первой поставленной метки это происходит само."])
    panel.arena = UI.Button(panel, 146, 26, Tr["Где ставить"], "dark", "search")
    panel.arena:SetPoint("LEFT", panel.share, "RIGHT", 6, 0)
    panel.arena:SetScript("OnClick", function() ns.BossSimWindow.ShowMarkers(panel.id, Name(panel.id)) end)
    UI.Tooltip(panel.arena, Tr["Где ставить"], Tr["Показать места меток на арене в симуляции боя."])
    panel.status = Text(panel, 12, C.dim)
    panel.status:SetPoint("BOTTOMLEFT", 10, 40)
    panel.status:SetPoint("RIGHT", -10, 0)
    panel.status:SetJustifyH("LEFT")
    panel.status:SetWordWrap(true)
    panel:Hide()
end

-- The words of the panel, or fields to change them.
function M.Edit(on)
    panel.editing = on
    for i, r in ipairs(panel.rows) do
        local d = M.list[panel.id][i]
        r.text:SetShown(d ~= nil and not on)
        r.box:SetShown(d ~= nil and on)
        r.box:ClearFocus()
        if d then
            r.text:SetText(M.Text(panel.id, d))
            r.box:SetText(M.Text(panel.id, d))
        end
    end
    panel.how:SetText(on and Tr["До 60 букв. Пустое поле вернёт прежний текст."] or Tr["Щелчок по метке, затем по полу. Правый щелчок снимает."])
    panel.edit.text:SetText(on and Tr["Сохранить"] or Tr["Изменить текст"])
    panel.reset:SetShown(on)
end

function M.SaveTexts()
    local texts = {}
    for i, r in ipairs(panel.rows) do texts[i] = r.box:GetText() end
    local ok, guild = M.SetTexts(panel.id, texts)
    if not ok then Status(guild) return end
    M.Edit(false)
    local text = guild and Tr["Сохранено для всей гильдии."] or Tr["Сохранено у вас."]
    if MayPlace() then -- the raid gets them at once
        local _, held = M.Share(panel.id)
        if held then text = text .. " " .. held end
    end
    Status(text, true)
end

-- The words are others now.
Refresh = function()
    if legend and legend:IsShown() then M.ShowLegend(legend.id) end
    if panel and panel:IsShown() and not panel.editing then M.Edit(false) end
    local W = ns.BossSimWindow
    if W.win and W.win:IsShown() then W.Update() end
end
ns.Listen("SYNC_CHANGED", function(coll) if coll == M.COLL then Refresh() end end)

function M.Open(id)
    local list = M.list[id]
    if not list then return false end
    if InCombatLockdown() then return false, Tr["В бою метки из аддона не открыть, сделайте это заранее."] end
    if not panel then BuildPanel() end
    panel.id = id
    panel.title:SetText((Tr["Метки: %s"]):format(Name(id)))
    for i, r in ipairs(panel.rows) do
        local d = list[i]
        for k, b in ipairs(r.buttons) do
            local m = d and d[2 + k]
            b:SetShown(m ~= nil)
            if m then
                b:SetAttribute("marker", m[1])
                b.icon:SetTexture(M.Icon(m[1]))
            end
        end
        if d then
            local x, y = 14 + (#d - 2) * 34, -63 - (i - 1) * 35
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", panel, "TOPLEFT", x, y)
            r.text:SetWidth(420 - x)
            r.box:ClearAllPoints()
            r.box:SetPoint("LEFT", panel, "TOPLEFT", x, y)
            r.box:SetWidth(420 - x)
        end
    end
    M.Edit(false)
    panel:SetHeight(122 + #list * 35)
    if IsRaidMarkerSystemEnabled and not IsRaidMarkerSystemEnabled() then Status(Tr["Игра сообщает, что меток на полу здесь нет."])
    elseif not MayPlace() then Status(IsInRaid() and Tr["Метки ставят лидер рейда и помощники."] or Tr["Метки ставят только в группе или рейде."])
    else Status() end
    panel:Show()
    if RegisterStateDriver then RegisterStateDriver(panel, "visibility", "[combat] hide; show") end
    return true
end

function M.Frames() return panel, legend, pad end -- for tests
