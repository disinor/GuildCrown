-- GuildCrown: short warnings during a boss fight, by what really happens (two by time, see at). The client hides
-- from addons which spell a boss casts and which debuffs lie on you, but not all of it:
--  1. that a boss started, ended or lost a cast is known, and how long it lasts tells which one it
--     is. ns.BossCalls holds a rule for every such spell; the row stands on the screen and a
--     woman's voice says it;
--  2. for debuffs on yourself (a pool under you, a mark on you) the game plays a given sound by
--     itself (C_UnitAuras.AddAuraSound). The addon is not told, so there is a voice but no row;
--     the game also writes the name of the debuff for us, in red and without a window (see Red).
--
-- A rule: start - any cast; runs=s - still casts after s seconds; done={a,b} - a cast of that length
-- succeeded; chan - a channel began; ends=s - a channel ended that lasted s or more; over=s - a
-- channel ended and none began for s seconds; adds=n - n new enemies out of combat at once;
-- charm - one of ours turned into an enemy; emote - the boss's emote; aura={ids} - see 2;
-- cotank={ids} - these debuffs on another tank, for the tanks (raid/TankWatch.lua); stack - every new stack too;
-- at=s, every=s - by time: first s seconds after the pull, then again and again. Only for what cannot be
-- seen and comes on a steady cycle; may stand beside another sign, gap keeps the two from doubling.
-- raid - the leader or an assistant writes it in the raid chat too (see TellRaid; marks=n does as well).
-- Conditions: lvl (-1, a boss, when not said), power (0 mana, 1 rage), bare - has no target now,
-- blank - had none 0.4 s after the start, fresh - this one has not channelled yet, after=n - soon
-- after call n, onto - the cast is aimed at somebody, pair=s - began within s seconds after another one
-- of the same unit, mute - no voice of ours (the game says it by itself, see cotank; with aura: the row for all, the voice for the one inside), gap - seconds before it may come again, who - see ForMe; aim - shows at whom.
-- marks=n - the cast puts a debuff on n players: the row names them (see Look); stay - seconds of the row.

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
    if on then A.Sample() else A.Stop() A.RedOff() ns.TankWatch.Stop() end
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

-- The bar on top of a window: it alone takes the mouse, to drag the window and to close it;
-- clicks anywhere else go to the world. The game's own icons hang on these windows: should it
-- guard one for that in a fight, it stays in its place.
A.HEAD = 20
function A.Head(f, title, drop, close)
    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(A.HEAD)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    UI.Solid(head, "BACKGROUND", 0.05, 0.04, 0.03, 0.75):SetAllPoints()
    head.title = Text(head, 12, C.gold)
    head.title:SetPoint("LEFT", 8, 0)
    head.title:SetText(title)
    head.close = UI.Button(head, 18, 18, nil, "dark", "close")
    head.close:SetPoint("RIGHT", -1, 0)
    head.close:SetScript("OnClick", close)
    function head.Drop()
        if not f.held then return end
        f.held = nil
        f:StopMovingOrSizing()
        drop(f)
    end
    head:SetScript("OnDragStart", function()
        if InCombatLockdown() and f:IsProtected() == true then return end
        f.held = true
        f:StartMoving()
    end)
    head:SetScript("OnDragStop", head.Drop)
    head:SetScript("OnHide", head.Drop)
    f:EnableMouse(false)
    f:SetMovable(true)
    return head
end

