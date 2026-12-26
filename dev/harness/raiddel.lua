-- Deleting on the "Рейды" page: a raid made from an event must not come back as that event.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _ = 1, 3 do RunTimers() end
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local E, R = ns.Events, ns.Raids
local function event(t) local _, err, id = E.Save(nil, { title = "raid" .. t, kind = "raid", at = NOW + 7200 + t, note = "", aud = { k = "all" } }) assert(id, err) return id end
local function raid(ev) local e = E.Get(ev); local _, err, id = R.Save(nil, { name = e.title, map = 0, ps = e.at, pe = e.at + 900, note = "", event = ev }) assert(id, err) return id end
local v
local function count() v.Refresh(); return #v.list.items end
local function press(key) v.Refresh(); local b = v.buttons[key]; if not b:IsShown() then return false end b:GetScript("OnClick")(b); local c = ns.UI.ConfirmFrame(); c.yes:GetScript("OnClick")(c.yes); return true end

local e1 = event(0); local r1 = raid(e1)
ns.OpenMain("raids"); v = ns.RaidsView
check("one raid in the list", count() == 1)
v.selected = r1; press("cancel"); v.selected = r1
check("cancelled, then deleted", press("delete") and R.Get(r1) == nil)
check("it does not come back as the event", count() == 0 and E.Get(e1) == nil, count())

local e2 = event(10); v.Refresh(); v.selected = "ev:" .. e2
check("a raid that is only an event can be deleted here", press("delete") and count() == 0 and E.Get(e2) == nil)
local e3 = event(20); local r3 = raid(e3); v.selected = r3
check("a planned raid: without cancelling it first", press("delete") and count() == 0)

-- somebody else's event, the player leads the raid but is not the guild master
local e4 = event(30); local r4 = raid(e4)
local manage = E.CanManage; E.CanManage = function() return false end
v.selected = r4; press("delete")
check("not allowed to delete the event: said so", R.Get(r4) == nil and E.Get(e4) ~= nil and v.status:GetText():find("событие осталось"), v.status:GetText())
v.selected = "ev:" .. e4; v.Refresh(); check("and no button for it", not v.buttons.delete:IsShown())
E.CanManage = manage; E.Delete(e4)

-- the event of a raid long over stays in the history of events
local e5 = event(40); local r5 = raid(e5); NOW = NOW + 86400
v.selected = r5; press("delete"); check("a past event is left alone", R.Get(r5) == nil and E.Get(e5) ~= nil)

-- the buttons of a planned raid fit
local _, _, r6 = R.Save(nil, { name = "Без записи", map = 0, ps = NOW + 600, pe = NOW + 900, note = "" })
v.selected = r6; v.Refresh()
local sum = 12; for _, b in pairs(v.buttons) do if b:IsShown() then sum = sum + b:GetWidth() + 6 end end
check("the buttons fit", sum <= v.detail:GetWidth(), sum .. " of " .. v.detail:GetWidth())
local a = v.ally; local need = 20 + 4 * 116 + a.tell:GetWidth()
check("the answers to an ally fit", need <= v.detail:GetWidth(), need .. " of " .. v.detail:GetWidth())
print("ERRORS", ERRORS)
