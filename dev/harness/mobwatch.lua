-- The window of mobs around: who is in it, bars from hidden values, the game's icons, on and off.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local MOB, fight, now, target = {}, false, 100, nil
-- a hidden number: comparing it or counting with it is an error, as in the game
local function hide(v) return setmetatable({ v = v }, { __lt = function() error("secret") end, __le = function() error("secret") end, __add = function() error("secret") end }) end
_G.issecretvalue = function(v) return type(v) == "table" and getmetatable(v) ~= nil and rawget(v, "v") ~= nil end
_G.GetTime = function() return now end
_G.InCombatLockdown = function() return fight end
_G.UnitExists = function(u) return MOB[u] ~= nil end
_G.UnitCanAttack = function(_, u) return MOB[u] ~= nil and not MOB[u].friend end
_G.UnitIsPlayer = function(u) return MOB[u] ~= nil and MOB[u].player == true end
_G.UnitIsDead = function(u) return MOB[u] ~= nil and MOB[u].dead == true end
_G.UnitAffectingCombat = function(u) return MOB[u] ~= nil and MOB[u].fights == true end
local name = _G.UnitName
_G.UnitName = function(u) if MOB[u] then return MOB[u].name end return name(u) end
_G.UnitHealth = function(u) return hide(MOB[u] and MOB[u].hp or 1) end
_G.UnitHealthMax = function() return hide(1000) end
_G.UnitHealthPercent = function(u) return MOB[u].hp / 10 end
_G.CurveConstants = { ScaleTo100 = {} }
_G.UnitPowerType = function(u) return 0, MOB[u] and MOB[u].power or "MANA" end
_G.UnitPowerMax = function(u) if MOB[u] and MOB[u].power then return hide(100) end return 0 end
_G.UnitPower = function() return hide(40) end
_G.UnitIsUnit = function() return hide(true) end
_G.UnitReaction = function() return 2 end
_G.UnitIsTapDenied = function() return false end
_G.C_NamePlate = { GetNamePlateForUnit = function(u) if u == "target" then return target end return MOB[u] end }
_G.C_AddOns = _G.C_AddOns or {}; C_AddOns.IsAddOnLoaded = function() return true end
_G.AnchorUtil = { FlowLayoutAxis = { Horizontal = 0 }, FlowDirection = { Left = 1, Right = 2, Down = 3 } }
local create = _G.CreateFrame
_G.CreateFrame = function(k, n, parent, template)
    local f = create((k == "AuraContainer" or k == "StatusBar") and "Frame" or k, n, parent, template)
    if k == "StatusBar" then
        local font = f.CreateFontString
        f.CreateFontString = function(s, ...) local t = font(s, ...) t.SetFormattedText = function(x, m, ...) x:SetText(m:format(...)) end return t end
        f.SetStatusBarTexture = function() end
        f.SetStatusBarColor = function(s, ...) s.color = { ... } end
        f.SetMinMaxValues = function(s, _, b) s.max = b end
        f.SetValue = function(s, v) s.value = v end
    elseif k == "AuraContainer" then
        assert(not fight, "made in a fight"); f.fresh = 0
        f.SetEnabled = function(s, x) s.on = x end
        f.SetUnit = function(s, u) s.unit = u end
        f.UpdateAllAuras = function(s) s.fresh = s.fresh + 1 end
        f.SetFlowLayoutAxis, f.SetFlowLayoutAnchorPoint = function(_, a) assert(a) end, function(_, a) assert(a) end
        f.SetFlowLayoutGrowthDirection = function(_, a, b) assert(a and b) end
        f.AddAuraGroup = function(s, _, filter, o)
            s.filter = filter
            local b = create("Frame", nil, s)
            b.SetIcon, b.SetDurationText, b.SetApplicationCount = function() end, function(_, _, y) assert(y) end, function(_, _, y) assert(y) end
            o.initializeFrame(b)
        end
    end
    return f
