-- GuildCrown: the beetle at the top of the window — where to report a bug. The game cannot
-- open a browser, so the address and a few facts for the message are given to be copied.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local B = {
    URL = "https://discord.gg/XDgV8JHu8T", -- the author's Discord; without it there is no button
}
ns.BugReport = B

local W, H = 460, 216
local win

function B.Facts()
    local version, build = GetBuildInfo()
    return ("GuildCrown %s, WoW %s.%s, %s"):format(ns.VERSION or "?", tostring(version), tostring(build), GetLocale())
end

local function Build()
    win = CreateFrame("Frame", "GuildCrownBugFrame", UIParent)
    win:SetSize(W, H)
    win:SetPoint("CENTER")
    win:SetFrameStrata("FULLSCREEN")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    UI.Solid(win, "BACKGROUND", 0.07, 0.055, 0.04, 0.98):SetAllPoints()
    UI.Border(win, C.gold[1], C.gold[2], C.gold[3], 0.8, 0)
    local title = Text(win, 15, C.gold)
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText(Tr["Сообщить об ошибке"])
    local close = UI.Button(win, 26, 26, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() win:Hide() end)
    local help = Text(win, 12, C.text)
    help:SetPoint("TOPLEFT", 16, -42)
    help:SetWidth(W - 32)
    help:SetWordWrap(true)
    help:SetText(Tr["Скопируйте ссылку на Discord и откройте её в браузере. Напишите, что вы делали и что пошло не так, лучше со скриншотом."])
    win.url = UI.CopyField(win, W - 32, Tr["Discord (Ctrl+C — скопировать)"], 16, -98)
    win.facts = UI.CopyField(win, W - 32, Tr["Добавьте в сообщение"], 16, -154)
    for _, box in ipairs({ win.url, win.facts }) do
        box:SetScript("OnEscapePressed", function() win:Hide() end)
    end
    B.win = win
    tinsert(UISpecialFrames, "GuildCrownBugFrame")
end

function B.Open()
    if B.URL == "" then return end
    if not win then Build() end
    win.url:Put(B.URL)
    win.facts:Put(B.Facts())
    win:Show()
    win.url:SetFocus()
    win.url:HighlightText()
end
