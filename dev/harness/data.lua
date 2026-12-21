-- Generated data files load and core/Data.lua unpacks them.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local D, bad = ns.Data, 0
local function check(cond, what) if not cond then print("FAIL", what) bad = bad + 1 end end
print("meta", D.META.build, D.META.date)
local e = D.Enchant(1900)
print("1900", e.name, e.slots.weapon, e.slots["2h"], e.temp, e.skill, #e.spells, #e.items, #e.effects)
check(e.name == "Рыцарь" and e.slots.weapon and #e.effects == 2, "enchant 1900")
check(D.Enchant(1900) == e, "cache")
check(D.Enchant(424242) == nil and D.Enchant(424242) == nil, "missing enchant")
local c = D.Consumable(13510); print("13510", c.name, c.kind, c.level, c.buffs[1])
check(c.kind == "flask", "flask")
local items = D.ConsumablesForBuff(c.buffs[1]); check(#items >= 1, "by buff")
local live = D.LiveRaids()
for _, r in ipairs(live) do print("live", r.id, r.name, r.size, #r.bosses) end
check(#live == 3, "live raids")
_G.GetBuildInfo = function() return "1.60.1", "71542" end; check(D.ClientNewer() == false, "same build")
_G.GetBuildInfo = function() return "1.60.2", "70000" end; check(D.ClientNewer() == true, "newer build")
_G.GetBuildInfo = function() return "1.59.9", "99999" end; check(D.ClientNewer() == false, "older build")
print("ERRORS", bad)
