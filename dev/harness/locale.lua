-- English version: every Tr["..."] in the code has a translation with the same
-- %-formats, no Russian text is left outside Tr, nothing in locale/en.lua is
-- stale, and every page opens with an English client. Places and bosses are recognised in both languages.
local root, mode = arg[1], arg[2]
local self = arg[0]
local H = (self:match("^(.*/)") or "./")
local CYR = "[\208\209][\128-\191]"

local ALLOWED = { "local REFUSALS", "Words(", "local LOOKALIKE", "LOOKALIKE):gsub", "local refused =", "local classPrefix", '["бис"]', '["ос"]', "local ALIASES", '"Milena"', '"Samantha"', '"Русский"' }

if not mode then
  local bad = 0
  local function fail(...) print("FAIL", ...) bad = bad + 1 end
  local files, used = {}, {}
  for line in io.lines(root .. "/GuildCrown.toc") do
    if not line:match("^#") and line:match("%.lua") and not line:match("^libs") and not line:match("^data") then
      files[#files + 1] = (line:gsub("\\", "/"):gsub("%s+$", ""))
    end
  end
  local T = {}
  assert(loadfile(root .. "/locale/en.lua"))("GuildCrown", { LOCALE = "en", Tr = T })
  local function unquote(q) return assert(load("return " .. q))() end
  local function formats(s) local t = {} for f in s:gmatch("%%[-%d%.]*[%a%%]") do t[#t + 1] = f end return table.concat(t, " ") end
  for _, f in ipairs(files) do
    if f ~= "locale/en.lua" then
      local h = assert(io.open(root .. "/" .. f)); local s = h:read("a"); h:close()
      for q in s:gmatch('Tr%[("[^\n]-[^\\]")%]') do
        local key = unquote(q)
        used[key] = true
        if not T[key] then fail("no translation", f, key)
        elseif formats(key) ~= formats(T[key]) then fail("formats differ", key, T[key]) end
      end
      -- Russian text outside Tr: only words players type and words compared with the game.
      local rest = s:gsub("%-%-[^\n]*", ""):gsub('Tr%["[^\n]-[^\\]"%]', ""):gsub('TrC%("[^\n]-", "[^\n]-"%)', "")
      for line in rest:gmatch("[^\n]+") do
        if line:find(CYR) then
          local ok = false
          for _, w in ipairs(ALLOWED) do ok = ok or line:find(w, 1, true) end
          if not ok then fail("not wrapped in Tr", f, line) end
        end
      end
      for a, b in s:gmatch('TrC%(("[^\n]-"), ("[^\n]-")%)') do
        local key = unquote(a) .. "@" .. unquote(b)
        used[key] = true
        if not T[key] then fail("no translation", f, key) end
      end
    end
  end
  for key, text in pairs(T) do
    if not used[key] then fail("stale", key) end
    if text:find(CYR) and key ~= "Язык / Language" then fail("Russian left", text) end
  end
  for _, m in ipairs({ "gm", "member", "noguild" }) do
    local p = io.popen(("GC_LOCALE=enUS lua %q %q %s 2>&1"):format(self, root, m))
    local out = p:read("a"); p:close()
    if not out:find("ERRORS%s+0") then fail("english " .. m) io.write(out) end
  end
  local p = io.popen(("GC_LOCALE=ruRU lua %q %q places 2>&1"):format(self, root))
  local out = p:read("a"); p:close()
  if not out:find("ERRORS%s+0") then fail("places ruRU") io.write(out) end
  p = io.popen(("GC_LOCALE=enUS lua %q %q places 2>&1"):format(self, root))
  out = p:read("a"); p:close()
  if not out:find("ERRORS%s+0") then fail("places enUS") io.write(out) end
  print("ERRORS", bad)
  return
end

if mode == "places" then
  local ns = dofile(H .. "run2.lua")
  local D, en, bad = ns.Data, ns.LOCALE == "en", 0
  local function eq(a, b) if a ~= b then print("FAIL", a, b) bad = bad + 1 end end
  eq(D.PlaceID("Огненные Недра"), 409) eq(D.PlaceID("Molten Core"), 409)
  eq(D.PlaceID("Курганные глубины"), 3052) eq(D.PlaceID("Обитель"), 3052) eq(D.PlaceID("nowhere"), nil)
  eq(D.PlaceName("Огненные Недра"), en and "Molten Core" or "Огненные Недра")
  eq(D.PlaceName("Molten Core"), en and "Molten Core" or "Огненные Недра")
  eq(D.PlaceName("Курганные глубины"), en and "The Barrow Deeps" or "Курганные глубины")
  eq(D.PlaceName("Свой рейд"), "Свой рейд") eq(D.PlaceName(""), "")
  eq(ns.Raids.MapForName("Molten Core"), 409) eq(ns.Raids.MapForName("Огненные Недра"), 409)
  eq(ns.Raids.MapForName("Ульдаман"), 0) eq(ns.Raids.MapForName("Naxxramas"), 533)
  eq(D.BossName(1084, "x"), en and "Onyxia" or "Ониксия") eq(D.BossName(999999, "Имя"), "Имя") eq(D.BossName(999999), "#999999")
  for _, r in ipairs(ns.Statics.RAIDS) do if ns.Raids.MapForName(r) == 0 then eq(r, "a raid map") end end
  print("ERRORS", bad)
  return
end

-- English run over every page, raid tab and slash command.
arg[0] = H .. "smoke.lua"
dofile(H .. "smoke.lua")
