local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local A = ns.GuildActions
local R = ns.Roster.members
for _, n in ipairs({"Гм Фамилия", "Офицер Второй", "Рядовой"}) do
  local m = R[n]
  print(n, "rank", m.rankIndex, "promote", A.CanPromote(m), "demote", A.CanDemote(m), "remove", A.CanRemove(m))
end
local m = R["Рядовой"]
print(A.Promote(m)); print(A.SetNote(m, "новая заметка очень длинная больше тридцати одного символа", false)); print(A.SetNote(m, "офиц", true))
A.InviteToGroup(m); A.ConfirmRemove(m)
for _, a in ipairs(ACTIONS) do print("  action:", a) end
-- UI: open guild page, simulate row click
ns.OpenMain("guild")
print("ERRORS", ERRORS or 0)
-- as an ordinary member (rank 4) nothing on the GM
PLAYER = "Рядовой"; GUIDS["Рядовой"] = nil
FireEvent("GUILD_ROSTER_UPDATE")
print("as member: me=", ns.PlayerName(), "promote GM", A.CanPromote(R["Гм Фамилия"] or ns.Roster.members["Гм Фамилия"]), "remove GM", A.CanRemove(ns.Roster.members["Гм Фамилия"]))
