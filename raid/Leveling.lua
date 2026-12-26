-- GuildCrown: what to take and what to enchant below level 60, for dungeons on the way.
--
-- The guides for WoW Forever write about level 60 only, so this is put together from the
-- tables of the client 1.60.1 (December 2026): the level an item asks for and what it does.
-- An enchant asks for no level, only armor kits and scopes do. Its level here is that of the
-- recipe: up to 20 those of the first 150 points of the skill or so, 30 of 210, 40 of 250,
-- 50 of 285. The expensive ones of 300 are left for the gear of level 60.
--
-- A ladder is { { level, item or pick }, ... }, the better the later.
--   L.Range(level) -> from, to; nil for 60. level: 20, 30, 40, 50 (a bracket), "own" or 60.
--   L.Supplies(spec, from, to) -> rows as in raid/Supplies.lua: { item, alt, why, lasts, opt, since }
--   L.Enchants(spec, from, to) -> rows as in raid/EnchantPicks.lua: { place, best, substitute, opt, by }

local _, ns = ...
local Tr = ns.Tr

local L = {}
ns.Leveling = L

local S = ns.Supplies
L.BRACKETS = { 20, 30, 40, 50 }

-- The player's own level when there is something for it here.
function L.Own()
    local level = UnitLevel and UnitLevel("player")
    if type(level) == "number" and level >= 20 and level < 60 then return level end
end

function L.Range(level)
    if level == "own" then
        local own = L.Own()
        if own then return own, own end
        return nil
    end
    if type(level) ~= "number" or level >= 60 then return nil end
    return level, level + 9
end

-- The best by the end of the bracket, the best of the others at its beginning, since what level.
local function Pick(ladder, from, to)
    local best, alt
    for i, step in ipairs(ladder) do if step[1] <= to then best = i end end
    if not best then return nil end
    for i = 1, best - 1 do if ladder[i][1] <= from then alt = i end end
    return ladder[best][2], alt and ladder[alt][2], ladder[best][1] > from and ladder[best][1] or nil
end

---------------------------------------------------------------------------
-- Consumables: { ladder, what for, minutes one lasts | "x" .. a number, optional }
---------------------------------------------------------------------------

local MANA = { { { 14, 3385 }, { 22, 3827 }, { 31, 6149 }, { 41, 13443 }, { 49, 13444 } }, Tr["Зелье в бою: мана"], 15 }
local FRENZY = { { { 15, 250939 }, { 25, 250940 }, { 35, 250941 }, { 45, 250942 }, { 55, 250943 } }, Tr["Зелье в бою: сила атаки"], 15, true }
local STONE = { { { 15, 2871 }, { 25, 7964 }, { 35, 12404 }, { 50, 18262 } }, Tr["Точило для острого оружия, для дробящего возьмите грузило"], 30 }
local FIREWATER = { { { 45, 12820 }, { 45, 246948 } }, Tr["Сила атаки в ближнем бою"], 30, true }
local STRENGTH = { { { 20, 3391 }, { 45, 13453 }, { 48, 9206 }, { 55, 250351 } }, Tr["Эликсир: сила"], 60 }
local AGILITY = { { { 18, 3390 }, { 27, 8949 }, { 38, 9187 }, { 46, 13452 } }, Tr["Эликсир: ловкость"], 60 }
local STRENGTH_FOOD = { { { 15, 2685 }, { 25, 250074 }, { 35, 250065 }, { 45, 20452 } }, Tr["Еда: сила"], 15 }
local AGILITY_FOOD = { { { 15, 1017 }, { 25, 3728 }, { 35, 12212 }, { 45, 250072 } }, Tr["Еда: ловкость"], 15 }
local STAMINA_FOOD = { { { 15, 3665 }, { 25, 12215 }, { 35, 12218 }, { 45, 250068 } }, Tr["Еда: выносливость"], 15 }
local INTELLECT = { { { 25, 250353 }, { 37, 9179 }, { 55, 250337 } }, Tr["Эликсир: интеллект"], 60, true }

