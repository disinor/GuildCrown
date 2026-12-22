-- "Объявить" on an event: the announcement form filled in, the question window
-- once more for those who have not answered, a pause between questions.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local R = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Офицер Второй-Realm","Офицер",1,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
}
_G.GetNumGuildMembers = function() return #R, 2 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.UnitLevel = function() return 60 end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local E = ns.Events
local OF = "Офицер Второй"
local aud = { k = "all", lo = 60 }
local function recv(v, d)
  FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "events", i = "e9", r = { v = v, a = OF, d = d } }), "GUILD", OF)
end
local function event(c) return { title = "ББЛ", kind = "raid", at = NOW + 7200, note = "", aud = aud, by = OF, t = NOW, c = c } end

-- the author's side
local _, _, id = E.Save(nil, { title = "УБРС 20:00", kind = "raid", at = NOW + 17400, note = "", aud = aud })
E.Answer(id, "Гм Фамилия", "Y")
ns.OpenMain("events"); local ev = ns.EventsView; ev.selected = id; ev.Refresh()
check("button shown", ev.again:IsShown())
ev.again:GetScript("OnClick")(ev.again)
local f = ns.AnnounceView.form
check("form opens with the text", ns.IsPageShown("announce") and f.catValue == "raid" and f.frame:IsShown() and f.text:GetText():find("УБРС 20:00", 1, true) and #WHISPERS == 0)
f.send:GetScript("OnClick")(f.send)
print(WHISPERS[1] and WHISPERS[1].text)
check("one line in guild chat, in the click", #WHISPERS == 1 and WHISPERS[1].kind == "GUILD")
check("level and count in the text", WHISPERS[1].text:find("от 60 ур.", 1, true) and WHISPERS[1].text:find("Записались: 1", 1, true))
check("no double full stop", not WHISPERS[1].text:find("..", 1, true))
check("the level limit reaches the announcement", ns.Announce.List()[1].d.aud.lo == 60)
check("those who did not answer are asked again", E.Get(id).c == NOW)
check("a pause between questions", not E.AskAgain(id))
E.Save(id, { title = "УБРС", kind = "raid", at = NOW + 17400, note = "", aud = aud })
check("editing keeps the pause", not E.AskAgain(id))
NOW = NOW + 301
ns.OpenAnnounceForm()
check("the plain form is empty", f.text:GetText() == "" and f.audValue == "all")
f.text:SetText("тест"); f.send:GetScript("OnClick")(f.send)
check("a plain announcement asks nobody", #WHISPERS == 2 and E.Get(id).c == NOW - 301 and not ns.Announce.List()[1].d.aud.lo)
do -- the game refuses the chat line: an event, not an error
  local real = C_ChatInfo.SendChatMessage
  C_ChatInfo.SendChatMessage = function() FireEvent("ADDON_ACTION_BLOCKED", "GuildCrown", "X()") end
  local ok, err = ns.Announce.Send("тест", { k = "all" }, "guild")
  check("a refused chat line is reported", ok and err and err:find("не вышло", 1, true))
  C_ChatInfo.SendChatMessage = real
  FireEvent("ADDON_ACTION_BLOCKED", "Другой", "X()")
  check("the log names the addon", GuildCrownSync.blocked[1].addon == "Другой" and GuildCrownSync.blocked[2].addon == "GuildCrown")
end
check("asked again after the pause", E.AskAgain(id))
check("answers stay", E.AnswerOf(id, "Гм Фамилия") == "Y")

-- the receiving side
recv(NOW * 1000 + 1, event(nil))
local function pending() for _, p in ipairs(E.Pending()) do if p.id == "e9" then return true end end return false end
check("asked at first", pending())
E.MarkPrompted("e9")
check("not asked twice", not pending())
recv(NOW * 1000 + 2, event(NOW))
check("asked again after the announcement", pending())
E.MarkPrompted("e9")
check("once per announcement", not pending())
E.Answer("e9", "Гм Фамилия", "N")
recv(NOW * 1000 + 3, event(NOW + 400))
check("those who answered are not asked", not pending())
NOW = NOW + 20000
check("not after the start", not E.AskAgain(id))
print("ERRORS", ERRORS)
