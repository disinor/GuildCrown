-- GuildCrown supplies: what to buy before a raid, for every class and spec.
--
-- Written by hand in December 2026 from the guides for WoW Forever (wow4evernews.com,
-- rankedboost.com, warcrafttavern.com). Item IDs, what the items do and how long they last
-- were checked with the tables of the client 1.60.1.71619. Nothing of the numbers is
-- written in the texts: the tooltip of the game shows them.
-- Rules of Forever it is built on: one flask at a time; elixirs have no "battle" and
-- "guardian" kinds, but two of the same stat do not add up; all potions share a cooldown of
-- two minutes, the runes have another one.
--
--   S.List(spec, hours) -> { { id, alt = other item or nil, why, need = number or nil, opt, total = in the bags with the substitute,
--     group = a key of S.GROUPS } }
--   spec: a group id of core/Spec.lua, or S.BEAR
--   S.List(spec, hours, from, to): for these levels, from raid/Leveling.lua

local _, ns = ...
local Tr = ns.Tr

local S = {}
ns.Supplies = S

S.BEAR = "bear" -- the bear and the cat are one talent tree
S.HOURS = { 2, 3, 4, 5 }

-- { item, cheaper or other item, what for, minutes one lasts | "x" .. a number for any raid, optional }
local TITANS = { 13510, nil, Tr["Настой: здоровье. Действует и после смерти"], 120 }
local WISDOM = { 13511, nil, Tr["Настой: запас маны. Действует и после смерти"], 120 }
local POWER = { 13512, nil, Tr["Настой: урон заклинаний. Действует и после смерти"], 120 }
local NATURAL = { 274274, nil, Tr["Вместо настоя титанов в Хиджале и Обители: крит"], 120, true }
local OWL = { 250337, 250338, Tr["Интеллект и крит. Крит от второго такого эликсира не добавится"], 60 }
local FIREWATER = { 246948, 12820, Tr["Сила атаки в ближнем бою"], 30 }
local STONE = { 18262, 12404, Tr["Камень на оружие, число для одного оружия"], 30 }
local FRENZY = { 250943, 250942, Tr["Зелье в бою: сила атаки"], 15 }
local MANA = { 13444, 13443, Tr["Зелье в бою: мана"], 15 }
local RUNE = { 12662, 20520, Tr["Мана ценой здоровья, перезаряжается отдельно от зелий"], 15, true }
local WIZARD_OIL = { 20749, 20750, Tr["Масло на оружие: урон заклинаний"], 30 }
local BLAST = { 250937, 250936, Tr["Зелье в бою: урон заклинаний"], 15 }
local ARCANE = { 13454, 9155, Tr["Урон всех заклинаний"], 60 }
local CASTER_FOOD = { 13933, 13935, Tr["Еда: урон заклинаний"], 15 }
local STRENGTH_FOOD = { 20452, 250070, Tr["Еда: сила"], 15 }
local AGILITY_FOOD = { 250072, 250069, Tr["Еда: ловкость"], 15 }
local GRIZZLY = { 250351, 9206, Tr["Сила и крит"], 60 }
local MONGOOSE = { 13452, 9187, Tr["Ловкость и крит"], 60 }
local NATURE = { 250343, nil, Tr["Урон силами природы"], 60 }
local SHADOW = { 9264, nil, Tr["Урон темной магией"], 60 }