local FIGHTER = { STRENGTH, STRENGTH_FOOD, STONE, FIREWATER, FRENZY }
local CAT = { AGILITY, AGILITY_FOOD, FIREWATER, FRENZY }
local TANK = {
    { { { 16, 3389 }, { 29, 8951 }, { 43, 13445 } }, Tr["Эликсир: броня"], 60 },
    { { { 25, 3825 }, { 45, 250334 }, { 55, 250335 } }, Tr["Эликсир: здоровье"], 60 },
    STAMINA_FOOD,
    { { { 15, 3388 }, { 26, 3826 }, { 53, 20004 } }, Tr["Восстановление здоровья"], 60, true },
    { { { 33, 4623 }, { 46, 13455 } }, Tr["Зелье в бою: броня"], 15, true },
}
local ROGUE = {
    AGILITY, AGILITY_FOOD,
    { { { 20, 6947 }, { 28, 6949 }, { 36, 6950 }, { 44, 8926 }, { 52, 8927 } }, Tr["Яд на оружие. Варите сами"], 30 },
    { { { 30, 2892 }, { 38, 2893 }, { 46, 8984 }, { 54, 8985 } }, Tr["Яд на другое оружие. Варите сами"], 30 },
    FIREWATER, FRENZY,
}
local HUNTER = {
    AGILITY, AGILITY_FOOD,
    { { { 10, 2515 }, { 25, 3030 }, { 40, 11285 }, { 52, 18042 } }, Tr["Стрелы для лука. Возьмите полный колчан"], nil },
    { { { 10, 2519 }, { 25, 3033 }, { 40, 11284 }, { 52, 15997 } }, Tr["Патроны для ружья. Возьмите полный подсумок"], nil },
    MANA, FRENZY,
}
local HEALER = {
    { { { 5, 250330 }, { 25, 250331 }, { 45, 250332 }, { 55, 250333 } }, Tr["Сила исцеления"], 60 },
    { { { 5, 250339 }, { 25, 250340 }, { 40, 20007 }, { 55, 250341 } }, Tr["Восстановление маны"], 60 },
    { { { 15, 249867 }, { 25, 249868 }, { 35, 249869 }, { 45, 249870 } }, Tr["Чай: сила исцеления. Считается едой"], 15 },
    { { { 20, 20745 }, { 40, 20747 }, { 45, 20748 } }, Tr["Масло на оружие: мана и исцеление"], 30 },
    MANA, INTELLECT,
    { { { 15, 250945 }, { 25, 250946 }, { 35, 250947 }, { 45, 250948 }, { 55, 250949 } }, Tr["Зелье в бою: сила исцеления"], 15, true },
}
local function Caster(school)
    return {
        { { { 25, 250342 }, { 37, 9155 }, { 47, 13454 } }, Tr["Урон всех заклинаний"], 60 },
        school or false,
        { { { 10, 21072 }, { 25, 274971 }, { 35, 13931 }, { 45, 13933 } }, Tr["Еда: урон заклинаний"], 15 },
        { { { 5, 20744 }, { 30, 20746 }, { 40, 20750 }, { 45, 20749 } }, Tr["Масло на оружие: урон заклинаний"], 30 },
        MANA, INTELLECT,
        { { { 15, 250933 }, { 25, 250934 }, { 35, 250935 }, { 45, 250936 }, { 55, 250937 } }, Tr["Зелье в бою: урон заклинаний"], 15, true },
    }
end
local SHADOW = Caster({ { { 40, 9264 } }, Tr["Урон темной магией"], 60 })
local NATURE = Caster({ { { 55, 250343 } }, Tr["Урон силами природы"], 60 })
local FIRE = Caster({ { { 18, 6373 } }, Tr["Урон огнем"], 60 })
local FROST = Caster({ { { 28, 17708 } }, Tr["Урон магией льда"], 60 })

