local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local St = ns.Statics
local ok, err, id = St.Create({ name = "A", size = 20, raid = "", schedule = "", note = "", leader = "" })
St.Place(id, "Гм Фамилия", 1); St.Place(id, "Офицер Второй", 2); St.Place(id, "Рядовой", "bench")
ns.OpenStatic(id); local v = ns.StaticsView
local function show() local d = St.Get(id); local t = {} for i = 1, d.size do if d.slots[i] then t[#t+1] = i .. "=" .. d.slots[i].n end end
  local b = {} for _, e in ipairs(d.bench) do b[#b+1] = e.n end print("  ", table.concat(t, " "), "| bench", table.concat(b, ",")) end
local function over(frame) frame.IsMouseOver = function() return true end; frame.IsVisible = function() return true end end
local function clear(frame) frame.IsMouseOver = nil end
local function drag(src, dst)
  src:GetScript("OnDragStart")(src)
  over(dst)
  src:GetScript("OnDragStop")(src)
  clear(dst)
end
-- slot1 -> slot 2 (swap)
drag(v.groups[1].slots[1], v.groups[1].slots[2]); show()
-- slot -> empty area of group 3
drag(v.groups[1].slots[1], v.groups[3]); show()
-- slot -> bench box
drag(v.groups[1].slots[2], v.bench); show()
-- bench player -> group 4 slot 5
v.Refresh()
drag(v.bench.slots[1], v.groups[4].slots[5]); show()
print("ERRORS", ERRORS or 0)
