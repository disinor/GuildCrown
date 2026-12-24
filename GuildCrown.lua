local addonName, ns = ...
local Tr = ns.Tr
local MAX_LEVEL = 60
local WHO_LIMIT = 50
local WHO_INTERVAL = 8
local WHO_TIMEOUT = 65
local CANDIDATE_LIFETIME = 60 * 60
local CONTACT_LIFETIME = 14 * 24 * 60 * 60
local MAX_CHAT_BYTES = 255
local MINIMAP_DEFAULT_ANGLE = 200
local CLASS_IDS = { 1, 2, 3, 4, 5, 7, 8, 9, 11 }

local db, window
local candidates, skipped, searches = {}, {}, {}
local classNames, classIDsByName = {}, {}
local inviteOutcomePatterns = {}
local pending, selected, prepared
local communityRequest, loadedCommunityID, communityError
local lastWhoAt, ownSend = -WHO_INTERVAL, false
local searchBlocked = false
local scanMessage = Tr["Запустите поиск игроков без гильдии."]
local lastResult = ""
local sendingChat, chatBlocked, announcementMessage, inviteWhisperStatus
-- Auto mode (until switched off or the end of the session): whispers the
-- invitation to the candidates one by one and searches again. The game runs
-- /who only from a real click, so the next search goes with the player's own
-- click in the game world. Guild invites are closed to addons altogether: a
-- player who answers comes back to the top of the list, for /ginvite.
local AUTO_WHISPER_GAP = 30      -- seconds between invitations
local AUTO_SCAN_GAP = 15         -- between the parts of one search
local AUTO_RESCAN_GAP = 180      -- before a finished search starts over
local AUTO_FRESH = 15 * 60       -- only players seen in /who this lately
local auto = { on = false, sent = 0, answered = 0, lastWhisper = 0 }
local asked = {}                 -- [key] = candidate who got the invitation this session

local function Readable(value, kind)
    return not (issecretvalue and issecretvalue(value)) and type(value) == kind
end

local function Integer(value, min, max)
    local number = tonumber(value)
    if number and number >= min and number <= max and number == math.floor(number) then
        return number
    end
end

local function CharacterName(value)
    if Readable(value, "string") and not value:find("[%c|]") then
        local name = value:match("^%s*([^%-]+)")
        return name and name:match("^(.-)%s*$")
    end
end

local function PruneContactHistory(history, now)
    local expiry = now - CONTACT_LIFETIME
    for key, stamp in pairs(history) do
        if type(stamp) ~= "number" or stamp <= expiry then
            history[key] = nil
        end
    end
end

local function ClassAllowed(classID)
    return not next(db.excludedClasses) or (classID ~= nil and not db.excludedClasses[classID])
end

local function ExcludedClassIDs()
    local ids = {}
    for _, classID in ipairs(CLASS_IDS) do
        if db.excludedClasses[classID] then ids[#ids + 1] = classID end
    end
    return ids
end

local function LoadClassNames()
    for _, classID in ipairs(CLASS_IDS) do
        local info = C_CreatureInfo.GetClassInfo(classID)
        if Readable(info, "table") and Readable(info.className, "string") and info.className ~= "" then
            classNames[classID] = info.className
            classIDsByName[info.className] = classID
            local token = info.classFile
            if Readable(token, "string") and token ~= "" then
                classIDsByName[token] = classID
                local male = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token]
                local female = LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[token]
                if male then classIDsByName[male] = classID end
                if female then classIDsByName[female] = classID end
            end
        end
    end
end

local function SearchText(search)
    local text = ("%d-%d"):format(search.low, search.high)
    if search.class then
        local classPrefix = GetLocale() == "ruRU" and "к-" or "c-"
        text = text .. (' %s"%s"'):format(classPrefix, search.class)
    end
    return text
end

local function SplitSearch(search)
    if search.low < search.high then
        local middle = math.floor((search.low + search.high) / 2)
        table.insert(searches, 1, { low = middle + 1, high = search.high })
        table.insert(searches, 1, { low = search.low, high = middle })
        return true
    end
    if not search.class then
        local added = false
        for index = #CLASS_IDS, 1, -1 do
            local classID = CLASS_IDS[index]
            if classNames[classID] and ClassAllowed(classID) then
                table.insert(searches, 1, {
                    low = search.low, high = search.high, class = classNames[classID],
                })
                added = true
            end
        end
        return added
    end
    return false
end

local function CollectResults(low, high)
    local count, total = C_FriendList.GetNumWhoResults()
    if not Readable(count, "number") then
        return
    end
    if not Readable(total, "number") then
        total = count
    end

    local now = GetServerTime()
    PruneContactHistory(db.contacted, now)
    PruneContactHistory(db.whispered, now)
    local ownName = CharacterName(GetUnitName("player", true))
    local ownKey = ownName and ownName:lower()
    local added = 0
    for index = 1, count do
        local info = C_FriendList.GetWhoInfo(index)
        local name = Readable(info, "table") and CharacterName(info.fullName)
        if name and name ~= "" and Readable(info.fullGuildName, "string") then
            local key = name:lower()
            if info.fullGuildName ~= "" then
                candidates[key] = nil
            elseif Readable(info.level, "number") and info.level >= low and info.level <= high
                and key ~= ownKey and not skipped[key] and not db.contacted[key]
                and (candidates[key] or not db.whispered[key]) then
                local class = Readable(info.classStr, "string") and info.classStr or ""
                local classFile = Readable(info.filename, "string") and info.filename
                local classID = classIDsByName[classFile] or classIDsByName[class]
                if not candidates[key] and ClassAllowed(classID) then
                    added = added + 1
                end
                candidates[key] = {
                    key = key, name = name, level = info.level, seenAt = now,
                    reply = candidates[key] and candidates[key].reply,
                    class = class, classID = classID,
                    area = Readable(info.area, "string") and info.area or "",
                }
            end
        end
    end
    return count, total, added
end

local function CanInvite()
    if not IsInGuild() then
        return false, Tr["Вступите в гильдию, чтобы приглашать игроков."]
    end
    if CanGuildInvite and not CanGuildInvite() then
        return false, Tr["У вашего ранга нет права приглашать в гильдию."]
    end
    return true
end

local function SetEnabled(button, enabled)
    button:SetActive(enabled and true or false)
end

local function SetCommand(text, selectText)
    if not window then return end
    window.command:ClearFocus()
    window.command.value = text
    window.command:SetText(text)
    if selectText then
        window.command:SetFocus()
        window.command:HighlightText()
    end
end

local function IsCommunity(club)
    return Readable(club, "table") and Readable(club.clubId, "number")
        and Readable(club.name, "string") and Readable(club.clubType, "number")
        and (club.clubType == Enum.ClubType.Character or club.clubType == Enum.ClubType.BattleNet)
end

local function SelectedCommunity()
    if not db.communityID or not C_Club or C_ChatInfo.InChatMessagingLockdown() then return end
    local ok, club = pcall(C_Club.GetClubInfo, db.communityID)
    if ok and IsCommunity(club) then return club end
end

