-- sado_Atlas_Profiles.lua -- profiles for the reminder settings and the tracked bosses / items, the way AceDB-3.0 does
-- it (the author 2026-12-11: "like the other addons"): each character uses by default a profile named "Class - Name"
-- (the author: "Classe - Nom du perso"); the character is known by "Name - Realm" (AceDB's key); a profile can be chosen by several characters, created, copied into the current one, reset, deleted.
-- sado_AtlasDB.profiles[name] = { reminder = {...}, ignoreBoss = {}, ignoreItem = {} }
-- sado_AtlasDB.profileKeys[charKey] = name                    (same layout as AceDB's)
local _, NS = ...

local P = {}
NS.Profiles = P

local function copy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = copy(v) end
    return o
end
P.Copy = copy

local function fill(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then dst[k] = copy(v)
        elseif type(v) == "table" and type(dst[k]) == "table" then fill(dst[k], v) end
    end
end

local function defaults()
    return { reminder = copy(NS.Reminder.DEFAULTS), ignoreBoss = {}, ignoreItem = {}, ignoreZone = {} }
end

function P.CharKey()
    local name, realm = NS.Env.PlayerName()
    return (name or "?") .. " - " .. (realm or "?")
end

-- the default profile name: "Class - Name" (class in the client's language)
function P.DefaultName()
    local name = NS.Env.PlayerName()
    return (NS.Env.PlayerClass() or "?") .. " - " .. (name or "?")
end

local function db() return NS.DB end

-- -> the active profile table (created and filled with defaults when needed); also NS.CharDB
function P.Init()
    local d = db()
    d.profiles = d.profiles or {}
    d.profileKeys = d.profileKeys or {}
    local key, def = P.CharKey(), P.DefaultName()
    local name = d.profileKeys[key]
    -- 1.4.0 named the default profile "Name - Realm": rename it once
    if name == key and d.profiles[key] and not d.profiles[def] then
        d.profiles[def], d.profiles[key] = d.profiles[key], nil
        name = def
    end
    if type(name) ~= "string" or name == "" or name == key then name = def end
    d.profileKeys[key] = name
    local isNew = d.profiles[name] == nil
    d.profiles[name] = d.profiles[name] or {}
    for _, prof in pairs(d.profiles) do NS.Reminder.Migrate(prof.reminder) end
    fill(d.profiles[name], defaults())
    NS.CharDB = d.profiles[name]
    return NS.CharDB, isNew
end

function P.Current() return db().profileKeys[P.CharKey()] end
function P.Get() return NS.CharDB end

function P.List()
    local t = {}
    for name in pairs(db().profiles or {}) do t[#t + 1] = name end
    table.sort(t)
    return t
end

function P.Valid(name)
    return type(name) == "string" and #name >= 1 and #name <= 50 and not name:find("^%s*$")
end

-- choose (or create) a profile for this character
function P.Set(name)
    if not P.Valid(name) then return false end
    db().profileKeys[P.CharKey()] = name
    P.Init()
    return true
end

-- copy another profile into the active one
function P.CopyFrom(name)
    local src = db().profiles[name]
    if not src or name == P.Current() then return false end
    local cur = P.Current()
    db().profiles[cur] = copy(src)
    P.Init()
    return true
end

function P.Reset()
    db().profiles[P.Current()] = defaults()
    P.Init()
end

-- delete a profile (AceDB: not the active one); characters on it go back to their default profile
function P.Delete(name)
    if name == P.Current() or not db().profiles[name] then return false end
    db().profiles[name] = nil
    for k, v in pairs(db().profileKeys) do
        if v == name then db().profileKeys[k] = nil end   -- back to their default profile at their next login
    end
    return true
end

-- how many characters use a profile
function P.Users(name)
    local n = 0
    for _, v in pairs(db().profileKeys or {}) do if v == name then n = n + 1 end end
    return n
end
