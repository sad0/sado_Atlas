-- sado_Atlas_Reminder.lua -- reminder logic (EXPERIMENTAL): out of combat, when the target is a boss (raid by default)
-- and an item in the bags works better against it (its creature type, a "maybe" family, the biome where we stand),
-- offer to equip it (or use it, for a potion). Afterwards, offer to put the old items back.
-- Rules chosen by the author on 2026-12-11 (journal/zone-atlas.md). Pure logic: the game through NS.Env, the popups in
-- sado_Atlas_ReminderUI.lua through NS.ReminderUI.
local _, NS = ...
local D = NS.Data
local Core = NS.Core

local R = {}
NS.Reminder = R

-- the author 2026-12-12 (1.8.0): one option per place x kind: Raid / Dungeon / Open World x Boss / Biome / Trash; "Only elite"
-- on dungeon and world trash; put back (after a boss only) per place. On by default (1.15.0): Raid, Dungeon and Open World
-- Biome, Maybe, Consumables, put back after raid and dungeon bosses. No migration (the author): older settings are replaced
-- by these defaults once (SETTINGS_V).
-- 1.15.0 (the author 2026-12-13): target reminders off by default, they likely fail on the API restrictions (secret
-- values in combat and in some instances); only the biomes stay checked.
R.SETTINGS_V = 5
R.DEFAULTS = {
    enabled = true, v = 5, wizardDone = false,
    raidBoss = false, raidBiome = true, raidTrash = false,
    dungeonBoss = false, dungeonBiome = true, dungeonTrash = false, dungeonTrashElite = true,
    worldBoss = false, worldBiome = true, worldTrash = false, worldTrashElite = true,
    maybe = true, consumables = true,
    putBackRaid = true, putBackDungeon = false, putBackWorld = false,
}
R.PLACES = { raid = "raid", party = "dungeon" }   -- GetInstanceInfo type -> option prefix (else "world")
local PUTBACK = { raid = "putBackRaid", dungeon = "putBackDungeon", world = "putBackWorld" }

-- settings older than SETTINGS_V -> the defaults (the author: "pas besoin [de reprise], met le réglage par défaut")
function R.Migrate(s)
    if type(s) ~= "table" or s.v == R.SETTINGS_V then return end
    -- 1.8.0 -> 1.8.1: keep the player's choices, only the new default for dungeon put back (the author 2026-12-12)
    if s.v == 2 then s.putBackDungeon = false; s.v = 3 end
    -- 1.11.x -> 1.12: dungeon biomes checked by default (the author 2026-12-13), the rest kept
    if s.v == 3 then s.dungeonBiome = true; s.v = 4 end
    -- 1.14 -> 1.15: raid boss reminders off (new default), the rest kept
    if s.v == 4 then s.raidBoss = false; s.v = 5; return end
    local enabled = s.enabled
    for k in pairs(s) do s[k] = nil end
    for k, v in pairs(R.DEFAULTS) do s[k] = v end
    if enabled == false then s.enabled = false end
end

-- equip location -> inventory slots (INVSLOT_*). Two slots: the player chooses which item to replace.
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
R.SLOTS = SLOTS

function R.SlotsFor(equipLoc)
    local s = SLOTS[equipLoc]
    if not s then return nil end
    if equipLoc == "INVTYPE_WEAPON" and not NS.Env.CanDualWield() then return { 16 } end
    return s
end

local function settings() return NS.CharDB and NS.CharDB.reminder or R.DEFAULTS end
local function char() return NS.CharDB or {} end
R.Settings = settings

-- tracking (per character; the author: "skip this boss" is for good, checkboxes in the atlas turn it back on)
function R.BossKey(inst, boss) return inst.key .. ":" .. boss.name end
function R.IsTracked(kind, key)
    local c = char()
    local t = kind == "boss" and c.ignoreBoss or c.ignoreItem
    return not (t and t[key])
end
function R.SetTracked(kind, key, on)
    local c = char()
    local f = kind == "boss" and "ignoreBoss" or "ignoreItem"
    c[f] = c[f] or {}
    c[f][key] = (not on) or nil
end