local function CommunityInviteLink(club)
    if not db.communityID then return end
    if not club then return nil, Tr["Выбранное сообщество сейчас недоступно."] end
    if communityRequest then return nil, Tr["Игра загружает ссылки сообщества..."] end
    if loadedCommunityID ~= club.clubId then
        return nil, communityError or Tr["Нажмите кнопку со стрелкой рядом с сообществом."]
    end

    local newest
    local now = GetServerTime() * 1000000
    for _, ticket in ipairs(C_Club.GetTickets(club.clubId) or {}) do
        if (ticket.expirationTime == 0 or ticket.expirationTime > now)
            and (ticket.allowedRedeemCount == 0 or ticket.currentRedeemCount < ticket.allowedRedeemCount)
            and (not newest or ticket.creationTime > newest.creationTime) then
            newest = ticket
        end
    end
    if not newest then
        return nil, Tr["Создайте ссылку в «Сообществах» и обновите её кнопкой со стрелкой."]
    end
    if GetClubTicketLink then
        local ok, link = pcall(GetClubTicketLink, newest.ticketId, club.name, club.clubType)
        if ok and Readable(link, "string") and link:find("|HclubTicket:", 1, true) then return link end
    end
    return nil, Tr["Игра не сформировала ссылку вступления."]
end

-- Ready-made texts, the longest first: the first one that fits into a chat line
-- with this guild's name (and the community link) is used.
local LINK_BYTES = 130
local READY_WHISPERS = {
    Tr["Привет! Гильдия «%s» ведёт набор. Рейды, статики, подземелья, и есть свой аддон GuildCrown для сборов и событий. Хочешь к нам?"],
    Tr["Привет! Гильдия «%s» ведёт набор. У нас есть свой аддон для рейдов и событий. Хочешь к нам?"],
    Tr["Привет! Гильдия «%s» ведёт набор. Хочешь к нам?"],
}
local READY_ANNOUNCEMENTS = {
    Tr["Гильдия «%s» ведёт набор! Рейды, статики, подземелья, и есть свой аддон GuildCrown для сборов и событий. Пишите в личку!"],
    Tr["Гильдия «%s» ведёт набор! Есть свой аддон для рейдов и событий. Пишите в личку!"],
    Tr["Гильдия «%s» ведёт набор! Есть свой аддон. Пишите в ЛС!"],
    Tr["Гильдия «%s» ведёт набор!"],
}

-- nil while the game has not told the guild's name.
local function ReadyText(variants, reserved)
    local guild = GetGuildInfo and GetGuildInfo("player")
    if not Readable(guild, "string") or guild == "" then return nil end
    local text
    for _, variant in ipairs(variants) do
        text = variant:format(guild)
        if #text + (reserved or 0) <= MAX_CHAT_BYTES then break end
    end
    return text
end

local function ReadyAnnouncement()
    return ReadyText(READY_ANNOUNCEMENTS, db.communityID and LINK_BYTES or 0)
end

-- The announcement: saved text, why it cannot be sent (or nil), the line to send.
local function AnnouncementLine()
    local guild = GetGuildInfo and GetGuildInfo("player")
    local message = db.announcementText
    if not IsInGuild() or not Readable(guild, "string") or guild == "" then
        return message, Tr["Название вашей гильдии пока недоступно."]
    end
    if message == nil then
        message = ReadyAnnouncement()
    end
    if not message:find("%S") then
        return message, Tr["Введите текст объявления."]
    end
    local outgoing = message
    if db.communityID then
        local link, unavailable = CommunityInviteLink(SelectedCommunity())
        if not link then return message, unavailable end
        outgoing = message .. " " .. link
    end
    if #outgoing > MAX_CHAT_BYTES then
        if db.communityID then return message, Tr["Сократите текст, чтобы поместилась ссылка."] end
        return message, (Tr["Сократите текст до %d байт."]):format(MAX_CHAT_BYTES)
    end
    if C_ChatInfo.InChatMessagingLockdown() then
        return message, Tr["Отправка в чат сейчас ограничена игрой."]
    end
    return message, nil, outgoing
end

-- The same for the General channel: text, channel or nil, why not, the line.
local function AnnouncementDetails()
    local message, problem, outgoing = AnnouncementLine()
    if problem then return message, nil, problem end
    local channel = C_ChatInfo.GetGeneralChannelLocalID()
    if not Readable(channel, "number") or channel <= 0 then
        return message, nil, Tr["Сначала подключитесь к каналу «Общий»."]
    end
    return message, channel, nil, outgoing
end

local UNSAVED = Tr["Не сохранено: нажмите галочку или Enter."]

local function RefreshAnnouncement()
    if not window then return end
    local announcement, channel, unavailable = AnnouncementDetails()
    local box = window.announcementText
    local shown = announcement or ""
    if not box.editing and box:GetText() ~= shown then box:SetText(shown) end
    -- Not while the text is being changed: the old one would go out.
    SetEnabled(window.announce, channel ~= nil and not box.editing)
    SetEnabled(window.yell, select(3, AnnouncementLine()) ~= nil and not box.editing)
    window.announcementStatus:SetText(box.editing and (box.problem or UNSAVED) or unavailable or announcementMessage or "")
    local club = SelectedCommunity()
    window.community:SetLabel(club and club.name or (db.communityID and Tr["Сообщество недоступно"] or Tr["Без ссылки"]))
    SetEnabled(window.reloadCommunity, club ~= nil and communityRequest == nil)
end

local function RequestCommunityTickets()
    local club = SelectedCommunity()
    if not club or communityRequest then
        RefreshAnnouncement()
        return
    end
    loadedCommunityID = nil
    communityError = nil
    local privileges = C_Club.GetClubPrivileges(club.clubId)
    if not privileges or not privileges.canGetTicket then
        communityError = Tr["У вас нет доступа к ссылкам этого сообщества."]
        RefreshAnnouncement()
        return
    end
    local request = {}
    communityRequest = request
    local ok = pcall(C_Club.RequestTickets, club.clubId)
    if not ok then
        communityRequest = nil
        communityError = Tr["Не удалось загрузить ссылки из игры."]
    else
        C_Timer.After(10, function()
            if communityRequest ~= request then return end
            communityRequest = nil
            communityError = Tr["Игра не вернула ссылки. Обновите их кнопкой со стрелкой."]
            if window and window:IsShown() then RefreshAnnouncement() end
        end)
    end
    RefreshAnnouncement()
end

local function WhisperDetails()
    local message = db.whisperText
    if message == nil then
        message = ReadyText(READY_WHISPERS)
        if not message then return "", Tr["Название гильдии пока недоступно."] end
    end
    if not message:find("%S") then
        return message, Tr["Личное сообщение отключено."]
    end
    if #message > MAX_CHAT_BYTES then
        return message, (Tr["Сократите текст до %d байт."]):format(MAX_CHAT_BYTES)
    end
    return message
end

local function RefreshWhisperText()
    if not window then return end
    local message, issue = WhisperDetails()
    local box = window.whisperText
    if not box.editing and box:GetText() ~= message then box:SetText(message) end
    window.whisperTextStatus:SetText(box.editing and (box.problem or UNSAVED) or issue or "")
end

