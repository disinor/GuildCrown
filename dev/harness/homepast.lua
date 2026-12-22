-- Home: an event leaves the list and the card as soon as it has started.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local bad = 0
local function check(what, ok) if not ok then bad = bad + 1 end print(ok and "ok" or "BAD", what) end
local R = { {"Гм Фамилия-Realm","Глава",0,60,"Воин","Оргриммар","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"} }
_G.GetNumGuildMembers = function() return #R, 1 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.UnitLevel = function() return 60 end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local E = ns.Events
local start = NOW + 600
local ok1 = E.Save(nil, { title = "Скоро", kind = "raid", at = start, note = "", aud = { k = "all" } })
local ok2 = E.Save(nil, { title = "Завтра", kind = "raid", at = start + 86400, note = "", aud = { k = "all" } })
check("saved", ok1 and ok2)
ns.OpenMain("home")
local hv = ns.HomeView
local function names()
    local t = {}
    for _, r in ipairs(hv.events.rows) do if r:IsShown() then t[#t + 1] = r.name:GetText() end end
    return table.concat(t, ",")
end
check("both before the start", names() == "Скоро,Завтра" and tostring(hv.cards.events:GetText()) == "2")
NOW = start + 1
hv.Update()
check("started one is gone", names() == "Завтра" and tostring(hv.cards.events:GetText()) == "1")
check("still on the events page", #E.List() == 2 and not E.List()[1].past)
print("ERRORS", bad)
