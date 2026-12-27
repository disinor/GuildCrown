-- A static from the raid we are in: groups, roles, strangers, sizes, the reserve, the form.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE"); RunTimers()
local St, V, me = ns.Statics, ns.StaticsView, ns.PlayerName()
local members, inGroup = {}, false
local get, guild = ns.Roster.Get, {}
ns.Roster.Get = function(n) return guild[n] or get(n) end
ns.Comp.Members = function() return members end
_G.IsInGroup = function() return inGroup end
_G.GetInstanceInfo = function() return "", "raid", 9, "", 0, 0, false, 3052 end
local function man(n, g, role, from, stranger) members[#members + 1] = { name = n, group = g, role = role, roleFrom = ns.Tr[from or "игра"] } if not stranger and not get(n) then guild[n] = { name = n, classFile = "PALADIN", note = "", officerNote = "" } end end
local function at(d, n) local w, i = St.Find(d, n) return w and w .. i end

check("no group: nothing", St.FromGroup() == nil)
inGroup = true; man(me, 1, "T"); man("Б", 1, "H"); man("В", 2, "D"); man("Чужак", 2, "D", nil, true)
local g = St.FromGroup()
check("ten is enough, by groups, with roles", g.size == 10 and g.count == 3 and g.slots[1].n == me and g.slots[1].r == "T" and g.slots[2].r == "H" and g.slots[6].n == "В" and g.slots[7] == nil)
check("a stranger is named, not taken", #g.strangers == 1 and g.strangers[1] == "Чужак" and not at(g, "Чужак"))
man("Г", 4, "D"); check("somebody in the fourth: twenty", St.FromGroup().size == 20 and at(St.FromGroup(), "Г") == "slot16")
g = St.FromGroup(10); check("ten all the same: to a free place", at(g, "Г") == "slot3" and #g.left == 0)
local role = ns.Roles.Get; ns.Roles.Get = function(m) return m.name == "Д" and "H" or nil end
man("Д", 3, "D", "класс"); man("Е", 3, "D", "класс"); g = St.FromGroup(); check("the role known in the guild before the class", g.slots[11].r == "H" and g.slots[12].r == "D"); ns.Roles.Get = role
for i = 1, 20 do man("П" .. i, 5 + math.floor((i - 1) / 5), "D") end
g = St.FromGroup(); check("forty", g.size == 40 and g.count == 26)
g = St.FromGroup(10); check("too many: ten, ten in reserve, the others named", g.count == 20 and #g.bench == 10 and #g.left == 6, g.count)

-- the form
ns.OpenMain("statics"); FireEvent("GROUP_ROSTER_UPDATE"); check("the button", V.fromGroup:IsShown())
V.fromGroup:GetScript("OnClick")(V.fromGroup); local f = V.form
check("filled in: the size, the raid", f.frame:IsShown() and f.group.on and f.sizeValue == 40 and f.raid:GetText() == St.RaidHere() and f.raid:GetText() ~= "")
check("how many, and strangers", f.groupText:GetText():find("26", 1, true) and f.groupText:GetText():find("1", 1, true))
f.save:GetScript("OnClick")(f.save); check("a name is needed", f.frame:IsShown() and f.status:GetText() ~= "")
f.name:SetText("Рейд"); f.save:GetScript("OnClick")(f.save)
local d = St.Get(V.selected)
check("made with the players", not f.frame:IsShown() and d and d.name == "Рейд" and d.size == 40 and St.Filled(d) == 26 and St.Valid(d) and at(d, "Г") == "slot16")
check("who was left out is said", V.status:GetText():find("Чужак", 1, true))
V.OpenForm(nil); check("the usual form: off, but at hand", f.group:IsShown() and not f.group.on); f.name:SetText("Пусто"); f.save:GetScript("OnClick")(f.save); check("an empty one as before", St.Filled(St.Get(V.selected)) == 0)
V.OpenForm(V.selected); check("not for one that exists", not f.group:IsShown() and not f.withGroup); f.save:GetScript("OnClick")(f.save); check("its players stay", St.Filled(St.Get(V.selected)) == 0)
inGroup = false; FireEvent("GROUP_ROSTER_UPDATE"); check("out of the group: no button", not V.fromGroup:IsShown()); V.OpenForm(nil); check("nor in the form", not f.group:IsShown())
print("ERRORS", ERRORS)
