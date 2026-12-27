-- GuildCrown core: shared namespace, event dispatch, internal messages, helpers.

local addonName, ns = ...
local Tr = ns.Tr

local GetMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.VERSION = GetMetadata and GetMetadata(addonName, "Version") or "0"
ns.Pages = ns.Pages or {}

---------------------------------------------------------------------------
-- Game events: ns.On("EVENT", fn)
---------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

local function SafeCall(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then geterrorhandler()(err) end
end

function ns.On(event, fn)
    local list = eventHandlers[event]
    if not list then
        list = {}
        eventHandlers[event] = list
        eventFrame:RegisterEvent(event)
    end
    list[#list + 1] = fn
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(eventHandlers[event]) do SafeCall(fn, ...) end
end)

---------------------------------------------------------------------------
-- Internal messages: ns.Listen("NAME", fn), ns.Fire("NAME", ...)
---------------------------------------------------------------------------

local listeners = {}

function ns.Listen(message, fn)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], fn)
end

function ns.Fire(message, ...)
    local list = listeners[message]
    if not list then return end
    for _, fn in ipairs(list) do SafeCall(fn, ...) end
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

function ns.Print(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffcc44GuildCrown:|r " .. tostring(text))
end

-- An old client may load saved settings after the files: then the choice is not
-- known in time and the game's language stays.
ns.On("PLAYER_LOGIN", function()
    local lang = ns.LanguageChoice()
    if lang ~= "auto" and lang ~= ns.LOCALE then
        ns.Print(ns.Tr["игра не дала применить выбранный язык, действует язык клиента."])
    end
end)

function ns.Now()
    return GetServerTime()
end

-- Character name without realm. Guild members share one realm here, so the
-- short name is the key everywhere (roster, sync records, comm senders).
-- Lower case that also knows Cyrillic (string.lower changes only ASCII).
function ns.Lower(text)
    text = tostring(text or ""):lower()
    text = text:gsub("\208([\144-\175])", function(c)
        local b = c:byte()
        if b < 160 then return "\208" .. string.char(b + 32) end -- А-П -> а-п
        return "\209" .. string.char(b - 32)                     -- Р-Я -> р-я
    end)
    return (text:gsub("\208\129", "\209\145"))                   -- Ё -> ё
end

-- Chat lines: the game takes at most 255 bytes and silently drops a line with
-- a broken UTF-8 letter or a cut item link. Where a line of `text` may end
-- (at most `limit` bytes), never inside a letter or a |H...|h...|h link.
local CHAT_LIMIT = 255

local function CutPoint(text, limit)
    if #text <= limit then return #text end
    local cut = limit
    while cut > 0 do
        local b = text:byte(cut + 1)
        if not b or b < 128 or b >= 192 then break end
        cut = cut - 1
    end
    local from = 1
    while true do
        local a, b = text:find("|H.-|h.-|h", from)
        if not a or a > cut then break end
        -- the colour code before the link and |r after it belong to it
        local s = text:sub(a - 10, a - 1):match("^|c%x%x%x%x%x%x%x%x$") and a - 10 or a
        local e = text:sub(b + 1, b + 2) == "|r" and b + 2 or b
        if e > cut then cut = s - 1 break end
        from = e + 1
    end
    return cut
end

function ns.FitChat(text, limit)
    text = tostring(text or "")
    local cut = CutPoint(text, limit or CHAT_LIMIT)
    if cut >= #text then return text end
    return (text:sub(1, cut):gsub("%s+$", ""))
end

-- Splits text into chat lines of at most `limit` bytes, at spaces where it can;
-- at most `maxLines` lines (the rest is dropped).
function ns.SplitChat(text, maxLines, limit)
    limit = limit or CHAT_LIMIT
    local lines, rest = {}, tostring(text or ""):gsub("^%s+", "")
    while rest ~= "" and #lines < (maxLines or 10) do
        local cut = CutPoint(rest, limit)
        if cut < #rest then
            local space = rest:sub(1, cut + 1):match("^.*()%s")
            if space and space > limit / 2 then cut = space - 1 end
        end
        if cut <= 0 then break end
        local line = rest:sub(1, cut):gsub("%s+$", "")
        if line ~= "" then lines[#lines + 1] = line end
        rest = rest:sub(cut + 1):gsub("^%s+", "")
    end
    return lines
end

-- A match pattern from a text of the game with %s in it: finds what stands there.
-- "|Hplayer:%s|h[%s]|h has come online." -> a pattern
function ns.LinePattern(text)
    if type(text) ~= "string" or not text:find("%%") then return nil end
    text = text:gsub("%%%d%$s", "%%s"):gsub("(%p)", "%%%1"):gsub("%%%%s", "(.+)")
    return "^" .. text .. "$"
end

function ns.ShortName(name)
    if type(name) ~= "string" then return nil end
    local short = name:match("^([^%-]+)")
    return short and short ~= "" and short or nil
end

-- The player's name as the guild roster and addon messages write it (with the
-- surname on servers that have one); the bare first name before the roster loads.
function ns.PlayerName()
    return (ns.Roster and ns.Roster.selfName) or ns.ShortName(UnitName("player"))
end

-- Is this roster/addon-message name the player? Also true for "First Surname"
-- when only the first name is known yet.
function ns.IsMe(name)
    name = ns.ShortName(name)
    if not name then return false end
    if name == ns.PlayerName() then return true end
    local first = UnitName("player")
    -- The surname is known: another one with the same first name is not the player.
    if ns.Roster and ns.Roster.selfName then return name == first end
    return type(first) == "string" and first ~= ""
        and (name == first or name:sub(1, #first + 1) == first .. " ")
end

function ns.RealmName()
    local realm = GetRealmName and GetRealmName()
    if type(realm) ~= "string" or realm == "" then
        realm = GetNormalizedRealmName and GetNormalizedRealmName()
    end
    if type(realm) == "string" and realm ~= "" then return realm end
end

function ns.GuildName()
    if not IsInGuild() then return nil end
    local name = GetGuildInfo("player")
    if type(name) == "string" and name ~= "" then return name end
end

-- Key for data that belongs to one guild.
function ns.GuildKey()
    local guild = ns.GuildName()
    if not guild then return nil end
    return guild .. "@" .. (ns.RealmName() or "")
end

function ns.ClassFileFromID(classID)
    local info = classID and C_CreatureInfo and C_CreatureInfo.GetClassInfo(classID)
    return info and info.classFile
end

-- "3 д. назад" style text from GetGuildRosterLastOnline values.
function ns.LastOnlineText(years, months, days, hours)
    years, months, days, hours = years or 0, months or 0, days or 0, hours or 0
    if years > 0 then return (Tr["%d г. назад"]):format(years) end
    if months > 0 then return (Tr["%d мес. назад"]):format(months) end
    if days > 0 then return (Tr["%d д. назад"]):format(days) end
    if hours > 0 then return (Tr["%d ч. назад"]):format(hours) end
    return Tr["недавно"]
end

function ns.LastOnlineDays(years, months, days, hours)
    return (years or 0) * 365 + (months or 0) * 30 + (days or 0) + (hours or 0) / 24
end


---------------------------------------------------------------------------
-- Diagnostics: remember what the game blocked and from where, so a blocked
-- action can be traced. /gcrown blocked prints the log.
---------------------------------------------------------------------------

local function OnBlocked(kind)
    return function(addon, fn)
        -- Other addons too: the game's chat line does not say whose action it was.
        GuildCrownSync = GuildCrownSync or {}
        local log = GuildCrownSync.blocked or {}
        GuildCrownSync.blocked = log
        table.insert(log, 1, {
            at = date("%Y-%m-%d %H:%M:%S"),
            kind = kind,
            addon = tostring(addon),
            fn = tostring(fn),
            combat = InCombatLockdown and InCombatLockdown() or false,
            stack = debugstack and debugstack(3, 12, 0) or "",
        })
        while #log > 10 do table.remove(log) end
    end
end
ns.On("ADDON_ACTION_BLOCKED", OnBlocked("blocked"))
ns.On("ADDON_ACTION_FORBIDDEN", OnBlocked("forbidden"))

-- Calls what the game may refuse to addons; false when it did. A refusal is an event
-- during the call, not an error, so pcall alone does not notice it.
local chatSending, chatRefused = false, false
local function OnChatRefused(addon)
    if chatSending and addon == "GuildCrown" then chatRefused = true end
end
ns.On("ADDON_ACTION_BLOCKED", OnChatRefused)
ns.On("ADDON_ACTION_FORBIDDEN", OnChatRefused)

function ns.TryCall(fn, ...)
    chatSending, chatRefused = true, false
    local ok = pcall(fn, ...)
    chatSending = false
    return ok and not chatRefused
end

-- Writes a chat line; false when the game refused it.
function ns.TrySendChat(text, chatType)
    return ns.TryCall((C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage, text, chatType)
end

-- Guild chat linked to Discord refuses addon lines, even from a click: only the player's
-- Enter sends them. So the text goes into the game's chat box, the next line after the
-- one before was sent. Returns how many lines there are, or nil without a chat box.
local typed = {} -- lines not sent yet; the first one is in the box

local function TypeNext()
    local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
    if not typed[1] or not open then return false end
    return (pcall(open, (SLASH_GUILD1 or "/g") .. " " .. typed[1], DEFAULT_CHAT_FRAME))
end

function ns.TypeGuildChat(text)
    -- The box holds 255 bytes together with the command.
    typed = ns.SplitChat(text, 4, CHAT_LIMIT - #(SLASH_GUILD1 or "/g") - 5)
    if not TypeNext() then typed = {} return nil end
    return #typed
end

-- After every chat line sent. Another guild line instead of ours: the player changed
-- their mind, the rest is dropped.
function ns.NoteTypedChat(text, chatType)
    if not typed[1] or chatType ~= "GUILD" or (issecretvalue and issecretvalue(text)) then return end
    if text ~= typed[1] then typed = {} return end
    table.remove(typed, 1)
    -- a frame later: the box empties itself right after sending
    if typed[1] then C_Timer.After(0, TypeNext) end
end
if hooksecurefunc and C_ChatInfo and C_ChatInfo.SendChatMessage then
    hooksecurefunc(C_ChatInfo, "SendChatMessage", function(...) ns.NoteTypedChat(...) end)
end
