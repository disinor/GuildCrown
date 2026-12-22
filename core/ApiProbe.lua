-- GuildCrown: /gcrown api — reports which game functions and events this
-- client has, and how a few of them answer right now. Used to check what the
-- raid module can rely on in WoW Forever. Prints into a copy window.

local _, ns = ...
local Tr = ns.Tr

local FUNCTIONS = {
    { Tr["Осмотр"], { "NotifyInspect", "ClearInspectPlayer", "CanInspect", "CheckInteractDistance",
        "GetInventoryItemLink", "GetInventoryItemID", "GetInspectSpecialization", "GetTalentTabInfo",
        "GetNumTalentTabs", "GetTalentInfo", "GetSpecialization", "C_SpecializationInfo.GetSpecialization",
        "C_PaperDollInfo.GetInspectItemLevel", "GetAverageItemLevel" } },
    { Tr["Бафы"], { "UnitAura", "UnitBuff", "UnitDebuff", "C_UnitAuras.GetAuraDataByIndex",
        "C_UnitAuras.GetBuffDataByIndex", "C_UnitAuras.GetPlayerAuraBySpellID", "AuraUtil.ForEachAura",
        "AuraUtil.FindAuraByName" } },
    { Tr["Предметы"], { "GetItemInfo", "C_Item.GetItemInfo", "GetItemInfoInstant", "C_Item.GetItemInfoInstant",
        "C_Item.RequestLoadItemDataByID", "Item.CreateFromItemID", "GetItemStats", "C_Item.GetItemStats",
        "GetItemCount", "C_Item.GetItemCount", "C_TooltipInfo.GetHyperlink", "C_TooltipInfo.GetInventoryItem",
        "GetItemSpell", "C_Item.GetItemSpell", "C_Container.GetContainerItemInfo", "GetContainerItemInfo" } },
    { Tr["Лут"], { "GetLootMethod", "C_PartyInfo.GetLootMethod", "SetLootMethod", "C_PartyInfo.SetLootMethod",
        "GetLootThreshold", "GetMasterLootCandidate", "GiveMasterLoot", "GetNumLootItems", "GetLootSlotLink",
        "GetLootSlotInfo", "LootSlotHasItem", "GetLootSourceInfo", "GetLootRollItemLink", "GetLootRollItemInfo",
        "RollOnLoot", "RandomRoll", "C_Loot.IsLegacyLootModeEnabled" } },
    { Tr["Рейд"], { "DoReadyCheck", "GetReadyCheckStatus", "ConfirmReadyCheck", "GetRaidRosterInfo",
        "SetRaidSubgroup", "SwapRaidSubgroup", "InviteUnit", "C_PartyInfo.InviteUnit", "ConvertToRaid",
        "C_PartyInfo.ConvertToRaid", "UnitGroupRolesAssigned", "GetPartyAssignment", "SetPartyAssignment",
        "UnitSetRole", "SetRaidTarget", "IsEncounterInProgress", "GetInstanceInfo", "GetDifficultyInfo",
        "UnitIsGroupAssistant", "PromoteToAssistant", "C_PartyInfo.ConfirmLeaveParty" } },
    { Tr["Боссы"], { "EJ_GetEncounterInfo", "C_EncounterJournal.GetEncounterInfo", "GetSavedInstanceInfo",
        "GetNumSavedInstances", "RequestRaidInfo" } },
    { Tr["Связь"], { "C_ChatInfo.SendAddonMessage", "C_ChatInfo.SendAddonMessageLogged",
        "C_ChatInfo.RegisterAddonMessagePrefix", "C_ChatInfo.SendChatMessage", "SendChatMessage",
        "C_BattleNet.GetFriendAccountInfo" } },
}

local EVENTS = {
    "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "INSTANCE_ENCOUNTER_ENGAGE_UNIT",
    "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "INSPECT_READY",
    "LOOT_OPENED", "LOOT_READY", "LOOT_CLOSED", "LOOT_SLOT_CLEARED", "OPEN_MASTER_LOOT_LIST",
    "UPDATE_MASTER_LOOT_LIST", "START_LOOT_ROLL", "LOOT_ROLLS_COMPLETE", "CHAT_MSG_LOOT",
    "PARTY_LOOT_METHOD_CHANGED", "UNIT_AURA", "GROUP_ROSTER_UPDATE", "PLAYER_EQUIPMENT_CHANGED",
    "UNIT_INVENTORY_CHANGED", "ROLE_CHANGED_INFORM", "PLAYER_ROLES_ASSIGNED", "RAID_INSTANCE_WELCOME",
    "UPDATE_INSTANCE_INFO", "PLAYER_REGEN_DISABLED", "CHAT_MSG_RAID_BOSS_EMOTE",
}