local COMMON = {
    { { { 12, 929 }, { 21, 1710 }, { 35, 3928 }, { 45, 13446 } }, Tr["Лечебное зелье на крайний случай"], "x5" },
    -- Bandages ask for the skill of First Aid; the level is about when it can be had.
    { { { 20, 6451 }, { 30, 8545 }, { 40, 14530 }, { 50, 232433 } }, Tr["Бинты"], "x20", true },
}
-- By the level of the spell that takes it.
local REAGENTS = {
    PALADIN = { { { { 52, 21177 } }, Tr["Для великих благословений"], "x20" }, { { { 30, 17033 } }, Tr["Для Божественного вмешательства"], "x2", true } },
    PRIEST = { { { { 48, 17028 } }, Tr["Для молитв на всю группу"], "x10" } },
    MAGE = { { { { 56, 17020 } }, Tr["Для Чародейской гениальности"], "x10" } },
    DRUID = { { { { 50, 17021 } }, Tr["Для Дара леса"], "x10" } },
    SHAMAN = { { { { 30, 17030 } }, Tr["Чтобы воскреснуть самому"], "x5" } },
    ROGUE = { { { { 22, 5140 } }, Tr["Для Исчезновения"], "x10" } },
    WARLOCK = { { { { 10, 6265 } }, Tr["Для камней здоровья, камня души и призыва. Соберите заранее"], "x10" } },
}
-- Every rank of Rebirth takes a seed of its own: a lower one does not stand in.
local SEEDS = { { 20, 17034 }, { 30, 17035 }, { 40, 17036 }, { 50, 17037 } }

---------------------------------------------------------------------------
-- Enchants: { place, ladder, ladder of the substitute or nil, optional, by }
---------------------------------------------------------------------------

local function X(ench, spell) return { ench = ench, spell = spell, rare = false } end

local KIT_POWER = { { 20, X(8483) }, { 30, X(8486) }, { 40, X(8488) }, { 50, X(8491) } }
local KIT_SPELL = { { 20, X(8482) }, { 30, X(8485) }, { 40, X(8489) }, { 50, X(8492) } }
local KIT_STAMINA = { { 20, X(8484) }, { 30, X(8487) }, { 40, X(8490) } }
local SPEED = { { 40, X(8737, 1328948) } }
local STATS = { { 20, X(847, 13626) }, { 30, X(866, 13700) }, { 40, X(928, 13941) } }
local NECK_STR, NECK_AGI, NECK_DEF = { { 30, X(856, 1249019) } }, { { 30, X(904, 1249059) } }, { { 30, X(925, 1249060) } }
local NECK_SPELL, NECK_HEAL = { { 30, X(8218, 1249057) } }, { { 30, X(8219, 1249058) } }
local CLOAK_AGI = { { 20, X(247, 13419) } }
local CLOAK_ARMOR = { { 20, X(848, 13635) }, { 30, X(884, 13746) }, { 50, X(1889, 20015) } }
local CLOAK_RESIST = { { 20, X(65, 7454) }, { 30, X(903, 13794) }, { 50, X(1888, 20014) } }
local WRIST_AGI = { { 20, X(8204, 1248460) }, { 30, X(904, 1248497) }, { 40, X(1887, 1248500) } }
local WRIST_STR = { { 20, X(823, 13536) }, { 30, X(856, 13661) }, { 40, X(927, 13939) } }
local WRIST_STA = { { 20, X(254, 13501) }, { 30, X(852, 13648) }, { 40, X(929, 13945) } }
local WRIST_DEF = { { 20, X(924, 7428) }, { 30, X(925, 13646) }, { 40, X(923, 13931) } }
local WRIST_INT = { { 20, X(246, 1248458) }, { 30, X(905, 13822) }, { 50, X(1883, 20008) } }
local WRIST_HEAL = { { 20, X(8208, 1248459) }, { 30, X(8209, 1248498) } }
local HANDS_STR = { { 20, X(8483) }, { 30, X(8486) }, { 40, X(927, 13887) } }
local HANDS_AGI = { { 20, X(8483) }, { 30, X(1887, 13815) }, { 50, X(8206, 20012) } }
local HASTE = { { 40, X(931, 13948) } }
local FEET_AGI = { { 20, X(247, 7867) }, { 30, X(8204, 13637) }, { 40, X(904, 13935) } }
local CHEST_INT = { { 20, X(843, 13607) }, { 30, X(857, 13663) }, { 40, X(913, 13917) } }
local CHEST_STA = { { 20, X(254, 7857) }, { 30, X(850, 13640) }, { 40, X(908, 13858) }, { 50, X(1892, 20026) } }
local TWO_STR = { { 20, X(1897, 13529) }, { 30, X(8205, 13695) }, { 40, X(963, 13937) }, { 40, X(8215, 1248668) } }
local TWO_AGI = { { 30, X(2618, 1248510) } }
local COUNTERWEIGHT = { { 30, X(34) } }
local STRIKING = { { 20, X(241, 13503) }, { 30, X(943, 13693) }, { 40, X(805, 13943) }, { 50, X(803, 13898) } }
local SCOPE = { { 20, X(33) }, { 30, X(663) }, { 40, X(664) }, { 50, X(2523) } }
local REVELATION, INSIGHT, RECOVERY = { { 20, X(8217, 1248805) } }, { { 20, X(8216, 1248757) } }, { { 20, X(8721, 1248760) } }
local TFG = "The Forever Guides"
-- The lesser arcanums are turned in for at Burning Steppes, the greater ones belong to level 60.
local function Arcanum(ench) return { { 50, X(ench) } } end

