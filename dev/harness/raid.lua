local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
ns.OpenMain("statics"); ns.OpenStatic(nil)
local form = ns.StaticsView.form
local d = form.raidPick
d:GetScript("OnClick")(d)
local b = d.buttons[3]
print("item", b.item.text)
b:GetScript("OnClick")(b)
print("raid text:", form.raid:GetText(), "pick text:", d.text:GetText())
