-- The history of the guild chat, faults found by the review before 1.50.0. Each case is a new session.
local dir = arg[0]:match("^(.*/)") or "./"
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info == nil and "" or tostring(info)) ERRORS = ERRORS + 1 end end
local ns, Ch
local id = 0
local function say(text, who) id = id + 1 FireEvent("CHAT_MSG_GUILD", text, who or "Рядовой-Realm", "", "", "", "", 0, 0, "", 0, id, nil) end
local function gm(t,text,who,pos) return {messageId={epoch=math.floor(t*1e6),position=pos or 1},content=text,author={name=who or "Рядовой",guid=""}} end
local function dm(t,text) return {messageId={epoch=math.floor(t*1e6),position=1},content=text,author={name="phone",discordInfo={fromDiscord=true,type=2,globalName="phone",lastOnlineName=""}}} end
local function club(hist,streams,limited)
 _G.C_Club={GetGuildClubId=function() return 7 end,GetStreams=function() return streams or {{streamId=1,streamType=1}} end,
 IsSubscribedToStream=function() return true end,FocusStream=function() return true end,
 GetMessageRanges=function(_,s) local h=hist[s] return h and #h>0 and {{oldestMessageId=h[1].messageId,newestMessageId=h[#h].messageId}} or {} end,
 GetMessagesBefore=function(_,s,m,n) local r={} for _,x in ipairs(hist[s]) do if x.messageId.epoch<=m.epoch then r[#r+1]=x end end while #r>n do table.remove(r,1) end return r end,
 IsBeginningOfStream=function(_,s,m) return not limited and m.epoch==hist[s][1].messageId.epoch end,
 RequestMoreMessagesBefore=function() ASKED=(ASKED or 0)+1 return false end}
end

local T
local function session(list, at)
  _G.C_Club = nil
  ns = dofile(dir .. "run2.lua") if at then NOW = at end T = T or NOW Ch = ns.GuildChat
  FireEvent("ADDON_LOADED", "GuildCrown") GuildCrownSync = GuildCrownSync or {} GuildCrownSync.gchat = { [ns.GuildKey()] = { list = list(T) } }
  FireEvent("PLAYER_LOGIN") FireEvent("GUILD_ROSTER_UPDATE") return T
end
local function texts() local r = {} for _, l in ipairs(Ch.List()) do r[#r + 1] = l.gap and "<gap>" or l.x or "LOST" end return table.concat(r, ", ") end
local function kept() local l = GuildCrownSync.gchat[ns.GuildKey()].list return function() return l end end

session(function(t) return { { t = t - 90000, n = "Рядовой", x = "A" }, { t = t - 80000, gap = true, full = true } } end)
say("live") session(kept(), T + 4000)
club({ [1] = { gm(T - 95000, "old"), gm(T - 85000, "m1"), gm(T - 40000, "m2"), gm(T, "live") } }) Ch.Restore()
check("two absences without a line between them are one", texts() == "A, <gap>, m1, m2, live", texts())

session(function(t) return { { t = t - 1000, n = "Рядовой", x = "before" } } end, T) NOW = T + 3 say("LIVE")
club({ [1] = { gm(T - 1000, "before"), gm(T - 4, "just before"), gm(T + 3, "LIVE") } }) Ch.Restore()
check("said just before coming in: not taken for the next line", texts() == "before, <gap>, just before, LIVE", texts())

session(function(t) return { { t = t - 5000, n = "Рядовой", x = "before" } } end, T)
club({ [1] = { gm(T - 6000, "older"), gm(T - 5000, "before"), gm(T - 3000, "guild") }, [3] = { dm(T - 5500, "dold"), dm(T - 2000, "discord") } },
  { { streamId = 1, streamType = 1 }, { streamId = 3, streamType = 3 } }) Ch.Restore()
check("a separate stream of Discord is read too", texts() == "before, <gap>, guild, discord", texts())

-- A line whose message is nowhere: looked for in three sessions, then left alone.
session(function(t) return { { t = t - 5000, n = "Рядовой", d = true, lost = true }, { t = t - 10, n = "Рядовой", x = "last" } } end, T)
for i = 1, 4 do
  club({ [1] = { gm(T - 6000, "older"), gm(T - 10, "last") } })
  Ch.Restore() for _ = 1, 3 do RunTimers() end
  if i < 4 then session(kept(), T + i) end
end
local first = GuildCrownSync.gchat[ns.GuildKey()].restore.first
check("what cannot be found is given up", first > T - 5000 and Ch.List()[1].tries >= 3, first - T)

session(function(t) return { { t = t - 5000, n = "Рядовой", x = "before" } } end, T)
ns.OpenMain("messages") local v = ns.MessagesView
v.new:GetScript("OnClick")(v.new) say("while picking") check("unread while a player is picked", Ch.Unread() == 1, Ch.Unread())
for _, b in ipairs({ v.pclose }) do b:GetScript("OnClick")(b) end
check("closed: read", Ch.Unread() == 0, Ch.Unread())
club({ [1] = { gm(T - 6000, "older"), gm(T - 10, "last") } })
_G.issecretvalue = function(x) return x == "hidden" end
_G.C_Club.GetMessageRanges = function() return { { oldestMessageId = { epoch = "hidden" }, newestMessageId = { epoch = 5 } } } end
NOW = NOW + 100 check("hidden parts of a message do not stop the page", pcall(v.OpenChat, "guild"))
print("ERRORS", ERRORS)
