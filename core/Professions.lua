-- GuildCrown: who has which profession and which recipes.
--
-- Sync collection "prof", id "<name>|<skill line>", written only by that player:
--   { r = skill, m = its maximum, l = recipes, k = link }
-- l: the recipe (spell) ids, sorted, each as the difference from the one before in
-- base 36, separated by blanks. Missing until the player has opened the window of the
-- profession once: the game lists recipes only there.
-- k: the game's own link to that window without its colours, "trade:<guid>:<spell>:<skill>".
--
-- Members without the addon: the guild list of the game knows their two main
-- professions and the skill, not the recipes.

local _, ns = ...
local Tr = ns.Tr

local P = {}
ns.Professions = P

P.COLL = "prof"
local RANK_GAP = 15 * 60  -- a changed skill alone is told at most this often
local CLUB_GAP = 30
local OPEN_WAIT = 3
local MAX_LIST = 6000

-- Skill lines in the order of the list; craft = has recipes.
P.SKILLS = {
    { id = 171, name = Tr["Алхимия"], icon = "Trade_Alchemy", craft = true },
    { id = 164, name = Tr["Кузнечное дело"], icon = "Trade_BlackSmithing", craft = true },
    { id = 333, name = Tr["Наложение чар"], icon = "Trade_Engraving", craft = true },
    { id = 202, name = Tr["Инженерное дело"], icon = "Trade_Engineering", craft = true },
    { id = 165, name = Tr["Кожевничество"], icon = "INV_Misc_ArmorKit_17", craft = true },
    { id = 197, name = Tr["Портняжное дело"], icon = "Trade_Tailoring", craft = true },
    { id = 186, name = Tr["Горное дело"], icon = "Trade_Mining", craft = true },
    { id = 182, name = Tr["Травничество"], icon = "Spell_Nature_NatureTouchGrow" },
    { id = 393, name = Tr["Снятие шкур"], icon = "INV_Misc_Pelt_Wolf_01" },
    { id = 185, name = Tr["Кулинария"], icon = "INV_Misc_Food_15", craft = true },
    { id = 129, name = Tr["Первая помощь"], icon = "Spell_Holy_SealOfSacrifice", craft = true },
    { id = 356, name = Tr["Рыбная ловля"], icon = "Trade_Fishing" },
}
P.BY_ID = {}
for i, s in ipairs(P.SKILLS) do
    s.order, s.icon = i, "Interface\\Icons\\" .. s.icon
    P.BY_ID[s.id] = s
end

-- The answer of a game function that may be missing, refuse or hide its value.
local function Ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(a)) then return nil end
    return a
end

local function Number(v)
    if (issecretvalue and issecretvalue(v)) or type(v) ~= "number" then return nil end
    return v
end

---------------------------------------------------------------------------
-- The list of recipes as text
---------------------------------------------------------------------------

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

local function Base36(n)
    local s = ""
    repeat
        local d = n % 36
        s = DIGITS:sub(d + 1, d + 1) .. s
        n = (n - d) / 36
    until n <= 0
    return s
end

