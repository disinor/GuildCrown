-- Auto-whisper: a player answers with several messages or several digits.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
SETTLED(ns)
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info == nil and "" or tostring(info)) ERRORS = ERRORS + 1 end end
local R = { {"Гм Фамилия-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Игрок Один-Realm","Рядовой",4,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-A"} }
_G.GetNumGuildMembers = function() return #R, 2 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local P, W, A = ns.Polls, ns.Whisper, "Игрок Один"
local line = 100
local function say(t) line = line + 1; WHISPERS = {}; FireEvent("CHAT_MSG_WHISPER", t, A .. "-Realm", "", "", "", "", 0, 0, "", 0, line, "Player-1-A"); NOW = NOW + 4; return WHISPERS[1] and WHISPERS[1].text or "" end
local function ask(multi, o)
  local before = {}; for i in ns.Sync.Each("polls") do before[i] = true end
  local ok, err = P.Create({ q = "Программа " .. NOW, o = o or { "Discord", "Lolka", "Чат игры", "Другое" }, multi = multi, dur = 86400, aud = { k = "all" } })
  local id; for i in ns.Sync.Each("polls") do if not before[i] then id = i end end
  assert(id, err)
  NOW = NOW + 700; WHISPERS = {}; W.Tick()
  return id, WHISPERS[1] and WHISPERS[1].text or ""
end
local function vote(id) return table.concat(P.VoteOf(id, A) or {}, ",") end

local id, text = ask(true)
check("the question says that several are allowed", text:find("можно несколько", 1, true), text)
say("2"); check("the first", vote(id) == "2")
local reply = say("1"); check("2, then 1: both", vote(id) == "1,2" and reply:find("Discord, Lolka", 1, true), vote(id) .. reply)
say("2"); check("the same once more changes nothing", vote(id) == "1,2")
say("3 4"); check("two in one message: the whole answer", vote(id) == "3,4", vote(id))
check("ordinary talk stays talk", say("го в 2 на бг") == "" and vote(id) == "3,4")
check("out of range", say("7"):find("от 1 до 4", 1, true) and vote(id) == "3,4")
NOW = NOW + 700; say("1"); check("much later a digit is just a digit", vote(id) == "3,4")

for t, want in pairs({ ["1,3"] = "1,3", ["13"] = "1,3", ["1 и 3"] = "1,3", ["2, наверное"] = "2", ["1/2"] = "1,2", ["4."] = "4" }) do
  id = ask(true); say(t); check("reply " .. t, vote(id) == want, vote(id))
end

id, text = ask(false)
check("one answer: the old words", text:find("Ответьте цифрой: ", 1, true), text)
say("2"); say("1"); check("2, then 1: the last", vote(id) == "1", vote(id))
check("1 2 at once: asked for one", (function() id = ask(false); return say("1 2"):find("одной цифрой", 1, true) end)() and vote(id) == "")
say("0"); check("0 still stops", W.Log(A).out == true); say("+")

-- a long answer is saved in the journal too
id = ask(true, { ("Длинный вариант "):rep(3), ("Другой вариант "):rep(3) }); say("1 2")
check("the journal is closed", W.Log(A).open == nil and vote(id) == "1,2" and #W.Log(A).a <= 60)
print("ERRORS", ERRORS)
