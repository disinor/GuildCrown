-- Rights 9-16 live in a second guild-info line, [GuildCrown+:...].
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local P, bad = ns.Perms, 0
local function check(c, what) if not c then print("FAIL", what) bad = bad + 1 end end
INFO = "Добро пожаловать!\n[GuildCrown:ff0102]"
_G.GetGuildInfoText = function() return INFO end
_G.SetGuildInfoText = function(t) INFO = t end
_G.IsGuildLeader = function() return true end
_G.CanEditGuildInfo = function() return true end
P.Load()
check(P.Mask(1) == 1, "rank 1: rights missing from a saved table are off " .. P.Mask(1))
INFO = "без таблицы"; P.Load(); check(P.Source() == "kept" and P.Mask(1) == 1, "table removed: the last one stays " .. P.Mask(1)); GuildCrownSync.rights = nil; P.Load(); check(P.Mask(1) == 511, "no table ever: officers get all " .. P.Mask(1)); INFO = "[GuildCrown:ff0102]"; P.Load()
check(P.Mask(2) == 2, "rank 2: new rights default off " .. P.Mask(2))
GuildCrownSync.rights = nil
INFO = "[GuildCrown:ff0102][GuildCrown+:000300]"
P.Load()
check(P.Mask(1) == 1 + 3 * 256, "ext read " .. P.Mask(1))
check(P.Mask(2) == 2, "ext 00")
-- 8 rights: the ninth key is "raids" -> bit 128 in the first line.
check(P.BIT.raids == 128, "raids bit")
-- With more than 8 rights the second line is written.
check(P.BIT.epgp == 256, "epgp is the ninth right")
P.BIT.x9 = P.BIT.epgp
table.insert(P.LIST, { key = "x10", label = "x10" }); P.BIT.x10 = 512
ns.Roster.NumRanks = function() return 3 end
INFO = "Привет\n[GuildCrown:ff0102]"
local ok, err = P.Save({ [1] = 1 + 256, [2] = 512 + 4 })
print("save", ok, err, INFO)
local meta = ("[GuildCrown@:%x.10]"):format(NOW)
check(INFO == "Привет\n[GuildCrown:ff0104]" .. meta .. "[GuildCrown+:010102]", "saved text " .. INFO)
P.Load()
check(P.Mask(1) == 257 and P.Mask(2) == 516, "reload")
check(P.RankHas(2, "x10") and not P.RankHas(2, "x9") and P.RankHas(1, "x9"), "RankHas high bits")
ok = P.Save({ [1] = 1, [2] = 0 })
check(INFO == "Привет\n[GuildCrown:ff0100]" .. meta .. "[GuildCrown+:010000]", "replace ext " .. INFO)
-- the game cleared the guild info, the addon was updated and loaded again
INFO = ""; P.Load()
check(P.Mask(1) == 1 and P.Mask(2) == 0 and P.Source() == "kept" and not P.InfoIsCurrent(), "rights survive a cleared guild info")
INFO = "[GuildCrown:ffff]"; P.Load(); check(P.Mask(1) == 1, "an older table does not come back " .. P.Mask(1))
-- saved by a version with 8 rights, read by one with a ninth: officers get the
-- new one, the others do not; one that was known and switched off stays off
INFO = ("[GuildCrown:ff0102][GuildCrown@:%x.8][GuildCrown+:010000]"):format(NOW + 5); P.Load()
check(P.RankHas(1, "x9") and not P.RankHas(2, "x9") and not P.RankHas(1, "polls"), "new right starts with its default")
INFO = ("[GuildCrown:ff0102][GuildCrown@:%x.9][GuildCrown+:010000]"):format(NOW + 6); P.Load()
check(not P.RankHas(1, "x9"), "switched off stays off")
-- the game refuses to write
_G.SetGuildInfoText = function() error("no") end
NOW = NOW + 10
local ok2, warn = P.Save({ [1] = 3, [2] = 4 })
check(ok2 and warn and P.Mask(1) == 3 and P.Mask(2) == 4, "saved although the guild info was refused")
P.Load(); check(P.Mask(2) == 4, "and stays")
print("ERRORS", bad)
