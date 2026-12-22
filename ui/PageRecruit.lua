-- GuildCrown: "Набор" page — hosts the recruiting page built in GuildCrown.lua.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI

local view = {}

local function Update()
    if not view.host then return end
    local allowed = ns.Perms.ICan("recruit")
    view.host:SetShown(allowed)
    view.locked:SetShown(not allowed)
end

ns.Pages.recruit = {
    Build = function(page)
        UI.PageTitle(page, Tr["Набор в гильдию"])
        local host = CreateFrame("Frame", nil, page)
        host:SetPoint("TOPLEFT", 0, -38)
        host:SetSize(page:GetWidth(), page:GetHeight() - 38)
        view.host = host
        view.locked = UI.EmptyText(page,
            Tr["Набор в гильдию недоступен для вашего ранга. Права настраивает глава гильдии во вкладке «Настройки»."], -50)
        if ns.Recruit then ns.Recruit.Build(host) end
        Update()
    end,
    OnShow = function()
        Update()
        if ns.Recruit then ns.Recruit.Refresh() end
    end,
}

ns.Listen("PERMS", function()
    if ns.IsPageShown("recruit") then Update() end
end)
ns.Listen("ROSTER", function()
    if ns.IsPageShown("recruit") then Update() end
end)
