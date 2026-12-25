-- Applications to a static, signing up on the "Рейды" page, and why a player cannot.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
ERRORS = 0
local function check(label, cond) if cond then print("ok   " .. label) else print("FAIL " .. label) ERRORS = ERRORS + 1 end end
local ME, OF, LO = "Гм Фамилия", "Офицер Второй", "Малыш"
local function M(n, rank, level, class, guid) return { n .. "-Realm", "Р" .. rank, rank, level, "Воин", "", "", "", true, 0, class, 0, 0, false, false, 0, guid } end
local R = { M(ME, 0, 60, "WARRIOR", "Player-1-GM"), M(OF, 1, 60, "MAGE", "Player-1-OF"), M(LO, 4, 45, "PRIEST", "Player-1-A"), M("Лекарь", 4, 60, "PRIEST", "Player-1-B") }
_G.GetNumGuildMembers = function() return #R, #R end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local function timers() for _ = 1, 3 do RunTimers() end end
timers()
local St, E, S, N = ns.Statics, ns.Events, ns.Sync, 0
local said = {}
local realPrint = ns.Print
ns.Print = function(t) said[#said + 1] = t return realPrint(t) end
local function heard(t) for _, s in ipairs(said) do if s:find(t, 1, true) then return true end end end
local function recv(c, i, a, d, from) N = N + 1 -- handed on by `from`
  FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "RECS", recs = { { c = c, i = i, r = { v = NOW * 1000 + N, a = a, d = d, x = d == nil or nil } } } }), "WHISPER", from or a) timers() end
local function as(name, fn) local real = ns.PlayerName; ns.PlayerName = function() return name end fn() ns.PlayerName = real end

