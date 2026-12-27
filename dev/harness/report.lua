-- Stage 8: raid linked to an event, plan from static + answers, plan vs fact, report, chat lines, UI.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local R, Rep, E, St, bad = ns.Raids, ns.RaidReport, ns.Events, ns.Statics, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
local GM, OF = "Гм Фамилия", "Офицер Второй"
RAID = { { n = "Гм", g = 1, on = true, guid = "Player-1-GM" }, { n = "Офицер", g = 1, on = true, guid = "Player-1-OF" },
         { n = "Чужак", g = 2, on = true, guid = "Player-9-XX" } }
IN_RAID, GROUP_N = true, 3
_G.GetRaidRosterInfo = function(i) local r = RAID[i]; return r.n, 0, r.g, 60, "Воин", "WARRIOR", "", r.on end
_G.UnitGUID = function(u) local i = tonumber((u or ""):match("^raid(%d+)$")); if i then return RAID[i] and RAID[i].guid end return GUIDS[PLAYER] end
_G.GetUnitName = function(u) local i = tonumber((u or ""):match("^raid(%d+)$")); if i then return RAID[i] and RAID[i].n end return PLAYER end
_G.UnitExists = function() return true end

-- static: GM, officer, Рядовой
local _, _, sid = St.Create({ name = "Основа", size = 10, raid = "Обитель", schedule = "", note = "", leader = "", need = { T = 1, H = 1 } })
St.Place(sid, GM, 1); St.Place(sid, OF, 2); St.Place(sid, "Рядовой", 3)
local t = date("*t", NOW + 3600)
local ps = time({ year = t.year, month = t.month, day = t.day, hour = t.hour, min = 0 })
local ok, err, id = R.Save(nil, { name = "Обитель", map = 3052, static = sid, ps = ps, pe = ps + 3 * 3600, note = "" })
check(ok, "raid " .. tostring(err))
check(Rep.Plan(R.Get(id))[GM] == "S" and Rep.Plan(R.Get(id))["Рядовой"] == "S", "plan from static slots")
-- open sign-ups
local eok, eerr, ev = Rep.CreateEvent(id)
check(eok and R.Get(id).ev == ev and E.Get(ev).aud.k == "static", "event created and linked " .. tostring(eerr))
check(not Rep.CreateEvent(id), "only one event")
E.Answer(ev, OF, "L"); E.Answer(ev, "Рядовой", "N")
local pl = Rep.Plan(R.Get(id))
check(pl[OF] == "L" and pl["Рядовой"] == "N" and pl[GM] == "S", "answers in plan")
-- UI before start: the sign-up
ns.OpenMain("raids"); ns.RaidsView.ShowTab("sessions"); ns.RaidsView.OpenRaid(id)
local v = ns.RaidsView
-- order of a planned raid, as in the event: coming, late, refused, no answer
local function Order()
    v.OpenRaid(id)
    local out = {}
    for _, p in ipairs(v.signup.list.items) do out[#out + 1] = p.name end
    return table.concat(out, ",")
end
check(Order() == table.concat({ OF, "Рядовой", GM }, ","), "no answer last: " .. Order())
E.Answer(ev, "Рядовой", "Y")
check(Order() == table.concat({ "Рядовой", OF, GM }, ","), "coming first: " .. Order())
E.Answer(ev, "Рядовой", "N")
-- start, raid, finish
check(R.Start(id), "start")
check(R.Get(id).pl[OF] == "L", "plan saved at start")
NOW = NOW + 1800; FireEvent("ENCOUNTER_END", 3491, "Хладовой", 0, 10, 1); R.Tick()
NOW = NOW + 1800
-- the answer changes during the raid and the event goes away: the saved plan stays
check(R.Finish(id), "finish")
E.Delete(ev)
local rows, n = Rep.PlanFact(R.Get(id))
local cat = {}; for _, r in ipairs(rows) do cat[r.name] = r.cat end
check(cat[GM] == "ok" and cat[OF] == "ok" and cat["Рядовой"] == "warned" and cat["Чужак"] == "extra", "plan vs fact")
check(n.expected == 2 and n.ok == 2 and n.warned == 1 and n.extra == 1 and n.silent == 0, "counts")
-- loot and points of the raid
ns.Sync.Put(ns.Loot.COLL, "l1", { it = 19019, lk = "item:19019", w = OF, r = "bis", gp = 300, st = "given", by = GM, t = NOW, s = id, en = "Хладовой" })
ns.EPGP.AwardRaid(id)
local ep, epN = Rep.Points(id)
check(ep > 0 and epN >= 2, "EP for the raid " .. ep .. " " .. epN)
local text = Rep.Text(id)
print(text)
check(text:find("Пришли вне плана: Чужак") and text:find("Предупредили: Рядовой") and text:find("Офицер Второй, 300 GP") and text:find("Рядовой .*не пришёл, предупредил"), "report text")
local lines = Rep.ChatLines(id)
for _, l in ipairs(lines) do print("chat:", l) check(not l:find("[\226]"), "no special characters in chat: " .. l) end
check(#lines == 3 and lines[2]:find("По плану пришли 2 из 2"), "chat lines")
-- a raid with someone silent
local _, _, id2 = R.Save(nil, { name = "Второй", map = 3052, static = sid, ps = ps, pe = ps + 3600, note = "" })
R.Start(id2); NOW = NOW + 600; R.Finish(id2)
local _, n2 = Rep.PlanFact(R.Get(id2))
check(n2.silent == 1 and n2.expected == 3, "Рядовой silent without answers")
-- UI after
ns.RaidsView.OpenRaid(id)
print("plan line:", v.plan:GetText())
check(v.plan:GetText():find("План 2: пришли 2"), "plan line in card")
check(v.buttons.export:IsShown() and v.buttons.chat:IsShown(), "report buttons")
for _, row in ipairs(v.people.rows) do if row:IsShown() and row.p then print("  ", row.name:GetText(), row.state:GetText()) end end
-- "В чат": the addon sends nothing itself, the lines wait in the chat box for Enter
do
    local box, sent = {}, 0
    ChatFrameUtil.OpenChat = function(t) box[#box + 1] = t end
    local real = C_ChatInfo.SendChatMessage
    C_ChatInfo.SendChatMessage = function() sent = sent + 1 end
    local function Press()
        box = {}
        v.buttons.chat:GetScript("OnClick")(v.buttons.chat)
        local c = ns.UI.ConfirmFrame(); c.yes:GetScript("OnClick")(c.yes)
    end
    local prefix = (SLASH_GUILD1 or "/g") .. " "
    Press()
    check(#box == 1 and box[1] == prefix .. table.concat(Rep.ChatLines(v.selected), " "), "a short report is one line")
    local short = Rep.ChatLines
    Rep.ChatLines = function(i) local l = short(i); l[#l + 1] = ("Не пришли: Рядовой, "):rep(8) .. "конец."; return l end
    Press()
    check(#box == 1 and box[1]:sub(1, #prefix) == prefix and sent == 0, "report in the chat box, not sent")
    local whole = {}
    for _ = 1, 5 do
        local n, line = #box, box[#box]:sub(#prefix + 1)
        check(#box[n] <= 255, "fits with the command " .. #box[n])
        whole[#whole + 1] = line
        ns.NoteTypedChat(line, "GUILD"); RunTimers()
        if #box == n then break end
    end
    check(#whole > 1 and table.concat(whole, " ") == table.concat(Rep.ChatLines(v.selected), " "), "whole report, line by line " .. #whole)
    Press()
    ns.NoteTypedChat("другое", "GUILD"); RunTimers()
    ns.NoteTypedChat(whole[1], "GUILD"); RunTimers()
    check(#box == 1, "another line drops the rest")
    C_ChatInfo.SendChatMessage = real
    Rep.ChatLines = short
end
-- form: new raid with "create event"
v.OpenForm(nil)
local form = v.form
check(form.eventValue == "new", "new raid: create event by default")
form.name:SetText("Ночной рейд"); form.day = 1
form.save:GetScript("OnClick")(form.save)
local newId = v.selected
local nd = R.Get(newId)
check(nd and nd.n == "Ночной рейд" and nd.ev and E.Get(nd.ev) and E.Get(nd.ev).title == "Ночной рейд", "form created raid with event")
-- edit: unlink
v.OpenForm(newId)
check(form.eventValue == nd.ev, "edit shows linked event")
form.eventValue = ""; form.save:GetScript("OnClick")(form.save)
check(R.Get(newId).ev == nil, "unlinked")
ns.RaidsView.OpenRaid(newId)
check(v.buttons.event:IsShown(), "open sign-up button on a planned raid")
v.buttons.event:GetScript("OnClick")(v.buttons.event)
check(form.frame:IsShown() and form.eventValue == "new" and form.aud:IsShown() and R.Get(newId).ev == nil, "the button asks for whom")
form.save:GetScript("OnClick")(form.save)
check(R.Get(newId).ev ~= nil, "and saving links an event")
print("ERRORS", bad + (ERRORS or 0))
