-- GuildCrown: short warnings during a boss fight, only by what really happens. The client hides
-- from addons which spell a boss casts and which debuffs lie on you, but not all of it:
--  1. that a boss started, ended or lost a cast is known, and how long it lasts tells which one it
--     is. ns.BossCalls holds a rule for every such spell; the row stands on the screen and a
--     woman's voice says it;
--  2. for debuffs on yourself (a pool under you, a mark on you) the game plays a given sound by
--     itself (C_UnitAuras.AddAuraSound). The addon is not told, so there is a voice but no row.
--
-- A rule: start - any cast; runs=s - still casts after s seconds; done={a,b} - a cast of that length
-- succeeded; chan - a channel began; ends=s - a channel ended that lasted s or more; over=s - a
-- channel ended and none began for s seconds; adds=n - n new enemies out of combat at once;
-- charm - one of ours turned into an enemy; emote - the boss's emote; aura={ids} - see 2.
-- Conditions: lvl (-1, a boss, when not said), power (0 mana, 1 rage), bare - has no target now,
-- blank - had none 0.4 s after the start, fresh - this one has not channelled yet, after=n - soon
-- after call n, gap - seconds before it may come again, who - see ForMe; aim - shows at whom.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local A = { STAY = 3.5 }
ns.BossAlerts = A

local DIR = "Interface\\AddOns\\GuildCrown\\media\\voice\\calls\\"
local GAP = 2.8      -- the voice does not cut itself
local SOUND = 8959   -- the raid warning, when there is no voice
local SOUND_FILE = 567397 -- the same as a file
local ROWS = 3
local OLD = 6        -- no cast is longer: the end of that one was missed

local win, fight
local ears = CreateFrame("Frame") -- hears the fight, only while it lasts

function A.IsOn() return not (GuildCrownDB and GuildCrownDB.noBossAlerts) end

function A.SetOn(on)
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.noBossAlerts = not on or nil
    if on then A.Sample() else A.Stop() end
    A.Auras()
end

-- Is a call meant for this player? Who is not known sees everything.
local FAR = { MAGE = true, WARLOCK = true, PRIEST = true, HUNTER = true }
local NEAR = { WARRIOR = true, ROGUE = true }
function A.ForMe(who)
    if not who then return true end
    local me = ns.PlayerName and ns.PlayerName()
    local m = me and ns.Roster.Get and ns.Roster.Get(me)
    local role = m and ns.Roles.Get(m)
    local class = UnitClass and select(2, UnitClass("player"))
    if who == "tank" then return role == nil or role == "T" end
    if who == "rest" then return role ~= "T" end
    if who == "healer" then return role == nil or role == "H" end
    if who == "near" then return not FAR[class or ""] end
    if who == "far" then return role ~= "T" and not NEAR[class or ""] end
    return true
end

