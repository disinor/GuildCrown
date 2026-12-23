-- GuildCrown roles: is a guild member a tank, a healer or a fighter.
--
-- A role set by hand wins: collection "roles", id = the player, data { r = "T"|"H"|"D" }.
-- Everybody sets their own, ranks with the right "roles" set anyone's. Without one the
-- role is read from the public note, then from the officer note (for those who see it).
-- Classes that only deal damage are fighters whatever the notes say.

local _, ns = ...
local Tr = ns.Tr

local R = { COLL = "roles" }
ns.Roles = R

R.COLORS = { T = { 0.45, 0.65, 1 }, H = { 0.40, 0.95, 0.45 }, D = { 1, 0.45, 0.35 } }

function R.CanSet(name, by)
    by = by or ns.PlayerName()
    return by ~= nil and ns.Roster.IsMember(name) and (by == name or ns.Perms.Can(by, "roles"))
end

ns.Sync.Register(R.COLL, {
    openRelay = true,
    retry = true,
    canWrite = function(author, data, _, id)
        return R.CanSet(id, author) and (data == nil or ns.Statics.ROLE_NAMES[data.r] ~= nil)
    end,
})

---------------------------------------------------------------------------
-- Reading a note
---------------------------------------------------------------------------

local function Words(into, role, text)
    for word in text:gmatch("%S+") do into[word] = role end
    return into
end

-- Whole words only: "против" is not "прот", "ресторан" is not "ресто". Both languages
-- count whatever the client's language is: these are words the players type.
-- "ё" is written "е" here, see Normal().
local PLAIN = {}
Words(PLAIN, "T", [[танк танки танкую танком танчу танчить танковать мт оффтанк офтанк мейнтанк мэйнтанк майнтанк
    tank tanks tanking maintank offtank mt ot]])
Words(PLAIN, "H", [[хил хилл хилы хилер хиллер хилю хилить хилка хилом лекарь лекарем целитель целительница
    heal heals healer healing]])
Words(PLAIN, "D", [[дд ддшник ддшер рдд мдд дпс рдпс мдпс дпсер дамагер дамаг дамажу демедж урон боец бойцом]])
Words(PLAIN, "D", [[мили милик рендж рейндж кастер
    dd rdd mdd dps rdps mdps damage dmg melee ranged caster]])

-- Talent trees count only for their class. Not here on purpose: "ферал" (a bear or a
-- cat), "энч" (enchanting, not enhancement), "миша" (a name).
local SPECS = { WARRIOR = {}, PALADIN = {}, PRIEST = {}, SHAMAN = {}, DRUID = {} }
Words(SPECS.WARRIOR, "T", [[прот прото протвар протовар протвоин протекшн протекшен деф дефф дефвар защита
    prot protection protwar def deff defence defense]])
Words(SPECS.WARRIOR, "D", [[фури фурри фурик фура фьюри фуривар армс арм армсвар неистовство неист оружие
    fury furi arms furywar armswar]])
Words(SPECS.PALADIN, "T", [[прот прото протпал протпала протопал протекшн протекшен деф танкадин защита
    prot protection protpal protpala protpaladin def tankadin]])
Words(SPECS.PALADIN, "H", [[холи холли холик холипал холипала холидин хпал хпала свет
    holy holi hpal hpala holypal holypala holydin holypaladin]])
Words(SPECS.PALADIN, "D", [[ретри ретрик рет ретро ретпал ретпала ретрипал ретрипала ретрибушн рпал воздаяние возмездие
    ret retri retro retpal retpala retripal retribution rpal]])
Words(SPECS.PRIEST, "H", [[холи холли холик холиприст холипри хприст хпри дц дцприст дисц диск дисциплина послушание свет
    holy holi hpriest hpri holypriest dc disc disco discipline discpriest]])
Words(SPECS.PRIEST, "D", [[шп шприст шпри шадоу шадов шэдоу шедоу шадоуприст шадовприст шэдоуприст шедоуприст тьма
    sp shadow shadowpriest spriest]])
Words(SPECS.SHAMAN, "H", [[рест реста ресто рестор рестик ресторация рестшам рестошам рестошаман ршам хилшам исцеление
    rest resto restor restoration restosham restoshaman restsham rsham]])
