-- Rights that come late, own questions of an author, level and gear score limits of a raid sign-up.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
SETTLED(ns)
local Ser = LibStub("AceSerializer-3.0")
local GM, VET, RY, NT = "Гм Фамилия", "Ветеран Третий", "Рядовой", "Новичок Тест"
local R = {
  {GM .. "-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {VET .. "-Realm","Ветеран",2,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-VT"},
  {RY .. "-Realm","Рядовой",4,60,"Жрец","","","",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
  {NT .. "-Realm","Новичок",4,30,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-NT"},
}
GUIDS["Ветеран"] = "Player-1-VT"
PLAYER = "Ветеран" -- this copy belongs to the veteran
GUILD_INFO = ""
_G.GetNumGuildMembers = function() return #R, 4 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
local out = {}
local real = ChatThrottleLib.SendAddonMessage
ChatThrottleLib.SendAddonMessage = function(self, prio, prefix, text, dist, to, ...)
  out[#out + 1] = { text = text, dist = dist }
  return real(self, prio, prefix, text, dist, to, ...)
end
local bad = 0
local function check(c, what) print(c and "ok  " or "FAIL", what) if not c then bad = bad + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local E, W, P, S, A = ns.Events, ns.Whisper, ns.Perms, ns.Sync, ns.Audience
local function net(from, msg, dist) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist or "GUILD", from) end
local function put(from, coll, id, d) NOW = NOW + 1; net(from, { t = "PUT", c = coll, i = id, r = { v = NOW * 1000, a = from, d = d } }) end
local function rights(from, h, t) net(from, { t = "D", k = "rights", p = { h = h, e = "000000", t = t, n = 9 } }) end

-- the page shows the button as soon as the right arrives, from a guild-wide message
ns.OpenMain("events")
local ev = ns.EventsView
check(not E.CanCreate() and not ev.create:IsShown(), "no right: no button")
rights(RY, "ff0084", NOW); check(not E.CanCreate(), "rights only from the guild master")
rights(GM, "ff0084", NOW)
check(E.CanCreate() and ev.create:IsShown(), "right given: the button is there at once")

-- a record refused for want of a right is taken when the right comes
local aud = { k = "all" }
local function event(by) return { title = "Рейд", kind = "raid", at = NOW + 7200, note = "", aud = aud, by = by, t = NOW } end
R[3][3] = 3; FireEvent("GUILD_ROSTER_UPDATE")
put(RY, "events", "e1", event(RY)); put(RY, "signup", "e1|" .. NT, { r = "Y", at = NOW })
check(not E.Get("e1") and not E.AnswerOf("e1", NT), "refused without the right")
NOW = NOW + 5; net(GM, { t = "D", k = "rights", p = { h = "ff008404", e = "00000000", t = NOW, n = 9 } })
RunTimers()
check(E.Get("e1") ~= nil and E.AnswerOf("e1", NT) == "Y", "event and hand-made sign-up appear with the right")
S.Forget("events", function(id) return id == "e1" end)
R[3][3] = 4; FireEvent("GUILD_ROSTER_UPDATE")
put(RY, "events", "e2", event(RY)); NOW = NOW + 1900
R[3][3] = 3; FireEvent("GUILD_ROSTER_UPDATE"); check(not E.Get("e2"), "forgotten after half an hour")
R[3][3] = 4; FireEvent("GUILD_ROSTER_UPDATE")

-- the author asks, not the common sender; no "announce" right is needed
local function ticks() WHISPERS = {} for _ = 1, 6 do NOW = NOW + 3; W.Tick() end end
net(GM, { t = "HI", ver = "1.43.0" }, "WHISPER"); put(GM, "wcfg", GM, { on = true })
S.peers[RY] = nil; GuildCrownDB.peerSeen[RY] = nil -- from here on a player without the addon
NOW = NOW + 700
local _, _, id = E.Save(nil, { title = "Обитель", kind = "raid", at = NOW + 7200, note = "", aud = { k = "all", lo = 60 } })
check(not W.HasRight(VET) and W.ActiveSender() == GM and W.SenderFor(VET) == VET, "the author sends")
ticks()
check(#WHISPERS == 1 and WHISPERS[1].to:find(RY, 1, true) and WHISPERS[1].text:find("(от 60 ур.)", 1, true), "asked by the author, limits named")
check(W.Log(RY).by == VET, "the journal takes it")
FireEvent("CHAT_MSG_WHISPER", "1", RY, "", "", "", "", 0, 0, "", 0, 51, "Player-1-RY")
check(E.AnswerOf(id, RY) == "Y" and not W.Log(RY).open, "the answer is saved")
put(GM, "events", "g1", event(GM)); NOW = NOW + 700; ticks()
check(#WHISPERS == 0, "somebody else's question is not mine")
check(W.SetOwn(false) and W.SenderFor(VET) == GM and not W.OwnOn(), "switched off: the common sender")
W.SetOwn(true); check(W.SenderFor(VET) == VET, "switched on again")
net(GM, { t = "HI", ver = "1.42.0" }, "WHISPER")
check(W.SenderFor(VET) == GM, "an older common sender sends all, nobody is asked twice")
S.peers[GM] = nil; check(W.SenderFor(GM) == nil and W.SenderFor(VET) == VET, "nobody for an absent author")
-- another sender asked the same player right after us: the reply still counts
local _, _, id2 = E.Save(nil, { title = "Второй", kind = "raid", at = NOW + 7200, note = "", aud = { k = "all", lo = 60 } })
NOW = NOW + 700; ticks(); check(#WHISPERS == 1, "second question")
put(GM, "wlog", RY, { k = "event|g1", q = "x", n = 3, at = NOW, by = GM, open = true, h = { ["event|g1"] = { -1, NOW } } })
FireEvent("CHAT_MSG_WHISPER", "3", RY, "", "", "", "", 0, 0, "", 0, 52, "Player-1-RY")
check(E.AnswerOf(id2, RY) == "N" and W.Log(RY).open, "reply to us is ours, the other question stays open")
-- a member cannot write the journal about questions of others
put(NT, "wlog", RY, { k = "event|g1", at = NOW, by = NT, out = true, h = {} })
check(not W.Log(RY).out, "forged journal refused")

-- gear score: known lower ones are out, unknown ones are asked
S.Get("gs", RY); put(RY, "gs", RY, { s = 200, i = 50 })
local g = { k = "all", gs = 300 }
check(A.Valid(g) and not A.Valid({ k = "all", gs = "x" }), "valid")
check(not A.Includes(g, RY) and A.Includes(g, NT), "low out, unknown in")
check(A.Text({ k = "all", lo = 60, gs = 300 }) == "вся гильдия, от 60 ур., ГС от 300" and A.Copy(g).gs == 300, "text")

-- the raid form makes the event with the limits, changes them later
ns.OpenMain("raids"); local v = ns.RaidsView; local f = v.form
check(v.create:IsShown(), "raid right")
v.OpenForm(nil)
check(f.eventValue == "new" and f.level.pick:IsShown(), "limits shown with a sign-up")
check(f.level.value == "lo" and f.level.box:GetText() == "60" and f.level.gs:GetText() == "", "level 60 by default")
f.name:SetText("Обитель"); f.day = 1; f.level.value = "lo"; f.level.box:SetText("60"); f.level.gs:SetText("300")
f.save:GetScript("OnClick")(f.save)
local d = ns.Raids.Get(v.selected); local e = d and d.ev and E.Get(d.ev)
check(e and e.aud.lo == 60 and e.aud.gs == 300, "event limited")
v.OpenForm(v.selected)
check(f.level.value == "lo" and f.level.gs:GetText() == "300", "limits loaded")
f.level.gs:SetText("150"); f.save:GetScript("OnClick")(f.save)
check(E.Get(d.ev).aud.gs == 150 and E.Get(d.ev).aud.lo == 60, "limits changed")
-- the raid card follows sign-ups at once
put(RY, "signup", d.ev .. "|" .. RY, { r = "Y", at = NOW })
check(v.signup.counts:GetText():find("Буду |cff59eb4d1|r", 1, true), "the card shows the new sign-up")
put(GM, "signup", d.ev .. "|" .. NT, { r = "Y", at = NOW })
check(v.signup.counts:GetText():find("Буду |cff59eb4d2|r", 1, true), "also a player added by hand")
-- answers of players with long Cyrillic names reach the others, also to events with the old long ids
check(#("%s|%s"):format(S.NewId(), "Осенний Первоцветов") <= 64, "new ids fit into what older copies accept")
local long = "Иванко Петренко-6b29bbbd-c233"
put(GM, "events", long, event(GM)); put(GM, "signup", long .. "|" .. NT, { r = "Y", at = NOW })
check(#(long .. "|" .. NT) > 64 and E.AnswerOf(long, NT) == "Y", "a long id is taken")
f.eventValue = ""; v.OpenForm(nil)
ns.OpenMain("settings"); ns.SettingsWhisper.Update(); check(ns.SettingsWhisper.view.own.on == true, "own toggle")

-- the guild master's copy tells the whole guild
check(#out > 0, "messages seen")
PLAYER = "Гм"; FireEvent("GUILD_ROSTER_UPDATE"); out = {}
check(P.Save({ [2] = 132 }), "saved")
local n = 0 for _, m in ipairs(out) do if m.dist == "GUILD" and m.text:find("rights", 1, true) then n = n + 1 end end
check(n == 1, "rights go to the guild channel")
print("ERRORS", bad + (ERRORS or 0))
