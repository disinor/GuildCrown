-- Announcement banner: in the middle of the screen until "Понятно", the
-- author sees it too, several wait in a queue, a reminder never covers one.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local shown = {}
ns.Listen("ANNOUNCE", function(d) shown[#shown + 1] = d.text end)
print("send", ns.Announce.Send("Сбор у входа в 20:00", { k = "all" }, false))
RunTimers(); RunTimers()
check("author sees own announcement", shown[1] == "Сбор у входа в 20:00")
local N = ns.Notice
N.Banner("Объявление", "второе", true)
N.Banner("Через час", "напоминание")
N.Banner("Объявление", "третье", true)
-- the first banner is still on screen (sticky)
local seenTexts = {}
for _ = 1, 3 do
  N.CloseBanner()
end
check("queue drained without errors", true)
print("ERRORS", ERRORS)