local function Build()
    win = CreateFrame("Frame", nil, UIParent)
    win:SetSize(460, A.HEAD + 4 + ROWS * 46)
    local at = GuildCrownDB and GuildCrownDB.alertsAt
    if type(at) == "table" and at[1] and at[2] then win:SetPoint("CENTER", UIParent, "CENTER", at[1], at[2]) else win:SetPoint("CENTER", 0, 190) end
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    win.head = A.Head(win, Tr["Предупреждения"], function(self)
        local x, y = self:GetCenter()
        local px, py = UIParent:GetCenter()
        if x and px and GuildCrownDB then GuildCrownDB.alertsAt = { math.floor(x - px + 0.5), math.floor(y - py + 0.5) } end
    end, function()
        if not fight or fight.sample then return A.Stop() end
        fight.closed = true -- the voice stays, and the window is back in the next fight
        win.head:Hide()
        ns.Print(Tr["Окно предупреждений закрыто до следующего босса, голос остаётся. Выключить совсем: «Рейды», «Тактики», «Подсказки в бою»."])
    end)
    win.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, win)
        r:SetSize(460, 42)
        r:SetPoint("TOP", 0, -A.HEAD - 4 - (i - 1) * 46)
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
        r.names = Text(r, 15, C.gold) -- the marked, under the text
        r.names:SetPoint("BOTTOMLEFT", 48, 4)
        r.names:SetPoint("RIGHT", -10, 0)
        r.names:SetJustifyH("LEFT")
        r.names:SetWordWrap(false)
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

local function Note(...)
    local log = fight.log
    if #log < 400 then log[#log + 1] = ("%.1f "):format(GetTime() - fight.began) .. strjoin(" ", ...) end
end

----------------------------------------------------------------------------
-- Who got the mark. What a debuff is stays hidden, but not that a player has a new one: the marks
-- of one cast land together, in the frame it ends. So near the end of a cast the numbers of all
-- debuffs are compared from frame to frame. A lone debuff of our own (Weakened Soul) in between
-- is left out, as the marked are the largest group.
----------------------------------------------------------------------------
local LOOK, AFTER = 1.5, 1 -- from this second of a cast, and as long after its end

