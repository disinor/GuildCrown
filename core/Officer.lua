-- GuildCrown officers: favourite players and the officers' own notes about players.
--
-- Shared by the ranks with the right "officer" and by nobody else: both collections
-- are private (see Sync.Register), so other members' copies never receive them.
--   ofav   id = the player: { f = true }
--   onote  id = the player: { n = text }

local _, ns = ...

local O = { FAV = "ofav", NOTE = "onote", RIGHT = "officer", NOTE_MAX = 200 } -- letters
ns.Officer = O

local function CanRead(name)
    return ns.Perms.Can(name, O.RIGHT)
end

local function Register(coll, valid)
    ns.Sync.Register(coll, {
        retry = true,
        canRead = CanRead,
        canWrite = function(author, data)
            return ns.Roster.IsMember(author) and CanRead(author)
                and (data == nil or (type(data) == "table" and valid(data)))
        end,
    })
end
Register(O.FAV, function(d) return d.f == true end)
Register(O.NOTE, function(d) return type(d.n) == "string" and d.n ~= "" and #d.n <= O.NOTE_MAX * 4 end)

function O.CanSee()
    return ns.Perms.ICan(O.RIGHT)
end

function O.IsFavorite(name)
    return O.CanSee() and ns.Sync.Get(O.FAV, name) ~= nil
end

function O.SetFavorite(name, on)
    if on == O.IsFavorite(name) then return true end
    if on then return ns.Sync.Put(O.FAV, name, { f = true }) end
    return ns.Sync.Delete(O.FAV, name)
end

-- The note, who wrote it and when; or nil.
function O.Note(name)
    if not O.CanSee() then return nil end
    local d, rec = ns.Sync.Get(O.NOTE, name)
    if d then return d.n, rec.a, math.floor(rec.v / 1000) end
end

-- An empty text removes the note.
function O.SetNote(name, text)
    text = tostring(text or ""):gsub("[\r\n|]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if text == (O.Note(name) or "") then return true end
    if text == "" then return ns.Sync.Delete(O.NOTE, name) end
    return ns.Sync.Put(O.NOTE, name, { n = text })
end

-- A star to put after the name of a favourite in a list, else "".
function O.Mark(name)
    return O.IsFavorite(name) and " |TInterface\\AddOns\\GuildCrown\\media\\star:12:12:0:0:64:64:0:64:0:64:255:204:51|t" or ""
end
