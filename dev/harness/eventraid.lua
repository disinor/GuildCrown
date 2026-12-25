-- A raid made on the "События" page is on the "Рейды" page by itself; answers put by hand.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _ = 1, 3 do RunTimers() end
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local E, R, S = ns.Events, ns.Raids, ns.Sync
local ME, OF, MB = "Гм Фамилия", "Офицер Второй", "Рядовой"
local function as(name, fn) local real = ns.PlayerName; ns.PlayerName = function() return name end fn() ns.PlayerName = real end
local at = NOW + 7200
local function event(kind, t) local _, err, id = E.Save(nil, { title = kind .. t, kind = kind, at = at + t, note = "Чанты", aud = { k = "all", lo = 60 } }) assert(id, err) return id end
local e1, e2 = event("raid", 0), event("dungeon", 5)
local _, _, r0 = R.Save(nil, { name = "Позже", map = 0, ps = at + 600, pe = at + 900, note = "" })
ns.OpenMain("raids"); local v = ns.RaidsView; v.Refresh()
local function ids() local t = {} for _, i in ipairs(v.list.items) do t[#t + 1] = i.id end return table.concat(t, ",") end
check("the raid event is listed by its time, the dungeon is not", ids() == "ev:" .. e1 .. "," .. r0, ids())
v.OpenRaid("ev:" .. e1)
check("its sign-up is shown", v.signup:IsShown() and v.title:GetText() == "raid0" and v.sub:GetText():find("лидер: " .. ME, 1, true))
check("to run it, nothing else", v.buttons.run:IsShown() and not v.buttons.start:IsShown() and not v.buttons.edit:IsShown() and not v.buttons.cancel:IsShown())

-- a long note takes more lines, what is under it moves down
local function top() local y; local set = v.under.SetPoint; v.under.SetPoint = function(_, _, _, py) y = py end v.Refresh(); v.under.SetPoint = set return y end
v.note.GetStringHeight = function() return 14 end; check("one line", top() == -96)
v.note.GetStringHeight = function() return 42 end; check("three lines", top() == -124)
v.note.GetStringHeight = function() return 90 end; check("not more", top() == -126)
v.note.GetStringHeight = nil

-- by hand
local shown; local real = ns.UI.ContextMenu
ns.UI.ContextMenu = function(_, items) shown = {} for _, i in ipairs(items) do if i.text then shown[i.text] = i.func end end end
local function row(name) for _, r in ipairs(v.signup.list.rows) do if r:IsShown() and r.item and r.item.name == name then return r end end end
local function press(name) shown = nil; row(name):GetScript("OnClick")(row(name), "RightButton") end
press(OF); check("in the right-click menu", shown and shown["Буду"] and shown["Не смогу"])
press(OF); shown["Буду"](); check("marked", E.AnswerOf(e1, OF) == "Y" and v.status:GetText() == OF .. ": Буду.", v.status:GetText())
press(OF); shown["Не смогу"](); check("changed", E.AnswerOf(e1, OF) == "N")
press(OF); check("can be taken away", shown["Убрать ответ"] ~= nil); shown["Убрать ответ"](); check("taken away", E.AnswerOf(e1, OF) == nil)
press(OF); shown["Буду"](); check("and put again", E.AnswerOf(e1, OF) == "Y")
local low for _, m in ipairs(ns.Roster.list) do if m.level < 60 then low = m.name end end
check("a player below the level is not listed", low and not row(low))
v.signup.search:SetText(low); v.signup.search:GetScript("OnTextChanged")(v.signup.search); v.Refresh()
check("but is found by name", row(low) and row(low).info:GetText():find("не подходит по условиям", 1, true))
press(low); shown["Буду"](); v.signup.search:SetText(""); v.Refresh()
check("and stays once marked", row(low) and E.AnswerOf(e1, low) == "Y")
local can = ns.Perms.Can
ns.Perms.Can = function(n, k) if n == MB then return false end return can(n, k) end
as(MB, function() v.Refresh()
  press(ME); check("without the right: not in the menu", not (shown and shown["Буду"]) and not v.buttons.run:IsShown())
  check("nor by the function", not E.Mark(e1, OF, "N") and E.AnswerOf(e1, OF) == "Y")
end)
ns.Perms.Can = function(n, k) if n == MB then return k == "raids" end return can(n, k) end
as(MB, function() check("whoever runs raids may mark", E.Mark(e1, OF, "L") and E.AnswerOf(e1, OF) == "L") end)
ns.Perms.Can = can
ns.UI.ContextMenu = real

-- taking the raid
v.Refresh(); v.buttons.run:GetScript("OnClick")(v.buttons.run)
local d = R.Get(v.selected)
check("a raid linked to the event, with its answers", d and d.ev == e1 and d.lead == ME and d.ps == at and d.note == "Чанты" and v.signup:IsShown() and v.buttons.start:IsShown())
check("listed once", ids() == v.selected .. "," .. r0, ids())
local rid = v.selected; v.OpenRaid("ev:" .. e1); check("an old selection goes to the raid", v.selected == rid)
-- the start is late: the answers stay open until the raid is begun, on both pages
local t0 = NOW; NOW = at + 4 * 3600; v.OpenRaid(rid)
check("a late raid: answers still open", v.signup.buttons.Y:IsShown() and E.CanMark(e1) and E.Answer(e1, ME, "Y"))
ns.OpenMain("events"); local ev = ns.EventsView; ev.selected = e1; ev.Refresh()
check("in the event too", ev.signup.buttons.Y:IsShown())
R.Cancel(rid); ev.Refresh()
check("no raid to begin: closed, and it says so", not ev.signup.buttons.Y:IsShown() and ev.signup.text:GetText() == "Событие прошло, ответы закрыты." and not E.Answer(e1, ME, "N"))
check("marking by hand still works", E.CanMark(e1) and E.Mark(e1, OF, "Y"))
NOW = t0; ns.OpenMain("raids"); v.Refresh(); check("a cancelled raid does not come back as an event", not ids():find("ev:", 1, true))
NOW = NOW + 86400; v.Refresh(); check("nor a past event", not ids():find("ev:", 1, true))
print("ERRORS", ERRORS)
