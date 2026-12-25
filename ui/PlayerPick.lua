-- GuildCrown: a window to choose one guild member from a list with a search.
--   UI.PickPlayer(title, items, onPick, none)
--   items  { { name = , m = roster entry }, ... } (UI.PlayerItems makes them)
--   none   the text of a button that chooses nobody (onPick(nil)), or nil

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local ROWS, ROW_H = 12, 22
local win

-- The members `fits(name)` lets through, those online first.
function UI.PlayerItems(fits)
    local items = {}
    for _, m in ipairs(ns.Roster.list) do
        if fits(m.name) then items[#items + 1] = { name = m.name, m = m } end
    end
    table.sort(items, function(a, b)
        if a.m.online ~= b.m.online then return a.m.online end
        return a.name < b.name
    end)
    return items
end

local function Choose(name)
    local fn = win.onPick
    win:Hide()
    if fn then fn(name) end
end

local function Update()
    local found = win.search:Filter(win.items)
    win.list:SetItems(found)
    win.empty:SetShown(#found == 0)
end

local function Build()
    win = CreateFrame("Frame", "GuildCrownPickFrame", UIParent)
    win:SetAllPoints(UIParent)
    win:SetFrameStrata("FULLSCREEN_DIALOG")
    win:SetToplevel(true)
    win:EnableMouse(true)
    win:Hide()
    UI.Solid(win, "BACKGROUND", 0, 0, 0, 0.45):SetAllPoints()
    tinsert(UISpecialFrames, "GuildCrownPickFrame")
    local box = UI.Panel(win, 380, ROWS * ROW_H + 136)
    box:SetPoint("CENTER")
    UI.Solid(box, "BACKGROUND", 0.07, 0.055, 0.04, 1):SetAllPoints()
    win.title = Text(box, 16, C.gold, UI.TITLE_FONT)
    win.title:SetPoint("TOPLEFT", 14, -14)
    win.list = UI.ScrollList(box, ROWS, ROW_H, function(row)
        row:RegisterForClicks("LeftButtonUp")
        row.name = Text(row, 13, C.text)
        row.name:SetPoint("LEFT", 8, 0)
        row.name:SetWidth(190)
        row.name:SetWordWrap(false)
        row.info = Text(row, 11, C.dim)
        row.info:SetPoint("LEFT", 204, 0)
        row.info:SetPoint("RIGHT", -6, 0)
        row.info:SetWordWrap(false)
        row:SetScript("OnClick", function(self) if self.item then Choose(self.item.name) end end)
    end, function(row, item)
        row.name:SetText(item.name)
        row.name:SetTextColor(UI.Unpack(UI.MemberColor(item.m)))
        row.info:SetText(("%s, %s"):format(item.m.rank, item.m.online and Tr["в сети"] or item.m.lastOnlineText or ""))
    end)
    win.search = UI.NameSearch(box, 352, 24, function()
        win.list.offset = 0
        Update()
    end)
    win.search:SetPoint("TOPLEFT", 14, -44)
    win.list:SetPoint("TOPLEFT", 10, -78)
    win.list:SetPoint("RIGHT", -10, 0)
    win.empty = UI.EmptyText(box, Tr["Никого не найдено."], -90)
    win.none = UI.Button(box, 170, 28, "", "dark")
    win.none:SetPoint("BOTTOMLEFT", 14, 14)
    win.none:SetScript("OnClick", function() Choose(nil) end)
    win.cancel = UI.Button(box, 130, 28, Tr["Отмена"], "dark", "close")
    win.cancel:SetPoint("BOTTOMRIGHT", -14, 14)
    win.cancel:SetScript("OnClick", function() win:Hide() end)
    win:SetScript("OnHide", function() win.onPick = nil end)
end

function UI.PickPlayer(title, items, onPick, none)
    if not win then Build() end
    win.items, win.onPick = items, onPick
    win.title:SetText(title)
    win.none:SetShown(none ~= nil)
    if none then win.none:SetLabel(none) end
    win.search:SetText("")
    win.list.offset = 0
    Update()
    win:Show()
    return win
end

-- Chooses who leads the event `id`; done(okText, ok, err) gets the result.
function UI.PickLead(id, done)
    local E = ns.Events
    local d = E.Get(id)
    if not d then return end
    local raid = d.kind == "raid"
    UI.PickPlayer(E.LeadTitle(d.kind), UI.PlayerItems(function(name) return E.CanLead(d.kind, name) end), function(name)
        done(E.LeadTitle(d.kind) .. ": " .. (name or Tr["не назначен"]) .. ".", E.SetLead(id, name))
    end, not raid and Tr["Без ответственного"] or nil)
end
