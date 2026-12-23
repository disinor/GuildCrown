-- Roles on the guild page: read from notes, set by hand, shared; the wider window.
local ns = dofile((arg[0]:match("^(.*/)") or "./") .. "run2.lua")
local Ser = LibStub("AceSerializer-3.0")
local GM, OF, RY, NT = "Гм Фамилия", "Офицер Второй", "Рядовой", "Новичок Тест"
local R = {
  {GM .. "-Realm","Глава",0,60,"Воин","","","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-GM"},
  {OF .. "-Realm","Офицер",1,60,"Маг","","Маг, ДД","",true,0,"MAGE",0,0,false,false,0,"Player-1-OF"},
  {RY .. "-Realm","Рядовой",4,60,"Жрец","","","хил",true,0,"PRIEST",0,0,false,false,0,"Player-1-RY"},
  {NT .. "-Realm","Новичок",4,30,"Воин","","альт","",true,0,"WARRIOR",0,0,false,false,0,"Player-1-NT"},
}
_G.GetNumGuildMembers = function() return #R, 4 end
_G.GetGuildRosterInfo = function(i) return unpack(R[i]) end
local officer = true
_G.C_GuildInfo.CanViewOfficerNote = function() return officer end
_G.IsGuildLeader = function() return false end
local bad = 0
local function check(c, what) print(c and "ok  " or "FAIL", what) if not c then bad = bad + 1 end end
FireEvent("ADDON_LOADED", "GuildCrown"); FireEvent("PLAYER_LOGIN"); FireEvent("GUILD_ROSTER_UPDATE")
local Ro = ns.Roles
local function M(n) return ns.Roster.Get(n) end
local function recv(who, id, d, dv, author, x)
  FireEvent("CHAT_MSG_ADDON", "GuildCrown1", Ser:Serialize({ t = "PUT", c = "roles", i = id, r = { v = (NOW + dv) * 1000, a = author or who, d = d, x = x } }), "GUILD", who)
end

for _, t in ipairs({
  { "Танк", "T" }, { "ТАНК/хил", "T" }, { "мт", "T" }, { "main tank", "T" }, { "«Хил», 20:00", "H" }, { "Дд", "D" }, { "RDD", "D" },
  { "ос хил мс танк", "T" }, { "ос хил", "H" }, { "не танк, дд", "D" }, { "не танк", nil },
  { "прот", "T", "WARRIOR" }, { "прот", nil, "MAGE" }, { "прот дд", "D", "WARRIOR" }, { "ресто", "H", "SHAMAN" },
  { "ферал танк", "T", "DRUID" }, { "шп", "D", "PRIEST" }, { "холи", "H", "PALADIN" },
  { "против всех", nil, "WARRIOR" }, { "ресторан", nil, "DRUID" }, { "танкист", nil }, { "хилый", nil }, { "альт Васи", nil }, { "", nil },
  -- as the guild really writes them
  { "Rest", "H", "DRUID" }, { "(anh+restor sham) Юра Кожевник", "D", "SHAMAN" },
  { "Хприст,, Паша, Алхимик", "H", "PRIEST" }, { "Айс / холик, энчант", "H", "PALADIN" }, { "Влад портное инчант ДЦ/ШП", "H", "PRIEST" },
  { "Тимур. Холи 90% \\ Чант.", "H", "PRIEST" }, { "Владимир Энх Химик Травник", "D", "SHAMAN" }, { "рестор, Макс, алхимка/трава", "H", "SHAMAN" },
  { "Сергей ( тряпки зачар)", nil, "PRIEST" },
  { "xприст", "H", "PRIEST" }, { "тaнк", "T" }, { "х-прист", "H", "PRIEST" }, { "Р дру", "H", "DRUID" }, { "H pal", "H", "PALADIN" },
  { "Фури, могу танк", "D", "WARRIOR" }, { "воздаяние", "D", "PALADIN" }, { "деф", "T", "WARRIOR" }, { "Шэдоу", "D", "PRIEST" },
  { "энч", nil, "SHAMAN" }, { "ферал", nil, "DRUID" }, { "ферал кот", "D", "DRUID" }, { "Миша", nil, "DRUID" }, { "альт от Васи", nil, "WARRIOR" },
}) do check(Ro.Parse(t[1], t[3]) == t[2], "note: " .. t[1] .. " " .. (t[3] or "")) end

