-- GuildCrown: "Набор" > "Заявки" — players without a guild who have applied through the addon.

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text
local P = ns.Applications

local ROW_H = 48
local ROLE_NAMES = { T = Tr["Танк"], H = Tr["Лекарь"], D = Tr["Боец"] }
local DOT = "  |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t  "

local V = {}
ns.ApplicationList = V

local function Do(ok, err, done)
    V.status:SetText(ok and done or err or "")
    V.status:SetTextColor(UI.Unpack(ok and C.green or C.red))
    V.Refresh()
end

local function MakeRow(row)
    row.name = Text(row, 14, C.text)
    row.name:SetPoint("TOPLEFT", 8, -6)
    row.info = Text(row, 12, C.dim)
    row.info:SetPoint("TOPLEFT", 8, -28)
    row.info:SetPoint("RIGHT", -370, 0)
    row.info:SetWordWrap(false)
    row.no = UI.Button(row, 104, 26, Tr["Отклонить"], "dark", "close")
    row.no:SetPoint("RIGHT", -4, 0)
    row.no:SetScript("OnClick", function()
        local ok, err = P.Decline(row.item.name)
        Do(ok, err, Tr["Заявка отклонена."])
    end)
    row.tell = UI.Button(row, 110, 26, Tr["Написать"], "dark", "mail", C.gold)
    row.tell:SetPoint("RIGHT", row.no, "LEFT", -6, 0)
    row.tell:SetScript("OnClick", function()
        local tell = ChatFrameUtil and ChatFrameUtil.SendTell or ChatFrame_SendTell
        if tell then tell(row.item.d.a) end
    end)
    row.yes = UI.Button(row, 120, 26, Tr["Пригласить"], "green", "check")
    row.yes:SetPoint("RIGHT", row.tell, "LEFT", -6, 0)
    row.yes:SetScript("OnClick", function()
        local name = row.item.name
        local ok, err = P.Invite(name)
        Do(ok, err, (Tr["Приглашение отправлено: "]) .. name .. ".")
    end)
    UI.Tooltip(row, function(self) return self.item and self.item.name end, function(self) return self.item and row.info:GetText() end)
end

local function FillRow(row, item)
    local d = item.d
    row.name:SetText(("|c%s%s|r  |cffa39780%s|r"):format(UI.Hex(UI.ClassColor(d.c) or C.text), item.name,
        d.st == "no" and (Tr["отказ: %s"]):format(d.w or "?") or d.st == "inv" and (Tr["приглашение: %s"]):format(d.w or "?") or ""))
    local parts = { (Tr["%d ур."]):format(d.l), (Tr["ГС %d (со слов игрока)"]):format(d.s), ROLE_NAMES[d.r] }
    if d.h ~= "" then parts[#parts + 1] = d.h end
    if d.x ~= "" then parts[#parts + 1] = d.x end
    parts[#parts + 1] = ns.Events.WhenText(d.t)
    row.info:SetText(table.concat(parts, DOT))
    row.no:SetActive(d.st == "new")
end

function V.Refresh()
    if not V.list then return end
    local items = P.List()
    V.list:SetItems(items)
    V.empty:SetShown(#items == 0)
end

function V.Build(parent)
    local p = UI.Panel(parent, parent:GetWidth(), parent:GetHeight())
    p:SetPoint("TOPLEFT")
    V.list = UI.ScrollList(p, math.floor((parent:GetHeight() - 44) / ROW_H), ROW_H, MakeRow, FillRow)
    V.list:SetPoint("TOPLEFT", 6, -8)
    V.list:SetPoint("RIGHT", -6, 0)
    V.empty = UI.EmptyText(p, Tr["Заявок нет. Их подают игроки без гильдии, у которых стоит GuildCrown, если ваша гильдия видна в каталоге (вкладка «Союзы») и набор открыт."], -20)
    V.status = Text(p, 12, C.dim)
    V.status:SetPoint("BOTTOMLEFT", 12, 10)
    V.Refresh()
end
