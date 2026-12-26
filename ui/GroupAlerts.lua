-- GuildCrown: somebody in the guild gathers a group — a small notice at the top of the
-- screen for four seconds with a soft sound, and the number of groups being gathered on
-- the minimap button. Only groups that suit the player's level; nothing pops up in combat.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local G = ns.Groups

local A = {}
ns.GroupAlerts = A

A.SHOW_FOR = 4
local FADE = 0.5
local FRESH = 120        -- an older post is only counted: the player has just logged in
local SAME_AUTHOR = 600  -- a post changed again and again is told once in this time
local QUEUE_MAX = 3
local SOUND = 3175       -- the ping of the minimap

-- "sound" (default), "silent" — the notice without a sound, "off" — only the counter.
function A.Mode()
    local mode = type(GuildCrownDB) == "table" and GuildCrownDB.groupNotice
    return (mode == "silent" or mode == "off") and mode or "sound"
end

function A.SetMode(mode)
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.groupNotice = mode ~= "sound" and mode or nil
    if mode == "off" then A.Clear() end
end

local function SuitsMe(name, p)
    return p.m == "L" and not ns.IsMe(name) and G.FitsLevel(p, G.MyLevel())
end

-- Groups being gathered for the player's level by others, allies too, newest first: { { name, p, guild }, ... }
function A.List()
    local list = {}
    for _, item in ipairs(G.List({ mode = "L" })) do
        if SuitsMe(item.name, item.p) then list[#list + 1] = item end
    end
    return list
end

-- "Стратхольм (58-60), нужны: танк, лекарь (2/5)"
function A.Text(p)
    local where = #G.PlacesOf(p) > 0 and G.DungeonText(p, 2) or p.x ~= "" and p.x or Tr["Другое"]
    return (Tr["%s, нужны: %s (%d/%d)"]):format(where, G.RolesText(p.r), p.n or 1, G.Size(p))
end

---------------------------------------------------------------------------
-- The notice
---------------------------------------------------------------------------

local toast
local queue = {}

local function Next()
    local item = table.remove(queue, 1)
    if not item then
        if toast then toast:Hide() end
        return
    end
    toast.title:SetText((Tr["%s собирает группу"]):format(item.name .. (item.guild and " «" .. item.guild .. "»" or "")))
    toast.text:SetText(A.Text(item.p))
    toast.age = 0
    toast:SetAlpha(1)
    toast:Show()
    if A.Mode() == "sound" then PlaySound(SOUND) end
end

local function Build()
    toast = CreateFrame("Button", nil, UIParent)
    toast:SetSize(360, 46)
    toast:SetPoint("TOP", 0, -90)
    toast:SetFrameStrata("HIGH")
    toast:SetClampedToScreen(true)
    UI.Solid(toast, "BACKGROUND", 0.05, 0.04, 0.03, 0.85):SetAllPoints()
    UI.Border(toast, C.bronze[1], C.bronze[2], C.bronze[3], 0.8, 0)
    local icon = UI.Glyph(toast, "person_add", 20, C.gold)
    icon:SetPoint("LEFT", 12, 0)
    toast.title = Text(toast, 13, C.gold)
    toast.title:SetPoint("TOPLEFT", 42, -7)
    toast.title:SetPoint("RIGHT", -10, 0)
    toast.title:SetJustifyH("LEFT")
    toast.title:SetWordWrap(false)
    toast.text = Text(toast, 12, C.text)
    toast.text:SetPoint("TOPLEFT", 42, -25)
    toast.text:SetPoint("RIGHT", -10, 0)
    toast.text:SetJustifyH("LEFT")
    toast.text:SetWordWrap(false)
    toast:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    -- Left click: the board; right click: away with it.
    toast:SetScript("OnClick", function(_, button)
        if button == "RightButton" then return Next() end
        A.Clear()
        ns.OpenMain("groups")
    end)
    toast:SetScript("OnUpdate", function(self, elapsed)
        self.age = (self.age or 0) + elapsed
        if self.age >= A.SHOW_FOR then return Next() end
        self:SetAlpha(math.min(1, (A.SHOW_FOR - self.age) / FADE))
    end)
    toast:Hide()
end

function A.Clear()
    queue = {}
    if toast then toast:Hide() end
end

function A.Frame() return toast end -- for tests

local function Tell(name, p, guild)
    if A.Mode() == "off" or (InCombatLockdown and InCombatLockdown()) or #queue >= QUEUE_MAX then return end
    if not toast then Build() end
    queue[#queue + 1] = { name = name, p = p, guild = guild }
    if not toast:IsShown() then Next() end
end

---------------------------------------------------------------------------
-- New posts and the counter
---------------------------------------------------------------------------

local told = {} -- [name] = when a post of this player was last told

ns.Listen("SYNC_CHANGED", function(coll, name)
    local p, guild
    if coll == G.COLL then
        p = ns.Sync.Get(G.COLL, name)
    elseif coll == ns.AllyGroups.COLL and name then
        name = name:match("|(.+)$")
        p, guild = ns.AllyGroups.Find(name)
    end
    local now = ns.Now()
    if not p or not SuitsMe(name, p) or now > p.e or (p.n or 1) >= G.Size(p) then return end
    if now - p.t > FRESH or now - (told[name] or 0) < SAME_AUTHOR then return end
    told[name] = now
    Tell(name, p, guild)
end)

function A.Update()
    if ns.Roster.loaded and ns.SetMinimapGroups then ns.SetMinimapGroups(#A.List()) end
end
ns.Listen("LFG", A.Update)            -- also after each roster update
C_Timer.NewTicker(30, function() A.Update() end) -- posts expire by themselves
