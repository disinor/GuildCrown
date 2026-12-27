-- The guild chat on the "Сообщения" page: kept lines, unread, sending, hidden lines.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info == nil and "" or tostring(info)) ERRORS = ERRORS + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _ = 1, 3 do RunTimers() end
local Ch, id = ns.GuildChat, 100
-- a line from Discord kept before a /reload
GuildCrownSync = GuildCrownSync or {}
GuildCrownSync.gchat = { [ns.GuildKey()] = { seen = NOW, list = { { t = NOW, n = "phone", x = "|Kx1|k", d = true, g = true }, { t = NOW, n = "Рядовой", x = "да" } } } }
local old = Ch.List()
check("an old code is dropped, other text stays", old[1].lost and old[1].x == nil and old[2].x == "да")
ns.OpenMain("home"); ns.OpenMain("messages")
check("the page opens with such a line", ns.MessagesView.chats.guild:IsShown())
ns.OpenMain("home"); table.remove(old); table.remove(old)
local function say(text, who, guid) id = id + 1; FireEvent("CHAT_MSG_GUILD", text, who or "Рядовой-Realm", "", "", "", "", 0, 0, "", 0, id, guid) end
say("всем привет"); say("|cffffffff|Hitem:19019|h[Меч]|h|r видели?")
check("kept", #Ch.List() == 2 and Ch.List()[1].n == "Рядовой" and Ch.Unread() == 2)
FireEvent("CHAT_MSG_GUILD", "повтор", "Рядовой", "", "", "", "", 0, 0, "", 0, id); check("one line once", #Ch.List() == 2)
say("я", ns.PlayerName()); check("one's own is not unread", Ch.Unread() == 2 and #Ch.List() == 3)

ns.OpenMain("home"); ns.OpenMain("messages"); local v = ns.MessagesView
local shown = {}
v.chats.guild.log.AddMessage = function(_, t) shown[#shown + 1] = t end
v.chats.guild.log.Clear = function() shown = {} end
v.OpenChat("guild")
check("opens by itself, is read", v.room == "guild" and v.chats.guild:IsShown() and not v.noSelection:IsShown() and Ch.Unread() == 0 and #shown == 3)
check("the name is a link, the item stays one", shown[1]:find("|Hgcplayer:Рядовой|h", 1, true) and shown[2]:find("|Hitem:19019|h", 1, true))
check("first in the list", v.list.items[1].room == "guild" and v.list.rows[1].name:GetText() == "Чат гильдии" and v.list.rows[1].sub:GetText():find("я$"))
say("новое"); check("a new line comes at once, read", #shown == 4 and Ch.Unread() == 0)

-- to a conversation and back
local menu; local real = ns.UI.ContextMenu
ns.UI.ContextMenu = function(_, items) menu = items end
v.chats.guild.log:GetScript("OnHyperlinkClick")(v.chats.guild.log, "gcplayer:Рядовой", "x", "LeftButton"); ns.UI.ContextMenu = real
menu[#menu].func(); check("a click on the name: their conversation", v.with == "Рядовой" and v.room == nil and v.thread:IsShown() and not v.chats.guild:IsShown())
local jumped; v.content.SetHeight = function() jumped = true end
say("тихо"); check("the open conversation does not jump", not jumped); v.content.SetHeight = nil; Ch.MarkRead()
say("ссылка |cffffffff|Hitem:1|h[Щит]|h|r"); check("unread meanwhile, no codes in the list", Ch.Unread() == 1 and #shown == 4 and v.list.rows[1].badge:IsShown() and v.list.rows[1].sub:GetText() == "Рядовой: ссылка [Щит]", v.list.rows[1].sub:GetText())
v.list.rows[1]:GetScript("OnClick")(v.list.rows[1], "LeftButton"); check("back to the chat", v.room == "guild" and v.with == nil and #shown == 6)
v.new:GetScript("OnClick")(v.new); check("choosing a player hides it", not v.chats.guild:IsShown() and v.picker:IsShown())
say("пока выбираю"); check("then lines are unread", Ch.Unread() == 1); v.OpenChat("guild")

-- Shift+click on a name
local box, put, opened = v.chats.guild.box, {}, false
box.Insert = function(_, t) put[#put + 1] = t end
local shift, menuFn, focus, game = IsShiftKeyDown, ns.UI.ContextMenu, false, nil
_G.IsShiftKeyDown = function() return true end
ns.UI.ContextMenu = function() opened = true end
box.HasFocus = function() return focus end; box.SetFocus = function() focus = true end
local util = _G.ChatFrameUtil; _G.ChatFrameUtil = { InsertLink = function(t) if game then game = t return true end return false end }
local function name() v.chats.guild.log:GetScript("OnHyperlinkClick")(v.chats.guild.log, "gcplayer:Рядовой", "x", "LeftButton") end
name(); check("no line open: into ours", put[1] == "Рядовой" and focus and not opened)
name(); check("ours is open: once", #put == 2)
focus, game = false, true; name(); check("the game's line is open: there", game == "Рядовой" and #put == 2 and not opened)
_G.IsShiftKeyDown, _G.ChatFrameUtil, ns.UI.ContextMenu, box.HasFocus, box.SetFocus = shift, util, menuFn, nil, nil

-- sending
local sent = {}; _G.C_ChatInfo = _G.C_ChatInfo or {}
C_ChatInfo.SendChatMessage = function(t, kind) sent[#sent + 1] = kind .. ":" .. t end
v.chats.guild.box:SetText("  иду  "); v.chats.guild.box:GetScript("OnEnterPressed")(v.chats.guild.box)
check("sent to the guild, the box is empty", sent[1] == "GUILD:иду" and v.chats.guild.box:GetText() == "")
v.chats.guild.box:SetText(("я"):rep(128)); v.chats.guild.send:GetScript("OnClick")(v.chats.guild.send)
check("too long: said so, the text stays", #sent == 1 and v.chats.guild.status:GetText():find("Слишком длинно") and v.chats.guild.box:GetText() ~= "")
check("empty", not Ch.Send(" ") and #sent == 1)
C_GuildInfo = C_GuildInfo or {}; C_GuildInfo.CanSpeakInGuildChat = function() return false end
check("no right to speak", not Ch.Send("а") and #sent == 1); C_GuildInfo.CanSpeakInGuildChat = nil

-- the search: by name and by words
do
  local chat, all = v.chats.guild, #shown
  local function find(t) chat.search:SetText(t); chat.search:GetScript("OnTextChanged")(chat.search) return #shown end
  check("search: a word, any case", find("  ПРИВЕТ ") == 1 and shown[1]:find("всем |cffffd100привет|r", 1, true) and chat.info:GetText() == "найдено: 1" and chat.clear:IsShown(), shown[1])
  local by = find("рядовой"); local n = 0 for _, l in ipairs(Ch.List()) do if l.n == "Рядовой" and not l.gap then n = n + 1 end end
  check("search: a name", by == n and by > 1 and by < all, by .. " " .. n)
  check("search: a name and a word", find("меч рядов") == 1 and shown[1]:find("|Hitem:19019|h[Меч]|h", 1, true))
  check("search: codes of a link are no words", find("19019") == 0 and find("hitem") == 0 and find("cffffffff") == 0)
  check("search: nothing", chat.empty:IsShown() and chat.empty:GetText() == "Ничего не найдено." and find("%d+") == 0 and find("[") > 0)
  find("ёлка"); say("Елка стоит"); check("search: a new line that fits comes, ё is е", #shown == 1 and chat.info:GetText() == "найдено: 1" and not chat.empty:IsShown() and shown[1]:find("|cffffd100Елка|r", 1, true))
  say("мимо"); check("search: another does not", #shown == 1)
  chat:Again(); check("search: stays when older lines come", #shown == 1)
  chat.search:GetScript("OnEscapePressed")(chat.search); check("Esc: all of it", #shown == all + 2 and chat.search:GetText() == "" and not chat.clear:IsShown() and not chat.info:GetText():find("найдено"))
  find("привет"); chat.clear:GetScript("OnClick")(chat.clear); check("the cross too", #shown == all + 2)
  find("привет"); v.OpenChat("guild"); check("opened anew: all of it", #shown == all + 2 and chat.search:GetText() == "")
  find("привет"); chat.box:SetText("ответ"); chat.send:GetScript("OnClick")(chat.send); check("sent: all of it", #shown == all + 2 and table.remove(sent) == "GUILD:ответ")
end

-- hidden by the game
local n = #Ch.List(); _G.issecretvalue = function(x) return x == "тайна" end
say("тайна"); check("a hidden line is counted, not kept", #Ch.List() == n and Ch.hidden == 1 and v.chats.guild.status:GetText():find("скрыла"))
_G.issecretvalue = nil
-- from Discord: a usual guild line with a mark
local function discord(text, flags, info, event)
  id = id + 1; FireEvent(event or "CHAT_MSG_GUILD", text, "Кто-то", "", "", "", flags, 0, 0, "", 0, id, "", 0, false, false, false, false, info)
  return shown[#shown], Ch.Last()
end
local t, l = discord("с телефона", "DISCORD", { fromDiscord = true, type = 1, globalName = "phone", lastOnlineName = "Рядовой", lastOnlineGUID = "" })
check("Discord: marked, the character is a link", l.d and not l.g and l.n == "Рядовой" and t:find("[Discord]", 1, true) and t:find("|Hgcplayer:Рядовой|h", 1, true), t)
t, l = discord("без персонажа", "", { fromDiscord = true, type = 2, globalName = "phone", lastOnlineName = "" })
check("Discord: no character, the name there", l.d and l.g and l.n == "phone" and t:find("[Discord]", 1, true) and not t:find("gcplayer"), t)
t, l = discord("игра", "", { fromDiscord = false, userID = 5, type = 0, globalName = "phone", lastOnlineName = "" })
check("a line from the game of a linked account: no mark", not l.d and not t:find("Discord"), t)
check("Discord: a code of this session is kept", select(2, discord("|Kx2|k", "DISCORD", { fromDiscord = true, globalName = "phone" })).x == "|Kx2|k" and Ch.List()[#Ch.List()].x)
check("Discord: an event of its own", select(2, discord("канал", "", nil, "CHAT_MSG_GUILD_DISCORD")).d)
local utl = _G.ChatFrameUtil; _G.ChatFrameUtil = { FormatDiscordMessage = function(i, m) return i.hasAttachment and "[Вложение] " .. m or m end }
check("Discord: a picture without text is not lost", select(2, discord("", "DISCORD", { fromDiscord = true, hasAttachment = true, globalName = "phone" })).x:find("Вложение"))
_G.ChatFrameUtil = utl
local tex, mk = _G.C_Texture, _G.CreateAtlasMarkup
_G.C_Texture = { GetAtlasInfo = function() return {} end }; _G.CreateAtlasMarkup = function(a) return "<" .. a .. ">" end
check("Discord: the game's icon", discord("значок", "DISCORD", { fromDiscord = true, globalName = "phone" }):find("<UI-ChatIcon-Discord>", 1, true))
_G.C_Texture, _G.CreateAtlasMarkup = tex, mk
-- after a /reload: the text comes back from the history of the game
local function msg(t, pos, text, who, account, extra)
  local m = { messageId = { epoch = t * 1e6, position = pos }, content = text, author = { name = "x", discordInfo = { fromDiscord = true, type = 1, lastOnlineName = who, globalName = account } } }
  if extra then m.author.discordInfo = nil end
  return m
end
local T = NOW - 1000
local keep = GuildCrownSync.gchat[ns.GuildKey()]
keep.list = {
  { t = T, n = "Рядовой", u = "phone", d = true, lost = true }, { t = T + 3, n = "Рядовой", u = "phone", d = true, lost = true },
  { t = T + 50, n = "Прежний", u = "phone", d = true, lost = true }, { t = T + 60, n = "Другой", u = "else", d = true, lost = true },
  { t = T + 70, n = "Рядовой", x = "обычная" } }
local all = { msg(T - 500, 1, "|Kq0|k", "Рядовой", "phone"), msg(T, 1, "|Kq1|k", "Рядовой", "phone"), msg(T + 3, 1, "|Kq2|k", "Рядовой", "phone"),
  msg(T + 51, 1, "|Kq3|k", "Рядовой", "phone"), msg(T + 60, 1, "|Kq4|k", "Рядовой", "phone"), msg(T + 70, 1, "|Kq5|k", "Рядовой", "phone", true) }
local from, asked, focused = #all + 1, 0, 0 -- nothing is downloaded at first
_G.C_Club = { GetGuildClubId = function() return 7 end, GetStreams = function() return { { streamId = 1, streamType = 1 }, { streamId = 2, streamType = 2 } } end,
  IsSubscribedToStream = function() return focused > 0 end, FocusStream = function(_, s) focused = focused + 1; assert(s == 1) return true end,
  GetMessageRanges = function() return from <= #all and { { oldestMessageId = all[from].messageId, newestMessageId = all[#all].messageId } } or {} end,
  GetMessagesBefore = function(_, _, id, n) local r = {} for i = from, #all do if all[i].messageId.epoch <= id.epoch then r[#r + 1] = all[i] end end return r end,
  IsBeginningOfStream = function(_, _, id) return id.epoch == all[1].messageId.epoch end,
  RequestMoreMessagesBefore = function() asked = asked + 1 return false end }
local function arrive(n) from = math.max(1, from - n); FireEvent("CLUB_MESSAGE_HISTORY_RECEIVED", 7, 1) end
v.OpenChat("guild")
check("restore: only the guild's stream is asked", focused == 1 and asked == 1)
check("restore: said so meanwhile", shown[1]:find("ещё не загружен", 1, true))
arrive(3); check("restore: a part, older ones are asked for", keep.list[3].x == "|Kq3|k" and keep.list[1].lost and asked == 2)
check("restore: known by the account when the character has changed", keep.list[3].lost == nil and keep.list[3].n == "Прежний")
arrive(3); check("restore: two lines of one author in their order", keep.list[1].x == "|Kq1|k" and keep.list[2].x == "|Kq2|k")
check("restore: never the words of another", keep.list[4].lost and keep.list[4].x == nil and keep.list[5].x == "обычная" and #keep.list == 5)
check("restore: shown at once, once each", #shown == 5 and shown[1]:find("|Kq1|k", 1, true))
-- what was said while the player was away
local Cal, saved = v.chats.guild, keep.list
local function guildmsg(t, text, who) return { messageId = { epoch = t * 1e6, position = 1 }, content = text, author = { name = who, guid = "" } } end
local function texts() local r = {} for _, l in ipairs(keep.list) do r[#r + 1] = l.gap and (l.full and "<all>" or "<gap>") or l.x or "?" end return table.concat(r, " ") end
local function away(lines, history, have)
  keep.list = lines; all = history; from = #all + 1 - (have or #all); NOW = NOW + 1000; v.OpenChat("guild")
end
T = NOW - 900
away({ { t = T, n = "Рядовой", x = "до" }, { t = T + 600, gap = true }, { t = T + 610, n = "Рядовой", x = "после" } },
  { guildmsg(T - 50, "|Kr0|k", "Рядовой"), guildmsg(T + 1, "|Kr1|k", "Рядовой"), guildmsg(T + 100, "|Kr2|k", "Рядовой"), msg(T + 200, 1, "|Kr3|k", "", "phone"), guildmsg(T + 300, "|Kr4|k", "|Kn1|k"), guildmsg(T + 611, "|Kr5|k", "Рядовой") })
check("missed: put between, known ones once, a nameless one left out", texts() == "до <all> |Kr2|k |Kr3|k после", texts())
check("missed: the mark says it is all", shown[2]:find("Пока вас не было в игре:", 1, true) and keep.list[4].d and keep.list[4].n == "phone")
T = NOW + 1000 - 900
away({ { t = T, n = "Рядовой", x = "до" }, { t = T + 600, gap = true }, { t = T + 610, n = "Рядовой", x = "после" } }, { guildmsg(T, "|Ks1|k", "Рядовой"), guildmsg(T + 610, "|Ks2|k", "Рядовой") })
check("missed: nothing was said, no mark", texts() == "до после", texts())
T = NOW + 1000 - 900
away({ { t = T, n = "Рядовой", x = "до" }, { t = T + 600, gap = true } }, { guildmsg(T + 100, "|Ku1|k", "Рядовой"), guildmsg(T + 200, "|Ku2|k", "Рядовой"), guildmsg(T + 300, "|Ku3|k", "Рядовой") }, 1)
_G.C_Club.IsBeginningOfStream = function() return false end
check("missed: only a part has come", texts() == "до <gap> |Ku3|k", texts())
arrive(1); check("missed: the mark stays above what is known", texts() == "до <gap> |Ku2|k |Ku3|k", texts())
keep.list, all, from = saved, {}, 1
local n0 = asked; arrive(0); RunTimers(); check("restore: a report for looking into faults", keep.restore and keep.restore.found and keep.restore.asks)
_G.C_Club = nil
v.OpenChat("guild"); check("restore: no such functions in the client", v.chats.guild:IsShown())

for i = 1, 400 do say("строка " .. i) end
check("not more than 300", #Ch.List() == 300 and Ch.Last().x == "строка 400")
print("ERRORS", ERRORS)