-- the leader's side
local fields = { name = "Основа", size = 10, raid = "", schedule = "", note = "", leader = ME, lo = 60, gs = 200 }
local ok, err, id = St.Create(fields)
check("requirements are kept", ok and St.Get(id).lo == 60 and St.Get(id).gs == 200)
St.Place(id, OF, 2)
check("... after a change of the roster", St.Get(id).lo == 60)
recv("stapp", id .. "|Лекарь", "Лекарь", { r = "H", m = "по средам", at = NOW }, LO)
check("an application, handed on by another player", #St.Apps(id) == 1 and heard("Лекарь просится в статик «Основа» (Лекарь)"))
recv("stapp", id .. "|" .. LO, "Лекарь", { r = "D", m = "", at = NOW })
check("nobody applies for another", #St.Apps(id) == 1)
recv("stapp", id .. "|Лекарь", LO, { r = "H", m = "", at = NOW, st = "N" })
recv("stapp", id .. "|Лекарь", LO, nil)
check("only an editor declines or removes", #St.Apps(id) == 1)
ns.Alerts.Update()
local found for _, a in ipairs((ns.Alerts.List())) do if a.key == "statics" and a.n == 1 then found = true end end
check("counted on the menu", found)
ns.OpenStatic(id)
local v = ns.StaticsView
check("the button for the leader, none to apply", v.apps:IsShown() and not v.apply:IsShown())
v.apps:GetScript("OnClick")(v.apps)
local row = v.appList.list.rows[1]
check("the list", v.appList.frame:IsShown() and row.item.name == "Лекарь" and row.text:GetText() == "по средам")
row:GetScript("OnEnter")(row)
row.yes:GetScript("OnClick")(row.yes)
local where, at = St.Find(St.Get(id), "Лекарь")
check("accepted: first free slot, the role asked for", where == "slot" and at == 1 and St.Get(id).slots[1].r == "H")
check("the list closes", #St.Apps(id) == 0 and not v.appList.frame:IsShown() and not v.apps:IsShown() and not St.AppOf(id, "Лекарь"))
recv("stapp", id .. "|" .. LO, LO, { r = "D", m = "", at = NOW - 40 * 86400 })
check("an old one is refused", not St.AppOf(id, LO))
recv("stapp", id .. "|" .. LO, LO, { r = "D", m = "", at = NOW })
check("declined", St.DeclineApp(id, LO) and #St.Apps(id) == 0 and St.AppOf(id, LO).st == "N")

-- the player's side: the officer's static
local function static(i, d) d.size, d.owner, d.leader, d.slots, d.bench, d.name = 10, OF, OF, {}, {}, i; d.raid, d.note, d.schedule = "", "", "" recv("statics", i, OF, d) end
static("Чужой", { lo = 60 })
ns.GS.Get = function(n) return ({ [ME] = 150, [LO] = 90 })[n] end
static("Крутой", { gs = 300 })
local function tab(i) v.selected = i; v.Refresh() end
as(LO, function()
  ns.Perms.ICan = function() return false end
  tab("Чужой")
  check("too low: grey with the reason", v.apply:IsShown() and v.callText:GetText():find("ваш уровень 45, нужен от 60", 1, true) and not St.Apply("Чужой", "D", ""))
  tab("Крутой"); check("low gear score", v.callText:GetText():find("ваш ГС 90, нужен от 300", 1, true)); print(v.dSub:GetText())
end)
static("Для всех", {})
as("Лекарь", function()
  tab("Для всех"); check("may apply", v.callText:GetText() == "Вы не в этом статике.")
  v.apply:GetScript("OnClick")(v.apply)
  local f = v.applyForm
  check("the form", f.frame:IsShown()); f.roleValue = "H"; f.text:SetText("Привет")
  f.send:GetScript("OnClick")(f.send)
  local a = St.AppOf("Для всех", "Лекарь")
  check("sent", a and a.r == "H" and a.m == "Привет" and v.callText:GetText():find("отправлена", 1, true))
  v.apply:GetScript("OnClick")(v.apply); check("taken back", not St.AppOf("Для всех", "Лекарь"))
  St.Apply("Для всех", "H", ""); said = {}; NOW = NOW + 5
  recv("stapp", "Для всех|Лекарь", OF, { r = "H", m = "", at = NOW, st = "N" })
  v.Refresh(); check("declined: told once, may apply again", heard("отклонена") and v.callText:GetText():find("отклонил " .. OF, 1, true))
  said = {}; ns.Fire("SYNC_CHANGED", "stapp"); timers(); check("not told twice", not heard("отклонена"))
  check("again", St.Apply("Для всех", "D", "") and not St.AppOf("Для всех", "Лекарь").st)
end)

-- the raid page
ns.Perms.ICan = function() return true end
local ps = NOW + 7200
local rok, rerr, rid = ns.Raids.Save(nil, { name = "Рейд", map = 0, ps = ps, pe = ps + 7200, note = "сбор" })
check("raid " .. tostring(rerr), rok)
ns.OpenMain("raids"); local rv = ns.RaidsView; rv.OpenRaid(rid)
check("no sign-up: no block", not rv.signup:IsShown() and rv.facts:IsShown())
local eok, eerr, ev = ns.RaidReport.CreateEvent(rid, { k = "all", lo = 60, gs = 100 })
rv.Refresh()
check("buttons and requirements", eok and rv.signup:IsShown() and not rv.facts:IsShown() and rv.signup.buttons.Y:IsShown() and rv.signup.buttons.N:IsShown() and rv.signup.text:GetText():find("от 60 ур.", 1, true))
rv.signup.buttons.Y:GetScript("OnClick")(rv.signup.buttons.Y)
check("signed up", E.AnswerOf(ev, ME) == "Y" and rv.signup.buttons.Y.sel:IsShown())
rv.signup.buttons.N:GetScript("OnClick")(rv.signup.buttons.N); check("changed", E.AnswerOf(ev, ME) == "N" and not rv.signup.buttons.Y.sel:IsShown())
as(LO, function() rv.Refresh()
  check("does not fit: one grey button, both reasons", rv.signup.buttons.Y:IsShown() and not rv.signup.buttons.N:IsShown() and rv.signup.text:GetText():find("ваш уровень 45, нужен от 60; ваш ГС 90, нужен от 100", 1, true))
  check("and cannot by the function either", not E.Answer(ev, LO, "Y"))
end)
E.Save(ev, { title = "Рейд", kind = "raid", at = ps, note = "", aud = { k = "all", gs = 9000 } }); rv.Refresh()
check("who has answered may change it", E.WhyNot(ev, ME) == nil and rv.signup.buttons.N:IsShown())
local W = ns.Audience.WhyNot
check("other reasons", W({ k = "static", s = "Чужой" }, ME):find("«Чужой»", 1, true) and W({ k = "rank", r = 1 }, LO):find("нужен ранг", 1, true) and W({ k = "all", c = "MAGE" }, LO):find("MAGE", 1, true) and W({ k = "all", hi = 30 }, LO):find("до 30", 1, true))
print("ERRORS", ERRORS)
