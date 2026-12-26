-- GuildCrown: the button of the guild's voice channel (core/Voice.lua), on the pages
-- "Гильдия" and "Сообщения": joins, a second click leaves; every copy shows the same state.
--   b = UI.VoiceButton(parent, w, h); b:Update()

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI

local buttons = {}

function UI.VoiceButton(parent, w, h)
    local b = UI.Button(parent, w, h, Tr["Голосовой чат"], "dark", "megaphone", UI.C.gold)
    b.on = UI.Solid(b, "BORDER", 0.35, 0.9, 0.3, 0.22)
    b.on:SetPoint("TOPLEFT", 2, -2)
    b.on:SetPoint("BOTTOMRIGHT", -2, 2)
    function b:Update()
        local state, n = ns.Voice.State()
        self:SetLabel(state == "on" and (n and (Tr["Выйти из голосового (%d)"]):format(n) or Tr["Выйти из голосового"])
            or state == "joining" and Tr["Подключение..."] or Tr["Голосовой чат"])
        self:SetActive(IsInGuild() and state ~= "joining")
        self.on:SetShown(state == "on")
    end
    b:SetScript("OnClick", function()
        if ns.Voice.State() == "on" then return ns.Voice.Leave() end
        local ok, err = ns.Voice.Join()
        if not ok then ns.Print(err) end
    end)
    UI.Tooltip(b, Tr["Голосовой чат гильдии"],
        Tr["Подключиться к голосовому каналу гильдии в самой игре, ещё раз — выйти. Если вы в голосовом канале группы или рейда, игра переключит вас на канал гильдии. Микрофон и громкость — в настройках игры."])
    buttons[#buttons + 1] = b
    b:Update()
    return b
end

ns.Listen("VOICE", function()
    for _, b in ipairs(buttons) do b:Update() end
end)
