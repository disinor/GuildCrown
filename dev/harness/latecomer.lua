-- Whoever logs in after an event or a raid was made sees who has signed up, also when
-- the lead and those who answered are offline; the raid and the event show one list.
local H = (arg[0]:match("^(.*/)") or "./")
local ns = dofile(H .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local R = {
  {"Гм Фамилия-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {"Офицер Второй-Realm","Офицер",1,60,"Маг","","","",false,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {"Рядовой Третий-Realm","Рядовой",4,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-RY"},
  {"Четвёртый Игрок-Realm","Рядовой",4,60,"Маг","","","",false,0,"MAGE",0,0,false,false,0,"Player-1-CH"},
  {"Пятый Игрок-Realm","Рядовой",4,60,"Маг","","","",true,0,"MAGE",0,0,false,false,0,"Player-1-PI"},
}
_G.GetNumGuildMembers = function() return #R, 3 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
_G.GetNumGroupMembers = function() return 0 end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _ = 1, 4 do RunTimers() end
local ME, OF, RY, CH, PI = "Гм Фамилия", "Офицер Второй", "Рядовой Третий", "Четвёртый Игрок", "Пятый Игрок"
local E, S, Raids = ns.Events, ns.Sync, ns.Raids
local out = {}
ns.Wire.Send = function(msg, dist, target, opts) out[#out + 1] = { m = msg, dist = dist, to = target } if opts and opts.onSent then opts.onSent() end end
local function sent(t, k) local l = {} for _, o in ipairs(out) do if o.m.t == t and (not k or o.m.k == k) then l[#l + 1] = o end end return l end
local function hear(msg, dist, from) FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist, from) end
local function recs(list) hear({ t = "RECS", recs = list }, "WHISPER", RY) end
local v, at = NOW * 1000, NOW + 86400
local function raid(lead, by) return { n = "Хиджал", m = 0, z = "", lead = lead, by = by, t = NOW, st = "plan", ps = at, pe = at + 3600, p = {}, bench = {}, k = {}, ev = "e1" } end
local function answer(name, r) return { c = "signup", i = "e1|" .. name, r = { v = v, a = name, d = { r = r, at = NOW } } } end

-- everything relayed by a plain member
recs({ answer(CH, "N"), { c = "rsess", i = "r1", r = { v = v, a = OF, d = raid(OF, OF) } },
  { c = "events", i = "e1", r = { v = v, a = OF, d = { title = "Хиджал", kind = "raid", at = at, note = "", aud = { k = "all" }, by = OF, t = NOW } } } })
check("the raid arrives without its lead", Raids.Get("r1") ~= nil)
check("the answer too", E.AnswerOf("e1", CH) == "N")
recs({ { c = "rsess", i = "r2", r = { v = v, a = OF, d = raid(OF, "Ушедший") } } })
check("a raid handed over earlier", Raids.Get("r2") ~= nil)
recs({ { c = "rsess", i = "r3", r = { v = v, a = RY, d = raid(RY, RY) } } })
check("a raid of a player without the right is refused", Raids.Get("r3") == nil)
recs({ { c = "rsess", i = "r4", r = { v = v, a = RY, d = raid(OF, OF) } } })
check("and one under another name", Raids.Get("r4") == nil)
S.Forget("rsess", function(id) return id == "r2" end)

-- the page asks the guild for the answers, once
out = {}
ns.OpenMain("raids"); ns.RaidsView.OpenRaid("r1"); ns.OpenMain("events"); ns.EventsView.selected = "e1"; ns.EventsView.Refresh()
local asks = sent("D", "su_ask")
check("the guild is asked once", #asks == 1 and asks[1].dist == "GUILD" and asks[1].m.p.e == "e1", #asks)
recs({ answer(RY, "M") })
check("late answers are shown", E.AnswerOf("e1", RY) == "M" and ns.EventsView.signup.counts:GetText():find("Не уверены |cff73bfff1|r", 1, true) ~= nil)

-- one list on both pages
local function shown(view)
  local t = { view.signup.counts:GetText() }
  for _, row in ipairs(view.signup.list.rows) do
    if row:IsShown() and row.item then t[#t + 1] = row.name:GetText() .. "=" .. row.answer:GetText() .. "=" .. row.info:GetText() end
  end
  return table.concat(t, "\n"), #t - 1
end
local inEvent, n = shown(ns.EventsView)
ns.OpenMain("raids"); ns.RaidsView.OpenRaid("r1")
check("the raid shows the block of the event", ns.RaidsView.signup:IsShown() and not ns.RaidsView.facts:IsShown())
check("the same players, words and counts", n == 5 and shown(ns.RaidsView) == inEvent, (shown(ns.RaidsView)))
local menu; local realMenu = ns.UI.ContextMenu
ns.UI.ContextMenu = function(_, items) menu = {} for _, it in ipairs(items) do if it.text then menu[it.text] = true end end end
local row = ns.RaidsView.signup.list.rows[1]
row:GetScript("OnClick")(row, "RightButton")
check("the lead's menu: the answer and the reserve", menu and menu["Буду"] and menu["В резерв"])
ns.RaidsView.signup.opts.menu(OF, {}); ns.OpenMain("events"); menu = nil
row = ns.EventsView.signup.list.rows[1]; row:GetScript("OnClick")(row, "RightButton")
check("the event's menu has no reserve", menu and menu["Буду"] and not menu["В резерв"])
ns.UI.ContextMenu = realMenu

-- answering such a question
local function ask(from, h) hear({ t = "D", k = "su_ask", p = { e = "e1", h = h } }, "GUILD", from) end
out = {}; ask(PI, 1); RunTimers()
local function given() local n = 0 for _, o in ipairs(sent("RECS")) do for _, r in ipairs(o.m.recs) do if r.c == "signup" and o.to == PI then n = n + 1 end end end return n end
check("other answers there: ours are sent", given() == 2 and #sent("D", "su_take") == 1, given())
local mine = sent("D", "su_take")[1].m.p.h
out = {}; ask(PI, mine); RunTimers(); check("the same answers there: silence", #sent("RECS") == 0)
out = {}; ask(PI, 1); hear({ t = "D", k = "su_take", p = { e = "e1", to = PI, h = mine } }, "GUILD", RY); RunTimers()
check("somebody else sends the same: silence", #sent("RECS") == 0)
out = {}; ask(PI, 1); hear({ t = "D", k = "su_take", p = { e = "e1", to = PI, h = 7 } }, "GUILD", RY); RunTimers()
check("somebody sends other ones: ours go too", given() == 2)

-- the author's copy greets a newcomer: the event with everybody's answers
local _, _, id = E.Save(nil, { title = "Сбор", kind = "raid", at = at, note = "", aud = { k = "all" } })
recs({ { c = "signup", i = id .. "|" .. CH, r = { v = v, a = CH, d = { r = "Y", at = NOW } } } })
out = {}; hear({ t = "HELLO", ver = "1.48.0", p = 2, dg = {}, new = true }, "GUILD", PI)
for _ = 1, 3 do RunTimers() end
local got = {} for _, o in ipairs(sent("RECS")) do for _, r in ipairs(o.m.recs) do got[r.i] = true end end
check("the answers go with the event", got[id] and got[id .. "|" .. CH])
print("ERRORS", ERRORS)
