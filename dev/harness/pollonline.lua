-- Polls only for those who are in the game now, and only for players with the addon.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local ON = { ["Гм Фамилия"] = true, ["Офицер Второй"] = true, ["Рядовой Третий"] = true, ["Поздний Четвёртый"] = false }
local NAMES = { "Гм Фамилия", "Офицер Второй", "Рядовой Третий", "Поздний Четвёртый" }
_G.GetNumGuildMembers = function() return #NAMES, 3 end
_G.GetGuildRosterInfo = function(i) local n = NAMES[i]
  return n .. "-Realm", "Ранг", i - 1, 60, "Маг", "", "", "", ON[n], 0, "MAGE", 0, 0, false, false, 0, "Player-1-" .. (i == 1 and "GM" or i) end
_G.GetNumGroupMembers = function() return 0 end
local function roster() FireEvent("GUILD_ROSTER_UPDATE") end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); roster()
local P = ns.Polls
local ME, OF, RY, LATE = NAMES[1], NAMES[2], NAMES[3], NAMES[4]
check("this copy is the guild master", ns.PlayerName() == ME, ns.PlayerName())
ns.Sync.peers[OF] = { ver = "1", seen = NOW, p = 1 }
local real = ns.PlayerName
local function as(name, fn) ns.PlayerName = function() return name end local r = fn() ns.PlayerName = real return r end
local function poll(f) f.q = "Идём?"; f.o = { "Да", "Нет" }; f.aud = f.aud or { k = "all" }; f.dur = 3600
  local ok, err, id = P.Create(f) check("created " .. tostring(err), ok) return id end
local function asked(id) return as(LATE, function() for _, i in ipairs(P.Unanswered()) do if i.id == id then return true end end return false end) end
local src = ns.Whisper.sources and ns.Whisper.sources.poll
local captured = {}
local function whispered(id)
  local list = {}
  for _, s in pairs(ns.Whisper.Pending and { { Pending = ns.Whisper.Pending } } or captured) do for _, i in ipairs(s.Pending()) do if i.key:find(id, 1, true) then list[i.to] = true end end end
  return list
end
if src then captured = { src } end

local all, now, with = poll({}), poll({ online = true }), poll({ addon = true })
ON[LATE] = true; roster()
check("as before: whoever logs in later is asked", asked(all))
check("online only: not asked", not asked(now))
check("and cannot vote", not P.Vote(now, LATE, { 1 }))
check("those who were online can", P.Vote(now, RY, { 1 }) and P.VoteOf(now, RY) ~= nil)
check("counted without the late one", select(4, P.Results(now, P.Get(now))) == 3, select(4, P.Results(now, P.Get(now))))
check("an ordinary poll counts all", select(4, P.Results(all, P.Get(all))) == 4)
check("addon only: counts who has it", select(4, P.Results(with, P.Get(with))) == 2, select(4, P.Results(with, P.Get(with))))
check("nobody is to be whispered", P.Silent(with, P.Get(with)).whisper == 0)
if src then
  check("whispers: usual poll", whispered(all)[LATE] and whispered(all)[RY])
  check("whispers: online only", not whispered(now)[LATE] and whispered(now)[OF])
  check("whispers: addon only", next(whispered(with)) == nil)
else print("no whisper sources") end
check("record is valid", P.Valid(P.Get(now)) and not P.Valid((function() local d = {} for k, v in pairs(P.Get(now)) do d[k] = v end d.on = "x|" return d end)()))

-- asked again: whoever is online now; the vote of someone who left stays good
ON[RY] = false; roster(); NOW = NOW + 700
check("repeated", P.Repeat(now))
check("now the late one is asked", asked(now))
local rec = ns.Sync.Raw(P.VOTES, now .. "|" .. RY)
check("an old vote stays good", ns.Sync.collections[P.VOTES].canWrite(RY, rec.d, nil, now .. "|" .. RY))
ON[OF], ON[LATE] = false, false; roster()
local ok = P.Create({ q = "?", o = { "а", "б" }, aud = { k = "all" }, online = true })
check("nobody online: says so", not ok)
ON[OF] = true; roster()
ns.Sync.peers[OF] = { ver = "1", seen = NOW, p = 1 } -- the addon says hello again

-- the form
ns.OpenMain("polls"); local v = ns.PollsView; v.OpenForm(); local f = v.form
check("defaults as before", f.whenValue == "all" and f.addonValue == "any")
f.q:SetText("Из формы"); f.o[1]:SetText("Да"); f.o[2]:SetText("Нет"); f.whenValue, f.addonValue = "now", "with"
f.save:GetScript("OnClick")(f.save)
local d = P.Get(v.selected)
check("the form passes both", d and d.q == "Из формы" and d.on and d.ad, f.status:GetText())
check("said in the details", v.meta:GetText():find("только кто был в сети", 1, true) and v.meta:GetText():find("только с GuildCrown", 1, true))
print("ERRORS", ERRORS)