local STRENGTH_GEAR = {
    { "head", Arcanum(1506), nil, true }, { "neck", NECK_STR }, { "back", CLOAK_AGI }, { "chest", STATS }, { "wrist", WRIST_STR },
    { "hands", HANDS_STR, HASTE }, { "legs", KIT_POWER, Arcanum(1506) }, { "feet", KIT_POWER, SPEED },
}
local AGILITY_GEAR = {
    { "head", Arcanum(1508), nil, true }, { "neck", NECK_AGI }, { "back", CLOAK_AGI }, { "chest", STATS }, { "wrist", WRIST_AGI },
    { "hands", HANDS_AGI, HASTE }, { "legs", KIT_POWER, Arcanum(1508) }, { "feet", FEET_AGI, SPEED },
}
local TWO, ONE, OFF = { "2h", TWO_STR, COUNTERWEIGHT }, { "1h", STRIKING }, { "off", STRIKING }
local TWO_CAT = { "2h", TWO_AGI }
local function Tank(...)
    local rows = {
        { "head", Arcanum(1507), nil, true }, { "neck", NECK_DEF }, { "back", CLOAK_ARMOR }, { "chest", CHEST_STA, KIT_STAMINA },
        { "wrist", WRIST_DEF, WRIST_STA }, { "hands", KIT_STAMINA, HANDS_AGI }, { "legs", KIT_STAMINA, Arcanum(1507) },
        { "feet", KIT_STAMINA, FEET_AGI },
    }
    for _, r in ipairs({ ... }) do rows[#rows + 1] = r end
    return rows
end
local SHIELD = { "shield", { { 20, X(852, 13631) }, { 30, X(929, 13817) }, { 50, X(1886, 20017) } }, { { 30, X(863, 13689) } } }
local SHIELD_SPIRIT = { "shield", { { 20, X(255, 13485) }, { 30, X(851, 13659) }, { 40, X(907, 13905) }, { 50, X(1890, 20016) } } }
local function Magic(neck, wrist, weapon, ...)
    local rows = {
        { "head", Arcanum(1509), nil, true }, { "neck", neck }, { "back", CLOAK_ARMOR, CLOAK_RESIST, true }, { "chest", CHEST_INT, KIT_SPELL },
        { "wrist", wrist, WRIST_INT }, { "hands", KIT_SPELL, HASTE }, { "legs", KIT_SPELL, Arcanum(1509) }, { "feet", KIT_SPELL, SPEED },
        { "2h", weapon, nil, nil, TFG }, { "1h", weapon, nil, nil, TFG },
    }
    for _, r in ipairs({ ... }) do rows[#rows + 1] = r end
    return rows
end
local function With(list, ...)
    local rows = {}
    for _, r in ipairs(list) do rows[#rows + 1] = r end
    for _, r in ipairs({ ... }) do rows[#rows + 1] = r end
    return rows
end
local CASTER_GEAR = Magic(NECK_SPELL, WRIST_HEAL, REVELATION)
local HEALER_GEAR = Magic(NECK_HEAL, WRIST_HEAL, INSIGHT)
local SHIELD_GEAR = With(HEALER_GEAR, SHIELD_SPIRIT)
local FIGHTER_GEAR = With(STRENGTH_GEAR, TWO, ONE, OFF)
local HUNTER_GEAR = With(AGILITY_GEAR, TWO_CAT, { "ranged", SCOPE })
local ROGUE_GEAR = With(AGILITY_GEAR, ONE, OFF)
local SHIELD_TANK = Tank({ "1h", STRIKING, RECOVERY }, SHIELD)

-- spec = { consumables, enchants }
local SPECS = {
    [11650] = { FIGHTER, With(STRENGTH_GEAR, TWO) }, [11657] = { FIGHTER, FIGHTER_GEAR }, [11670] = { TANK, SHIELD_TANK },
    [11486] = { HEALER, SHIELD_GEAR }, [11541] = { TANK, SHIELD_TANK }, [11559] = { FIGHTER, With(STRENGTH_GEAR, TWO) },
    [11372] = { HUNTER, HUNTER_GEAR }, [11371] = { HUNTER, HUNTER_GEAR }, [11370] = { HUNTER, HUNTER_GEAR },
    [11580] = { ROGUE, ROGUE_GEAR }, [11573] = { ROGUE, ROGUE_GEAR }, [11572] = { ROGUE, ROGUE_GEAR },
    [11608] = { HEALER, HEALER_GEAR }, [11615] = { HEALER, HEALER_GEAR }, [11622] = { SHADOW, CASTER_GEAR },
    [11326] = { NATURE, With(CASTER_GEAR, SHIELD_SPIRIT) }, [11363] = { FIGHTER, FIGHTER_GEAR }, [11362] = { HEALER, SHIELD_GEAR },
    [11582] = { Caster(), CASTER_GEAR }, [11594] = { FIRE, CASTER_GEAR }, [11601] = { FROST, CASTER_GEAR },
    [11629] = { SHADOW, CASTER_GEAR }, [11636] = { SHADOW, CASTER_GEAR }, [11637] = { SHADOW, CASTER_GEAR },
    [11328] = { NATURE, CASTER_GEAR }, [11347] = { CAT, With(AGILITY_GEAR, TWO_CAT) }, [11340] = { HEALER, HEALER_GEAR },
    [S.BEAR] = { TANK, Tank(TWO_CAT) },
}

function L.Supplies(spec, from, to)
    local out, own = {}, SPECS[spec]
    if not own then return out end
    local function Add(list)
        for _, r in ipairs(list) do
            local item, alt, since
            if r then item, alt, since = Pick(r[1], from, to) end
            if item then out[#out + 1] = { item, alt, r[2], r[3], r[4], since } end
        end
    end
    local class = S.ClassOf(spec)
    Add(own[1])
    Add(REAGENTS[class] or {})
    if class == "DRUID" then
        local seed = Pick(SEEDS, from, to)
        if seed then out[#out + 1] = { seed, nil, Tr["Для Возрождения в бою"], "x5" } end
    end
    Add(COMMON)
    return out
end

function L.Enchants(spec, from, to)
    local out = {}
    for _, r in ipairs(SPECS[spec] and SPECS[spec][2] or {}) do
        local best, alt = Pick(r[2], from, to)
        if best then
            local other = r[3] and Pick(r[3], from, to)
            out[#out + 1] = { r[1], best, other or alt, r[4], by = r[5] }
        end
    end
    return out
end
