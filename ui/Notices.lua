-- GuildCrown notices: the question pop-up (polls, events) and the banner in
-- the middle of the screen (announcements, event reminders).

local _, ns = ...
local Tr = ns.Tr
local UI = ns.UI
local C = UI.C
local Text = UI.Text

local Notice = {}
ns.Notice = Notice

---------------------------------------------------------------------------
-- Question pop-up: one at a time, the rest wait in a queue.
--   Notice.Ask{ key, glyph, title, text, options = { "..." }, colors = { ... },
--               multi = bool, onAnswer = fn(choices) -> ok, err }
---------------------------------------------------------------------------

local W = 400
local queue, current = {}, nil
local pop

local function BuildPopup()
    pop = UI.Panel(UIParent, W, 200)
    pop:SetPoint("TOP", 0, -270)
    pop:SetFrameStrata("DIALOG")
    pop:SetClampedToScreen(true)
    pop:EnableMouse(true)
    pop:SetMovable(true)
    pop:RegisterForDrag("LeftButton")
    pop:SetScript("OnDragStart", pop.StartMoving)
    pop:SetScript("OnDragStop", pop.StopMovingOrSizing)
    pop.icon = UI.Glyph(pop, "poll", 20, C.gold)
    pop.icon:SetPoint("TOPLEFT", 12, -10)
    pop.title = Text(pop, 15, C.gold, UI.TITLE_FONT)
    pop.title:SetPoint("LEFT", pop.icon, "RIGHT", 8, 0)
    pop.title:SetPoint("RIGHT", pop, "RIGHT", -40, 0)
    pop.title:SetWordWrap(false)
    local close = UI.Button(pop, 24, 24, nil, "dark", "close")
    close:SetPoint("TOPRIGHT", -8, -8)
    UI.Tooltip(close, Tr["Позже"], Tr["Ответить можно в окне GuildCrown."])
    close:SetScript("OnClick", function() Notice.Next() end)
    pop.text = Text(pop, 13, C.text)
    pop.text:SetPoint("TOPLEFT", 14, -42)
    pop.text:SetPoint("RIGHT", -14, 0)
    pop.text:SetWordWrap(true)
    pop.text:SetJustifyH("LEFT")
    pop.buttons = {}
    pop.done = UI.Button(pop, 140, 28, Tr["Ответить"], "green", "check")
    pop.done:SetScript("OnClick", function()
        local choices = {}
        for i, b in ipairs(pop.buttons) do
            if b:IsShown() and b.on then choices[#choices + 1] = i end
        end
        if #choices > 0 then Notice.Answer(choices) end
    end)
    pop.error = Text(pop, 12, C.red)
    pop.error:SetPoint("BOTTOMLEFT", 160, 18)
    pop.error:SetPoint("RIGHT", -14, 0)
    pop:Hide()
end

local function OptionButton(i)
    local b = pop.buttons[i]
    if b then return b end
    b = UI.Button(pop, W - 28, 26, "", "dark")
    b.mark = UI.Glyph(b, "check", 14, C.green)
    b.mark:SetPoint("LEFT", 8, 0)
    b:SetScript("OnClick", function(self)
        if current and current.multi then
            self.on = not self.on
            self.mark:SetShown(self.on)
        else
            Notice.Answer({ i })
        end
    end)
    pop.buttons[i] = b
    return b
end

local function ShowCurrent()
    if not pop then BuildPopup() end
    local q = current
    pop.icon:SetTexture(UI.MEDIA .. (q.glyph or "poll"))
    pop.title:SetText(q.title or "")
    pop.text:SetText(q.text or "")
    pop.error:SetText("")
    local y = -48 - math.max(16, pop.text:GetStringHeight() or 16)
    for i, label in ipairs(q.options) do
        local b = OptionButton(i)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 14, y)
        b.on = false
        b.mark:Hide()
        b.text:ClearAllPoints()
        b.text:SetPoint("LEFT", q.multi and 28 or 10, 0)
        b.text:SetPoint("RIGHT", -8, 0)
        b.text:SetWordWrap(false)
        b.text:SetText(("%d. %s"):format(i, label))
        b.text:SetTextColor(UI.Unpack(q.colors and q.colors[i] or C.text))
        b:Show()
        y = y - 30
    end
    for i = #q.options + 1, #pop.buttons do pop.buttons[i]:Hide() end
    pop.done:ClearAllPoints()
    pop.done:SetPoint("TOPLEFT", 14, y - 6)
    pop.done:SetShown(q.multi and true or false)
    pop:SetHeight(-y + (q.multi and 48 or 20))
    pop:Show()
    PlaySound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960)
