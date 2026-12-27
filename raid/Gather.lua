-- GuildCrown: "Объявить сбор" on a raid's card: invites everyone from the raid's list who is
-- online and has not refused. A party has five places, so without a group only four are asked
-- at first; as soon as somebody joins the party becomes a raid and the rest are asked.

local _, ns = ...
local Tr = ns.Tr

local G = { FIRST = 4, NEXT = 65, LIFE = 900 } -- an invitation lives a minute
ns.RaidGather = G

local run -- { queue = { names for the invitation }, till }

local function MayInvite()
    return not IsInGroup() or UnitIsGroupLeader("player")
        or IsInRaid() and UnitIsGroupAssistant and UnitIsGroupAssistant("player") or false
end

-- Whom to ask: names for the invitation; how many are offline, how many are not sure.
function G.List(d)
    local names, offline, unsure = {}, 0, 0
    local here, guests = ns.Loot.GroupNames(), {}
    local e = d.ev and ns.Events.Get(d.ev)
    if e and e.al then
        for _, p in ipairs(ns.AllyEvents.Guests(d.ev, e)) do guests[p.name] = true end
    end
    for name, code in pairs(ns.RaidReport.Plan(d)) do
        if not ns.IsMe(name) and not here[name] and not ns.Raids.IsBench(d, name) then
            if code == "M" then
                unsure = unsure + 1
            elseif code ~= "N" then
                local m = ns.Roster.Get(name)
                if m and m.online then names[#names + 1] = m.fullName or name
                elseif not m and guests[name] then names[#names + 1] = name -- is he online: not known
                else offline = offline + 1 end
            end
        end
    end
    table.sort(names)
    return names, offline, unsure
end

local function Ask(count)
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    for _ = 1, math.min(count, #run.queue) do pcall(invite, table.remove(run.queue, 1)) end
end

local function Step()
    if not run then return end
    if ns.Now() > run.till or not MayInvite() then run = nil return end
    if IsInRaid() then
        Ask(#run.queue)
        run = nil
    elseif IsInGroup() then
        -- GROUP_ROSTER_UPDATE comes when it is a raid
        local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
        if convert then pcall(convert) end
    else
        Ask(G.FIRST)
        -- Nobody of these came: the next ones.
        local mine = run
        if #run.queue > 0 then
            C_Timer.After(G.NEXT, function() if run == mine and not IsInGroup() then Step() end end)
        end
    end
end

ns.On("GROUP_ROSTER_UPDATE", function() if run then Step() end end)

-- Returns ok, error or the number of players to ask.
function G.Start(d)
    if not MayInvite() then return false, Tr["Приглашать может только лидер группы."] end
    local names = G.List(d)
    if #names == 0 then return false, Tr["Звать некого: никого из списка нет в сети, или все уже в группе."] end
    local count = #names -- Step takes names off the queue
    run = { queue = names, till = ns.Now() + G.LIFE }
    Step()
    return true, count
end
