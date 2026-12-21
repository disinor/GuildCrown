local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run.lua")
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local St = ns.Statics
ns.OpenMain("statics"); ns.OpenStatic(nil)
local v = ns.StaticsView; local form = v.form
local d = form.raidPick
local function pick(i) d:GetScript("OnClick")(d); local b = d.buttons[i]; b:GetScript("OnClick")(b) end
pick(3); print("picked:", form.raid:GetText(), "| shown text:", d.text:GetText(), "| field shown:", form.raid.__shown)
pick(#d.items); print("other:", form.raid:GetText(), form.raid.__shown)
form.raid:SetText("Свой рейд"); form.name:SetText("Тест")
form.save:GetScript("OnClick")(form.save)
local id = v.selected; print("saved raid:", St.Get(id).raid)
v.OpenForm(id); print("reopen shows:", d.text:GetText(), form.raid:GetText(), form.raid.__shown)
-- delete through confirm
v.delete:GetScript("OnClick")(v.delete)
-- find confirm yes: it's the only button labelled "Удалить" ... call via UI internals: simulate by clicking the frame stored? 
local c = ns.UI.ConfirmFrame(); c.yes:GetScript("OnClick")(c.yes)
print("after delete:", ns.Statics.Get(id))
print("ERRORS", ERRORS or 0)
