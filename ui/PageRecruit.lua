-- GuildCrown: "Набор" page — hosts the recruiting page built in GuildCrown.lua.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI

local view = {}

local function Update()
    if not view.host then return end
    local allowed = ns.Perms.ICan("recruit")
    local n = ns.Applications.NewCount()
    view.host:SetShown(allowed and not view.apps)
    view.appHost:SetShown(allowed and view.apps == true)
    view.switch:SetShown(allowed)
    view.switch:SetLabel(view.apps and Tr["Поиск игроков"] or (Tr["Заявки: %d"]):format(n))
    if allowed and view.apps then ns.ApplicationList.Refresh() end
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
        view.appHost = CreateFrame("Frame", nil, page)
        view.appHost:SetPoint("TOPLEFT", 0, -38)
        view.appHost:SetSize(page:GetWidth(), page:GetHeight() - 38)
        ns.ApplicationList.Build(view.appHost)
        view.switch = UI.Button(page, 170, 26, "", "gold", "person_add", UI.C.gold)
        view.switch:SetPoint("TOPRIGHT", 0, -4)
        view.switch:SetScript("OnClick", function()
            view.apps = not view.apps
            Update()
        end)
        view.apps = ns.Applications.NewCount() > 0
        Update()
    end,
    OnShow = function()
        Update()
        if ns.Recruit then ns.Recruit.Refresh() end
    end,
}

ns.RecruitView = view

ns.Listen("APPLICATIONS", function()
    if ns.IsPageShown("recruit") then Update() end
end)
ns.Listen("PERMS", function()
    if ns.IsPageShown("recruit") then Update() end
end)
ns.Listen("ROSTER", function()
    if ns.IsPageShown("recruit") then Update() end
end)