end

function Notice.Next()
    current = table.remove(queue, 1)
    if current then
        ShowCurrent()
    elseif pop then
        pop:Hide()
    end
end

function Notice.Answer(choices)
    if not current then return end
    local ok, err = current.onAnswer(choices)
    if ok == false then
        pop.error:SetText(err or Tr["Не получилось ответить."])
        return
    end
    Notice.Next()
end

-- Adds a question unless one with the same key is shown or waiting.
function Notice.Ask(q)
    if current and current.key == q.key then return end
    for _, w in ipairs(queue) do if w.key == q.key then return end end
    queue[#queue + 1] = q
    if not current then Notice.Next() end
end

---------------------------------------------------------------------------
-- Banner: large text in the middle of the screen, fades after a while.
---------------------------------------------------------------------------

local banner
local SHOW_FOR, FADE = 10, 1.5
local stickyQueue = {}

local function BuildBanner()
    banner = CreateFrame("Button", nil, UIParent)
    banner:SetSize(760, 120)
    banner:SetFrameStrata("DIALOG")
    banner:SetClampedToScreen(true)
    local bg = banner:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    UI.Gradient(bg, "HORIZONTAL", 0, 0, 0, 0, 0, 0, 0, 0.8)
    local bg2 = banner:CreateTexture(nil, "BACKGROUND")
    bg2:SetPoint("TOPLEFT", banner, "TOP")
    bg2:SetPoint("BOTTOMRIGHT")
    UI.Gradient(bg2, "HORIZONTAL", 0, 0, 0, 0.8, 0, 0, 0, 0)
    bg:SetPoint("TOPLEFT")
    bg:SetPoint("BOTTOMRIGHT", banner, "BOTTOM")
    banner.title = Text(banner, 22, C.gold, UI.TITLE_FONT, "OUTLINE")
    banner.title:SetPoint("TOP", 0, -14)
    banner.text = Text(banner, 18, C.text, nil, "OUTLINE")
    banner.text:SetPoint("TOP", banner.title, "BOTTOM", 0, -10)
    banner.text:SetWidth(720)
    banner.text:SetWordWrap(true)
    banner.text:SetJustifyH("CENTER")
    banner.ok = UI.Button(banner, 140, 26, Tr["Понятно"], "gold")
    banner.ok:SetPoint("BOTTOM", 0, 12)
    banner.ok:SetScript("OnClick", function(self)
        local fn = self.func
        Notice.CloseBanner()
        if fn then fn() end
    end)
    banner.act = UI.Button(banner, 140, 26, "", "dark")
    banner.act:SetPoint("RIGHT", banner.ok, "LEFT", -8, 0)
    banner.act:SetScript("OnClick", function(self)
        local fn = self.func
        Notice.CloseBanner()
        if fn then fn() end
    end)
    banner.more = Text(banner, 12, C.dim)
    banner.more:SetPoint("LEFT", banner.ok, "RIGHT", 12, 0)
    banner:SetScript("OnClick", function(self) if not self.sticky then self:Hide() end end)
    banner:SetScript("OnUpdate", function(self, elapsed)
        if self.sticky then return end
        self.age = (self.age or 0) + elapsed
        if self.age > SHOW_FOR + FADE then
            Notice.CloseBanner()
        elseif self.age > SHOW_FOR then
            self:SetAlpha(1 - (self.age - SHOW_FOR) / FADE)
        end
    end)
    banner:Hide()
end

local function ShowBanner(item)
    if not banner then BuildBanner() end
    banner.sticky = item.sticky
    banner.ok.func = item.onOk
    banner.title:SetText(item.title or "")
    banner.text:SetText(item.text or "")
    banner.ok:SetShown(item.sticky and true or false)
    banner.act:SetShown(item.sticky and item.action ~= nil)
    if item.action then
        banner.act:SetLabel(item.action.label)
        banner.act.func = item.action.func
        banner.ok:ClearAllPoints()
        banner.ok:SetPoint("BOTTOM", 74, 12)
    else
        banner.act.func = nil
        banner.ok:ClearAllPoints()
        banner.ok:SetPoint("BOTTOM", 0, 12)
    end
    banner.more:SetText(item.sticky and #stickyQueue > 0 and (Tr["Ещё объявлений: %d"]):format(#stickyQueue) or "")
    banner:ClearAllPoints()
    if item.sticky then
        banner:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    else
        banner:SetPoint("TOP", UIParent, "TOP", 0, -150)
    end
    banner:SetHeight(60 + math.max(20, banner.text:GetStringHeight() or 20) + (item.sticky and 40 or 0))
    banner.age = 0
    banner:SetAlpha(1)
    banner:Show()
    PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
end

-- Closes the banner; the next waiting announcement takes its place.
function Notice.CloseBanner()
    if banner then banner:Hide() end
    local nextItem = table.remove(stickyQueue, 1)
    if nextItem then ShowBanner(nextItem) end
end

function Notice.BannerFrame() return banner end -- for tests

-- sticky: stays in the middle of the screen until "Понятно"; several wait
-- in a queue. Otherwise: near the top, fades after a few seconds.
-- action = { label = "...", func = fn }: a second button (sticky only).
-- onOk: called when the player presses "Понятно".
function Notice.Banner(title, text, sticky, action, onOk)
    ns.Print(("|cffffcc44%s:|r %s"):format(title or "", text or ""))
    local item = { title = title, text = text, sticky = sticky, action = action, onOk = onOk }
    if banner and banner:IsShown() and banner.sticky then
        if sticky then
            stickyQueue[#stickyQueue + 1] = item
            banner.more:SetText((Tr["Ещё объявлений: %d"]):format(#stickyQueue))
        end
        -- a reminder never covers an announcement; it is in the chat anyway
        return
    end
    ShowBanner(item)
end

---------------------------------------------------------------------------
-- Wiring: announcements, reminders, poll and event questions
---------------------------------------------------------------------------

ns.Listen("ANNOUNCE", function(d, id)
    Notice.Banner(ns.Announce.CategoryText(d) .. " |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t " .. d.by,
        d.text, true, nil, function() ns.Announce.MarkRead(id) end)
end)

ns.Listen("EVENT_REMINDER", function(_, d, before)
    local E = ns.Events
    Notice.Banner(before >= 3600 and Tr["Через час"] or Tr["Через 15 минут"],
        ("%s «%s» |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t %s"):format(E.KIND_NAMES[d.kind], d.title, E.DateText(d.at)))
end)

local ANSWER_COLORS = { { 0.35, 0.92, 0.30 }, { 1, 0.80, 0.18 }, { 0.95, 0.25, 0.18 } }

function Notice.CheckQuestions()
    if not ns.Roster.loaded then return end
    local me = ns.PlayerName()
    for _, item in ipairs(ns.Polls.Pending()) do
        local id, d = item.id, item.d
        ns.Polls.MarkPrompted(id)
        Notice.Ask({
            key = "poll|" .. id, glyph = "poll", title = Tr["Опрос |TInterface\\AddOns\\GuildCrown\\media\\dot:6:6:0:0:64:64:0:64:0:64:163:151:128|t "] .. d.by,
            text = d.q .. (d.multi and Tr["\n|cffa39780Можно выбрать несколько.|r"] or ""),
            options = d.o, multi = d.multi,
            onAnswer = function(choices) return ns.Polls.Vote(id, me, choices) end,
        })
    end
    local E = ns.Events
    for _, item in ipairs(E.Pending()) do
        local id, d = item.id, item.d
        E.MarkPrompted(id)
        local need = ns.Audience.NeedText(d.aud)
        Notice.Ask({
            key = "event|" .. id, glyph = "calendar",
            title = ("%s «%s»"):format(E.KIND_NAMES[d.kind], d.title),
            text = E.DateText(d.at) .. " (" .. E.LeftText(d.at) .. ")" .. (need and ("\n" .. (Tr["Требования: %s"]):format(need)) or "") .. (d.note ~= "" and ("\n" .. d.note) or ""),
            options = { Tr["Буду"], Tr["Опоздаю"], Tr["Не смогу"] }, colors = ANSWER_COLORS,
            onAnswer = function(choices)
                return E.Answer(id, me, ({ "Y", "L", "N" })[choices[1]])
            end,
        })
    end
end

ns.Listen("SYNC_CHANGED", function(coll)
    if coll == ns.Polls.COLL or coll == ns.Events.COLL then C_Timer.After(1, Notice.CheckQuestions) end
end)

local loginChecked = false
ns.Listen("ROSTER", function()
    if loginChecked or not ns.Roster.loaded then return end
    loginChecked = true
    C_Timer.After(25, Notice.CheckQuestions)
end)