local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

local function Lookup(path)
    local v = _G
    for part in path:gmatch("[^%.]+") do
        if type(v) ~= "table" then return nil end
        v = v[part]
    end
    return v
end

local function Safe(fn, ...)
    if type(fn) ~= "function" then return Tr["нет функции"] end
    local res = { pcall(fn, ...) }
    if not res[1] then return Tr["ошибка: "] .. tostring(res[2]) end
    local out = {}
    for i = 2, math.min(#res, 8) do out[#out + 1] = tostring(res[i]) end
    return #out > 0 and table.concat(out, ", ") or Tr["(пусто)"]
end

function ns.ApiProbe()
    local L = {}
    local function Add(text) L[#L + 1] = text end
    local version, build, date, toc = GetBuildInfo()
    Add((Tr["GuildCrown %s, клиент %s.%s (%s), интерфейс %s, WOW_PROJECT_ID %s"]):format(ns.VERSION or "?",
        tostring(version), tostring(build), tostring(date), tostring(toc), tostring(WOW_PROJECT_ID)))
    Add("")
    for _, group in ipairs(FUNCTIONS) do
        local yes, no = {}, {}
        for _, name in ipairs(group[2]) do
            local v = Lookup(name)
            if type(v) == "function" or (type(v) == "table" and name:find("Item%.Create")) then
                yes[#yes + 1] = name
            else
                no[#no + 1] = name
            end
        end
        Add((Tr["[%s] есть: %s"]):format(group[1], table.concat(yes, ", ")))
        if #no > 0 then Add((Tr["[%s] НЕТ: %s"]):format(group[1], table.concat(no, ", "))) end
    end
    Add("")
    local frame = CreateFrame("Frame")
    local okEv, badEv = {}, {}
    for _, e in ipairs(EVENTS) do
        if pcall(frame.RegisterEvent, frame, e) then okEv[#okEv + 1] = e else badEv[#badEv + 1] = e end
    end
    frame:UnregisterAllEvents()
    Add(Tr["[События] есть: "] .. table.concat(okEv, ", "))
    if #badEv > 0 then Add(Tr["[События] НЕТ: "] .. table.concat(badEv, ", ")) end
    Add("")
    Add(Tr["[Сейчас] GetLootMethod: "] .. Safe(GetLootMethod))
    if C_PartyInfo and C_PartyInfo.GetLootMethod then Add(Tr["[Сейчас] C_PartyInfo.GetLootMethod: "] .. Safe(C_PartyInfo.GetLootMethod)) end
    Add(Tr["[Сейчас] GetLootThreshold: "] .. Safe(GetLootThreshold))
    Add(Tr["[Сейчас] IsInRaid / IsInGroup: "] .. Safe(IsInRaid) .. " / " .. Safe(IsInGroup))
    Add(Tr["[Сейчас] GetInstanceInfo: "] .. Safe(GetInstanceInfo))
    Add(Tr["[Сейчас] UnitGroupRolesAssigned(player): "] .. Safe(UnitGroupRolesAssigned, "player"))
    if GetNumTalentTabs then
        local tabs = {}
        for i = 1, (GetNumTalentTabs() or 0) do tabs[#tabs + 1] = Safe(GetTalentTabInfo, i) end
        Add(Tr["[Сейчас] GetTalentTabInfo: "] .. table.concat(tabs, " | "))
    end
    Add(Tr["[Сейчас] GetAverageItemLevel: "] .. Safe(GetAverageItemLevel))
    Add("")
    Add(Tr["[Экипировка] слот: ссылка (поле 2 после ID — чарка)"])
    for _, slot in ipairs(SLOTS) do
        local link = GetInventoryItemLink("player", slot)
        if link then
            Add(("  %d: %s"):format(slot, (link:gsub("|", "||"))))
        end
    end
    Add("")
    Add(Tr["[Бафы игрока] имя, spellId"])
    for i = 1, 40 do
        local name, spellId
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
            if a then name, spellId = a.name, a.spellId end
        elseif UnitAura then
            local r = { UnitAura("player", i, "HELPFUL") }
            name, spellId = r[1], r[10]
        end
        if not name then break end
        Add(("  %s, %s"):format(tostring(name), tostring(spellId)))
    end
    ns.UI.CopyWindow(Tr["Проверка API клиента"], table.concat(L, "\n"))
end
