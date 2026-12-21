local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
local Ser = LibStub("AceSerializer-3.0")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local St = ns.Statics
local function show(id) local d = St.Get(id); local t = {} for i = 1, d.size do if d.slots[i] then t[#t+1] = i .. "=" .. d.slots[i].n .. ":" .. d.slots[i].r end end
  local b = {} for _, e in ipairs(d.bench) do b[#b+1] = e.n end
  print("  size", d.size, "slots", table.concat(t, " "), "| bench", table.concat(b, ","), "| leader", d.leader) end
print("canCreate", St.CanCreate())
local ok, err, id = St.Create({ name = "Основа MC", size = 40, raid = "Огненные Недра", schedule = "Ср 20:00", note = "", leader = "Офицер Второй" })
print("create", ok, err, id); show(id)
print("place", St.Place(id, "Гм Фамилия", 1)); print("place", St.Place(id, "Рядовой", 6)); show(id)
print("move swap", St.Move(id, 1, 6)); show(id)
print("to bench", St.Place(id, "Офицер Второй", "bench")); show(id)
print("bench->slot 38", St.Place(id, "Офицер Второй", 38)); show(id)
print("role", St.SetRole(id, "Гм Фамилия", "T")); show(id)
print("shrink to 10", St.Update(id, { name = "Основа", size = 10, raid = "", schedule = "", note = "", leader = "Офицер Второй" })); show(id)
print("remove", St.Remove(id, "Рядовой")); show(id)
print("invite", St.InviteOnline(id))
-- UI
for _, k in ipairs({"home","statics","guild","settings"}) do local ok, e = xpcall(ns.OpenMain, debug.traceback, k) if not ok then print("PAGE FAIL", k, e) end end
local ok2, e2 = xpcall(ns.OpenStatic, debug.traceback, id) print("openStatic", ok2, e2 or "")
-- sync: forged PUT from Рядовой claiming author Гм
local d = St.Get(id)
local forged = { v = 9e15, a = "Офицер Второй", d = { name = "ВЗЛОМ", size = 10, owner = "Гм Фамилия", slots = {}, bench = {}, raid = "", schedule = "", note = "" } }
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "statics", i = id, r = forged }), "GUILD", "Рядовой")
print("after forged PUT:", St.Get(id).name)
-- relayed via RECS by member without rights
forged.v = (ns.Now()) * 1000 + 5
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "RECS", recs = { { c = "statics", i = id, r = forged } } }), "WHISPER", "Рядовой")
print("after RECS relay by member:", St.Get(id).name)
-- leader's own legit PUT (leader edits roster, not leader field)
local legit = { v = ns.Now() * 1000 + 50, a = "Офицер Второй", d = { name = "Основа (лидер)", size = 10, owner = "Гм Фамилия", leader = "Офицер Второй", slots = {}, bench = {}, raid = "", schedule = "", note = "" } }
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "statics", i = id, r = legit }), "GUILD", "Офицер Второй")
print("after leader PUT:", St.Get(id).name)
-- new static by Рядовой (no rights) rejected
local mine = { v = ns.Now() * 1000 + 60, a = "Рядовой", d = { name = "Чужой", size = 10, owner = "Рядовой", slots = {}, bench = {}, raid = "", schedule = "", note = "" } }
FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "statics", i = "x1", r = mine }), "GUILD", "Рядовой")
print("member static accepted?", St.Get("x1") ~= nil)
print("delete", St.Delete(id), St.Get(id))
print("ERRORS", ERRORS or 0)