local function Look()
    local get = C_UnitAuras and C_UnitAuras.GetUnitAuraInstanceIDs
    if not get or fight.blind then return end
    local t, raid, all = GetTime(), IsInRaid(), GetNumGroupMembers()
    local old = fight.harms and t - fight.harms.at < 0.5 and fight.harms or nil
    local new, came, me = { at = t }, {}, false
    local ok, err = pcall(function()
        for i = 0, raid and all or all - 1 do
            local u = i == 0 and "player" or (raid and "raid" or "party") .. i
            local had, has, fresh = old and old[u], {}, false
            for _, id in ipairs(get(u, "HARMFUL") or {}) do
                has[id] = true
                if had and not had[id] then fresh = true end
            end
            new[u] = has
            if fresh then
                if i == 0 then me = true end
                if i > 0 or not raid then came[#came + 1] = u end -- in a raid you are among raid1-40 too
            end
        end
    end)
    if not ok then -- the client does not let us: no names, the call itself stays
        fight.blind = true
        Note("marks", "blind", tostring(err))
        return
    end
    fight.harms = new
    if came[1] then
        table.insert(fight.came, { at = t, units = came, me = me })
        if #fight.came > 20 then table.remove(fight.came, 1) end
    end
end

-- The marked of one call, once they are known.
local function Marked(s)
    local all, most, units, me = 0, nil, {}, false
    for _, b in ipairs(fight.came) do
        if b.at >= s.at - 0.1 and b.at <= s.at + AFTER then
            all = all + #b.units
            if not most or #b.units > #most.units then most = b end
            for _, u in ipairs(b.units) do units[#units + 1] = u end
            me = me or b.me
        end
    end
    if not most then return end
    if all > s.call.marks then units, me = most.units, most.me end
    if #units > s.call.marks then units, me = {}, false end -- something else hit them all
    if s.units and #s.units == #units and s.units[1] == units[1] and s.me == me then return end
    s.units, s.me, s.redraw = units, me, true
end

-- The same spell has a call of its own for the marked one, which the game says by itself.
local function Own(s)
    for n, c in ipairs(fight.calls) do
        if c.aura and c[1] == s.call[1] then return n end
    end
end

local function Names(units)
    local list = {}
    for _, u in ipairs(units) do
        local _, class = UnitClass(u)
        local c = UI.ClassColor(Open(class))
        list[#list + 1] = ("|c%s%s|r"):format(UI.Hex(c), (UnitName(u))) -- a hidden name may still be shown
    end
    return table.concat(list, ", ")
end

----------------------------------------------------------------------------
-- For the whole raid: a line in the raid chat, and an icon over each of the marked. Only the leader
-- and the assistants who switched it on. Addon messages do not pass in a raid, so who writes is
-- settled without them: the leader at once, every assistant a little later in the order of the raid,
-- and whoever sees the line in the chat by then keeps silent. The client may refuse both to addons in
-- a fight: what was refused is not tried again until switched on anew, and it is said after the fight.
----------------------------------------------------------------------------
local ICONS = { 3, 7, 1 } -- the signs of the ground markers at the edge (raid/Markers.lua)

function A.TellsRaid() return GuildCrownDB ~= nil and GuildCrownDB.marksToRaid == true end
function A.SetTellsRaid(on)
    GuildCrownDB = type(GuildCrownDB) == "table" and GuildCrownDB or {}
    GuildCrownDB.marksToRaid = on or nil
    GuildCrownDB.marksRefused = nil
end

local function Ask(what, fn, ...)
    local no = GuildCrownDB.marksRefused or {}
    if no[what] then return false end
    local ok = ns.TryCall(fn, ...)
    Note("raid", what, ok and "sent" or "refused")
    if not ok then
        no[what] = true
        GuildCrownDB.marksRefused = no
        fight.refused = true
    end
    return ok
end

local TURN, TURNS = 0.8, 4 -- seconds for the line to come back, and how many try at all

-- false: only the assistants write in a raid, not the leader (to try it out as an assistant).
A.LEADER_TELLS = true

-- 0 for the leader, 1, 2.. for the assistants; nil for the others. Without the leader the first assistant is 0.
local function Turn()
    if UnitIsGroupLeader("player") then return (A.LEADER_TELLS or not IsInRaid()) and 0 or nil end
    if not IsInRaid() or not UnitIsGroupAssistant("player") then return nil end
    local n = 0
    for i = 1, GetNumGroupMembers() do
        local u = "raid" .. i
        if UnitIsGroupAssistant(u) and not UnitIsGroupLeader(u) then
            n = n + 1
            if Open(UnitIsUnit(u, "player")) then return n < TURNS and (A.LEADER_TELLS and n or n - 1) or nil end
        end
    end
end

-- A line in the chat of the group: is it one of ours? A hidden one counts for what is shown now.
local function Heard(text)
    local t = GetTime()
    if issecretvalue and issecretvalue(text) then fight.heardAny = t return end
    for n, c in ipairs(fight.calls) do
        if (c.marks or c.raid) and type(text) == "string" and text:sub(1, #c[2]) == c[2] then fight.heard[n] = t end
    end
end

local function TellRaid(s)
    if fight.sample or not A.TellsRaid() or not IsInGroup() then return true end
    local turn, t = Turn(), GetTime()
    if not turn then return true end
    if t - s.at < 0.3 + turn * TURN then return false end -- not yet
    if fight.heard[s.n] and t - fight.heard[s.n] < 10 or fight.heardAny and fight.heardAny >= s.at then
        Note("raid", "chat", "other")
        return true
    end
    local raid, list = IsInRaid(), {}
    for i, u in ipairs(s.units or {}) do
        local icon, name = ICONS[i], Open((UnitName(u)))
        local put = icon and Ask("icons", SetRaidTarget, u, icon)
        if put then
            s.iconed = s.iconed or {}
            table.insert(s.iconed, u)
        end
        if name then list[#list + 1] = (put and "{rt" .. icon .. "} " or "") .. name end
    end
    local text = s.call[2]
    if list[1] then text = text .. ": " .. table.concat(list, ", ") end
    Ask("chat", (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage, text, raid and "RAID" or "PARTY")
    return true
end

local function Unmark(s)
    for _, u in ipairs(s.iconed or {}) do Ask("icons", SetRaidTarget, u, 0) end
    s.iconed = nil
end

----------------------------------------------------------------------------
-- The rows
----------------------------------------------------------------------------
local function Row(i, s)
    local r, call = win.rows[i], s.call
    if r.shows == s and not s.redraw then return end
    r.shows, s.redraw = s, nil
    local _, icon = ns.BossGuides.Spell(call[1])
    r.icon:SetTexture(icon)
    r.text:SetText(call[2])
    r.aim:SetText("")
    r.names:SetText("")
    r.me:Hide()
    local named = s.units and s.units[1] and pcall(function() r.names:SetText(Names(s.units)) end)
    r.text:ClearAllPoints()
    r.text:SetPoint("LEFT", 48, named and 9 or 0)
    r.text:SetPoint("RIGHT", s.unit and -130 or -10, named and 9 or 0) -- room for the name only when there is one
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

-- A call: once for all the units that show the same cast.
local function Fire(n, unit)
    local call, t = fight.calls[n], GetTime()
    if fight.last[n] and t - fight.last[n] < (call.gap or 5) then return end
    if call.after and not (fight.last[call.after] and t - fight.last[call.after] > 4 and t - fight.last[call.after] < 23) then return end
    fight.last[n] = t
    Note("call", tostring(n))
    if not A.ForMe(call.who) then -- not on his screen, but he may be the one who writes it to the raid
        if call.raid then fight.others[#fight.others + 1] = { call = call, n = n, at = t } end
        return
    end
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
            and (not c.onto or cast and cast.onto)
            and (not c.pair or cast and cast.after and cast.after <= c.pair)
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
    -- whom it is aimed at is hidden, but not that there is somebody
    local ok, onto = pcall(function() return UnitSpellTargetName ~= nil and UnitSpellTargetName(u) ~= nil end)
    fight.casts[u] = { at = t, tried = {}, onto = ok and onto, after = fight.begun[u] and t - fight.begun[u] }
    fight.begun[u] = t
    Try("start", u)
end

function hear.UNIT_SPELLCAST_SUCCEEDED(u) -- comes before STOP
    local c = fight.casts[u]
    if not c or not Watched(u) then return end
    local long = GetTime() - c.at
    Note("cast", tostring(Level(u)), ("%.2f"):format(long), tostring(Open((UnitPowerType(u)))))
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

local function Forget(u) fight.casts[u], fight.channelled[u], fight.begun[u] = nil, nil, nil end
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
    Note("new", tostring(Level(u)), tostring(Open((UnitPowerType(u)))), tostring(Open(UnitClassification(u)))) -- to tell them apart later
    Try("adds", nil, function(r) return fight.adds >= r.adds end)
end

function hear.UNIT_FACTION(u)
    if type(u) ~= "string" or not u:find(IsInRaid() and "^raid%d+$" or "^party%d$") or not Hostile(u) then return end
    fight.charm = fight.charm or GetTime()
end

function hear.CHAT_MSG_RAID(text) Heard(text) end
hear.CHAT_MSG_RAID_LEADER, hear.CHAT_MSG_PARTY, hear.CHAT_MSG_PARTY_LEADER = hear.CHAT_MSG_RAID, hear.CHAT_MSG_RAID, hear.CHAT_MSG_RAID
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
    if fight.marks then
        local look = fight.last[fight.marks] and t - fight.last[fight.marks] <= AFTER
        for _, c in pairs(fight.casts) do look = look or t - c.at >= LOOK and t - c.at <= OLD end
        if look then Look() end
    end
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
    if not fight.sample then
        for n, c in ipairs(fight.calls) do
            local late = c.at and t - fight.began - c.at or -1
            local beat = late >= 0 and math.floor(late / c.every)
            if beat and beat ~= fight.beat[n] then
                fight.beat[n] = beat
                if late - beat * c.every < 2 then Fire(n) end
            end
        end
    end
    if fight.over then
        local quiet = t - fight.over
        Try("over", nil, function(r) return quiet >= r.over and quiet < r.over + 1 end)
    end
    if fight.charm and t - fight.charm > 0.15 then fight.charm = nil Charmed() end
    for i = #fight.others, 1, -1 do
        if TellRaid(fight.others[i]) then table.remove(fight.others, i) end
    end
    -- the newest on top; the voice says one after another
    for i = #fight.shown, 1, -1 do
        local s = fight.shown[i]
        if s.call.marks and t - s.at <= AFTER + 0.1 then Marked(s) end
        if not s.told and not s.call.mute and t - (fight.spoke or -10) >= GAP and (not s.call.marks or t - s.at >= 0.3) then
            s.told, fight.spoke = true, t
            local own = Own(s)
            if not (s.me and own) then Speak(fight.id, s.n)
            elseif A.Given() == 0 then Speak(fight.id, own)
            elseif ns.BossVoice.On() then PlaySound(SOUND) end -- the game says the words
        end
        if (s.call.marks or s.call.raid) and not s.raided then s.raided = TellRaid(s) end
        if s.call.marks and not s.noted and t - s.at > AFTER then
            s.noted = true
            Note("marks", tostring(s.units and #s.units or 0), tostring(#fight.came))
        end
        if not fight.moving and t - s.at > (s.call.stay or A.STAY) then
            Unmark(s)
            table.remove(fight.shown, i)
        end
    end
    for i, r in ipairs(win.rows) do
        if fight.shown[i] and not fight.closed then Row(i, fight.shown[i]) else r.shows = nil r:Hide() end
    end
    if fight.sample and not fight.moving and not fight.shown[1] then A.Stop() end
end

local function New(id)
    if not win then Build() end
    win.head.Drop() -- it may be in the hand when a fight begins
    win.head:Show()
    if win.move then win.move:Hide() end
    fight = { id = id, began = GetTime(), calls = ns.BossCalls[id], casts = {}, channelled = {}, last = {}, shown = {}, log = {}, came = {}, heard = {}, beat = {}, begun = {}, others = {} }
    for n, c in ipairs(fight.calls) do if c.marks then fight.marks = n end end
end

function A.Start(id)
    if not A.IsOn() or not ns.BossCalls[id] then return false end
    New(id)
    win:Show()
    Listen(true)
    return true
end

-- The last fight with every boss stays noted (times and lengths of casts, no names): to check the rules.
function A.Stop()
    Listen(false)
    if fight and not fight.sample then
        for _, s in ipairs(fight.shown) do Unmark(s) end
        if fight.refused then
            local no = GuildCrownDB.marksRefused or {}
            if no.icons then ns.Print(Tr["Игра не дала аддону повесить метки на помеченных в бою."]) end
            if no.chat then ns.Print(Tr["Игра не дала аддону написать в чат в бою."]) end
        end
    end
    if fight and not fight.sample and GuildCrownDB and #fight.log > 0 then
        GuildCrownDB.alertsLog = type(GuildCrownDB.alertsLog) == "table" and GuildCrownDB.alertsLog or {}
        fight.log.err = fight.err
        GuildCrownDB.alertsLog[fight.id] = fight.log
    end
    fight = nil
    ns.TankWatch.EndSample()
    if win then
        for _, r in ipairs(win.rows) do r.shows = nil r:Hide() end
        if win.sample then win.sample:Hide() end
        win.head.Drop()
        if win.move then win.move:Hide() end
        win:Hide()
    end
end

----------------------------------------------------------------------------
-- "ON YOU: <debuff>" in red, without a window. An addon may neither read the debuffs of a fight
-- nor put its own words to one of them, but the game's aura container shows what enemies have put
-- on you and writes the name itself. With DBM there is no such line: it shows these debuffs too.
----------------------------------------------------------------------------
local red
local RED = { 1, 0.13, 0.1 }

local function RedLine(parent, name)
    local on = Text(parent, 24, RED, nil, "OUTLINE")
    on:SetPoint("RIGHT", parent, "CENTER", -50, 0)
    on:SetText(Tr["НА ВАС:"])
    local what = Text(parent, 24, RED, nil, "OUTLINE")
    what:SetPoint("LEFT", parent, "CENTER", -42, 0)
    if name then what:SetText(name) end
    return what
end

local function HasDBM() return type(_G.DBM) == "table" end

local function MakeRed()
    if red ~= nil or HasDBM() then return end
    red = false
    if not win then Build() win:Hide() end
    local ready, why
    local ok, err = pcall(function()
        if not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then C_AddOns.LoadAddOn("Blizzard_AuraContainer") end
        local box = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
        box:SetEnabled(false)
        box:Hide()
        box:SetFrameStrata("HIGH")
        box:SetSize(460, 32)
        box:SetPoint("BOTTOMLEFT", win, "TOPLEFT", 0, 6)
        box:SetUnit("player")
        box:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Vertical)
        box:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
        box:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Up)
        box:AddAuraGroup("GuildCrownOnYou", "HARMFUL", {
            maxFrameCount = 3,
            candidateFilters = { isFromPlayerOrPlayerPet = false },
            layout = { elementWidth = 460, elementHeight = 32 },
            initializeFrame = function(b) -- an error in here is swallowed by the game
                ready, why = pcall(function()
                    b:SetSize(460, 32)
                    b:EnableMouse(false)
                    b:SetSpellName(RedLine(b))
                end)
            end,
        })
        assert(ready, why or "no lines")
        red = box
    end)
    if not ok and GuildCrownDB then GuildCrownDB.alertsRedError = tostring(err) end
end

local function Red(on)
    if on then MakeRed() end
    if not red then return end
    local ok, err = pcall(function() red:SetShown(on) red:SetEnabled(on) end)
    if not ok and GuildCrownDB then GuildCrownDB.alertsRedError = tostring(err) end
end

function A.RedOff() Red(false) end

-- One warning to look at and to drag to its place. Never over a real fight.
function A.Sample()
    if fight and not fight.sample then return end
    New(3491)
    fight.sample = true
    fight.shown[1] = { call = fight.calls[1], n = 1, at = GetTime() + 6 }
    if not win.sample then
        win.sample = CreateFrame("Frame", nil, win)
        win.sample:SetSize(460, 32)
        win.sample:SetPoint("BOTTOMLEFT", win, "TOPLEFT", 0, 6)
        RedLine(win.sample, (ns.BossGuides.Spell(1250387)))
    end
    win.sample:SetShown(not HasDBM())
    ns.TankWatch.Sample()
    win:Show()
end

-- The windows stay on the screen, all rows full, until "Готово": to put them where one likes.
-- Ends by itself when a boss fight begins.
local function MoveFrame()
    local f = CreateFrame("Frame", nil, win)
    f:SetSize(460, 62)
    f:SetPoint("TOP", win, "BOTTOM", 0, -2)
    f:EnableMouse(true)
    UI.Solid(f, "BACKGROUND", 0.05, 0.04, 0.03, 0.95):SetAllPoints()
    UI.Border(f, C.gold[1], C.gold[2], C.gold[3], 0.9, 0)
    local how = Text(f, 13, C.text)
    how:SetPoint("TOP", 0, -8)
    how:SetText(Tr["Перетащите окно мышью за верхнюю полоску"])
    f.done = UI.Button(f, 130, 24, Tr["Готово"], "green", "check")
    f.done:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 7)
    f.done:SetScript("OnClick", function() A.Stop() end)
    f.reset = UI.Button(f, 130, 24, Tr["Вернуть на место"], "dark")
    f.reset:SetPoint("BOTTOMLEFT", f, "BOTTOM", 4, 7)
    f.reset:SetScript("OnClick", function()
        if GuildCrownDB then GuildCrownDB.alertsAt = nil end
        win:ClearAllPoints()
        win:SetPoint("CENTER", 0, 190)
        ns.TankWatch.ResetPlace()
    end)
    return f
end

-- Returns ok, err.
function A.Move()
    if fight and not fight.sample then return false, Tr["Идёт бой с боссом: окно уже на экране, тащите его за верхнюю полоску."] end
    A.Sample()
    fight.moving = true
    fight.shown = {}
    for n = 1, math.min(ROWS, #fight.calls) do
        fight.shown[n] = { call = fight.calls[n], n = n, at = GetTime(), told = true, raided = true, noted = true } -- no voice
    end
    win.move = win.move or MoveFrame()
    win.move:Show()
    return true
end

function A.Moving() return fight ~= nil and fight.moving == true end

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
    if A.IsOn() and select(2, GetInstanceInfo()) == "raid" then MakeRed() end
    local map = A.IsOn() and ns.BossVoice.On() and select(8, GetInstanceInfo()) or nil
    local tanks = A.IsOn() and select(2, GetInstanceInfo()) == "raid" and ns.TankWatch.Tanks() or {}
    ns.TankWatch.Prepare(tanks)
    local list, key = {}, ""
    for id, calls in pairs(ns.BossCalls) do
        if Raid(id) == map then
            for n, c in ipairs(calls) do
                if c.aura and A.ForMe(c.who) then
                    for _, spell in ipairs(c.aura) do list[#list + 1] = { spell = spell, id = id, n = n, kind = c.stack and 1 or 0, unit = "player" } end
                end
                for i = 2, c.cotank and #tanks or 0 do
                    for _, spell in ipairs(c.cotank) do
                        for kind = 0, c.stack and 1 or 0 do list[#list + 1] = { spell = spell, id = id, n = n, kind = kind, unit = tanks[i].unit } end
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.spell ~= b.spell then return a.spell < b.spell end
        if a.unit ~= b.unit then return a.unit < b.unit end
        return a.kind < b.kind
    end)
    for _, l in ipairs(list) do key = key .. l.spell .. l.unit .. l.kind .. " " end
    if key == givenFor then return end
    for _, h in ipairs(given) do if drop then pcall(drop, h) end end
    given, givenFor = {}, key
    for _, l in ipairs(list) do
        local f = File(l.id, l.n)
        local ok, h = pcall(add, l.kind, { spellID = l.spell, unitToken = l.unit, outputChannel = "Dialog",
            soundFileName = f, soundFileID = not f and SOUND_FILE or nil, throttleSeconds = 3 })
        if ok and h then given[#given + 1] = h elseif not ok and GuildCrownDB then GuildCrownDB.alertsAuraError = tostring(h) end
    end
end
function A.Given() return #given end

ns.On("PLAYER_ENTERING_WORLD", function() A.Auras() end)
ns.On("ZONE_CHANGED_NEW_AREA", function() A.Auras() end)
ns.On("PLAYER_REGEN_ENABLED", function() A.Auras() end) -- also a role given meanwhile
-- The tanks of the raid are others now. Such events come in crowds: once for all of them.
local soon
local function Later()
    if soon then return end
    soon = true
    C_Timer.After(1, function() soon = false A.Auras() end)
end
ns.On("GROUP_ROSTER_UPDATE", Later)
ns.On("PLAYER_ROLES_ASSIGNED", Later)
ns.Listen("COMP_CHANGED", Later)

ns.On("ENCOUNTER_START", function(id)
    if (issecretvalue and issecretvalue(id)) or type(id) ~= "number" then return end
    A.Start(id)
    if A.IsOn() and ns.BossGuides.NPC[id] then Red(true) end
end)
ns.On("ENCOUNTER_END", function() A.Stop() Red(false) end)