local function Build()
    win = CreateFrame("Frame", nil, UIParent)
    win:SetSize(460, ROWS * 46)
    local at = GuildCrownDB and GuildCrownDB.alertsAt
    if type(at) == "table" and at[1] and at[2] then win:SetPoint("CENTER", UIParent, "CENTER", at[1], at[2]) else win:SetPoint("CENTER", 0, 190) end
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local px, py = UIParent:GetCenter()
        if x and px and GuildCrownDB then GuildCrownDB.alertsAt = { math.floor(x - px + 0.5), math.floor(y - py + 0.5) } end
    end)
    win.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, win)
        r:SetSize(460, 42)
        r:SetPoint("TOP", 0, -(i - 1) * 46)
        UI.Solid(r, "BACKGROUND", 0.05, 0.04, 0.03, 0.8):SetAllPoints()
        UI.Border(r, C.bronze[1], C.bronze[2], C.bronze[3], 0.8, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(34, 34)
        r.icon:SetPoint("LEFT", 4, 0)
        r.aim = Text(r, 16, C.gold) -- the name of the one it flies at
        r.aim:SetPoint("RIGHT", -10, 0)
        r.text = Text(r, 18, C.yellow)
        r.text:SetPoint("LEFT", 48, 0)
        r.text:SetPoint("RIGHT", -130, 0)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(false)
        -- over the row, and only the game knows if it is seen: "it flies at you"
        r.me = CreateFrame("Frame", nil, r)
        r.me:SetAllPoints()
        UI.Solid(r.me, "BACKGROUND", 0.6, 0.08, 0.05, 1):SetAllPoints()
        local t = Text(r.me, 22, C.yellow)
        t:SetPoint("CENTER")
        t:SetText(Tr["В ВАС! Шаг в сторону"])
        r.me:Hide()
        r:Hide()
        win.rows[i] = r
    end
    win:SetScript("OnUpdate", function()
        local ok, err = pcall(A.Tick)
        if not ok and fight then fight.err = fight.err or tostring(err) end
    end)
    win:Hide()
end

function A.Frame() return win end -- for tests

local function File(id, n)
    if ns.LOCALE ~= "en" and ns.BossCalls[id].voice then return ("%s%d_ru_%02d.ogg"):format(DIR, id, n) end
end

local function Speak(id, n)
    if not ns.BossVoice.On() then return end
    local f = File(id, n)
    if not (f and PlaySoundFile(f, "Dialog")) then PlaySound(SOUND) end
end

----------------------------------------------------------------------------
-- What may be asked about a unit. A hidden answer counts as none.
----------------------------------------------------------------------------
local function Open(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end
local function Level(u) return Open(UnitLevel(u)) end
local function Hostile(u) return Open(UnitCanAttack("player", u)) == true end
local function Bare(u) return Open(UnitExists(u .. "target")) == false end
local function Watched(u)
    return type(u) == "string" and (u == "target" or u == "focus" or u:find("^nameplate%d") or u:find("^boss%d")) and Hostile(u)
end

----------------------------------------------------------------------------
-- The rows
----------------------------------------------------------------------------
local function Row(i, s)
    local r, call = win.rows[i], s.call
    if r.shows == s then return end
    r.shows = s
    local _, icon = ns.BossGuides.Spell(call[1])
    r.icon:SetTexture(icon)
    r.text:SetText(call[2])
    r.aim:SetText("")
    r.me:Hide()
    if s.unit then -- the name and "is it me" are hidden from us, but they may be shown
        pcall(function() r.aim:SetText((UnitName(s.unit))) end)
        pcall(function()
            local me = UnitIsUnit(s.unit, "player")
            if me == nil or not r.me.SetAlphaFromBoolean then return end
            r.me:SetAlphaFromBoolean(me)
            r.me:Show()
        end)
    end
    r:Show()
end

local function Note(...)
    local log = fight.log
    if #log < 400 then log[#log + 1] = ("%.1f "):format(GetTime() - fight.began) .. strjoin(" ", ...) end
end

-- A call: once for all the units that show the same cast.
local function Fire(n, unit)
    local call, t = fight.calls[n], GetTime()
    if fight.last[n] and t - fight.last[n] < (call.gap or 5) then return end
    if call.after and not (fight.last[call.after] and t - fight.last[call.after] > 4 and t - fight.last[call.after] < 23) then return end
    fight.last[n] = t
    Note("call", tostring(n))
    if not A.ForMe(call.who) then return end
    table.insert(fight.shown, 1, { call = call, n = n, at = t, unit = call.aim and unit and unit .. "target" or nil })
    fight.shown[ROWS + 1] = nil
    return true
end

-- Every rule of one kind that suits the unit.
local function Try(kind, unit, fits, cast)
    for n, c in ipairs(fight.calls) do
        if c[kind] and (not unit or Level(unit) == (c.lvl or -1))
            and (not c.power or Open((UnitPowerType(unit))) == c.power)
            and (not fits or fits(c, n))
            and (not c.bare or Bare(unit))
            and (not c.blank or cast and cast.blank)
            and (not c.fresh or unit:find("^nameplate") and not fight.channelled[unit]) then
            Fire(n, unit)
        end
    end
end

----------------------------------------------------------------------------
-- What is heard
----------------------------------------------------------------------------
local hear = {}

-- One cast comes for every unit that shows the boss, and may start twice without an end.
function hear.UNIT_SPELLCAST_START(u)
    if not Watched(u) then return end
    local c, t = fight.casts[u], GetTime()
    if c and t - c.at < OLD then return end
    fight.casts[u] = { at = t, tried = {} }
    Try("start", u)
end

function hear.UNIT_SPELLCAST_SUCCEEDED(u) -- comes before STOP
    local c = fight.casts[u]
    if not c or not Watched(u) then return end
    local long = GetTime() - c.at
    Note("cast", tostring(Level(u)), ("%.2f"):format(long))
    Try("done", u, function(r) return long >= r.done[1] and long <= r.done[2] end, c)
end

function hear.UNIT_SPELLCAST_STOP(u) if type(u) == "string" then fight.casts[u] = nil end end
hear.UNIT_SPELLCAST_INTERRUPTED = hear.UNIT_SPELLCAST_STOP

function hear.UNIT_SPELLCAST_CHANNEL_START(u)
    if not Watched(u) then return end
    local t = GetTime()
    fight.casts[u] = nil
    if Level(u) ~= -1 then return end
    fight.channelled[u] = true
    fight.over = nil
    if not fight.channel or t - fight.channel > 20 then fight.channel = t end -- it may start anew in the middle
    Note("channel")
    Try("chan", u)
end

function hear.UNIT_SPELLCAST_CHANNEL_STOP(u)
    if not Watched(u) or Level(u) ~= -1 then return end
    local t = GetTime()
    fight.over = fight.over or t
    if fight.channel then
        local long = t - fight.channel
        Try("ends", u, function(r) return long >= r.ends and long < 20 end)
    end
end

local function Forget(u) fight.casts[u], fight.channelled[u] = nil, nil end
function hear.PLAYER_TARGET_CHANGED() Forget("target") end
function hear.PLAYER_FOCUS_CHANGED() Forget("focus") end
function hear.NAME_PLATE_UNIT_REMOVED(u) if type(u) == "string" then Forget(u) end end

function hear.NAME_PLATE_UNIT_ADDED(u)
    if type(u) ~= "string" then return end
    Forget(u)
    if not Hostile(u) or Level(u) == -1 or Open(UnitAffectingCombat(u)) ~= false then return end
    local t = GetTime()
    if not fight.addsAt or t - fight.addsAt > 0.3 then fight.addsAt, fight.adds = t, 0 end
    fight.adds = fight.adds + 1
    Try("adds", nil, function(r) return fight.adds >= r.adds end)
end

function hear.UNIT_FACTION(u)
    if type(u) ~= "string" or not u:find(IsInRaid() and "^raid%d+$" or "^party%d$") or not Hostile(u) then return end
    fight.charm = fight.charm or GetTime()
end

function hear.CHAT_MSG_MONSTER_EMOTE() Try("emote") end

-- Charmed yourself, you see every other one as an enemy: that is no call to hit them.
local function Charmed()
    local raid, all, bad = IsInRaid(), GetNumGroupMembers(), 0
    for i = 1, raid and all or all - 1 do
        if Hostile((raid and "raid" or "party") .. i) then bad = bad + 1 end
    end
    if bad > 0 and bad <= all / 2 then Try("charm") end
end

local function Listen(on)
    ears:UnregisterAllEvents()
    if not on then return end
    for event in pairs(hear) do pcall(ears.RegisterEvent, ears, event) end
end

ears:SetScript("OnEvent", function(_, event, ...)
    if not fight or fight.sample or not hear[event] then return end
    local ok, err = pcall(hear[event], ...)
    if not ok and fight and not fight.err then fight.err = event .. ": " .. tostring(err) end
end)

function A.Tick()
    if not fight then return end
    local t = GetTime()
    for u, c in pairs(fight.casts) do
        local long = t - c.at
        if long > OLD then
            fight.casts[u] = nil
        else
            if long >= 0.4 and c.blank == nil then c.blank = Bare(u) end
            Try("runs", u, function(r, n)
                if long < r.runs or c.tried[n] then return false end
                c.tried[n] = true
                return true
            end, c)
        end
    end
    if fight.over then
        local quiet = t - fight.over
        Try("over", nil, function(r) return quiet >= r.over and quiet < r.over + 1 end)
    end
    if fight.charm and t - fight.charm > 0.15 then fight.charm = nil Charmed() end
    -- the newest on top; the voice says one after another
    for i = #fight.shown, 1, -1 do
        local s = fight.shown[i]
        if not s.told and t - (fight.spoke or -10) >= GAP then
            s.told, fight.spoke = true, t
            Speak(fight.id, s.n)
        end
        if t - s.at > A.STAY then table.remove(fight.shown, i) end
    end
    for i, r in ipairs(win.rows) do
        if fight.shown[i] then Row(i, fight.shown[i]) else r.shows = nil r:Hide() end
    end
    if fight.sample and not fight.shown[1] then A.Stop() end
end

local function New(id)
    if not win then Build() end
    fight = { id = id, began = GetTime(), calls = ns.BossCalls[id], casts = {}, channelled = {}, last = {}, shown = {}, log = {} }
end

function A.Start(id)
    if not A.IsOn() or not ns.BossCalls[id] then return false end
    New(id)
    win:EnableMouse(false)
    win:Show()
    Listen(true)
    return true
end

-- The last fight with every boss stays noted (times and lengths of casts, no names): to check the rules.
function A.Stop()
    Listen(false)
    if fight and not fight.sample and GuildCrownDB and #fight.log > 0 then
        GuildCrownDB.alertsLog = type(GuildCrownDB.alertsLog) == "table" and GuildCrownDB.alertsLog or {}
        fight.log.err = fight.err
        GuildCrownDB.alertsLog[fight.id] = fight.log
    end
    fight = nil
    if win then
        for _, r in ipairs(win.rows) do r.shows = nil r:Hide() end
        win:Hide()
    end
end

-- One warning to look at and to drag to its place. Never over a real fight.
function A.Sample()
    if fight and not fight.sample then return end
    New(3491)
    fight.sample = true
    fight.shown[1] = { call = fight.calls[1], n = 1, at = GetTime() + 6 }
    win:EnableMouse(true)
    win:Show()
end

----------------------------------------------------------------------------
-- Debuffs on yourself: the game plays the sound. It takes the list only out of a fight, so
-- the list is given on entering the raid.
----------------------------------------------------------------------------
local given, givenFor = {}, nil

local function Raid(id) return id == 1084 and 249 or id >= 3483 and id <= 3491 and 3052 or 2981 end

function A.Auras()
    local api = C_UnitAuras
    local add, drop = api and api.AddAuraSound, api and (api.RemoveAuraSound or api.RemovePrivateAuraAppliedSound)
    if not add then return end
    if InCombatLockdown() or C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and Open(C_ChatInfo.InChatMessagingLockdown()) ~= false then -- again after the fight
        return
    end
    local map = A.IsOn() and ns.BossVoice.On() and select(8, GetInstanceInfo()) or nil
    local list, key = {}, ""
    for id, calls in pairs(ns.BossCalls) do
        if Raid(id) == map then
            for n, c in ipairs(calls) do
                if c.aura and A.ForMe(c.who) then
                    for _, spell in ipairs(c.aura) do list[#list + 1] = { spell = spell, id = id, n = n, stack = c.stack } end
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.spell < b.spell end)
    for _, l in ipairs(list) do key = key .. l.spell .. " " end
    if key == givenFor then return end
    for _, h in ipairs(given) do if drop then pcall(drop, h) end end
    given, givenFor = {}, key
    for _, l in ipairs(list) do
        local f = File(l.id, l.n)
        local ok, h = pcall(add, l.stack and 1 or 0, { spellID = l.spell, unitToken = "player", outputChannel = "Dialog",
            soundFileName = f, soundFileID = not f and SOUND_FILE or nil, throttleSeconds = 3 })
        if ok and h then given[#given + 1] = h elseif not ok and GuildCrownDB then GuildCrownDB.alertsAuraError = tostring(h) end
    end
end
function A.Given() return #given end

ns.On("PLAYER_ENTERING_WORLD", function() A.Auras() end)
ns.On("ZONE_CHANGED_NEW_AREA", function() A.Auras() end)
ns.On("PLAYER_REGEN_ENABLED", function() A.Auras() end) -- also a role given meanwhile

ns.On("ENCOUNTER_START", function(id)
    if (issecretvalue and issecretvalue(id)) or type(id) ~= "number" then return end
    A.Start(id)
end)
ns.On("ENCOUNTER_END", function() A.Stop() end)