local function is(n, role, from) local r, f = Ro.Get(M(n)); return r == role and f == from end
check(is(OF, "D", "class") and is(RY, "H", "officer") and is(NT, nil, nil) and is(GM, nil, nil), "roles by notes")
for _, c in ipairs({ "MAGE", "ROGUE", "WARLOCK", "HUNTER" }) do
  local r, f = Ro.Auto({ note = "альт, основа танк", officerNote = "", classFile = c }); check(r == "D" and f == "class", "fighter by class: " .. c)
end
check(Ro.Describe(M(OF)):find("по классу", 1, true), "the card says so")
officer = false; check(is(RY, nil, nil), "the officer note only for those who see it"); officer = true

-- by hand
check(Ro.Set(RY, "D") and is(RY, "D", "set"), "set by hand beats the note")
check(Ro.Set(RY, nil) and is(RY, "H", "officer") and Ro.Set(RY, nil), "back to the note")
recv(NT, NT, { r = "T" }, 1); check(is(NT, "T", "set"), "a player sets their own role")
recv(NT, RY, { r = "T" }, 5); check(is(RY, "H", "officer"), "but not another's")
recv(OF, NT, { r = "D" }, 6); check(is(NT, "D", "set"), "an officer sets anyone's")
recv(OF, NT, { r = "X" }, 7); recv(OF, NT, {}, 8); check(is(NT, "D", "set"), "garbage refused")
recv(RY, NT, nil, 9, nil, true); check(is(NT, "D", "set"), "a stranger cannot delete it")
recv(OF, NT, nil, 10, nil, true); check(is(NT, nil, nil), "an officer can")
recv(OF, "Чужак", { r = "T" }, 11); check(not Ro.Manual("Чужак"), "only guild members")

-- the page
ns.OpenMain("guild"); local g = ns.GuildView
local function header(k) for _, h in ipairs(g.headers) do if h.key == k then return h end end end
local function row(n) for _, r in ipairs(g.list.rows) do if r.item and r.item.name == n then return r end end end
Ro.Set(NT, "T")
local names = ns.Statics.ROLE_NAMES
check(row(NT).cells.role:GetText() == names.T and row(RY).cells.role:GetText() == names.H and row(GM).cells.role:GetText() == "—", "column")
local h = header("role"); h:GetScript("OnClick")(h)
check(g.list.items[1].name == NT and g.list.items[2].name == RY and g.list.items[3].name == OF and g.list.items[4].name == GM, "sorted: tank, healer, fighter, none")
g.Select(M(OF)); local d = g.Card().role
check(d.value == "" and d.text:GetText():find(names.D, 1, true), "card: by the class")
local function pick(i) d.buttons[i]:GetScript("OnClick")(d.buttons[i]) end
pick(2); check(Ro.Manual(OF) == "T" and d.value == "T" and row(OF).cells.role:GetText() == names.T, "card: tank")
pick(1); check(not Ro.Manual(OF) and d.value == "" and row(OF).cells.role:GetText() == names.D, "card: auto again")
local can = ns.Perms.Can; ns.Perms.Can = function() return false end
check(not Ro.Set(OF, "T") and Ro.Set(GM, "T"), "without the right only my own"); ns.Perms.Can = can

-- the columns stay apart and inside the window, with and without the statistics
local see = ns.Stats.CanSee
for _, on in ipairs({ true, false }) do
  ns.Stats.CanSee = function() return on end; ns.Fire("PERMS")
  local last, inside = 0, true
  for _, hd in ipairs(g.headers) do
    local c = hd.col
    local x, w = on and c.sx or c.x, on and c.sw or c.w
    if not on then x, w = c.x, c.w end
    if x then inside = inside and x >= last; last = x + w end
  end
  check(inside and last <= GuildCrownMainFrame:GetWidth() - 14 - 190 - 20 - 16 - 12 - 20, "columns fit " .. last)
end
ns.Stats.CanSee = see

-- the window is no wider than the screen
local scale
GuildCrownMainFrame.SetScale = function(_, s) scale = s end
for _, w in ipairs({ 1366, 1229, 1024 }) do
  UIParent.__w = w; ns.ResetScale()
  check(scale <= 1 and scale * GuildCrownMainFrame:GetWidth() <= w, "fits the screen " .. w)
  ns.ScaleWheel(20); check(scale * GuildCrownMainFrame:GetWidth() <= w, "also after zooming in")
end
print("ERRORS", bad + (ERRORS or 0))