end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("PLAYER_ENTERING_WORLD")
local W = ns.MobWatch
local function add(u, m) MOB[u] = m m.hp = m.hp or 500 FireEvent("NAME_PLATE_UNIT_ADDED", u) end
local function gone(u) MOB[u] = nil FireEvent("NAME_PLATE_UNIT_REMOVED", u) end
local function row(u) for _, r in ipairs(W.Frame().rows) do if r.unit == u and r:IsShown() then return r end end end

add("nameplate1", { name = "Волк", power = "RAGE" })
check("off at first: nothing is made", not W.IsOn() and W.Frame() == nil)
check("the command", ns.SlashCommand("mobs") and W.IsOn() and W.Frame():IsShown() and not GuildCrownDB.mobWatchError, GuildCrownDB.mobWatchError)
local r = row("nameplate1")
check("one who was there already", r and r.name:GetText() == "Волк" and r.percent:GetText() == "50%", r and r.percent:GetText())
check("bars from hidden values", r.health.value.v == 500 and r.health.max.v == 1000 and r.power:IsShown() and r.power.value.v == 40 and r.power.color[1] == 0.9)
check("my debuffs, his buffs", r.auras[1].filter == "HARMFUL|PLAYER" and r.auras[2].filter == "HELPFUL" and r.auras[1].unit == "nameplate1" and r.auras[2].on)
MOB.nameplate1.hp = 300; W.Frame():GetScript("OnUpdate")(W.Frame(), 0.2); check("it moves", r.health.value.v == 300)
add("nameplate2", { name = "Игрок", player = true }); add("nameplate3", { name = "Страж", friend = true }); add("nameplate4", { name = "Труп", dead = true }); W.Update()
check("no players, friends or bodies", not row("nameplate2") and not row("nameplate3") and not row("nameplate4") and select(2, W.List()) == 1)
fight = true; add("nameplate5", { name = "Маг", fights = true }); W.Update()
check("a new one in a fight; who fights is first", row("nameplate5") and row("nameplate5").place == 1 and r.place == 2 and not row("nameplate5").power:IsShown())
target = MOB.nameplate5; W.Update(); check("the target is framed", row("nameplate5").mark:IsShown() and not r.mark:IsShown())
local box, was = r.auras[1], r.auras[1].fresh
gone("nameplate1"); check("gone at once", not row("nameplate1") and not box.on)
add("nameplate1", { name = "Паук" }); W.Update(); r = row("nameplate1")
check("another mob under the same number: read again", r.name:GetText() == "Паук" and r.auras[1].fresh > (r.auras[1] == box and was or 0))
for i = 10, 20 do add("nameplate" .. i, { name = "Мурлок" .. i }) end; W.Update()
local seen, places = 0, {} for _, x in ipairs(W.Frame().rows) do if x.unit then seen = seen + 1 places[x.place] = true end end
check("eight at most, each in his own place, the number is said", seen == 8 and #places == 8 and W.Frame().title:GetText():find("13", 1, true), W.Frame().title:GetText())
for u in pairs(MOB) do if u ~= "nameplate1" then gone(u) end end; gone("nameplate1"); W.Update(); check("empty: stays a while to be dragged", W.Frame():IsShown() and W.Frame().empty:IsShown())
now = 200; W.Update(); check("then hides", not W.Frame():IsShown())
add("nameplate1", { name = "Кабан" }); check("and comes back with a mob", W.Frame():IsShown() and row("nameplate1"))
fight = false; W.Frame().close:GetScript("OnClick")(W.Frame().close); check("the cross turns it off", not W.IsOn() and not W.Frame():IsShown() and not row("nameplate1"))
add("nameplate7", { name = "Краб" }); check("off means off", not W.Frame():IsShown())
check("no errors", not GuildCrownDB.mobWatchError, GuildCrownDB.mobWatchError)
ns.OpenMain("raids"); ns.RaidsView.ShowTab("bosses"); local t = ns.BossesView.mobs
t:GetScript("OnClick")(t); check("the switch on the tactics tab", W.IsOn() and t.on); ns.SlashCommand("mobs"); check("it follows the command", not W.IsOn() and not t.on)
print("ERRORS", ERRORS)
