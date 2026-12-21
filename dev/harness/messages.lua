-- Offline messages: send, delivery to me, delivered/read marks, forged
-- records refused, recall, page and notices.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
_G.UnitIsConnected = function() return true end
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local function recv(msg, sender, dist)
  FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist or "GUILD", sender)
end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers(); RunTimers()
local M, S = ns.Messages, ns.Sync
local me = ns.PlayerName()
print("me", me)
local news, banners = {}, {}
ns.Listen("MESSAGES_NEW", function(f) for _, m in ipairs(f) do news[#news + 1] = m end end)
local oldBanner = ns.Notice.Banner
ns.Notice.Banner = function(title, text, sticky, action) banners[#banners + 1] = { title = title, text = text, action = action } return oldBanner(title, text, sticky, action) end

-- sending
check("to self refused", not M.Send(me, "привет"))
check("empty refused", not M.Send("Рядовой", "   "))
check("stranger refused", not M.Send("Никто", "привет"))
local ok, err = M.Send("Рядовой", "Привет! Завтра рейд в 20:00, |cffff0000приходи|r.")
check("send to offline member", ok)
local mine
for id, m in pairs(GuildCrownDB.msgs) do if m.out then mine = m end end
check("kept locally as waiting", mine and mine.st == "wait" and not mine.text:find("|", 1, true))
check("shared record exists", S.Get(M.COLL, mine.id) ~= nil)
check("no addon hint for Рядовой", not M.HasAddon("Рядовой"))
local long = ("я"):rep(700)
M.Send("Рядовой", long)
local longest = 0
for _, m in pairs(GuildCrownDB.msgs) do longest = math.max(longest, utf8.len(m.text)) end
check("long text cut to MAX letters", longest == M.MAX)

-- incoming
recv({ t = "HI", ver = ns.VERSION }, "Офицер Второй", "WHISPER")
local inId = S.NewId()
recv({ t = "PUT", c = M.COLL, i = inId, r = { v = NOW * 1000 + 5, a = "Офицер Второй",
  d = { to = me, from = "Офицер Второй", text = "Ты где? Ответь, когда зайдёшь.", t = NOW - 3600, e = NOW - 3600 + M.TTL } } }, "Офицер Второй")
RunTimers(); RunTimers()
check("incoming delivered locally", GuildCrownDB.msgs[inId] and not GuildCrownDB.msgs[inId].out)
local raw = S.Raw(M.COLL, inId)
check("shared copy deleted by me", raw and raw.x and ns.IsMe(raw.a))
check("MESSAGES_NEW fired once", #news == 1 and news[1].id == inId)
check("banner with Ответить", banners[#banners] and banners[#banners].title:find("Офицер", 1, true) and banners[#banners].action.label == "Ответить")
check("unread 1", M.Unread() == 1)
-- the same record again (relay) is not delivered twice
recv({ t = "RECS", recs = { { c = M.COLL, i = inId, r = { v = NOW * 1000 + 5, a = "Офицер Второй",
  d = { to = me, from = "Офицер Второй", text = "x", t = NOW, e = NOW + M.TTL } } } } }, "Офицер Второй", "WHISPER")
RunTimers(); RunTimers()
check("no double delivery", #news == 1)

-- forged
local fId = S.NewId()
recv({ t = "PUT", c = M.COLL, i = fId, r = { v = NOW * 1000 + 6, a = "Офицер Второй",
  d = { to = me, from = "Рядовой", text = "подделка", t = NOW, e = NOW + M.TTL } } }, "Офицер Второй")
RunTimers()
check("forged sender refused", GuildCrownDB.msgs[fId] == nil and S.Raw(M.COLL, fId) == nil)
recv({ t = "PUT", c = M.COLL, i = mine.id, r = { v = NOW * 1000 + 7, a = "Офицер Второй", x = true } }, "Офицер Второй")
RunTimers()
check("third party cannot delete my message", S.Get(M.COLL, mine.id) ~= nil and mine.st == "wait")

-- delivered and read
recv({ t = "PUT", c = M.COLL, i = mine.id, r = { v = NOW * 1000 + 8, a = "Рядовой", x = true } }, "Рядовой")
RunTimers(); RunTimers()
check("delivered when recipient deleted it", mine.st == "done")
recv({ t = "D", k = "msg_read", p = { mine.id } }, "Рядовой", "WHISPER")
check("read mark", mine.st == "read")
recv({ t = "D", k = "msg_read", p = { mine.id } }, "Офицер Второй", "WHISPER")

-- reading
M.MarkRead("Офицер Второй")
check("mark read", M.Unread() == 0)

-- recall
M.Send("Офицер Второй", "отзови меня")
local rid
for id, m in pairs(GuildCrownDB.msgs) do if m.text == "отзови меня" then rid = id end end
check("recall", M.Recall(rid) and GuildCrownDB.msgs[rid] == nil and S.Get(M.COLL, rid) == nil)

-- expired message of mine: lost
local ok2 = M.Send("Рядовой", "старое")
local oid
for id, m in pairs(GuildCrownDB.msgs) do if m.text == "старое" then oid = id end end
NOW = NOW + M.TTL + 10
M.Deliver()
check("expired: not delivered", GuildCrownDB.msgs[oid].st == "lost" and S.Get(M.COLL, oid) == nil)

-- conversations
local convs = M.Conversations()
check("two conversations", #convs == 2)
check("thread order", #M.Thread("Офицер Второй") == 1)

-- page
local function try(label, fn) local okp, e = pcall(fn) check(label .. (okp and "" or (": " .. tostring(e))), okp) end
try("open page", function() ns.OpenMain("messages") end)
try("open conversation", function() ns.OpenMessages("Рядовой") end)
try("send from page", function()
  local v = ns.MessagesView
  v.box:SetText("из окна")
  v.box.__scripts.OnEnterPressed(v.box)
end)
local fromPage = false
for _, m in pairs(GuildCrownDB.msgs) do if m.text == "из окна" then fromPage = true end end
check("page sends", fromPage)
try("picker", function() ns.MessagesView.new.__scripts.OnClick(ns.MessagesView.new) end)
try("delete conversation", function() M.DeleteConversation("Рядовой") end)
check("conversation gone", #M.Thread("Рядовой") == 0)
-- several new at once -> one banner
local before = #banners
for i = 1, 2 do
  recv({ t = "PUT", c = M.COLL, i = S.NewId(), r = { v = NOW * 1000 + 20 + i, a = "Офицер Второй",
    d = { to = me, from = "Офицер Второй", text = "ещё " .. i, t = NOW, e = NOW + M.TTL } } }, "Офицер Второй")
end
ns.OpenMain("guild")
RunTimers(); RunTimers()
check("one banner for several", #banners - before == 1 and banners[#banners].title:find("2", 1, true))
print("ERRORS", ERRORS)
