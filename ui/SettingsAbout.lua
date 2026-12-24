-- GuildCrown: "Настройки" > "Об аддоне": version, where to report bugs and where to
-- support the work. Nothing of this is shown anywhere else: no windows, no chat lines.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local S = { SUPPORT_URL = "https://boosty.to/disinor" }
ns.SettingsAbout = S

local FIELD_W = 460

local function Paragraph(p, y, text)
    local t = Text(p, 13, C.text)
    t:SetPoint("TOPLEFT", 16, y)
    t:SetPoint("RIGHT", -16, 0)
    t:SetWordWrap(true)
    t:SetSpacing(4)
    t:SetText(text)
end

function S.Build(frame)
    local p = UI.Panel(frame, frame:GetWidth(), 300)
    p:SetPoint("TOPLEFT", 0, -34)
    UI.PanelHeader(p, "crown", Tr["Об аддоне"])
    Paragraph(p, -50, (Tr["GuildCrown %s. Аддон бесплатный, все функции доступны каждому."]):format(ns.VERSION))
    S.bugs = UI.CopyField(p, FIELD_W, Tr["Ошибки и идеи: Discord (Ctrl+C — скопировать)"], 16, -86)
    S.bugs:Put(ns.BugReport.URL)
    S.support = UI.CopyField(p, FIELD_W, Tr["Поддержать разработку (Ctrl+C — скопировать)"], 16, -150)
    S.support:Put(S.SUPPORT_URL)
    Paragraph(p, -210, Tr["Поддержка добровольная и ничего не открывает в аддоне. Она помогает уделять больше времени новым функциям и исправлению ошибок."])
end
