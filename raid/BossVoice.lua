-- GuildCrown: the voice of the boss fight. A line is read from a recording of the addon when there
-- is one (ns.BossVoice.files), otherwise by the speech of the computer with a woman's voice.

local _, ns = ...

local V = { files = {} } -- files[encounterID][language] = how many lines are recorded
ns.BossVoice = V

local DIR = "Interface\\AddOns\\GuildCrown\\media\\voice\\"
-- Women among the voices of macOS and Windows, best first. macOS writes names in the language of
-- the system ("Милена [ru-RU]"), Windows - "Microsoft Irina Desktop - Russian".
local WOMEN = {
    ru = { "Милена", "Milena", "Катя", "Katya", "Svetlana", "Светлана", "Dariya", "Irina", "Ирина", "Alyona" },
    en = { "Ava", "Allison", "Samantha", "Саманта", "Aria", "Jenny", "Zira", "Susan", "Hazel", "Karen", "Карен", "Moira", "Мойра", "Kathy", "Кэти" },
}

local function Lang() return ns.LOCALE == "en" and "en" or "ru" end

local function Note(key, value)
    local log = GuildCrownDB and GuildCrownDB.sceneLog
    if log then log[key] = tostring(value) end
end

function V.On() return not (GuildCrownDB and GuildCrownDB.bossVoiceOff) end

-- The voice of the computer for this language, or nil. An English voice cannot read Russian.
local function Speaker()
    if not (C_VoiceChat and C_VoiceChat.GetTtsVoices and C_VoiceChat.SpeakText) then return nil end
    local ok, voices = pcall(C_VoiceChat.GetTtsVoices)
    if not ok or type(voices) ~= "table" then return nil end
    local names = {}
    for i, v in ipairs(voices) do names[i] = tostring(v.name) end
    Note("voices", #voices .. ": " .. table.concat(names, "; "):sub(1, 600))
    local lang = Lang()
    for _, want in ipairs(WOMEN[lang]) do
        for _, v in ipairs(voices) do
            local name = tostring(v.name)
            local tag = name:match("%[(%a%a)[-_]") -- a voice of another language is never ours
            -- whole words only: "Elena" is not in "Helena"
            if (not tag or tag:lower() == lang) and (" " .. name .. " "):find("[%s%p]" .. want .. "[%s%p]") then return v.voiceID, v.name end
        end
    end
end

function V.Ready(id)
    local f = V.files[id]
    if f and f[Lang()] then return true end
    return Speaker() ~= nil
end

function V.Stop()
    if V.handle then
        if StopSound then StopSound(V.handle, 200) end
        V.handle = nil
    end
    if V.talking then
        V.talking = nil
        if C_VoiceChat and C_VoiceChat.StopSpeakingText then pcall(C_VoiceChat.StopSpeakingText) end
    end
end

-- Reads line n of a fight; the line before it is cut off.
function V.Say(id, n, text, speed)
    V.Stop()
    if not V.On() or not text or text == "" then return false end
    local lang = Lang()
    local f = V.files[id]
    if f and f[lang] and n <= f[lang] then
        local ok, handle = PlaySoundFile(("%s%d_%s_%02d.ogg"):format(DIR, id, lang, n), "Dialog")
        if ok then V.handle = handle return true end
    end
    local voice, name = Speaker()
    if not voice then return false end
    local ok, err = pcall(C_VoiceChat.SpeakText, voice, text, speed == 2 and 4 or 0, 100, false)
    V.talking = ok or nil
    Note("voice", tostring(name) .. " " .. (ok and "asked" or tostring(err)))
    return ok
end

local ear = CreateFrame("Frame")
for _, e in ipairs({ "VOICE_CHAT_TTS_PLAYBACK_STARTED", "VOICE_CHAT_TTS_PLAYBACK_FAILED" }) do pcall(ear.RegisterEvent, ear, e) end
ear:SetScript("OnEvent", function(_, event, status)
    if not V.talking then return end
    Note(event == "VOICE_CHAT_TTS_PLAYBACK_FAILED" and "voice failed" or "voice started", status)
    if event == "VOICE_CHAT_TTS_PLAYBACK_FAILED" then
        V.talking = nil
        if V.OnFail then V.OnFail() end
    end
end)
