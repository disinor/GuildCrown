-- The raid leader of a raid event (must be named) and who is in charge of other events.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
for _ = 1, 3 do RunTimers() end
ERRORS = 0
local function check(label, cond, info) if cond then print("ok   " .. label) else print("FAIL " .. label, info or "") ERRORS = ERRORS + 1 end end
local E, R, S = ns.Events, ns.Raids, ns.Sync
local ME, OF, MB = "Гм Фамилия", "Офицер Второй", "Рядовой"
local function as(name, fn) local real = ns.PlayerName; ns.PlayerName = function() return name end fn() ns.PlayerName = real end
local rights = { [OF] = { officer = true, raids = true }, [MB] = { events = true } }
ns.Perms.Can = function(n, k) return n == ME or (rights[n] and rights[n][k]) or false end
local function fields(kind, lead) return { title = "Сбор", kind = kind, at = NOW + 7200, note = "", aud = { k = "all" }, lead = lead } end
local function pickNames() local t = {} for _, i in ipairs(GuildCrownPickFrameRef.list.items) do t[i.name] = true end return t end
local realPick = ns.UI.PickPlayer
ns.UI.PickPlayer = function(...) GuildCrownPickFrameRef = realPick(...) return GuildCrownPickFrameRef end
local function choose(name) for _, r in ipairs(GuildCrownPickFrameRef.list.rows) do if r:IsShown() and r.item.name == name then return r:GetScript("OnClick")(r) end end error("not in the list: " .. name) end

-- the form
ns.OpenMain("events"); local v = ns.EventsView; v.OpenForm(nil); local f = v.form
check("a raid: the player by default", f.lead == ME and f.leadLabel:GetText() == "Рейд-лидер")
f.leadPick:GetScript("OnClick")(f.leadPick)
check("only those who may run raids", pickNames()[OF] and pickNames()[ME] and not pickNames()[MB] and not GuildCrownPickFrameRef.none:IsShown())
choose(OF); check("chosen", f.lead == OF and not GuildCrownPickFrameRef:IsShown())
f.title:SetText("Хиджал"); f.day = 1; f.save:GetScript("OnClick")(f.save)
local e1 = v.selected
check("saved", e1 and E.LeadOf(e1) == OF and v.meta:GetText():find("РЛ: " .. OF, 1, true), v.meta:GetText())
v.OpenForm(nil); f.kindValue = "other"; f.SetLead(f.lead, true)
check("another kind: nobody, optional", f.lead == nil and f.leadLabel:GetText() == "Ответственный")
f.leadPick:GetScript("OnClick")(f.leadPick); check("anybody may be in charge", pickNames()[MB] and GuildCrownPickFrameRef.none:IsShown())
choose(MB); f.title:SetText("Сходка"); f.day = 1; f.save:GetScript("OnClick")(f.save); local e2 = v.selected
check("in charge", E.LeadOf(e2) == MB and v.meta:GetText():find("ответственный: " .. MB, 1, true))
check("may be nobody again", E.SetLead(e2, nil) and E.LeadOf(e2) == nil)

-- the rules
as(MB, function()
  local ok, err = E.Save(nil, fields("raid"))
  check("an author who cannot run raids must name somebody", not ok and err:find("нет права", 1, true), err)
  check("nobody is refused", not E.Save(nil, fields("raid", "")))
  v.OpenForm(nil); check("the form has no default for them", f.lead == nil)
  local ok2, _, id = E.Save(nil, fields("raid", OF)); check("with a name it works", ok2 and E.LeadOf(id) == OF)
  check("a stranger's event: no change", not E.CanSetLead(e1) and not E.SetLead(e1, ME))
  check("without a leader an event of another kind is fine", E.Save(nil, fields("other")))
end)
as(OF, function() check("an officer changes the leader of another's event", E.SetLead(e1, ME) and E.LeadOf(e1) == ME) end)
check("not to a player without the right", not E.SetLead(e1, MB))
E.Save(e1, { title = "Хиджал 2", kind = "raid", at = NOW + 7200, note = "", aud = { k = "all" } })
check("an edit keeps the leader", E.LeadOf(e1) == ME)

-- on the raids page
E.SetLead(e1, OF); ns.OpenMain("raids"); local rv = ns.RaidsView; rv.OpenRaid("ev:" .. e1)
check("only the leader runs it", not rv.buttons.run:IsShown() and rv.setLead:IsShown() and rv.sub:GetText():find("лидер: " .. OF, 1, true))
rv.setLead:GetScript("OnClick")(rv.setLead); choose(ME)
check("changed there", E.LeadOf(e1) == ME and rv.buttons.run:IsShown())
rv.buttons.run:GetScript("OnClick")(rv.buttons.run); local rid = rv.selected
check("the raid", R.Get(rid) and R.Get(rid).lead == ME)
as(OF, function() check("an officer changes the leader of the raid", R.SetLead(rid, OF) and R.Get(rid).lead == OF and E.LeadOf(e1) == OF) end)
as(MB, function() check("a plain member does not", not R.SetLead(rid, ME)) end)
E.SetLead(e1, ME); check("from the event it goes to the raid", R.Get(rid).lead == ME)
-- records of others
local can = S.collections.rsess.canWrite
local old = S.Raw("rsess", rid)
local function with(lead) local d = {} for k, x in pairs(old.d) do d[k] = x end d.lead = lead return d end
rights[MB] = { raids = true }
check("an officer writes only another leader", can(OF, with(OF), old) and not can(OF, with(ME), old))
check("a new copy takes it from an officer", can(OF, with(MB), nil) and not can(MB, with(OF), nil))
check("evlead: officers and the author", S.collections.evlead.canWrite(OF, { n = ME }, nil, e1) and not S.collections.evlead.canWrite(MB, { n = ME }, nil, e1))
print("ERRORS", ERRORS)
