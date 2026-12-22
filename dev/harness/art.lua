-- 1.39.0: the faction's picture behind the pages, drawn piece by piece by the panels.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
ERRORS = ERRORS or 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _, key in ipairs({ "home", "guild", "stats", "recruit", "settings" }) do ns.OpenMain(key) end
local UI = ns.UI
check("behind the pages: off by default", not ns.ArtOn())

local function box(f, l, t, w, h)
  f.GetLeft = function() return l end; f.GetRight = function() return l + w end
  f.GetTop = function() return t end; f.GetBottom = function() return t - h end
end
local function rec(tex)
  tex.SetTexture = function(s, v) s.file = v end
  tex.SetPoint = function(s, _, _, _, x, y) s.x, s.y = x, y end
  tex.SetTexCoord = function(s, ...) s.c = { ... } end
end
local root, place = CreateFrame("Frame"), CreateFrame("Frame")
box(place, 100, 600, 500, 500)
UI.SetArtPlace(root, place, 0.2); UI.SetArt("bg_horde")
local host = CreateFrame("Frame", nil, root)
local p = UI.Panel(host, 250, 250); box(p, 50, 650, 300, 300); rec(p.artPiece); UI.PlaceArt()
local a = p.artPiece
check("the piece under the panel", a:IsShown() and a.x == 50 and a.y == -50 and a.__w == 250 and a.__h == 250)
check("its part of the picture", a.c[1] == 0 and a.c[2] == 0.5 and a.c[3] == 0 and a.c[4] == 0.5)
check("the right file", a.file:find("bg_horde$") ~= nil)
box(p, 700, 650, 100, 100); UI.PlaceArt(); check("away from the picture: nothing", not a:IsShown())
box(p, 200, 500, 100, 100); UI.PlaceArt(); check("moved: the piece follows", a:IsShown() and a.x == 0 and a.c[1] == 0.2 and math.abs(a.c[4] - 0.4) < 1e-9)
UI.SetArt(nil); check("switched off", not a:IsShown())
UI.SetArt("bg_alliance"); check("the other faction", a:IsShown() and a.file:find("bg_alliance$") ~= nil)
check("other windows have none", UI.Panel(UIParent, 10, 10).artPiece == nil)
ns.SetArtOn(true); check("the choice is saved", GuildCrownDB.pageArt == true and ns.ArtOn())
ns.SetArtOn(false); check("and back", GuildCrownDB.pageArt == nil and not ns.ArtOn())
for _, n in ipairs({ "bg_horde", "bg_alliance", "side_horde", "side_alliance" }) do
  local f = io.open(arg[1] .. "/media/" .. n .. ".tga", "rb"); local s = f and f:read("*a") or ""; if f then f:close() end
  local w, h = (s:byte(13) or 0) + (s:byte(14) or 0) * 256, (s:byte(15) or 0) + (s:byte(16) or 0) * 256
  check(n .. ": a whole 32-bit texture", s:byte(3) == 2 and s:byte(17) == 32 and #s == 18 + w * h * 4 and ((w == 512 and h == 512) or (w == 256 and h == 1024)))
end
print("ERRORS", ERRORS)
