-- GuildCrown: recommended enchants for every class and spec, shown with the supplies.
--
-- Written by hand in December 2026 from the guides for WoW Forever (hardcorehelper.com,
-- timesaver.gg, almostgaming.com, warcrafttavern.com). Where they disagree every pick has a
-- line of its own with the guides that name it. The enchants themselves are those of
-- the profession (skill 333) and of the items in the client: data/Enchants.lua.
--
--   E.List(spec) -> { { slot, kind, name, best = pick, alt = pick or nil, opt, by = guides or nil, note,
--                       now = "best"|"also"|"alt"|"other"|"none"|"empty"|"na"|nil, enchant } }
--   E.List(spec, from, to): the same for levels below 60.
--   Another pick for the same slot follows it: { also = true, name, best, by, note, now = "best" or nil }.
--   pick: { ench = enchantID, spell = the recipe, or item = what is put on, rare }

local _, ns = ...
local Tr = ns.Tr

local E = {}
ns.EnchantPicks = E

local S, D, Prep = ns.Supplies, ns.Data, ns.Prep

-- Timesaver (21 Dec 2026) knows a source of these recipes only in raids that are not open yet.
local RARE = { [22749] = true, [22750] = true, [25080] = true, [25079] = true, [25073] = true, [25078] = true, [25074] = true }

-- An enchant of the profession: enchantID and the recipe. Without a recipe: an armor kit,
-- an arcanum or a scope, the item is in the data.
local function X(ench, spell) return { ench = ench, spell = spell, rare = RARE[spell] or false } end

local FOCUS, RAPIDITY, PROTECTION = X(2544), X(2543), X(2545)
local MYSTIC, FORCEFUL, WILD = X(8492), X(8491), X(8719)
local SPEED = X(8737, 1328948)
local HASTE = X(931, 13948)
local CRUSADER, WEAPON_AGI, WEAPON_STR = X(1900, 20034), X(2564, 23800), X(2563, 23799)
local TWO_AGI, TWO_STR = X(2646, 27837), X(8215, 1248668)
local STATS, LESSER_STATS = X(1891, 20025), X(928, 13941)
local NECK_AGI, NECK_STR = X(904, 1249059), X(856, 1249019)
local BOOTS_AGI = X(1887, 20023)
local CLOAK_ARMOR, CLOAK_RESIST = X(1889, 20015), X(1888, 20014)

