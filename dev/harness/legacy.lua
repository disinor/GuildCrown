local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
GUILD_INFO = "Наш дискорд: ...\n[GuildPilot:7f7f0000ff]"
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
print("from info:", ns.Perms.IsFromGuildInfo(), "rank4 stats (ff in legacy):", ns.Perms.RankHas(4, "stats"))
local d = {} for r=0,9 do d[r]=ns.Perms.Mask(r) end
print("save:", ns.Perms.Save(d))
print(GUILD_INFO)
