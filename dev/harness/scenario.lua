local root = arg[1]
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
local function try(label, fn) local ok, err = pcall(fn) if not ok then print("FAIL "..label..": "..tostring(err)); ERRORS=(ERRORS or 0)+1 else print("ok   "..label) end end
FireEvent("ADDON_LOADED", "GuildCrown")
FireEvent("PLAYER_LOGIN")
FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
print("roster", ns.Roster.total, ns.Roster.online, "loaded", ns.Roster.loaded)
print("perm GM stats", ns.Perms.ICan("stats"), "rank4 recruit", ns.Perms.RankHas(4, "recruit"))
for _, key in ipairs({"home","guild","statics","groups","polls","events","recruit","stats","settings"}) do
  try("open "..key, function() ns.OpenMain(key) end)
end
-- call OnUpdate scripts of all visible frames? exercise home update
try("home update via event", function() ns.Fire("ROSTER") ns.Fire("PEERS") ns.Fire("PERMS") end)
-- Perms save
try("perms save", function()
  local draft = {}
  for r=0,9 do draft[r] = ns.Perms.Mask(r) end
  draft[4] = 2^5 -- recruit
  local ok, err = ns.Perms.Save(draft)
  print("   save:", ok, err, "info:", GUILD_INFO)
end)
FireEvent("GUILD_ROSTER_UPDATE")
print("rank4 recruit after save", ns.Perms.RankHas(4, "recruit"), "rank4 stats", ns.Perms.RankHas(4, "stats"))
-- Sync put
try("sync put", function() print("   put:", ns.Sync.Put("test", "note-Гм", {text="привет"})) end)
-- simulate incoming messages
local Ser = LibStub("AceSerializer-3.0")
local function recv(msg, dist, sender)
  FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize(msg), dist, sender)
end
try("recv hello", function() recv({t="HELLO", ver="1.3.0", dg={}}, "GUILD", "Офицер-Realm") end)
RunTimers()
try("recv put", function() recv({t="PUT", c="test", i="note-Офицер", r={v=os.time()*1000, a="Офицер", d={text="hi"}}}, "GUILD", "Офицер-Realm") end)
try("recv forged put", function() recv({t="PUT", c="test", i="note-Гм", r={v=os.time()*1000+999999, a="Чужак", d={text="x"}}}, "GUILD", "Офицер-Realm") end)
try("recv manifest", function() recv({t="MANIFEST", ver="1.2.0", m={test={["note-x"]={os.time()*1000,"Рядовой"}}}}, "WHISPER", "Офицер-Realm") end)
try("recv recs", function() recv({t="RECS", recs={{c="test", i="note-x", r={v=os.time()*1000, a="Рядовой", d={text="from relay"}}}}}, "WHISPER", "Офицер-Realm") end)
for id, d, rec in ns.Sync.Each("test") do print("   rec", id, d.text, rec.a) end
print("peers", ns.Sync.PeerCount(), "sent addon msgs", SENT)
try("slash sync", function() ns.SlashCommand("sync") end)
-- non-GM view of settings
PLAYER = "Рядовой"
try("settings as member", function() ns.OpenMain("settings"); ns.OpenMain("home"); ns.OpenMain("recruit") end)
print("ERRORS", ERRORS or 0)
