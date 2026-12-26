-- GuildCrown: what waits for the player — unread messages, requests to join
-- their group, to join their static, unanswered roll calls, polls and events. The numbers stand on the
-- menu, their sum on the minimap button.

local _, ns = ...
local Tr = ns.Tr

local A = {}
ns.Alerts = A

-- key: the page. go: a click on the minimap button opens it.
local SOURCES = {
    { key = "groups", go = true, text = Tr["Запросов в группу: %d"], count = function() return #ns.Groups.RequestList() end },
    { key = "messages", go = true, text = Tr["Непрочитанных сообщений: %d"], count = function() return ns.Messages.Unread() end },
    { key = "statics", text = Tr["Сборов статика без ответа: %d"], count = function() return #ns.Statics.UnansweredCalls() end },
    { key = "statics", text = Tr["Заявок в ваши статики: %d"], count = function() return ns.Statics.WaitingApps() end },
    { key = "events", text = Tr["Событий без ответа: %d"], count = function() return #ns.Events.Unanswered() end },
    { key = "allies", go = true, text = Tr["Предложений союза: %d"], count = function() return ns.Allies.ICan() and ns.Allies.Incoming() or 0 end },
    { key = "allies", go = true, text = Tr["Вас просят быть послом: %d"], count = function() return ns.Allies.EnvoyQuestion() and 1 or 0 end },
    { key = "recruit", go = true, text = Tr["Заявок в гильдию: %d"], count = function() return ns.Applications.NewCount() end },
    { key = "polls", text = Tr["Опросов без ответа: %d"], count = function() return #ns.Polls.Unanswered() end },
}

local list, total = {}, 0

-- { { key, n, text, go }, ... } of what is waiting now, and the sum.
function A.List()
    return list, total
end

function A.Update()
    if not ns.Roster.loaded then return end
    list, total = {}, 0
    local pages = {} -- a page may have several sources
    for _, s in ipairs(SOURCES) do
        local n = s.count()
        pages[s.key] = (pages[s.key] or 0) + n
        if n > 0 then
            list[#list + 1] = { key = s.key, n = n, text = s.text:format(n), go = s.go }
            total = total + n
        end
    end
    for key, n in pairs(pages) do ns.SetMenuBadge(key, n) end
    if ns.SetMinimapBadge then ns.SetMinimapBadge(total) end
end

-- Records may come by the hundred: count once after them.
local waiting = false
local function Soon()
    if waiting then return end
    waiting = true
    C_Timer.After(0.3, function()
        waiting = false
        A.Update()
    end)
end

ns.Listen("MESSAGES_CHANGED", A.Update)
ns.Listen("LFG", Soon)
ns.Listen("SYNC_CHANGED", Soon)
ns.Listen("ROSTER", Soon)
C_Timer.NewTicker(60, Soon) -- polls and events end by themselves