-- set: { [recipe id] = true }
function P.Encode(set)
    local ids, out, last = {}, {}, 0
    for id in pairs(set) do ids[#ids + 1] = id end
    table.sort(ids)
    for i, id in ipairs(ids) do out[i], last = Base36(id - last), id end
    return table.concat(out, " ")
end

local decoded = setmetatable({}, { __mode = "v" })

-- The ids, sorted. The same table for the same text: do not change it.
function P.Decode(text)
    if not text then return nil end
    local ids = decoded[text]
    if not ids then
        ids = {}
        local last = 0
        for part in text:gmatch("%w+") do
            last = last + (tonumber(part, 36) or 0)
            ids[#ids + 1] = last
        end
        decoded[text] = ids
    end
    return ids
end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------

local LINK = "^trade:[%w%-]+:%d+:%d+$"

local function Valid(d)
    local function Level(v) return type(v) == "number" and v >= 0 and v <= 1000 end
    return type(d) == "table" and Level(d.r) and Level(d.m)
        and (d.l == nil or (type(d.l) == "string" and #d.l <= MAX_LIST and d.l:find("^[0-9a-z ]*$") ~= nil))
        and (d.k == nil or (type(d.k) == "string" and #d.k <= 120 and d.k:find(LINK) ~= nil))
end

ns.Sync.Register(P.COLL, {
    openRelay = true,
    canWrite = function(author, data, _, id)
        if type(id) ~= "string" or not ns.Roster.IsMember(author) then return false end
        local name, skill = id:match("^(.+)|(%d+)$")
        return name == author and P.BY_ID[tonumber(skill)] ~= nil and (data == nil or Valid(data))
    end,
})

local function IdOf(name, skill) return name .. "|" .. skill end

-- Keeps what is known of the player's own profession and tells the guild if it is news.
-- recipes: { [id] = true } or nil: not read now.
local function Save(skill, rank, max, recipes, link)
    local me = ns.PlayerName()
    if not me or not ns.Roster.IsMember(me) then return end
    local id = IdOf(me, skill)
    local old, rec = ns.Sync.Get(P.COLL, id)
    rank, max = rank or old and old.r or 0, max or old and old.m or 0
    local list = old and old.l
    if recipes then
        -- The game may give a part of the list while it loads. A lower skill: learned anew.
        if old and rank >= old.r then
            for _, r in ipairs(P.Decode(old.l) or {}) do recipes[r] = true end
        end
        if next(recipes) then list = P.Encode(recipes) end
    elseif old and rank < old.r then
        list = nil
    end
    link = link or old and old.k
    if old and list == old.l and link == old.k and max == old.m
        and (rank == old.r or ns.Now() - rec.v / 1000 < RANK_GAP) then return end
    ns.Sync.Put(P.COLL, id, { r = rank, m = max, l = list, k = link })
end

---------------------------------------------------------------------------
-- The player's own professions
---------------------------------------------------------------------------

local function ReadSkills()
    local found = {}
    local function Add(skill, rank, max)
        skill, rank, max = Number(skill), Number(rank), Number(max)
        if skill and P.BY_ID[skill] and rank and rank > 0 and not found[skill] then
            found[skill] = { r = rank, m = max or rank }
        end
    end
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
        for _, s in ipairs(P.SKILLS) do
            local info = Ask(C_SkillInfo.GetSkillLineInfoByID, s.id)
            if type(info) == "table" then Add(s.id, info.rank, info.maxRank) end
        end
    end
    if GetProfessions and GetProfessionInfo then
        local slots = { GetProfessions() }
        for i = 1, 8 do
            if slots[i] then
                local ok, _, _, rank, max, _, _, skill = pcall(GetProfessionInfo, slots[i])
                if ok then Add(skill, rank, max) end
            end
        end
    end
    return found
end

local missing = {} -- [skill] = since when an earlier profession is not there

function P.ReadOwn()
    local me = ns.PlayerName()
    if not me or not ns.Roster.loaded then return end
    local found = ReadSkills()
    if not next(found) then return end -- the game has not answered yet
    for skill, s in pairs(found) do
        missing[skill] = nil
        Save(skill, s.r, s.m)
    end
    for _, s in ipairs(P.SKILLS) do
        if not found[s.id] and ns.Sync.Get(P.COLL, IdOf(me, s.id)) then
            missing[s.id] = missing[s.id] or ns.Now()
            if ns.Now() - missing[s.id] >= 60 then
                missing[s.id] = nil
                ns.Sync.Delete(P.COLL, IdOf(me, s.id))
            end
        end
    end
end

-- The skill line a recipe belongs to, or nil.
local function SkillOfRecipe(id)
    local info = Ask(C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoByRecipeID, id)
    if type(info) ~= "table" then return nil end
    return P.BY_ID[info.parentProfessionID] and info.parentProfessionID
        or P.BY_ID[info.professionID] and info.professionID or nil
end

---------------------------------------------------------------------------
-- Groups of recipes, as in the profession window. The game is sure to tell them only
-- for the profession whose window is open (anybody's), so they are kept:
-- GuildCrownSync.recipeGroups = { loc, r = { [recipe] = group }, g = { [group] = { name, order } } }
---------------------------------------------------------------------------

local function Groups()
    if type(GuildCrownSync) ~= "table" then GuildCrownSync = {} end
    local g, loc = GuildCrownSync.recipeGroups, GetLocale()
    if type(g) ~= "table" or g.loc ~= loc then
        g = { loc = loc, r = {}, g = {} }
        GuildCrownSync.recipeGroups = g
    end
    return g
end

local function KeepGroup(id, info)
    local T, kept = C_TradeSkillUI, Groups()
    local group = type(info) == "table" and Number(info.categoryID)
    if not group then return end
    if not kept.g[group] then
        local c = Ask(T.GetCategoryInfo, group)
        if type(c) ~= "table" or type(c.name) ~= "string" or c.name == "" then return end
        local parent = c.parentCategoryID and Ask(T.GetCategoryInfo, c.parentCategoryID)
        local own = Number(c.uiOrder) or 0
        kept.g[group] = { c.name, type(parent) == "table" and (Number(parent.uiOrder) or 0) * 1000 + own or own * 1000 }
    end
    kept.r[id] = group
end

local function LearnGroups()
    local T = C_TradeSkillUI
    if not T or not T.GetAllRecipeIDs or not T.GetCategoryInfo then return end
    local kept = Groups()
    for _, id in ipairs(Ask(T.GetAllRecipeIDs) or {}) do
        if not kept.r[id] then KeepGroup(id, Ask(T.GetRecipeInfo, id)) end
    end
end

-- Reads the profession window when it shows the player's own profession.
function P.ReadWindow()
    local T = C_TradeSkillUI
    if not T or not T.GetAllRecipeIDs or not T.GetRecipeInfo or not ns.Roster.loaded then return end
    if Ask(T.IsTradeSkillLinked) or Ask(T.IsTradeSkillGuild) or Ask(T.IsTradeSkillGuildMember) or Ask(T.IsNPCCrafting) then return end
    if T.IsTradeSkillReady and not Ask(T.IsTradeSkillReady) then return end
    local base = Ask(T.GetBaseProfessionInfo)
    local skill = type(base) == "table" and (P.BY_ID[base.professionID] and base.professionID
        or P.BY_ID[base.parentProfessionID] and base.parentProfessionID)
    if not skill then return end
    local recipes = {}
    for _, id in ipairs(Ask(T.GetAllRecipeIDs) or {}) do
        local info = Ask(T.GetRecipeInfo, id)
        if type(info) == "table" and info.learned and not info.isDummyRecipe and not info.isGatheringRecipe
            and not info.isRecraft and (SkillOfRecipe(id) or skill) == skill then
            recipes[id] = true
        end
    end
    local link = Ask(T.GetTradeSkillListLink)
    link = type(link) == "string" and link:match("|H(trade:[^|]+)|h")
    if link and not link:find(LINK) then link = nil end
    local mine = ReadSkills()[skill]
    if not mine then return end
    Save(skill, mine.r, mine.m, recipes, link or nil)
end

-- Many events come in a row: wait for the last one.
local function Soon(fn, delay)
    local waiting
    return function()
        if waiting then return end
        waiting = true
        C_Timer.After(delay, function()
            waiting = false
            fn()
        end)
    end
end

local readOwn, readWindow = Soon(P.ReadOwn, 3), Soon(function()
    LearnGroups()
    P.ReadWindow()
    ns.Fire("RECIPE_GROUPS")
end, 1)
ns.On("SKILL_LINES_CHANGED", readOwn)
ns.On("NEW_RECIPE_LEARNED", function(id)
    local skill = Number(id) and SkillOfRecipe(id)
    local old = skill and ns.Sync.Get(P.COLL, IdOf(ns.PlayerName() or "", skill))
    -- Without a list the whole window is needed: one recipe would look like all of them.
    if old and old.l then Save(skill, old.r, old.m, { [id] = true }) end
end)

local started = false
ns.Listen("ROSTER", function()
    if not ns.Roster.loaded then return end
    ns.Sync.Forget(P.COLL, function(id) return not ns.Roster.IsMember(id:match("^(.+)|") or "") end)
    if started then return end
    started = true
    -- After the others have sent what they have; then a skill that was waiting its turn.
    C_Timer.After(20, function()
        P.ReadOwn()
        C_Timer.NewTicker(300, P.ReadOwn)
    end)
end)

---------------------------------------------------------------------------
-- Everybody's professions
---------------------------------------------------------------------------

local club, clubAt = {}, nil -- [guid] = { [skill] = rank }

local function ReadClub()
    if clubAt and ns.Now() - clubAt < CLUB_GAP then return end
    clubAt = ns.Now()
    local id = C_Club and Ask(C_Club.GetGuildClubId)
    local members = id and Ask(C_Club.GetClubMembers, id)
    if type(members) ~= "table" then return end
    club = {}
    for _, member in ipairs(members) do
        local info = Ask(C_Club.GetMemberInfo, id, member)
        local guid = type(info) == "table" and info.guid
        if guid and not (issecretvalue and issecretvalue(guid)) then
            for _, key in ipairs({ "profession1", "profession2" }) do
                local skill, rank = Number(info[key .. "ID"]), Number(info[key .. "Rank"])
                if skill and P.BY_ID[skill] then
                    club[guid] = club[guid] or {}
                    club[guid][skill] = rank or 0
                end
            end
        end
    end
end

-- { { name, m = roster member, skill = P.SKILLS entry, r, max, ids = recipes or nil, link } }
function P.List()
    ReadClub()
    local rows, has = {}, {}
    for id, d in ns.Sync.Each(P.COLL) do
        local name, skill = id:match("^(.+)|(%d+)$")
        local m, s = ns.Roster.Get(name), P.BY_ID[tonumber(skill)]
        if m and s then
            has[name] = true
            rows[#rows + 1] = { name = name, m = m, skill = s, r = d.r, max = d.m, ids = P.Decode(d.l), link = d.k }
        end
    end
    for _, m in ipairs(ns.Roster.list) do
        if not has[m.name] and m.guid then -- the player's own copy knows better
            for skill, rank in pairs(club[m.guid] or {}) do
                rows[#rows + 1] = { name = m.name, m = m, skill = P.BY_ID[skill], r = rank }
            end
        end
    end
    return rows
end

---------------------------------------------------------------------------
-- Recipes
---------------------------------------------------------------------------

local names, details = {}, {}

function P.RecipeName(id)
    local name = names[id]
    if name then return name end
    name = Ask(C_Spell and C_Spell.GetSpellName, id) or Ask(GetSpellInfo, id)
    if type(name) ~= "string" or name == "" then
        local info = Ask(C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo, id)
        name = type(info) == "table" and info.name
    end
    if type(name) ~= "string" or name == "" then return ("#%d"):format(id) end
    names[id] = name
    return name
end

local lowered = {}
function P.Matches(id, needle)
    local low = lowered[id]
    if not low then
        low = ns.Lower(P.RecipeName(id))
        if names[id] then lowered[id] = low end
    end
    return low:find(needle, 1, true) ~= nil
end

function P.ItemIcon(item)
    return Ask(C_Item and C_Item.GetItemIconByID, item) or Ask(GetItemIcon, item) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- item (made by it, or nil), icon, reagents { { item, count } }
function P.Recipe(id)
    local d = details[id]
    if d then return d end
    local s = Ask(C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic, id, false)
    d = { reagents = {} }
    if type(s) == "table" then
        d.item = Number(s.outputItemID)
        local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
        for _, slot in ipairs(s.reagentSlotSchematics or {}) do
            local r = slot.reagents and slot.reagents[1]
            if r and r.itemID and (basic == nil or slot.reagentType == basic) and (slot.quantityRequired or 0) > 0 then
                d.reagents[#d.reagents + 1] = { r.itemID, slot.quantityRequired }
            end
        end
    end
    d.icon = d.item and P.ItemIcon(d.item) or Ask(C_Spell and C_Spell.GetSpellTexture, id)
        or type(s) == "table" and s.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
    if type(s) == "table" then details[id] = d end
    return d
end

local function GetInfo(item)
    return ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(item)
end

-- name, link of an item; nil while the game loads it.
function P.Item(item)
    local ok, name, link = pcall(GetInfo, item)
    if ok and name then return name, link end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, item) end
end

-- What to put into the chat or the auction search for a recipe.
function P.RecipeLink(id)
    local item = P.Recipe(id).item
    if item then return (select(2, P.Item(item))) end
    local link = Ask(C_TradeSkillUI and C_TradeSkillUI.GetRecipeLink, id)
    return type(link) == "string" and link or nil
end

-- key, name, order. Not known from the profession window: by what the recipe makes.
function P.Group(id)
    local kept = Groups()
    if not kept.r[id] and C_TradeSkillUI and C_TradeSkillUI.GetCategoryInfo then
        KeepGroup(id, Ask(C_TradeSkillUI.GetRecipeInfo, id))
    end
    local group = kept.r[id]
    if group and kept.g[group] then return group, kept.g[group][1], kept.g[group][2] end
    local item, name = P.Recipe(id).item, nil
    if item then
        local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        local ok, _, class, sub, slot, _, classID = pcall(get, item)
        if ok then
            name = classID == 4 and slot and slot ~= "" and _G[slot] or sub ~= "" and sub or class
        end
    else
        name = P.RecipeName(id):match("^(.-) %- ") -- "Enchant Cloak - ..."
    end
    if type(name) ~= "string" or name == "" then return "?", Tr["Прочее"], 2e9 end
    return name, name, 1e9
end

---------------------------------------------------------------------------
-- The auction house: the reagents through Auctionator's own interface for addons
---------------------------------------------------------------------------

function P.AuctionOpen()
    return ((AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())) and true or false
end

local function Search()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    return api and api.MultiSearchAdvanced
end

function P.CanSearch() return P.AuctionOpen() and Search() ~= nil end

-- Bound on pickup, quest items: never on the auction house.
local BOUND = { [1] = true, [4] = true }

-- Looks for the reagents of `times` pieces. done(ok, reason)
function P.SearchReagents(id, times, done, attempt)
    if not P.CanSearch() then return done(false, Tr["Откройте аукцион (нужен аддон Auctionator)."]) end
    local terms, loading = {}, false
    for _, r in ipairs(P.Recipe(id).reagents) do
        local name = P.Item(r[1])
        if not name then
            loading = true
        elseif not BOUND[select(14, GetInfo(r[1])) or 0] then
            terms[#terms + 1] = { searchString = name, isExact = true, quantity = r[2] * times }
        end
    end
    attempt = attempt or 1
    if loading and attempt < 8 then
        C_Timer.After(0.3, function() P.SearchReagents(id, times, done, attempt + 1) end)
        return
    end
    if loading then return done(false, Tr["Предметы ещё загружаются, попробуйте ещё раз."]) end
    if #terms == 0 then return done(false, Tr["Этих реагентов на аукционе не бывает."]) end
    local ok = pcall(Search(), "GuildCrown", terms)
    done(ok, not ok and Tr["Auctionator не смог начать поиск."] or nil)
end

---------------------------------------------------------------------------
-- The game's window of somebody's profession
---------------------------------------------------------------------------

local opening -- the request the game has not answered yet

local function Opened()
    opening = nil
    readWindow()
end
ns.On("TRADE_SKILL_SHOW", Opened)
ns.On("TRADE_SKILL_DATA_SOURCE_CHANGED", Opened)
ns.On("TRADE_SKILL_LIST_UPDATE", readWindow)

-- The ways to ask, best first: the link, then the guild's list of the game.
local function Ways(row)
    local ways, guid = {}, row.m.guid
    if ns.IsMe(row.name) then
        if C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill then
            ways[1] = function() C_TradeSkillUI.OpenTradeSkill(row.skill.id) end
        end
        return ways
    end
    -- The link came from another copy: it may lead only to that player.
    if row.link and SetItemRef and guid and row.link:match("^trade:([^:]+)") == guid then
        ways[#ways + 1] = function() SetItemRef(row.link, "[" .. row.skill.name .. "]", "LeftButton") end
    end
    if guid and C_GuildInfo and C_GuildInfo.QueryGuildMemberRecipes then
        ways[#ways + 1] = function() C_GuildInfo.QueryGuildMemberRecipes(guid, row.skill.id) end
    end
    return ways
end

-- The game shows the window only of players who are online (checked in game).
local function Offline(row) return not row.m.online and not ns.IsMe(row.name) end

-- true, or false and why not.
function P.CanOpen(row)
    if not row.skill.craft then return false, Tr["У этой профессии нет рецептов."] end
    if Offline(row) then return false, Tr["Игрок не в сети: игра показывает это окно только у тех, кто в сети."] end
    if #Ways(row) == 0 then return false, Tr["Игра не даёт открыть это окно."] end
    return true
end

-- onFail(): the game did not open the window. Returns true or false, reason.
function P.OpenWindow(row, onFail)
    if InCombatLockdown and InCombatLockdown() then return false, Tr["В бою окно профессии не открыть."] end
    local can, why = P.CanOpen(row)
    if not can then return false, why end
    local ways = Ways(row)
    local request = {}
    opening = request
    local function Try(i)
        if opening ~= request then return end
        if not ways[i] then
            opening = nil
            return onFail()
        end
        if not pcall(ways[i]) then return Try(i + 1) end
        C_Timer.After(OPEN_WAIT, function() Try(i + 1) end)
    end
    Try(1)
    return true
end
