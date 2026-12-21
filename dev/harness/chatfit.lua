-- ns.FitChat / ns.SplitChat: 255 bytes, whole UTF-8 letters, item links never cut.
local root = arg[1]
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local function valid(s) return utf8.len(s) ~= nil end
local function links(s) local n = 0 for _ in s:gmatch("|c%x+|H.-|h.-|h|r") do n = n + 1 end return n end

check("short text unchanged", ns.FitChat("привет") == "привет")
local ru = ("Ж"):rep(200) -- 400 bytes
for lim = 250, 255 do
  local f = ns.FitChat(ru, lim)
  check("cyrillic fit " .. lim, #f <= lim and valid(f) and #f >= lim - 1)
end
local link = "|cffa335ee|Hitem:19019:7665:::::::60:1490::1:3524:::::|h[Громовая ярость, Благословенный клинок]|h|r"
local text = ("а"):rep(100) .. " " .. link .. " конец"
local f = ns.FitChat(text)
check("link not cut (dropped whole)", #f <= 255 and valid(f) and not f:find("|H", 1, true) and not f:find("|c", 1, true))
local text2 = "x " .. link .. " " .. ("б"):rep(150)
local f2 = ns.FitChat(text2)
check("link kept when it fits", links(f2) == 1 and #f2 <= 255 and valid(f2))

local lines = ns.SplitChat(("слово "):rep(120), 3)
local okAll = #lines == 3
for _, l in ipairs(lines) do okAll = okAll and #l <= 255 and valid(l) and not l:find("^%s") and not l:find("%s$") and l:sub(-10) == ("слово"):sub(-10) end
check("split on words, 3 lines max", okAll)
local s2 = ns.SplitChat(("а"):rep(60) .. " " .. link .. " " .. ("б"):rep(80), 5)
local nl = 0 for _, l in ipairs(s2) do nl = nl + links(l); okAll = okAll and #l <= 255 and valid(l) end
check("split keeps link whole", nl == 1 and okAll)
check("empty", #ns.SplitChat("   ") == 0 and ns.FitChat(nil) == "")
print("ERRORS", ERRORS)