local function Join(...)
    local out = {}
    for _, list in ipairs({ ... }) do
        for _, row in ipairs(list) do out[#out + 1] = row end
    end
    return out
end

local TANK = {
    TITANS,
    { 250329, 13445, Tr["Здоровье и броня"], 60 },
    { 13453, nil, Tr["Сила и выносливость"], 60 },
    { 20004, nil, Tr["Восстановление здоровья"], 60, true },
    { 250068, 250081, Tr["Еда: выносливость"], 15 },
    { 13455, nil, Tr["Зелье в бою: броня"], 15 },
}
local RAGE = { { 13442, nil, Tr["Зелье в бою: ярость и сила"], 15, true } }
local STRENGTH = { TITANS, NATURAL, GRIZZLY, FIREWATER, STRENGTH_FOOD, STONE, FRENZY }
local HEALER = {
    WISDOM,
    { 250333, 250332, Tr["Сила исцеления"], 60 },
    { 250341, 20007, Tr["Восстановление маны"], 60 },
    OWL,
    { 249870, 249869, Tr["Чай: сила исцеления. Считается едой"], 15 },
    { 20748, 20747, Tr["Масло на оружие: мана и исцеление"], 30 },
    MANA,
    RUNE,
    { 250949, 250948, Tr["Зелье в бою: сила исцеления"], 15, true },
}
local function Caster(...)
    return Join({ POWER, ARCANE }, { ... }, { OWL, CASTER_FOOD, WIZARD_OIL, BLAST, MANA, RUNE })
end
local ROGUE = {
    TITANS, NATURAL, MONGOOSE, FIREWATER, AGILITY_FOOD,
    { 8928, nil, Tr["Яд на оружие. Варите сами"], 30 },
    { 20844, nil, Tr["Яд на другое оружие. Варите сами"], 30 },
    { 18262, 12404, Tr["Камень на оружие. Проверьте, что он не снимает яд: в гайдах пишут по-разному"], 30, true },
    FRENZY,
}
local HUNTER = {
    TITANS, NATURAL, MONGOOSE, AGILITY_FOOD,
    { 274387, 18042, Tr["Стрелы для лука. Возьмите полный колчан"], nil },
    { 274388, 15997, Tr["Патроны для ружья. Возьмите полный подсумок"], nil },
    FRENZY, MANA,
}

-- For everybody.
local COMMON = {
    { 13446, nil, Tr["Лечебное зелье на крайний случай"], "x5" },
    { 13457, nil, Tr["Для Ониксии: защита от огня"], "x5", true },
    { 14530, 232433, Tr["Бинты"], "x20", true },
}
-- What the spells of the class take.
local REAGENTS = {
    PALADIN = { { 21177, nil, Tr["Для великих благословений"], "x40" }, { 17033, nil, Tr["Для Божественного вмешательства"], "x2", true } },
    PRIEST = { { 17029, nil, Tr["Для молитв на всю группу"], "x20" } },
    MAGE = { { 17020, nil, Tr["Для Чародейской гениальности"], "x20" } },
    DRUID = { { 17026, nil, Tr["Для Дара леса"], "x20" }, { 17038, nil, Tr["Для Возрождения в бою"], "x5" } },
    SHAMAN = { { 17030, nil, Tr["Чтобы воскреснуть самому"], "x5" } },
    ROGUE = { { 5140, nil, Tr["Для Исчезновения"], "x10" } },
    WARLOCK = { { 6265, nil, Tr["Для камней здоровья, камня души и призыва. Соберите заранее"], "x20" } },
}

local PROFILES = {
    [11650] = STRENGTH, [11657] = STRENGTH,             -- Arms, Fury
    [11670] = TANK,                                     -- Protection
    [11486] = HEALER, [11541] = TANK, [11559] = STRENGTH, -- Holy, Protection, Retribution
    [11372] = HUNTER, [11371] = HUNTER, [11370] = HUNTER,
    [11580] = ROGUE, [11573] = ROGUE, [11572] = ROGUE,
    [11608] = HEALER, [11615] = HEALER, [11622] = Caster(SHADOW), -- Discipline, Holy, Shadow
    [11326] = Caster(NATURE), [11363] = STRENGTH, [11362] = HEALER, -- Elemental, Enhancement, Restoration
    [11582] = Caster(),                                 -- Arcane
    [11594] = Caster({ 6373, nil, Tr["Урон огнем"], 60 }),
    [11601] = Caster({ 17708, nil, Tr["Урон магией льда"], 60 }),
    [11629] = Caster(SHADOW), [11636] = Caster(SHADOW), [11637] = Caster(SHADOW),
    [11328] = Caster(NATURE), [11340] = HEALER,         -- Balance, Restoration
    [11347] = { TITANS, NATURAL, GRIZZLY, FIREWATER, AGILITY_FOOD, STONE, FRENZY }, -- cat
    [S.BEAR] = TANK,
}
PROFILES[11650] = Join(STRENGTH, RAGE)
PROFILES[11657] = PROFILES[11650]
PROFILES[11670] = Join(TANK, RAGE)

-- The specs of a class in the order of its talent trees: { { id, name } }.
local ORDER = {
    WARRIOR = { 11650, 11657, 11670 }, PALADIN = { 11486, 11541, 11559 }, HUNTER = { 11372, 11371, 11370 },
    ROGUE = { 11580, 11573, 11572 }, PRIEST = { 11608, 11615, 11622 }, SHAMAN = { 11326, 11363, 11362 },
    MAGE = { 11582, 11594, 11601 }, WARLOCK = { 11629, 11636, 11637 }, DRUID = { 11328, 11347, S.BEAR, 11340 },
}
function S.Specs(class)
    local list = {}
    for i, id in ipairs(ORDER[class] or {}) do
        local name = id == S.BEAR and Tr["Медведь (танк)"] or id == 11347 and Tr["Кошка (урон)"] or ns.Spec.Name(id)
        list[i] = { id = id, name = name }
    end
    return list
end

function S.ClassOf(spec)
    if spec == S.BEAR then return "DRUID" end
    return ns.Spec.TREES[spec] and ns.Spec.TREES[spec][1]
end

-- The player's class and spec; without talents the first spec that fits the role.
local FOR_ROLE = {
    T = { WARRIOR = 11670, PALADIN = 11541, DRUID = S.BEAR },
    H = { PALADIN = 11486, PRIEST = 11615, SHAMAN = 11362, DRUID = 11340 },
}
function S.Own()
    local class = select(2, UnitClass("player"))
    if not ORDER[class] then return nil end
    local me = ns.Roster.Get(ns.PlayerName())
    local role = me and ns.Roles.Get(me)
    local spec = ns.Spec.Own()
    if spec == 11347 and role == "T" then return class, S.BEAR end
    if spec and S.ClassOf(spec) == class then return class, spec end
    return class, FOR_ROLE[role] and FOR_ROLE[role][class] or ORDER[class][1]
end

-- The recipes of the items here and in raid/EnchantPicks.lua and raid/Leveling.lua, from the client tables:
-- [skill line] = { [item] = recipe }. What is not here is bought, found or made by its own class.
local RECIPES = {
    [129] = { -- First Aid
        [929] = 1244433, [1710] = 1244434, [3928] = 1244435, [6451] = 7929, [8545] = 10841,
        [13446] = 1244436, [14530] = 18630, [232433] = 470349,
    },
    [164] = { -- Blacksmithing
        [2871] = 2674, [6043] = 7222, [7964] = 9918, [11608] = 15292, [12404] = 16641,
        [18262] = 22757,
    },
    [165] = { -- Leatherworking
        [4265] = 3780, [8173] = 10487, [15564] = 19058, [252436] = 1255124, [252437] = 1255123,
        [252452] = 1255096, [252453] = 1255095, [252462] = 1255074, [252463] = 1255073, [252487] = 1254966,
        [252488] = 1254965, [279258] = 1306532,
    },
    [171] = { -- Alchemy
        [3385] = 3173, [3388] = 3176, [3389] = 3177, [3390] = 2333, [3391] = 3188,
        [3825] = 3450, [3826] = 3451, [3827] = 3452, [4623] = 4942, [6149] = 11448,
        [6373] = 7845, [8949] = 11449, [8951] = 11450, [9155] = 11461, [9179] = 11465,
        [9187] = 11467, [9206] = 11472, [9264] = 11476, [13442] = 17552, [13443] = 17553,
        [13444] = 17580, [13445] = 17554, [13452] = 17571, [13453] = 17557, [13454] = 17573,
        [13455] = 17570, [13457] = 17574, [13510] = 17635, [13511] = 17636, [13512] = 17637,
        [17708] = 21923, [20004] = 24368, [20007] = 24365, [246948] = 1244421, [250329] = 1250778,
        [250330] = 1250779, [250331] = 1250780, [250332] = 1250781, [250333] = 1250782, [250334] = 1250783,
        [250335] = 1250784, [250337] = 1250786, [250338] = 1250787, [250339] = 1250788, [250340] = 1250789,
        [250341] = 1250790, [250342] = 1250791, [250343] = 1250792, [250351] = 1250800, [250353] = 1250801,
        [250933] = 1251730, [250934] = 1251731, [250935] = 1251732, [250936] = 1251733, [250937] = 1251734,
        [250939] = 1251736, [250940] = 1251737, [250941] = 1251738, [250942] = 1251739, [250943] = 1251740,
        [250945] = 1251742, [250946] = 1251743, [250947] = 1251744, [250948] = 1251745, [250949] = 1251747,
        [274274] = 1293560,
    },
    [185] = { -- Cooking
        [1017] = 2549, [2685] = 2548, [3665] = 3376, [3728] = 3399, [12212] = 15861,
        [12215] = 15910, [12218] = 15933, [13931] = 18243, [13933] = 18245, [13935] = 18247,
        [20452] = 24801, [21072] = 25704, [249867] = 1249959, [249868] = 1249960, [249869] = 1249961,
        [249870] = 1249962, [250065] = 1250142, [250068] = 1250145, [250069] = 1250146, [250070] = 1250147,
        [250072] = 1250149, [250074] = 1250151, [250081] = 1250158, [274971] = 1295805,
    },
    [202] = { -- Engineering
        [4407] = 3979, [10546] = 12597, [10548] = 12620, [15997] = 19800, [18283] = 22793,
        [274387] = 1293849, [274388] = 1293850, [279272] = 1306546,
    },
    [333] = { -- Enchanting
        [20744] = 25124, [20745] = 25125, [20746] = 25126, [20747] = 25127, [20748] = 25130,
        [20749] = 25129, [20750] = 25128,
    },
}
-- recipe, skill line; nil when nobody makes it by a profession.
function S.Recipe(item)
    for skill, list in pairs(RECIPES) do
        if list[item] then return list[item], skill end
    end
end

-- Oils are used up by charges: this many in a new one (ItemEffect of the client).
local CHARGES = { [20744] = 5, [20745] = 5, [20746] = 5, [20747] = 5, [20748] = 5, [20749] = 5, [20750] = 5 }

-- How many uses are in the bags; nil when the client does not tell.
function S.Have(item)
    local get = C_Item and C_Item.GetItemCount or GetItemCount
    if not get or not item then return nil end
    local ok, n = pcall(get, item, false, CHARGES[item] ~= nil)
    if ok and type(n) == "number" and not (issecretvalue and issecretvalue(n)) then return n end
end

-- The sections of the list in their order, and what goes together.
S.GROUPS = {
    { "flask", Tr["Настои"], Tr["действует только один, эликсирам не мешает"] }, { "elixir", Tr["Эликсиры"], Tr["можно несколько сразу, если усиливают разное"] }, { "food", Tr["Еда"], Tr["действует только одна"] }, { "weapon", Tr["На оружие"] },
    { "ammo", Tr["Боеприпасы"] }, { "potion", Tr["Зелья в бою"], Tr["у зелий общая перезарядка, у рун отдельная"] }, { "spell", Tr["Для заклинаний"] }, { "other", Tr["Прочее"] },
}
-- What data/Consumables does not know the kind of.
local KINDS = {}
for kind, ids in pairs({
    weapon = { 20744, 20745, 20746, 20747, 20748, 20749, 20750, 2871, 7964, 12404, 18262, -- oils, stones
        6947, 6949, 6950, 8926, 8927, 8928, 2892, 2893, 8984, 8985, 20844 }, -- poisons
    ammo = { 2515, 3030, 11285, 18042, 274387, 2519, 3033, 11284, 15997, 274388 },
    potion = { 12662, 20520 }, -- runes
    spell = { 5140, 6265, 17020, 17021, 17026, 17028, 17029, 17030, 17033, 17034, 17035, 17036, 17037, 17038, 21177 },
}) do
    for _, id in ipairs(ids) do KINDS[id] = kind end
end
function S.Group(item)
    local c = ns.Data.Consumable(item)
    return KINDS[item] or c and c.kind or "other"
end

function S.List(spec, hours, from, to)
    local profile = PROFILES[spec]
    if not profile then return {} end
    local out = {}
    local rows = from and ns.Leveling.Supplies(spec, from, to) or Join(profile, REAGENTS[S.ClassOf(spec)] or {}, COMMON)
    for _, r in ipairs(rows) do
        local lasts, need = r[4], nil
        if type(lasts) == "number" then need = math.ceil(hours * 60 / lasts)
        elseif lasts then need = tonumber(lasts:sub(2)) end
        local have, haveAlt, charges = S.Have(r[1]), S.Have(r[2]), CHARGES[r[1]]
        local total = have and have + (haveAlt or 0)
        if charges then
            -- Whole items are shown; one begun counts when the uses left are enough.
            local enough = total and total >= need
            need = math.ceil(need / charges)
            if total then total = enough and math.max(need, math.floor(total / charges)) or math.min(need - 1, math.floor(total / charges)) end
        end
        out[#out + 1] = { id = r[1], alt = r[2], why = r[3], need = need, opt = r[5] or false, since = r[6], total = total,
            group = S.Group(r[1]) }
    end
    return out
end