Words(SPECS.SHAMAN, "D", [[энх энха энханс энхансер энхансмент энхшам анх элем эле элемент элементал элементаль элемшам]])
Words(SPECS.SHAMAN, "D", [[стихии стихия совершенствование
    enh enha enhance enhancer enhancement enhsham anh ele elem elemental elesham elemsham]])
Words(SPECS.DRUID, "T", "медведь медвед мишка бир bear")
Words(SPECS.DRUID, "H", [[рест реста ресто рестор рестик ресторация рестдру рестодру рестодруид рдру дерево древо исцеление
    rest resto restor restoration restodru restodruid restdruid rdru rdruid tree]])
Words(SPECS.DRUID, "D", [[баланс сова совух совушка мункин бумкин кот котик кошка
    balance boomkin boomie moonkin owl cat kitty]])

-- These have no other role.
local FIGHTERS = { MAGE = true, ROGUE = true, WARLOCK = true, HUNTER = true }

local NOT = Words({}, true, "не not no")
local SECOND = Words({}, true, "ос офф оффспек могу иногда изредка редко os off offspec can sometimes")

-- Latin letters that look Cyrillic, typed inside a Russian word: "xприст", "тaнк".
local LOOKALIKE = { a = "а", c = "с", e = "е", o = "о", p = "р", x = "х", y = "у", k = "к", m = "м", t = "т", h = "н", b = "в" }
local function Normal(word)
    if not word:find("[\208\209]") then return word end
    return (word:gsub("[a-z]", LOOKALIKE):gsub("ё", "е"))
end

-- "T" | "H" | "D" or nil: the first role named, a talent tree if none is, the
-- second role ("ос хил") only when there is nothing else.
function R.Parse(note, class)
    local specs = SPECS[class] or {}
    local plain, spec, second, before
    for typed in ns.Lower(note):gmatch("[a-z\208\209][a-z\128-\191\208\209]*") do
        local word = Normal(typed)
        -- "х-прист", "р дру", "h pal": a lone letter belongs to the next word
        if before and (#before == 1 or #before == 2 and before:byte() >= 208) and specs[before .. word] then
            word = before .. word
        end
        local role = PLAIN[word] or specs[word]
        if role and not NOT[before] then
            if SECOND[before] then second = second or role
            elseif PLAIN[word] then plain = plain or role
            else spec = spec or role end
        end
        before = word
    end
    return plain or spec or second
end

-- The list asks again for every row and comparison, so answers are kept.
local parsed, parsedCount = {}, 0
local function FromNote(note, class)
    if note == "" then return nil end
    local key = (class or "") .. "\n" .. note
    if parsed[key] == nil then
        if parsedCount >= 3000 then parsed, parsedCount = {}, 0 end
        parsed[key] = R.Parse(note, class) or false
        parsedCount = parsedCount + 1
    end
    return parsed[key] or nil
end

---------------------------------------------------------------------------
-- The role of a roster member
---------------------------------------------------------------------------

-- The role nobody set: role, "class" | "note" | "officer"; or nil.
function R.Auto(m)
    if FIGHTERS[m.classFile] then return "D", "class" end
    local role = FromNote(m.note, m.classFile)
    if role then return role, "note" end
    if m.officerNote ~= "" and ns.GuildActions.CanViewOfficerNote() then
        role = FromNote(m.officerNote, m.classFile)
        if role then return role, "officer" end
    end
end

-- The role set by hand and who set it, or nil.
function R.Manual(name)
    local d, rec = ns.Sync.Get(R.COLL, name)
    if d then return d.r, rec.a end
end

function R.Get(m)
    local role, by = R.Manual(m.name)
    if role then return role, "set", by end
    return R.Auto(m)
end

-- role = nil: back to the class and the notes.
function R.Set(name, role)
    if role == R.Manual(name) then return true end
    if role then return ns.Sync.Put(R.COLL, name, { r = role }) end
    return ns.Sync.Delete(R.COLL, name)
end

function R.Describe(m)
    local role, from, by = R.Get(m)
    if not role then return Tr["Роль не указана"] end
    return Tr["Роль: "] .. ns.Statics.ROLE_NAMES[role] .. " (" .. (from == "note" and Tr["из заметки"]
        or from == "class" and Tr["по классу"]
        or from == "officer" and Tr["из заметки офицера"]
        or by == m.name and Tr["игрок выбрал сам"] or (Tr["назначил(а) %s"]):format(by)) .. ")"
end