local function has(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end

function R.FindBoss(inst, npc, name)
    for i, b in ipairs(inst and inst.bosses or {}) do
        if (npc and b.npc == npc) or (name and b.name == name) then return b, i end
        -- the other units of a multi-unit encounter (Council of Thorns, Time-Lost Battalion...)
        if npc and b.npcs then
            for _, n in ipairs(b.npcs) do if n == npc then return b, i end end
        end
    end
    return nil
end

-- What the target is for the reminder -> ctx { key, name, types, scope, boss, inst } | nil
-- scope: raidBoss, dungeonBoss, dungeonTrash, world (raid trash: never, no option for it).
function R.TargetContext(unit)
    local E = NS.Env
    if not E.UnitExists(unit) or E.UnitIsPlayer(unit) then return nil end
    if E.UnitIsDead(unit) then return nil end
    local npc = Core.NpcFromGUID(E.UnitGUID(unit))
    local name = E.UnitName(unit)
    if E.IsSecret(name) then name = nil end
    -- every instance of the map (Blackrock Spire lower / upper share one)
    local inst, boss
    for _, i in ipairs(Core.InstancesByMap(E.GetInstanceMap())) do
        boss = R.FindBoss(i, npc, name)
        if boss then inst = i; break end
        inst = inst or i
    end
    -- a known boss counts even while it is not attackable yet (talked to before the pull, still friendly)
    if not boss and not E.UnitCanAttack(unit) then return nil end
    local info = Core.UnitInfo(unit)
    local level = E.UnitLevel(unit)
    -- open world boss: "boss" classification or "??" level (the author: rare elites are trash)
    local isBoss = boss ~= nil or info.classif == "worldboss" or level == -1
    local place = R.PLACES[E.InstanceType()] or "world"
    local scope = place .. (isBoss and "Boss" or "Trash")
    if not settings()[scope] then return nil, "scope" end   -- cheap: before types, families, bags
    -- "Only elite" (dungeon and open world trash): elites and rare elites only
    local S = settings()
    if scope ~= "raidTrash" and not isBoss and S[place .. "TrashElite"] then
        local c = info.classif
        if not (c == "elite" or c == "rareelite") then return nil end
    end
    local types
    if boss then types = Core.BossView(NS.DB and NS.DB.learned, inst, boss).types end
    if (not types or #types == 0) and info.typeId then types = { info.typeId } end
    -- families: confirmed by hand for the bosses; else read from the model (experimental), only once a scope is on
    local fams = boss and Core.BossView(NS.DB and NS.DB.learned, inst, boss).fams   -- data or a learned race
    if not fams then
        local f = Core.UnitFamilies(unit)
        if #f > 0 then fams = f end
    end
    local key = boss and R.BossKey(inst, boss) or ("npc:" .. tostring(npc or name))
    return { key = key, name = (boss and boss.name) or name or "?", types = types or {}, typeName = info.typeName,
             place = place, isBoss = isBoss,
             fams = fams,
             scope = scope, boss = boss, inst = inst }
end

-- Items in the bags that work here -> list of { item, reason = "type" | "maybe" | "biome", slots | use }
function R.Candidates(types, biomes, fams, withBiome)
    local E, S = NS.Env, settings()
    local out = {}
    for _, it in ipairs(D.ITEMS) do
        -- data first (no API call), then the bags only for the items that match
        local reason, match
        for _, t in ipairs(types or {}) do if has(it.types, t) then reason, match = "type", { t } end end
        -- a family confirmed for the boss is sure (the author 2026-12-11); "maybe" families only when none is known
        if not reason and fams and #fams > 0 then
            for _, f in ipairs(it.fam) do
                if has(fams, f) then reason, match = "family", { f }; break end
            end
        elseif not reason and S.maybe then
            for _, f in ipairs(it.fam) do
                local p = D.FAMILY_PARENT[f]
                if p and has(types, p) then reason, match = "maybe", { p } end
            end
        end
        if not reason and withBiome ~= false then
            for _, b in ipairs(biomes or {}) do
                if has(it.biomes, b) then reason = "biome"; match = match or {}; match[#match + 1] = b end
            end
        end
        if reason and R.IsTracked("item", it.id) and (E.GetItemCount(it.id) or 0) > 0 then
            local loc = E.ItemEquipLoc(it.id)
            if loc and loc ~= "" then
                local slots = R.SlotsFor(loc)
                if slots and not E.IsEquippedItem(it.id) then
                    out[#out + 1] = { item = it, reason = reason, match = match, slots = slots, loc = loc }
                end
            elseif S.consumables and E.ItemHasUse(it.id) then
                out[#out + 1] = { item = it, reason = reason, match = match, use = true }
            end
        end
    end
    local rank = { type = 1, family = 1, biome = 2, maybe = 3 }
    table.sort(out, function(a, b)
        if rank[a.reason] ~= rank[b.reason] then return rank[a.reason] < rank[b.reason] end
        return a.item.id < b.item.id
    end)
    return out
end

-- Selection: slot -> item id. Same slot = one or the other; different slots = both; one copy of an item goes to
-- one slot only (two copies: both slots allowed).
function R.NewSelection() return {} end
function R.Toggle(sel, slot, id)
    if sel[slot] == id then sel[slot] = nil; return sel end
    if (NS.Env.GetItemCount(id) or 0) < 2 then
        for s, v in pairs(sel) do if v == id then sel[s] = nil end end
    end
    sel[slot] = id
    return sel
end
-- the slot a click on the item itself picks: its first slot not taken by another choice
function R.DefaultSlot(sel, cand)
    for _, s in ipairs(cand.slots) do if sel[s] == nil then return s end end
    return cand.slots[1]
end

-- state of the evening
local state = { shown = {}, skipTry = {}, swaps = nil, biomeKey = nil }
R.state = state

local function scopeOn(scope)
    return settings()[scope] and true or false
end
R.ScopeOn = scopeOn

-- target changed -> the popup content or nil (and why)
function R.CheckTarget(unit)
    local E, S = NS.Env, settings()
    if not S.enabled then return nil, "off" end
    if E.InCombat() then return nil, "combat" end
    -- cheapest test first: nothing to do where no scope is on (world off by default: one API call per target change)
    local p = R.PLACES[E.InstanceType()] or "world"
    if not (S[p .. "Boss"] or S[p .. "Trash"]) then return nil, "scope" end
    local ctx, why = R.TargetContext(unit or "target")
    if not ctx then return nil, why or "target" end
    if not scopeOn(ctx.scope) then return nil, "scope" end
    if not R.IsTracked("boss", ctx.key) then return nil, "ignored" end
    if state.skipTry[ctx.key] or state.shown[ctx.key] then return nil, "done" end
    local here = NS.here or {}
    local cands = R.Candidates(ctx.types, here.biomes, ctx.fams, S[ctx.place .. "Biome"] and true or false)
    if #cands == 0 then return nil, "none" end
    state.shown[ctx.key] = true
    ctx.cands = cands
    return ctx
end

-- /satlas target: what the reminder makes of the target, without showing or remembering anything
function R.Explain(unit)
    local E, S = NS.Env, settings()
    if not S.enabled then return "off (/satlas reminder)" end
    if E.InCombat() then return "in combat: never" end
    local ctx, why = R.TargetContext(unit or "target")
    -- the game may hide who the target is (GUID secret, seen in Dire Maul 2026-12-13): then no boss can be matched
    local hidden = E.UnitExists(unit or "target") and not E.UnitGUID(unit or "target")
    if hidden then why = (why and why .. ", " or "") .. "GUID hidden by the game" end
    if not ctx then return "no (" .. tostring(why or "not a target for it") .. ")" end
    if hidden and not ctx.boss then return "GUID hidden by the game: boss not recognized (" .. ctx.scope .. ")" end
    local t = {}
    for i, v in ipairs(ctx.types) do t[i] = tostring(v) end
    local out = ("%s, %s, types {%s}, families {%s}"):format(ctx.boss and ("boss " .. ctx.boss.name) or ctx.name, ctx.scope,
        table.concat(t, ","), table.concat(ctx.fams or {}, ","))
    if not scopeOn(ctx.scope) then return out .. ": option off" end
    if not R.IsTracked("boss", ctx.key) then return out .. ": skipped for good (atlas checkbox)" end
    if state.skipTry[ctx.key] or state.shown[ctx.key] then return out .. ": already shown for this try" end
    local here = NS.here or {}
    local n = #R.Candidates(ctx.types, here.biomes, ctx.fams, S[ctx.place .. "Biome"] and true or false)
    return out .. (n > 0 and (": popup, %d item(s)"):format(n) or ": no matching item in the bags")
end

function R.BiomeKey(biomes)
    local sorted = {}
    for i, b in ipairs(biomes or {}) do sorted[i] = b end
    table.sort(sorted)
    return "biome:" .. table.concat(sorted, ",")
end

-- zone or subzone changed -> biome popup content or nil
function R.CheckHere(here)
    local E, S = NS.Env, settings()
    if not S.enabled or E.InCombat() then return nil end
    local biomes = here and here.biomes or {}
    if #biomes == 0 then state.biomeKey = nil; return nil end
    local p = R.PLACES[E.InstanceType()] or "world"
    local scope = p .. "Biome"
    if not S[scope] then return nil end
    local place = R.PlaceKey(here)
    if place and char().ignoreZone and char().ignoreZone[place] then return nil end
    local key = R.BiomeKey(biomes)
    if state.biomeKey == key or state.skipTry[key] then return nil end
    state.biomeKey = key
    local cands = {}
    for _, c in ipairs(R.Candidates({}, biomes)) do if c.reason == "biome" then cands[#cands + 1] = c end end
    if #cands == 0 then return nil end
    return { key = key, biomes = biomes, scope = scope, cands = cands, isBiome = true, place = place,
             placeName = R.PlaceName(here) }
end

-- equip the selection, remember what was there
function R.Equip(sel, ctx)
    local E = NS.Env
    if E.InCombat() then return false end
    local swaps = state.swaps or { list = {} }
    for slot, id in pairs(sel) do
        local prev = E.GetInventoryItemID("player", slot)
        if prev ~= id then
            E.EquipItemByName(id, slot)
            swaps.list[#swaps.list + 1] = { slot = slot, item = id, prev = prev }
        end
    end
    if #swaps.list > 0 then
        -- put back is offered after a boss only (the author 2026-12-12), per place
        if ctx and ctx.isBoss and not ctx.isBiome then swaps.putBack = PUTBACK[ctx.place] end
        swaps.waitEncounter = ctx and (ctx.scope == "raidBoss" or ctx.scope == "dungeonBoss") or false
        swaps.ready = false
        state.swaps = swaps
    end
    return true
end

-- "never here" for biome reminders (per profile): the most precise area we know (subzone, else zone)
function R.PlaceKey(here)
    if not here then return nil end
    local id = here.sub or here.zone
    if id then return "area:" .. id end
    local t = (here.subText ~= "" and here.subText) or here.zoneText
    return t and t ~= "" and ("text:" .. t) or nil
end
function R.PlaceName(here)
    local id = here.sub or here.zone
    if id then return Core.AreaName(id) end
    return (here.subText ~= "" and here.subText) or here.zoneText or "?"
end
function R.MuteZone(place, name)
    if not place then return end
    local c = char()
    c.ignoreZone = c.ignoreZone or {}
    c.ignoreZone[place] = name or place
end
function R.UnmuteZone(place) local c = char(); if c.ignoreZone then c.ignoreZone[place] = nil end end
function R.MutedZones()
    local t = {}
    for k, name in pairs(char().ignoreZone or {}) do t[#t + 1] = { key = k, name = name } end
    table.sort(t, function(a, b) return a.name < b.name end)
    return t
end

function R.SkipTry(key) if key then state.skipTry[key] = true end end
function R.SkipBoss(key) if key then R.SetTracked("boss", key, false) end end

-- a pull or an encounter is over: the next try may remind again
local function newTry()
    state.shown, state.skipTry = {}, {}
end

-- -> swaps to offer back or nil
local function readySwaps()
    local s = state.swaps
    if not (s and s.ready) then return nil end
    if not (s.putBack and settings()[s.putBack]) then state.swaps = nil; return nil end
    local E = NS.Env
    local list = {}
    for _, w in ipairs(s.list) do
        if w.prev and E.GetInventoryItemID("player", w.slot) == w.item then list[#list + 1] = w end
    end
    state.swaps = nil
    return #list > 0 and list or nil
end

function R.OnEncounterEnd()
    newTry()
    if state.swaps and state.swaps.waitEncounter then state.swaps.ready = true end
    if not NS.Env.InCombat() then return readySwaps() end
    return nil
end

function R.OnCombatStart()
    if state.swaps and not state.swaps.waitEncounter then state.swaps.fought = true end
end

function R.OnCombatEnd()
    newTry()
    local s = state.swaps
    if s and not s.waitEncounter and s.fought then s.ready = true end
    return readySwaps()
end

function R.PutBack(list)
    local E = NS.Env
    if E.InCombat() then return false end
    for _, w in ipairs(list) do E.EquipItemByName(w.prev, w.slot) end
    return true
end
