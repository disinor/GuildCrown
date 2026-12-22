-- GuildCrown: language of the addon. Texts are written in Russian in the code
-- as keys of ns.Tr; locale/en.lua gives the English ones. Without a translation the
-- Russian text is shown. Must load before every other file: many tables with
-- texts are built while the files load.

local _, ns = ...

-- The player's choice ("ru" / "en") is known this early thanks to
-- "LoadSavedVariablesFirst" in the .toc; nil means "same as the game client".
local saved = type(GuildCrownSync) == "table" and GuildCrownSync.lang or nil
if saved ~= "ru" and saved ~= "en" then saved = nil end

ns.LOCALE = saved or (GetLocale() == "ruRU" and "ru" or "en")
ns.Tr = setmetatable({}, { __index = function(_, text) return text end })

-- A word that needs another translation in this place.
function ns.TrC(text, context)
    return rawget(ns.Tr, text .. "@" .. context) or ns.Tr[text]
end

function ns.LanguageChoice()
    local lang = type(GuildCrownSync) == "table" and GuildCrownSync.lang
    return (lang == "ru" or lang == "en") and lang or "auto"
end

-- "auto", "ru" or "en"; works after a reload.
function ns.SetLanguage(lang)
    if type(GuildCrownSync) ~= "table" then GuildCrownSync = {} end
    GuildCrownSync.lang = (lang == "ru" or lang == "en") and lang or nil
end