local function Refresh(advanceSelection)
    if not window or not window:IsVisible() then return end

    local now = GetServerTime()
    local list = {}
    for key, candidate in pairs(candidates) do
        if candidate.seenAt + CANDIDATE_LIFETIME <= now then
            candidates[key] = nil
        elseif candidate.reply or ClassAllowed(candidate.classID) then
            list[#list + 1] = candidate
        end
    end
    table.sort(list, function(a, b)
        if (a.reply ~= nil) ~= (b.reply ~= nil) then return a.reply ~= nil end
        if a.level ~= b.level then return a.level > b.level end
        return a.key < b.key
    end)
    for index, candidate in ipairs(list) do
        if candidate.key == selected then
            local selectedIndex = advanceSelection and (index % #list + 1) or index
            selected = list[selectedIndex].key
            break
        end
    end
    local current = selected and candidates[selected]
    if not current or not (current.reply or ClassAllowed(current.classID)) then
        selected = list[1] and list[1].key
    end
    if prepared and not candidates[prepared] then
        prepared = nil
        SetCommand("")
    end
    window.list:SetItems(list)
    -- Keep the selected row in view.
    for index, candidate in ipairs(list) do
        if candidate.key == selected then
            local rows = #window.list.rows
            if index <= window.list.offset then
                window.list.offset = index - 1
            elseif index > window.list.offset + rows then
                window.list.offset = index - rows
            end
            window.list:Update()
            break
        end
    end
    window.empty:SetShown(#list == 0)
    window.count:SetText((Tr["Кандидатов: %d"]):format(#list))
    window.auto:SetOn(auto.on)
    window.autoLabel:SetText(auto.on and (Tr["Авто: написали %d, ответили %d"]):format(auto.sent, auto.answered)
        or Tr["Авто: поиск и приглашения в ЛС"])

    local scanWait = math.max(0, math.ceil(lastWhoAt + WHO_INTERVAL - GetTime()))
    local canInvite, reason = CanInvite()
    local classCount = #CLASS_IDS - #ExcludedClassIDs()
    local searchButtonText = #searches > 0 and Tr["Следующий /who"] or Tr["Найти игроков"]
    if searchBlocked then
        searchButtonText = Tr["Поиск в игре"]
    elseif pending then
        searchButtonText = Tr["Жду ответ..."]
    elseif scanWait > 0 then
        searchButtonText = (Tr["Поиск через %d с"]):format(scanWait)
    end
    window.scan:SetLabel(searchButtonText)
    SetEnabled(window.scan, classCount > 0 and not searchBlocked and not pending
        and scanWait == 0 and not InCombatLockdown())
    window.classFilter:SetLabel(classCount == #CLASS_IDS and Tr["Классы: все"]
        or (Tr["Классы: %d/%d"]):format(classCount, #CLASS_IDS))
    SetEnabled(window.import, not pending)
    SetEnabled(window.prepare, canInvite and selected)
    SetEnabled(window.skip, prepared ~= nil or selected ~= nil)
    SetEnabled(window.mark, canInvite and prepared ~= nil)
    window.scanStatus:SetText(classCount == 0 and Tr["Выберите хотя бы один класс."] or scanMessage)
    window.scanResult:SetText(lastResult)
    if not canInvite then
        window.inviteStatus:SetText(reason)
    elseif prepared then
        window.inviteStatus:SetText((Tr["%s: %s Скопируйте /ginvite в чат."]):format(candidates[prepared].name, inviteWhisperStatus))
    elseif selected then
        window.inviteStatus:SetText((Tr["Выбран игрок: %s"]):format(candidates[selected].name))
    else
        window.inviteStatus:SetText("")
    end

    RefreshWhisperText()
    RefreshAnnouncement()
end

local function SendChat(message, chatType, target)
    sendingChat, chatBlocked = true, false
    local ok = pcall(C_ChatInfo.SendChatMessage, message, chatType, nil, target)
    sendingChat = false
    return ok and not chatBlocked
end

local function SendAnnouncement()
    local _, channel, _, outgoing = AnnouncementDetails()
    if not channel then
        RefreshAnnouncement()
        return
    end
    if SendChat(outgoing, "CHANNEL", tostring(channel)) then
        announcementMessage = Tr["Объявление передано игре."]
    elseif db.communityID then
        local command = ("/%d %s"):format(channel, outgoing)
        local opened = ChatFrameUtil and ChatFrameUtil.OpenChat and pcall(ChatFrameUtil.OpenChat, command)
        announcementMessage = opened and Tr["Нажмите Enter, чтобы отправить объявление со ссылкой."]
            or Tr["Игра отклонила объявление со ссылкой."]
    else
        announcementMessage = Tr["Отправить не удалось. Скопируйте текст в «Общий»."]
    end
    RefreshAnnouncement()
end

-- The same text as a yell, for the players around.
local function YellAnnouncement()
    local _, _, outgoing = AnnouncementLine()
    if not outgoing then
        RefreshAnnouncement()
        return
    end
    if SendChat(outgoing, "YELL") then
        announcementMessage = Tr["Крикнули."]
    elseif db.communityID then
        local command = ("%s %s"):format(SLASH_YELL1 or "/y", outgoing)
        local opened = ChatFrameUtil and ChatFrameUtil.OpenChat and pcall(ChatFrameUtil.OpenChat, command)
        announcementMessage = opened and Tr["Нажмите Enter, чтобы крикнуть объявление со ссылкой."]
            or Tr["Игра отклонила объявление со ссылкой."]
    else
        announcementMessage = Tr["Крикнуть не удалось: игра отклонила сообщение."]
    end
    RefreshAnnouncement()
end

local function FinishSearch()
    pending = nil
    -- Blizzard keeps this flag on while its own Who tab is visible.
    local whoPanel = LFGWhoListFrame
    C_FriendList.SetWhoToUi(whoPanel ~= nil and whoPanel:IsVisible())
end

local function ReportResults(low, high, search)
    local count, total, added = CollectResults(low, high)
    if not count then
        scanMessage = Tr["Список /who сейчас недоступен. Повторите поиск."]
        Refresh()
        return
    end
    local source = search and SearchText(search) or Tr["Импорт /who"]
    lastResult = (Tr["%s   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   %d из %d в списке   |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t   добавлено %d"]):format(source, count, total, added)
    local currentSearch = search and searches[1] == search
    if currentSearch then table.remove(searches, 1) end
    if search and not currentSearch then
        scanMessage = Tr["Фильтр изменился. Можно запустить новый поиск."]
    elseif count < total or count >= WHO_LIMIT then
        if currentSearch and SplitSearch(search) then
            scanMessage = (Tr["Список заполнен. Уточняющих запросов в очереди: %d."]):format(#searches)
        else
            scanMessage = Tr["Список заполнен. Уточните поиск по классу или зоне во вкладке /who и импортируйте."]
        end
    else
        scanMessage = #searches > 0 and (Tr["Запросов в очереди: %d."]):format(#searches)
            or Tr["Поиск завершён. Можно начать новый."]
    end
    Refresh()
end

local function SaveSearchRange()
    local low = Integer(window.low:GetText(), 1, MAX_LEVEL)
    local high = Integer(window.high:GetText(), 1, MAX_LEVEL)
    if not low or not high or low > high then
        scanMessage = Tr["Укажите диапазон уровней от 1 до 60."]
        Refresh()
        return false
    end
    if db.low ~= low or db.high ~= high then
        searches = {}
        for key, candidate in pairs(candidates) do
            if not candidate.reply and (candidate.level < low or candidate.level > high) then
                candidates[key] = nil
            end
        end
    end
    db.low, db.high = low, high
    return true
end

local function BlockSearch()
    if pending then FinishSearch() end
    searchBlocked = true
    scanMessage = Tr["Запустите поиск во вкладке «Кто», затем нажмите «Импорт /who»."]
    Refresh()
end

local function StartSearch()
    if pending or searchBlocked or InCombatLockdown() or GetTime() < lastWhoAt + WHO_INTERVAL
        or not SaveSearchRange() then
        return
    end
    local excluded = ExcludedClassIDs()
    if #excluded == #CLASS_IDS then return end
    local filters = #excluded > 0 and { classIDs = excluded, raceIDs = {}, uiMapIDs = {} } or nil
    if #searches == 0 then searches[1] = { low = db.low, high = db.high } end

    local search = searches[1]
    local request = { search = search }
    pending = request
    lastWhoAt = GetTime()
    scanMessage = (Tr["Ожидание ответа на /who %s..."]):format(SearchText(search))
    C_FriendList.SetWhoToUi(true)
    ownSend = true
    local ok = pcall(C_FriendList.SendWho, SearchText(search), nil, filters)
    ownSend = false
    if not ok then
        BlockSearch()
        return
    end
    C_Timer.After(WHO_TIMEOUT, function()
        if pending == request then
            FinishSearch()
            scanMessage = Tr["Сервер не ответил. Повторите запрос или импортируйте список из вкладки «Кто»."]
            Refresh()
        end
    end)
    Refresh()
end

local function OnCandidateClick(row, button)
    local candidate = row.candidate
    if not candidate then return end
    if button == "RightButton" then
        if Readable(candidate.name, "string") then
            ChatFrameUtil.SendTell(candidate.name)
        end
        return
    end
    selected = candidate.key
    Refresh()
end

local function WhisperCandidate(candidate)
    local now = GetServerTime()
    local lastWhisper = db.whispered[candidate.key]
    if lastWhisper and lastWhisper + CONTACT_LIFETIME > now then
        return Tr["Личное сообщение уже отправлялось."]
    end
    local message, issue = WhisperDetails()
    if issue then return issue end
    if C_ChatInfo.InChatMessagingLockdown() then
        return Tr["Игра сейчас ограничивает отправку личных сообщений."]
    end
    if not SendChat(message, "WHISPER", candidate.name) then
        return Tr["Личное сообщение не удалось отправить."]
    end
    db.whispered[candidate.key] = now
    return Tr["Личное сообщение передано игре."]
end

local function StopAuto(why)
    if not auto.on then return end
    auto.on = false
    ns.Print(Tr["автонабор остановлен"] .. (why and (": " .. why) or "") .. ".")
    Refresh()
end

-- Invites the next candidate in a whisper.
local function AutoWhisper()
    if not auto.on then return end
    local now = GetServerTime()
    if now - auto.lastWhisper < AUTO_WHISPER_GAP or C_ChatInfo.InChatMessagingLockdown() then return end
    if not CanInvite() or not ns.Perms.ICan("recruit") then return StopAuto(Tr["нет права приглашать в гильдию"]) end
    local message, issue = WhisperDetails()
    if issue then return StopAuto(issue:gsub("%.$", "")) end
    local best
    for key, c in pairs(candidates) do
        if not c.reply and key ~= prepared and not db.whispered[key] and not db.contacted[key]
            and now - c.seenAt < AUTO_FRESH and ClassAllowed(c.classID)
            and (not best or c.level > best.level or (c.level == best.level and key < best.key)) then
            best = c
        end
    end
    if not best then return end
    auto.lastWhisper = now
    if not SendChat(message, "WHISPER", best.name) then
        return StopAuto(Tr["игра не дала отправить ЛС"])
    end
    db.whispered[best.key] = now
    asked[best.key] = best
    candidates[best.key] = nil
    auto.sent = auto.sent + 1
    Refresh()
end

-- Called from a real mouse click: the only moment the game allows /who.
local function AutoScan()
    if not auto.on or pending or searchBlocked or InCombatLockdown() then return end
    if GetTime() < lastWhoAt + (#searches > 0 and AUTO_SCAN_GAP or AUTO_RESCAN_GAP) then return end
    StartSearch()
end

local clickHooked = false
local function SetAuto(on)
    if not on then return StopAuto() end
    local allowed, reason = CanInvite()
    local _, issue = WhisperDetails()
    if not allowed or issue then
        ns.Print(Tr["автонабор не включён: "] .. (reason or issue))
        Refresh()
        return
    end
    auto.on, auto.sent, auto.answered = true, 0, 0
    if not clickHooked and WorldFrame and WorldFrame.HookScript then
        clickHooked = true
        WorldFrame:HookScript("OnMouseDown", AutoScan)
    end
    StartSearch() -- the switch itself is a click
    Refresh()
end

C_Timer.NewTicker(5, AutoWhisper)

local REFUSALS = { ["нет"] = true, ["не"] = true, ["неа"] = true, ["no"] = true, ["отказ"] = true, ["отстань"] = true, ["-"] = true }

-- A whisper from someone we invited: a refusal is only counted, anything else
-- puts the player on top of the list.
local function OnInviteReply(text, sender)
    if not Readable(text, "string") or not Readable(sender, "string") then return end
    local name = CharacterName(sender)
    local key = name and name:lower()
    if not key or key == "" then return end
    local c = asked[key]
    if not c then
        -- the chat may give only the first name of a "First Surname" character
        for k, candidate in pairs(asked) do
            if k:sub(1, #key + 1) == key .. " " then
                if c then return end
                c = candidate
            end
        end
    end
    if not c then return end
    asked[c.key] = nil
    auto.answered = auto.answered + 1
    local lower = ns.Lower(text)
    local refused = REFUSALS[lower:match("^%s*([^%s,%.!]+)") or ""] and not lower:find("^%s*не против")
    if not refused and not db.contacted[c.key] then
        c.reply, c.seenAt = text:gsub("|", " "), GetServerTime()
        candidates[c.key] = c
        if not prepared then selected = c.key end
        ns.Notice.Banner(Tr["Ответ на приглашение"], (Tr["%s, %d ур.: %s"]):format(c.name, c.level, c.reply))
    end
    Refresh()
end

local function PrepareInvite()
    if not CanInvite() then
        return
    end
    Refresh()
    if not selected then return end
    local candidate = candidates[selected]
    inviteWhisperStatus = WhisperCandidate(candidate)
    prepared = candidate.key
    SetCommand("/ginvite " .. candidate.name, true)
    Refresh(true)
end

local function RecordInvite(key, keepTimestamp)
    if not key or key == "" then return end
    local now = GetServerTime()
    local stamp = db.contacted[key]
    if not keepTimestamp or not stamp or stamp + CONTACT_LIFETIME <= now then
        db.contacted[key] = now
    end
    if candidates[key] then
        candidates[key] = nil
        Refresh()
    end
end

local function MarkInvite()
    if prepared and candidates[prepared] and CanInvite() then RecordInvite(prepared) end
end

local function AddInviteOutcomePattern(messageFormat)
    if not Readable(messageFormat, "string") then return end
    local escaped = messageFormat:gsub("%%1%$s", "%%s"):gsub("(%p)", "%%%1")
    local pattern, replacements = escaped:gsub("%%%%s", "(.+)")
    if replacements == 1 then
        inviteOutcomePatterns[#inviteOutcomePatterns + 1] = "^" .. pattern .. "$"
    end
end

local function OnSystemMessage(message)
    if not Readable(message, "string") then return end
    for _, pattern in ipairs(inviteOutcomePatterns) do
        local target = message:match(pattern)
        if target then
            local name = CharacterName(target:match("|Hplayer:([^:|]+)") or target)
            if name then RecordInvite(name:lower(), true) end
            return
        end
    end
end

local function OnInviteSubmitted(target)
    local name = CharacterName(target)
    if not name or name == "" then return end
    local key = name:lower()
    -- Update the addon after Blizzard finishes handling the player's chat command.
    C_Timer.After(0, function() RecordInvite(key) end)
end

local function SkipCandidate()
    local key = prepared or selected
    if not key then return end
    skipped[key] = true
    candidates[key] = nil
    Refresh()
end

---------------------------------------------------------------------------
-- The "Набор" page, in the window's style (ns.UI widgets).
---------------------------------------------------------------------------

local function ClassMenu(inPlace)
    local UI = ns.UI
    local function Changed()
        searches = {}
        lastResult = ""
        if not pending and not searchBlocked then
            scanMessage = Tr["Список отфильтрован. Запустите поиск для новых результатов."]
        end
        Refresh()
        ClassMenu(true)
    end
    local items = {
        { text = Tr["Выбрать все"], keepOpen = true, func = function() db.excludedClasses = {} Changed() end },
        { text = Tr["Снять все"], keepOpen = true, func = function()
            for _, classID in ipairs(CLASS_IDS) do db.excludedClasses[classID] = true end
            Changed()
        end },
        { separator = true },
    }
    for _, classID in ipairs(CLASS_IDS) do
        if classNames[classID] then
            local info = C_CreatureInfo.GetClassInfo(classID)
            items[#items + 1] = {
                text = classNames[classID], checked = ClassAllowed(classID),
                color = info and UI.ClassColor(info.classFile) or nil,
                keepOpen = true,
                func = function()
                    db.excludedClasses[classID] = not db.excludedClasses[classID] or nil
                    Changed()
                end,
            }
        end
    end
    UI.ContextMenu(Tr["Классы в поиске"], items, inPlace)
end

local function CommunityMenu()
    local items = {
        { text = Tr["Без ссылки"], checked = db.communityID == nil, func = function()
            db.communityID, communityRequest, loadedCommunityID = nil, nil, nil
            announcementMessage = nil
            RefreshAnnouncement()
        end },
    }
    if C_Club and not C_ChatInfo.InChatMessagingLockdown() then
        local ok, clubs = pcall(C_Club.GetSubscribedClubs)
        if ok and Readable(clubs, "table") then
            for _, club in ipairs(clubs) do
                if IsCommunity(club) then
                    local id = club.clubId
                    items[#items + 1] = { text = club.name, checked = db.communityID == id, func = function()
                        db.communityID, communityRequest, loadedCommunityID = id, nil, nil
                        announcementMessage = nil
                        RequestCommunityTickets()
                    end }
                end
            end
        end
    end
    ns.UI.ContextMenu(Tr["Ссылка на сообщество"], items)
end

-- Asks before a recruiting text is replaced: shows the old one and the new one.
local function ConfirmText(question, old, new, onYes)
    local function Shown(text) return text:find("%S") and ("«" .. text .. "»") or Tr["пусто"] end
    ns.UI.Confirm((Tr["%s\n\n|cffa39780Было:|r %s\n\n|cffffcc44Станет:|r %s"]):format(question, Shown(old), Shown(new)),
        Tr["Сохранить"], onYes)
end

-- A text field that changes nothing until the player confirms it. Editing starts
-- with the pencil or a click into the field; the check mark (or Enter) asks and
-- saves, the cross puts the saved text back.
--   spec = { y, x, w, placeholder, question, saved = fn() -> text, check = fn(text) -> problem or nil,
--            save = fn(text), refresh = fn(), ready = fn() -> ready-made text or nil }
local function TextEditor(parent, spec)
    local UI = ns.UI
    local box = UI.EditBox(parent, spec.w - 68 - 116, 26, spec.placeholder)
    box:SetPoint("TOPLEFT", spec.x, spec.y)
    box.edit = UI.Button(parent, 62, 26, nil, "dark", "pencil", UI.C.gold)
    box.edit:SetPoint("LEFT", box, "RIGHT", 6, 0)
    box.save = UI.Button(parent, 28, 26, nil, "green", "check")
    box.save:SetPoint("LEFT", box, "RIGHT", 6, 0)
    box.cancel = UI.Button(parent, 28, 26, nil, "dark", "close")
    box.cancel:SetPoint("LEFT", box.save, "RIGHT", 6, 0)
    box.fill = UI.Button(parent, 110, 26, Tr["Подставить"], "dark", "pencil", UI.C.gold)
    box.fill:SetPoint("LEFT", box, "RIGHT", 74, 0)
    UI.Tooltip(box.fill, Tr["Подставить готовый текст"],
        Tr["Приглашение с названием вашей гильдии и упоминанием аддона. Перед заменой покажем старый и новый текст."])
    UI.Tooltip(box.edit, Tr["Изменить"], Tr["Новый текст начнёт действовать после подтверждения."])
    UI.Tooltip(box.save, Tr["Сохранить"], Tr["Показать старый и новый текст и сохранить."])
    UI.Tooltip(box.cancel, Tr["Отменить"], Tr["Вернуть сохранённый текст."])

    function box:SetEditing(on)
        self.editing, self.problem = on, nil
        self.edit:SetShown(not on)
        self.save:SetShown(on)
        self.cancel:SetShown(on)
        local color = on and UI.C.text or UI.C.dim
        self:SetTextColor(UI.Unpack(color))
        if not on then self:ClearFocus() end
        spec.refresh()
    end
    function box:Submit()
        local text = self:GetText()
        if text == spec.saved() then
            self:SetEditing(false)
            return
        end
        self.problem = spec.check(text)
        if self.problem then
            spec.refresh()
            return
        end
        self:ClearFocus()
        ConfirmText(spec.question, spec.saved(), text, function()
            spec.save(text)
            self:SetEditing(false)
        end)
    end

    box.edit:SetScript("OnClick", function() box:SetFocus() end)
    box.fill:SetScript("OnClick", function()
        local text = spec.ready()
        if not text then return end
        box:SetEditing(true)
        box:SetText(text)
        box:Submit()
    end)
    box.save:SetScript("OnClick", function() box:Submit() end)
    box.cancel:SetScript("OnClick", function() box:SetEditing(false) end)
    box:SetScript("OnEnterPressed", function() box:Submit() end)
    box:HookScript("OnEditFocusGained", function()
        if not box.editing then box:SetEditing(true) end
    end)
    -- Clicked into the field and left it without a change.
    box:HookScript("OnEditFocusLost", function()
        if box.editing and box:GetText() == spec.saved() then box:SetEditing(false) end
    end)
    box:HookScript("OnTextChanged", function(_, userInput)
        if not userInput then return end
        box.problem = nil
        spec.refresh()
    end)
    box.save:Hide()
    box.cancel:Hide()
    box:SetTextColor(UI.Unpack(UI.C.dim))
    return box
end

-- Builds the recruiting page inside `host` (the "Набор" page of the main window).
local function BuildWindow(host)
    local UI = ns.UI
    local C, Text = UI.C, UI.Text
    local w, h = host:GetWidth(), host:GetHeight()
    window = CreateFrame("Frame", nil, host)
    window:SetAllPoints()

    -- Search and candidates
    local textsH = 150
    local searchH = h - textsH - 8
    local sp = UI.Panel(window, w, searchH)
    sp:SetPoint("TOPLEFT")
    UI.PanelHeader(sp, "search", Tr["Поиск игроков без гильдии"])
    window.count = Text(sp, 12, C.dim)
    window.count:SetPoint("TOPRIGHT", -12, -13)

    local lvl = Text(sp, 13, C.dim)
    lvl:SetPoint("TOPLEFT", 14, -52)
    lvl:SetText(Tr["Уровни"])
    local function LevelBox(value)
        local box = UI.EditBox(sp, 40, 26)
        box:SetNumeric(true)
        box:SetMaxLetters(2)
        box:SetText(tostring(value))
        return box
    end
    window.low = LevelBox(db.low)
    window.low:SetPoint("LEFT", lvl, "RIGHT", 8, 0)
    local dash = Text(sp, 13, C.dim)
    dash:SetPoint("LEFT", window.low, "RIGHT", 4, 0)
    dash:SetText("—")
    window.high = LevelBox(db.high)
    window.high:SetPoint("LEFT", dash, "RIGHT", 4, 0)
    window.scan = UI.Button(sp, 170, 26, Tr["Найти игроков"], "gold", "search", C.gold)
    window.scan:SetPoint("LEFT", window.high, "RIGHT", 10, 0)
    window.scan:SetScript("OnClick", StartSearch)
    window.import = UI.Button(sp, 120, 26, Tr["Импорт /who"], "dark")
    window.import:SetPoint("LEFT", window.scan, "RIGHT", 6, 0)
    window.import:SetScript("OnClick", function()
        if not pending and SaveSearchRange() then ReportResults(db.low, db.high) end
    end)
    UI.Tooltip(window.import, Tr["Импорт /who"], Tr["Забрать игроков без гильдии из списка, который сейчас открыт во вкладке «Кто»."])
    window.classFilter = UI.Button(sp, 140, 26, Tr["Классы: все"], "dark", "arrow_down", C.gold)
    window.classFilter:SetPoint("LEFT", window.import, "RIGHT", 6, 0)
    window.classFilter:SetScript("OnClick", function() ClassMenu() end)

    window.scanStatus = Text(sp, 12, C.text)
    window.scanStatus:SetPoint("TOPLEFT", 14, -86)
    window.scanStatus:SetPoint("RIGHT", -290, 0)
    window.scanStatus:SetWordWrap(false)
    window.auto = UI.Toggle(sp, false, SetAuto)
    window.auto:SetPoint("TOPRIGHT", -14, -84)
    window.autoLabel = Text(sp, 12, C.gold)
    window.autoLabel:SetPoint("RIGHT", window.auto, "LEFT", -8, 0)
    window.autoLabel:SetJustifyH("RIGHT")
    UI.Tooltip(window.auto, Tr["Автонабор"],
        Tr["Сам пишет кандидатам приглашение из поля «Личное сообщение»: одному игроку раз в 30 секунд, "]
        .. Tr["каждому не чаще раза в 2 недели. Список обновляется сам, когда вы щёлкаете мышью по игровому миру: "]
        .. Tr["без щелчка игра не разрешает поиск. Кто ответил, поднимается наверх списка. "]
        .. Tr["Окно можно закрыть. Выключается при выходе из игры."])
    window.scanResult = Text(sp, 11, C.dim)
    window.scanResult:SetPoint("TOPLEFT", 14, -104)
    window.scanResult:SetPoint("RIGHT", -14, 0)

    local cols = { { Tr["Персонаж"], 8 }, { Tr["Ур."], 220 }, { Tr["Класс"], 262 }, { Tr["Зона"], 400 } }
    for _, c in ipairs(cols) do
        local t = Text(sp, 11, C.gold)
        t:SetPoint("TOPLEFT", 8 + c[2], -124)
        t:SetText(c[1])
    end
    local rowsH = searchH - 140 - 78
    local rows = math.max(3, math.floor(rowsH / 22))
    window.list = UI.ScrollList(sp, rows, 22, function(row)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.sel = UI.Solid(row, "BACKGROUND", 1, 0.75, 0.3, 0.16, 1)
        row.sel:SetAllPoints()
        row.name = Text(row, 13, C.text)
        row.name:SetPoint("LEFT", 6, 0)
        row.name:SetWidth(206)
        row.name:SetWordWrap(false)
        row.level = Text(row, 12, C.text)
        row.level:SetPoint("LEFT", 220, 0)
        row.class = Text(row, 12, C.dim)
        row.class:SetPoint("LEFT", 262, 0)
        row.class:SetWidth(132)
        row.class:SetWordWrap(false)
        row.area = Text(row, 12, C.dim)
        row.area:SetPoint("LEFT", 400, 0)
        row.area:SetPoint("RIGHT", -4, 0)
        row.area:SetWordWrap(false)
        row:SetScript("OnClick", OnCandidateClick)
        UI.Tooltip(row, nil, Tr["Левый клик — выбрать, правый — написать в личку."])
    end, function(row, c)
        row.candidate = c
        local info = c.classID and C_CreatureInfo.GetClassInfo(c.classID)
        local color = info and UI.ClassColor(info.classFile) or C.text
        row.sel:SetShown(c.key == selected)
        row.name:SetText(c.name)
        row.name:SetTextColor(UI.Unpack(color))
        row.level:SetText(c.level)
        row.class:SetText(c.class)
        row.area:SetText(c.reply and (Tr["|cff59eb4dответ:|r "] .. c.reply) or c.area)
    end)
    window.list:SetPoint("TOPLEFT", 8, -140)
    window.list:SetPoint("RIGHT", -8, 0)
    window.empty = UI.EmptyText(sp, Tr["Кандидатов пока нет: нажмите «Найти игроков»."], -146)

    window.inviteStatus = Text(sp, 12, C.text)
    window.inviteStatus:SetPoint("BOTTOMLEFT", 14, 50)
    window.inviteStatus:SetPoint("RIGHT", -14, 0)
    window.prepare = UI.Button(sp, 170, 28, Tr["Личка и /ginvite"], "green", "person_add")
    window.prepare:SetPoint("BOTTOMLEFT", 12, 12)
    window.prepare:SetScript("OnClick", PrepareInvite)
    UI.Tooltip(window.prepare, Tr["Личка и /ginvite"],
        Tr["Отправить игроку личное сообщение и подготовить команду /ginvite: скопируйте её в чат и нажмите Enter."])
    window.mark = UI.Button(sp, 120, 28, Tr["Отправлено"], "dark", "check")
    window.mark:SetPoint("LEFT", window.prepare, "RIGHT", 6, 0)
    window.mark:SetScript("OnClick", MarkInvite)
    UI.Tooltip(window.mark, Tr["Отметить отправленным"], Tr["Игрок пропадёт из списка на 2 недели."])
    window.skip = UI.Button(sp, 110, 28, Tr["Пропустить"], "dark", "close")
    window.skip:SetPoint("LEFT", window.mark, "RIGHT", 6, 0)
    window.skip:SetScript("OnClick", SkipCandidate)
    window.command = UI.EditBox(sp, w - 12 - 170 - 6 - 120 - 6 - 110 - 10 - 14, 28, Tr["здесь появится /ginvite"])
    window.command:SetPoint("LEFT", window.skip, "RIGHT", 10, 0)
    window.command.value = ""
    window.command:HookScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(self.value)
            self:HighlightText()
        end
    end)
    window.command:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    window.command:SetScript("OnKeyDown", function(box, key)
        if key ~= "C" or not prepared or not (IsControlKeyDown() or IsMetaKeyDown()) then return end
        local command = box.value
        -- Let the edit box complete the native copy before releasing keyboard focus.
        C_Timer.After(0.05, function()
            if box.value == command and box:HasFocus() then box:ClearFocus() end
        end)
    end)
    UI.Tooltip(window.command, Tr["Команда приглашения"], "Ctrl+C > Enter > Ctrl+V > Enter.")

    -- Texts: whisper and announcement
    local tp = UI.Panel(window, w, textsH)
    tp:SetPoint("TOPLEFT", 0, -searchH - 8)
    UI.PanelHeader(tp, "megaphone", Tr["Тексты"])
    window.whisperTextStatus = Text(tp, 11, C.red)
    window.whisperTextStatus:SetPoint("TOPRIGHT", -12, -6)
    window.whisperTextStatus:SetJustifyH("RIGHT")
    window.announcementStatus = Text(tp, 11, C.dim)
    window.announcementStatus:SetPoint("TOPRIGHT", -12, -20)
    window.announcementStatus:SetJustifyH("RIGHT")
    local x, fw = 150, w - 150 - 12
    local function Label(y, text)
        local t = Text(tp, 13, C.dim)
        t:SetPoint("TOPLEFT", 14, y - 6)
        t:SetText(text)
    end
    Label(-42, Tr["Личное сообщение"])
    window.whisperText = TextEditor(tp, {
        x = x, y = -42, w = fw, placeholder = Tr["пусто — личку не отправлять"],
        question = Tr["Изменить личное сообщение?"],
        saved = function() return (WhisperDetails()) end,
        check = function(text)
            if #text > MAX_CHAT_BYTES then return (Tr["Сократите текст до %d байт."]):format(MAX_CHAT_BYTES) end
        end,
        save = function(text) db.whisperText = text end,
        refresh = RefreshWhisperText,
        ready = function() return ReadyText(READY_WHISPERS) end,
    })
    UI.Tooltip(window.whisperText, Tr["Личное сообщение"],
        Tr["Уходит игроку по кнопке «Личка и /ginvite», не чаще раза в 2 недели одному игроку."])

    Label(-76, Tr["Объявление"])
    window.announcementText = TextEditor(tp, {
        x = x, y = -76, w = fw, placeholder = Tr["текст для канала «Общий»"],
        question = Tr["Изменить объявление?"],
        saved = function() return (AnnouncementDetails()) or "" end,
        check = function(text)
            if not text:find("%S") then return Tr["Введите текст объявления."] end
            if #text > MAX_CHAT_BYTES then return (Tr["Сократите текст до %d байт."]):format(MAX_CHAT_BYTES) end
        end,
        save = function(text)
            db.announcementText = text
            announcementMessage = nil
        end,
        refresh = RefreshAnnouncement,
        ready = ReadyAnnouncement,
    })

    window.announce = UI.Button(tp, 190, 28, Tr["Объявить в «Общий»"], "gold", "megaphone", C.gold)
    window.announce:SetPoint("TOPRIGHT", -12, -110)
    Label(-110, Tr["Сообщество"])
    window.announce:SetScript("OnClick", SendAnnouncement)
    window.yell = UI.Button(tp, 130, 28, Tr["Крикнуть"], "gold", "megaphone", C.gold)
    window.yell:SetPoint("RIGHT", window.announce, "LEFT", -6, 0)
    window.yell:SetScript("OnClick", YellAnnouncement)
    UI.Tooltip(window.yell, Tr["Крикнуть"], Tr["Тот же текст объявления криком: его услышат игроки рядом с вами."])
    window.community = UI.Button(tp, 230, 28, Tr["Без ссылки"], "dark", "arrow_down", C.gold)
    window.community:SetPoint("TOPLEFT", x, -110)
    window.community:SetScript("OnClick", CommunityMenu)
    UI.Tooltip(window.community, Tr["Ссылка на сообщество"],
        Tr["Добавить к объявлению ссылку-приглашение в сообщество (создаётся в окне «Сообщества»)."])
    window.reloadCommunity = UI.Button(tp, 32, 28, nil, "dark", "refresh", C.gold)
    UI.Tooltip(window.reloadCommunity, Tr["Обновить ссылку"], Tr["Заново получить у игры ссылку на сообщество."])
    window.reloadCommunity:SetPoint("LEFT", window.community, "RIGHT", 6, 0)
    window.reloadCommunity:SetScript("OnClick", RequestCommunityTickets)

    window:SetScript("OnHide", function()
        window.command:ClearFocus()
        window.whisperText:ClearFocus()
        window.announcementText:ClearFocus()
    end)
    window:SetScript("OnShow", function()
        RequestCommunityTickets()
        Refresh()
    end)
    local elapsed = 0
    window:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= 1 then
            elapsed = 0
            Refresh()
        end
    end)
end

local function ToggleWindow()
    if ns.OpenMain then ns.OpenMain("recruit") end
end

-- Recruiting functions used by the main window.
ns.Recruit = {
    Build = function(host)
        if window then return end
        BuildWindow(host)
        RequestCommunityTickets()
        Refresh()
    end,
    Refresh = function() Refresh() end,
    -- Asks first; onDone() after the player agreed.
    SetAnnouncement = function(text, onDone)
        ConfirmText(Tr["Заменить объявление в наборе?"], (AnnouncementDetails()) or "", text, function()
            db.announcementText = text
            announcementMessage = nil
            if window then window.announcementText:SetEditing(false) end
            if onDone then onDone() end
        end)
    end,
    Window = function() return window end, -- for debugging
    Auto = auto, AutoWhisper = AutoWhisper, AutoScan = AutoScan, -- for tests
}

local function PlaceMinimapButton(button)
    local angle = math.rad(db.minimapAngle)
    local x, y = math.cos(angle), math.sin(angle)
    local radiusX = Minimap:GetWidth() / 2 + 5
    local radiusY = Minimap:GetHeight() / 2 + 5
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then
        local largest = math.max(math.abs(x), math.abs(y))
        x, y = x / largest, y / largest
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x * radiusX, y * radiusY)
end

local function DragMinimapButton(button)
    local centerX, centerY = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    if not Readable(centerX, "number") or not Readable(centerY, "number")
        or not Readable(scale, "number") or scale <= 0 then
        return
    end
    local x, y = GetCursorPosition()
    x, y = x / scale - centerX, y / scale - centerY
    if x == 0 and y == 0 then return end
    db.minimapAngle = math.deg(math.atan2(y, x)) % 360
    PlaceMinimapButton(button)
end

local function StopMinimapDrag(button)
    button:SetScript("OnUpdate", nil)
end

local function CreateMinimapButton()
    if not Minimap then return end
    local button = CreateFrame("Button", "GuildCrownMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(24, 24)
    background:SetPoint("CENTER")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\GuildCrown\\icon")
    icon:SetSize(21, 21)
    icon:SetPoint("CENTER")

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(50, 50)
    border:SetPoint("TOPLEFT")

    -- What waits for the player (ui/Alerts.lua): a red counter on the button.
    local badge = CreateFrame("Frame", nil, button)
    badge:SetSize(16, 14)
    badge:SetPoint("TOPRIGHT", 4, 2)
    badge:SetFrameLevel(button:GetFrameLevel() + 2)
    local badgeBg = badge:CreateTexture(nil, "ARTWORK")
    badgeBg:SetAllPoints()
    badgeBg:SetTexture("Interface\\Buttons\\WHITE8X8")
    badgeBg:SetVertexColor(0.78, 0.12, 0.06, 1)
    local badgeText = badge:CreateFontString(nil, "OVERLAY")
    badgeText:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    badgeText:SetPoint("CENTER", 0, 0)
    badge:Hide()
    function ns.SetMinimapBadge(n)
        badge:SetShown(n > 0)
        badgeText:SetText(n > 99 and "99+" or tostring(n))
        badge:SetWidth(math.max(14, (badgeText:GetStringWidth() or 6) + 6))
    end

    -- Groups being gathered in the guild (ui/GroupAlerts.lua): a green counter.
    local groups = CreateFrame("Frame", nil, button)
    groups:SetSize(16, 14)
    groups:SetPoint("BOTTOMLEFT", -4, -2)
    groups:SetFrameLevel(button:GetFrameLevel() + 2)
    local groupsBg = groups:CreateTexture(nil, "ARTWORK")
    groupsBg:SetAllPoints()
    groupsBg:SetTexture("Interface\\Buttons\\WHITE8X8")
    groupsBg:SetVertexColor(0.12, 0.42, 0.10, 1)
    local groupsText = groups:CreateFontString(nil, "OVERLAY")
    groupsText:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    groupsText:SetPoint("CENTER", 0, 0)
    groups:Hide()
    button.groups = groups
    function ns.SetMinimapGroups(n)
        groups:SetShown(n > 0)
        groupsText:SetText(n > 99 and "99+" or tostring(n))
        groups:SetWidth(math.max(14, (groupsText:GetStringWidth() or 6) + 6))
    end

    -- The page a click opens because someone waits there, or nil.
    local function WaitingPage()
        for _, a in ipairs((ns.Alerts.List())) do
            if a.go then return not ns.IsPageShown(a.key) and a or nil end
        end
    end

    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            ns.OpenMain("recruit")
            return
        end
        local a = WaitingPage()
        if not a then ns.ToggleMain()
        elseif a.key == "messages" then ns.OpenMessages()
        else ns.OpenMain(a.key) end
    end)
    button:SetScript("OnEnter", function(self)
        if self:GetScript("OnUpdate") then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("GuildCrown")
        GameTooltip:AddLine(Tr["Управление гильдией"], 1, 1, 1)
        for _, a in ipairs((ns.Alerts.List())) do GameTooltip:AddLine(a.text, 1, 0.45, 0.3) end
        local gathering = ns.GroupAlerts.List()
        if #gathering > 0 then
            GameTooltip:AddLine((Tr["Собирают группы: %d"]):format(#gathering), 0.45, 0.9, 0.4)
            for i = 1, math.min(5, #gathering) do
                GameTooltip:AddLine("  " .. gathering[i].name .. ": " .. ns.GroupAlerts.Text(gathering[i].p), 0.8, 0.8, 0.8)
            end
        end
        local go = WaitingPage()
        GameTooltip:AddLine(go and (go.key == "messages" and Tr["Левый клик — открыть сообщения"]
            or Tr["Левый клик — открыть запросы в группу"]) or Tr["Левый клик — главное окно"])
        GameTooltip:AddLine(Tr["Правый клик — набор в гильдию"])
        GameTooltip:AddLine(Tr["Перетащите, чтобы переместить кнопку"])
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", DragMinimapButton)
    end)
    button:SetScript("OnDragStop", StopMinimapDrag)
    button:SetScript("OnHide", StopMinimapDrag)
    PlaceMinimapButton(button)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("WHO_LIST_UPDATE")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:RegisterEvent("CLUB_TICKETS_RECEIVED")
events:RegisterEvent("INITIAL_CLUBS_LOADED")
events:RegisterEvent("CHAT_MSG_WHISPER")
events:SetScript("OnEvent", function(self, event, name, functionName)
    if event == "ADDON_LOADED" and name == addonName then
        self:UnregisterEvent(event)
        db = type(GuildCrownDB) == "table" and GuildCrownDB or {}
        GuildCrownDB = db
        db.low = Integer(db.low, 1, MAX_LEVEL) or 1
        db.high = Integer(db.high, db.low, MAX_LEVEL) or MAX_LEVEL
        local savedClasses = type(db.excludedClasses) == "table" and db.excludedClasses or {}
        db.excludedClasses = {}
        for _, classID in ipairs(CLASS_IDS) do
            if savedClasses[classID] == true then db.excludedClasses[classID] = true end
        end
        LoadClassNames()
        db.interval = nil
        db.lastInviteAt = nil
        db.lastAnnouncementAt = nil
        if type(db.communityID) ~= "number" then db.communityID = nil end
        if type(db.announcementText) ~= "string" then db.announcementText = nil end
        if type(db.whisperText) ~= "string" then db.whisperText = nil end
        if type(db.minimapAngle) ~= "number" or db.minimapAngle ~= db.minimapAngle
            or db.minimapAngle < 0 or db.minimapAngle >= 360 then
            db.minimapAngle = MINIMAP_DEFAULT_ANGLE
        end
        db.contacted = type(db.contacted) == "table" and db.contacted or {}
        db.whispered = type(db.whispered) == "table" and db.whispered or {}
        local now = GetServerTime()
        PruneContactHistory(db.contacted, now)
        PruneContactHistory(db.whispered, now)

        hooksecurefunc(C_FriendList, "SendWho", function()
            lastWhoAt = GetTime()
            if pending and not ownSend then pending.interrupted = true end
        end)
        if C_GuildInfo and C_GuildInfo.Invite then
            hooksecurefunc(C_GuildInfo, "Invite", OnInviteSubmitted)
        end
        SLASH_GUILDCROWN1 = "/gcrown"
        SLASH_GUILDCROWN2 = "/guildcrown"
        SlashCmdList.GUILDCROWN = function(input)
            if ns.SlashCommand and ns.SlashCommand(input) then return end
            ns.ToggleMain()
        end
        SLASH_GUILDCROWNRECRUIT1 = "/grecruit"
        SLASH_GUILDCROWNRECRUIT2 = "/guildrecruit"
        SlashCmdList.GUILDCROWNRECRUIT = ToggleWindow
        AddInviteOutcomePattern(ERR_GUILD_INVITE_S)
        AddInviteOutcomePattern(ERR_GUILD_DECLINE_S)
        AddInviteOutcomePattern(ERR_GUILD_DECLINE_AUTO_S)
        AddInviteOutcomePattern(ERR_ALREADY_INVITED_TO_GUILD_S)
        AddInviteOutcomePattern(ERR_GUILD_JOIN_S)
        if #inviteOutcomePatterns > 0 then
            self:RegisterEvent("CHAT_MSG_SYSTEM")
            self:RegisterEvent("UI_INFO_MESSAGE")
        end
        self:RegisterEvent("PLAYER_LOGIN")
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        CreateMinimapButton()
    elseif event == "INITIAL_CLUBS_LOADED" then
        if window and window:IsShown() then RequestCommunityTickets() end
    elseif event == "CLUB_TICKETS_RECEIVED" and db and Readable(name, "number") and name == db.communityID then
        communityRequest = nil
        loadedCommunityID = name
        if window and window:IsShown() then RefreshAnnouncement() end
    elseif event == "CHAT_MSG_WHISPER" then
        OnInviteReply(name, functionName)
    elseif event == "CHAT_MSG_SYSTEM" then
        OnSystemMessage(name)
    elseif event == "UI_INFO_MESSAGE" then
        OnSystemMessage(functionName)
    elseif event == "WHO_LIST_UPDATE" and pending then
        local request = pending
        FinishSearch()
        if request.interrupted then
            scanMessage = Tr["Поступил другой запрос /who. Повторите поиск или импортируйте список."]
            Refresh()
        else
            local search = request.search
            ReportResults(search.low, search.high, search)
        end
    elseif sendingChat and name == addonName
        and (event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN") then
        chatBlocked = true
    elseif pending and name == addonName and type(functionName) == "string"
        and functionName:find("SendWho", 1, true) then
        BlockSearch()
    end
end)