-- The guides by name.
local HH, TS, AG, WT, TFG = "HardcoreHelper", "Timesaver", "AlmostGaming", "Warcraft Tavern", "The Forever Guides"
local function By(...)
    local names = {}
    for i = 1, select("#", ...) do names[#names + 1] = (select(i, ...)) end
    return #names > 0 and table.concat(names, ", ") or nil
end

-- { place, best, substitute, optional, by = who names the best, also = { { pick, by, note } } }
local SHOULDER = { "shoulder", X(2488), nil, true }
local CLOAK_AGI = { "back", X(7667, 1219587), X(849, 13882) }
local SHIELD_SPIRIT = { "shield", X(1890, 20016), X(907, 13905) }
local SHIELD_STAMINA = { "shield", X(7663, 1219581), X(1886, 20017) }

local function With(list, ...)
    local out = {}
    for _, r in ipairs(list) do out[#out + 1] = r end
    for _, r in ipairs({ ... }) do -- a row for a place that is there already replaces it
        local at = #out + 1
        for i, o in ipairs(out) do if o[1] == r[1] then at = i end end
        out[at] = r
    end
    return out
end

local STRENGTH = {
    { "head", RAPIDITY, X(1506) }, { "neck", NECK_STR, NECK_AGI }, SHOULDER, CLOAK_AGI,
    { "chest", STATS, LESSER_STATS }, { "wrist", X(1885, 20010), X(927, 13939) },
    { "hands", X(2563, 1248640), HASTE }, { "legs", RAPIDITY, X(1506) }, { "feet", FORCEFUL, BOOTS_AGI },
}
local AGILITY = {
    { "head", RAPIDITY, X(1508) }, { "neck", NECK_AGI, NECK_STR }, SHOULDER, CLOAK_AGI,
    { "chest", STATS, LESSER_STATS }, { "wrist", X(7656, 1248599), X(1887, 1248500) },
    { "hands", X(2564, 25080), X(8206, 20012) }, { "legs", RAPIDITY, X(1508) }, { "feet", BOOTS_AGI, X(904, 13935) },
}
local TANK = {
    { "head", PROTECTION, X(1507) }, { "neck", X(925, 1249060), NECK_AGI }, SHOULDER,
    { "back", X(2622, 25086), CLOAK_ARMOR }, { "chest", WILD, X(1892, 20026) },
    { "wrist", X(8214, 1248665), X(1886, 20011) }, { "hands", WILD, X(2564, 25080) },
    { "legs", WILD, PROTECTION }, { "feet", WILD, X(929, 20020) },
}
local HEALER = {
    { "head", FOCUS, X(1509) }, { "neck", X(8219, 1249058), X(8218, 1249057) }, SHOULDER,
    { "back", CLOAK_ARMOR, CLOAK_RESIST, true }, { "chest", X(1893, 20028), MYSTIC },
    { "wrist", X(2566, 23802), X(8209, 1248498) }, { "hands", X(2617, 25079), MYSTIC },
    { "legs", FOCUS, MYSTIC }, { "feet", MYSTIC, SPEED },
    { "2h", X(8212, 1248636), X(2505, 22750) }, { "1h", X(2505, 22750), X(8216, 1248757) },
}
local WISDOM = { "held", X(7661, 1219579), X(7659, 1219577) }
local REVELATION, MAJOR_INT = X(8217, 1248805), X(1893, 20028)
local STAMINA_BOOTS = X(929, 20020)
-- guide: the one that writes about this very spec, if any.
local function Caster(hands, guide)
    hands[1] = "hands"
    return {
        { "head", FOCUS, X(1509) }, { "neck", X(8218, 1249057), X(8219, 1249058) }, SHOULDER,
        { "back", CLOAK_RESIST, nil, true, by = By(AG, guide == WT and WT or nil), also = { { CLOAK_ARMOR, TS } } },
        { "chest", MYSTIC, nil, by = By(HH, AG, guide), also = { { MAJOR_INT, TS } } },
        { "wrist", X(7665, 1220624), X(7655, 1217189) }, hands,
        { "legs", FOCUS, MYSTIC },
        { "feet", MYSTIC, nil, by = By(HH, guide), also = { { SPEED, By(AG, guide) }, { STAMINA_BOOTS, TS } } },
        { "2h", X(7662, 1219580), nil, by = By(guide), also = { { X(8211, 1248607), HH }, { REVELATION, AG } } },
        { "1h", X(2504, 22749), nil, by = TS, also = { { REVELATION, By(AG, guide == WT and WT or nil) } } }, WISDOM,
    }
end

local COUNTERWEIGHT, STRIKING = X(34), X(1897, 20031)
local TWO_CRUSADER = { "2h", CRUSADER, TWO_STR, by = By(TS, AG), also = { { COUNTERWEIGHT, HH } } }
local function Crusader(place, pick, substitute)
    return { place, CRUSADER, substitute, by = By(TS, AG), also = { { pick, HH } } }
end
local SHADOW = X(2614, 25073)
local NATURE, ARCANE = X(8213, 1248645), X(7647, 1213626)

local HUNTER = With(AGILITY, { "2h", TWO_AGI, TWO_STR }, { "1h", WEAPON_AGI, X(1897, 20031) },
    { "off", WEAPON_AGI, X(1897, 20031) }, { "ranged", X(2523), X(8720), by = HH, also = { { X(664), AG } } })
local COMBAT = With(AGILITY, Crusader("1h", STRIKING, WEAPON_AGI), Crusader("off", STRIKING, WEAPON_AGI))
local SUBTLETY = With(AGILITY, Crusader("1h", WEAPON_AGI, STRIKING), Crusader("off", WEAPON_AGI, STRIKING))
local ASSASSIN = With(AGILITY, { "1h", WEAPON_AGI, CRUSADER }, { "off", WEAPON_AGI, CRUSADER })
local LOCK = Caster({ nil, SHADOW, HASTE })
local DRUID, SHAMAN = With(HEALER, WISDOM), With(HEALER, SHIELD_SPIRIT, WISDOM)
local PRIEST = With(DRUID, { "feet", MYSTIC, nil, by = HH, also = { { SPEED, AG }, { X(851, 20024), TS } } })
local HOLY = With(SHAMAN, { "feet", MYSTIC, nil, by = HH, also = { { STAMINA_BOOTS, TS } } })
local FURY = With(STRENGTH, TWO_CRUSADER, Crusader("1h", WEAPON_STR, STRIKING), Crusader("off", WEAPON_STR, STRIKING))
local GLOVES_AGI, WRIST_AGI = X(2564, 25080), X(7656, 1248599)
local STAMINA_CHEST = X(1892, 20026)

local PICKS = {
    [11650] = With(STRENGTH, TWO_CRUSADER),
    [11657] = FURY,
    [11670] = With(TANK, { "chest", WILD, nil, by = HH, also = { { STATS, TS }, { STAMINA_CHEST, TFG } } },
        { "wrist", X(8214, 1248665), X(1886, 20011), by = HH, also = { { WRIST_AGI, TS } } },
        { "hands", WILD, nil, by = HH, also = { { GLOVES_AGI, TS } } },
        { "feet", WILD, STAMINA_BOOTS, by = HH, also = { { BOOTS_AGI, TS } } },
        Crusader("1h", WEAPON_AGI, WEAPON_STR), SHIELD_STAMINA),
    [11486] = HOLY, [11362] = SHAMAN,
    [11541] = With(TANK, { "chest", WILD, nil, by = HH, also = { { STAMINA_CHEST, TS } } },
        { "wrist", X(8214, 1248665), nil, by = HH, also = { { X(1886, 20011), TS } } },
        { "hands", WILD, GLOVES_AGI, by = HH, also = { { X(2617, 25079), TS } } },
        { "1h", X(2504, 22749), WEAPON_AGI, by = By(HH, TS), also = { { CRUSADER, AG } } }, SHIELD_STAMINA),
    [11559] = With(STRENGTH, { "neck", NECK_STR, NECK_AGI, by = HH, also = { { X(8218, 1249057), AG } } },
        { "feet", FORCEFUL, nil, by = HH, also = { { BOOTS_AGI, TS } } },
        { "2h", CRUSADER, TWO_STR, by = AG, also = { { COUNTERWEIGHT, HH }, { X(7662, 1219580), TS } } }),
    [11372] = HUNTER, [11371] = HUNTER, [11370] = HUNTER,
    [11580] = ASSASSIN, [11573] = COMBAT, [11572] = SUBTLETY,
    [11608] = PRIEST, [11615] = PRIEST, [11340] = DRUID,
    [11622] = Caster({ nil, SHADOW, nil, by = HH, also = { { MYSTIC, "WoW4Ever" } } }, "WoW4Ever"),
    [11326] = With(Caster({ nil, NATURE, HASTE, by = By(HH, TS), also = { { MYSTIC, AG } } }), SHIELD_SPIRIT),
    [11363] = FURY,
    [11582] = Caster({ nil, ARCANE, nil, by = WT, also = { { HASTE, HH } } }, WT),
    [11594] = Caster({ nil, X(2616, 25078), HASTE }, WT), [11601] = Caster({ nil, X(2615, 25074), HASTE }, WT),
    [11629] = LOCK, [11636] = LOCK, [11637] = LOCK,
    [11328] = Caster({ nil, ARCANE, nil, by = WT, note = Tr["когда целей от одной до трёх"],
        also = { { NATURE, WT, Tr["когда целей четыре и больше"] }, { HASTE, HH } } }, WT),
    [11347] = With(AGILITY, { "2h", TWO_AGI, TWO_STR }, { "1h", WEAPON_AGI, WEAPON_STR }),
    [S.BEAR] = With(TANK, { "2h", TWO_AGI, TWO_STR }, { "1h", WEAPON_AGI, WEAPON_STR }),
}

-- place = { inventory slot, name, kind of the slot in data/Enchants.lua, INVTYPE_s it is for (nil: any) }
local HAND = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true }
E.PLACES = {
    head = { 1, Prep.SLOT_NAME[1], "head" }, neck = { 2, Tr["Шея"], "neck" }, shoulder = { 3, Prep.SLOT_NAME[3], "shoulder" },
    back = { 15, Prep.SLOT_NAME[15], "back" }, chest = { 5, Prep.SLOT_NAME[5], "chest" }, wrist = { 9, Prep.SLOT_NAME[9], "wrist" },
    hands = { 10, Prep.SLOT_NAME[10], "hands" }, legs = { 7, Prep.SLOT_NAME[7], "legs" }, feet = { 8, Prep.SLOT_NAME[8], "feet" },
    ["2h"] = { 16, Tr["Двуручное оружие"], "2h", { INVTYPE_2HWEAPON = true } },
    ["1h"] = { 16, Tr["Оружие в правой руке"], "weapon", HAND },
    off = { 17, Tr["Оружие в левой руке"], "weapon", HAND },
    held = { 17, Tr["Предмет в левой руке"], "offhand", { INVTYPE_HOLDABLE = true } },
    shield = { 17, Tr["Щит"], "shield", { INVTYPE_SHIELD = true } },
    ranged = { 18, Prep.SLOT_NAME[18], "ranged", { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true } },
}

-- What it does, in the words of the game.
function E.Effect(pick)
    local e = D.Enchant(pick.ench)
    return e and e.name or "?"
end

-- The item that is put on (an armor kit, an arcanum, a scope); nil for a recipe.
function E.Item(pick)
    local e = not pick.spell and D.Enchant(pick.ench)
    return e and e.items[1] or nil
end

-- The recipe that makes it and its skill line; nil: nobody in the guild can (an arcanum).
function E.Recipe(pick)
    if pick.spell then return pick.spell, 333 end
    return S.Recipe(E.Item(pick))
end

-- What the player wears there: state, enchantID.
local function Now(place, row)
    local link = GetInventoryItemLink("player", place[1])
    if not link then return GetInventoryItemID and GetInventoryItemID("player", place[1]) and "unknown" or "empty" end
    if place[4] then
        local info = ns.LootPrice.Info(link)
        if not info then return "unknown" end
        if not place[4][info.equipLoc] then return "na" end -- another kind of weapon in this hand
    end
    local ench = Prep.EnchantOf(link) or 0
    if ench == 0 then return "none", 0 end
    for _, a in ipairs(row.also or {}) do if a[1].ench == ench then return "also", ench end end
    return ench == row[2].ench and "best" or row[3] and ench == row[3].ench and "alt" or "other", ench
end

-- from, to: for these levels, from raid/Leveling.lua.
function E.List(spec, from, to)
    local out, own = {}, S.ClassOf(spec) == select(2, UnitClass("player"))
    for _, row in ipairs(from and ns.Leveling.Enchants(spec, from, to) or PICKS[spec] or {}) do
        local place = E.PLACES[row[1]]
        local r = { slot = place[1], kind = place[3], name = place[2], best = row[2], alt = row[3], opt = row[4] or false,
            by = row.by, note = row.note }
        if own then r.now, r.enchant = Now(place, row) end
        out[#out + 1] = r
        for _, a in ipairs(row.also or {}) do
            out[#out + 1] = { also = true, slot = r.slot, kind = r.kind, name = r.name, best = a[1], by = a[2], note = a[3],
                opt = r.opt, now = r.enchant == a[1].ench and "best" or nil }
        end
    end
    return out
end
