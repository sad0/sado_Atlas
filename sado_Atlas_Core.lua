-- sado_Atlas_Core.lua -- pure logic: area name index, where am I, biomes, boss lookups, learning.
-- Every client call goes through NS.Env (set by sado_Atlas_Main.lua, mocked by the tests).
local _, NS = ...
local Core = {}
NS.Core = Core

local D = NS.Data

-- Biome order of D.BIOMES, for stable display.
local ORDER = {}
for i, b in ipairs(D.BIOMES) do ORDER[b] = i end

local function area(id) return D.AREAS[id] end
function Core.AreaParent(id) local a = area(id); return a and a[2] or 0 end
function Core.AreaMap(id) local a = area(id); return a and a[3] end
function Core.AreaOwnBiomes(id) local a = area(id); return a and a[4] or {} end

-- Localized area name: the client's own (C_Map.GetAreaInfo), else the enUS name of the data.
function Core.AreaName(id)
    local n = NS.Env.GetAreaName and NS.Env.GetAreaName(id)
    if type(n) == "string" and n ~= "" then return n end
    local a = area(id)
    return a and a[1] or tostring(id)
end

-- name -> { areaID, ... } with both the localized and the enUS names (a French client shows French names).
function Core.BuildIndex()
    local idx = {}
    local function add(name, id)
        if type(name) ~= "string" or name == "" then return end
        local l = idx[name]
        if not l then l = {}; idx[name] = l end
        for _, v in ipairs(l) do if v == id then return end end
        l[#l + 1] = id
    end
    for id, a in pairs(D.AREAS) do
        add(a[1], id)
        add(Core.AreaName(id), id)
    end
    for _, l in pairs(idx) do table.sort(l) end
    Core.index = idx
    return idx
end

local function pick(cands, test)
    if not cands then return nil end
    for _, id in ipairs(cands) do if test(id) then return id end end
    return nil
end

-- Zone and subzone area ids from the client texts. instMap = 8th value of GetInstanceInfo (0 / 1 in the
-- open world, the instance map inside). Same names exist on several maps (Dun Morogh, Naxxramas, Warsong
-- Gulch...): the map decides. Returns zoneID or nil, subID or nil.
function Core.Resolve(zoneText, subText, instMap)
    local idx = Core.index or Core.BuildIndex()
    local zc = idx[zoneText or ""]
    local zone = pick(zc, function(id) return Core.AreaParent(id) == 0 and Core.AreaMap(id) == instMap end)
        or pick(zc, function(id) return Core.AreaMap(id) == instMap end)
        or pick(zc, function(id) return Core.AreaParent(id) == 0 end)
        or (zc and zc[1])
    -- in an instance the zone text can differ from the area name ("Stormwind Stockade" vs AreaTable "The Stockade"):
    -- the instance's own area, from its map id
    if not zone and instMap and instMap ~= 0 then
        local inst = Core.InstanceByMap(instMap)
        if inst and inst.area and D.AREAS[inst.area] then zone = inst.area end
    end
    local sub
    if subText and subText ~= "" then
        local sc = idx[subText]
        sub = pick(sc, function(id) return id ~= zone and zone and Core.AreaParent(id) == zone end)
        if not sub and subText ~= zoneText then
            sub = pick(sc, function(id) return id ~= zone and Core.AreaMap(id) == instMap end)
                or pick(sc, function(id) return id ~= zone end)
        end
    end
    return zone, sub
end

-- Union of the zone and subzone biomes, in D.BIOMES order. The game grants a biome item when the zone
-- OR the subzone is in the item's AreaGroup (TrinityCore SpellInfo::CheckLocation; Blizzard: assumed).
function Core.Biomes(zoneID, subID)
    local set, out = {}, {}
    -- not ipairs({ zoneID, subID }): it would stop at a nil zoneID and drop the subzone
    for _, id in pairs({ zoneID or false, subID or false }) do
        if id then
            for _, b in ipairs(Core.AreaOwnBiomes(id)) do set[b] = true end
        end
    end
    for b in pairs(set) do out[#out + 1] = b end
    table.sort(out, function(a, b) return ORDER[a] < ORDER[b] end)
    return out
end

-- Where the player is now: { zone, sub, biomes, zoneText, subText }.
function Core.Here()
    local E = NS.Env
    local zoneText, subText = E.GetZoneText(), E.GetSubZoneText()
    local instMap = E.GetInstanceMap()
    local zone, sub = Core.Resolve(zoneText, subText, instMap)
    return { zone = zone, sub = sub, biomes = Core.Biomes(zone, sub), zoneText = zoneText, subText = subText,
             map = instMap }
end

-- npc id from a creature GUID ("Creature-0-server-map-instance-npc-spawn"; Vehicle too).
function Core.NpcFromGUID(guid)
    if type(guid) ~= "string" or NS.Env.IsSecret(guid) then return nil end
    local kind, _, _, _, _, npc = strsplit("-", guid)
    if kind == "Creature" or kind == "Vehicle" then return tonumber(npc) end
    return nil
end

-- Creature type id from a localized type name (reverse of the client's names seen so far and ours).
function Core.TypeIdFromName(name)
    if type(name) ~= "string" then return nil end
    for _, loc in pairs(NS.LOCALES) do
        for id, n in pairs(loc.TYPES) do if n == name then return id end end
    end
    return nil
end

-- What the box shows about a unit: { none = true } | { player = true } | { typeName, typeId, classif }.
-- The client hides the creature type of a non-player unit in combat (secret value, "SecretWhenUnitIdentityRestricted",
-- warcraft.wiki.gg API_UnitCreatureType / Secret_aspects, read 2026-12-13): seen by the author in Dire Maul. So the type
-- read out of combat is kept for the current target until the target changes (Core.TargetChanged); a target picked
-- in combat gets hidden = true (no way to read it then).
local targetMemo
function Core.TargetChanged() targetMemo = nil end
function Core.UnitInfo(unit)
    local E = NS.Env
    if not E.UnitExists(unit) then return { none = true } end
    if E.UnitIsPlayer(unit) then return { player = true } end
    local name, id = E.UnitCreatureType(unit)
    local hidden = false
    if E.IsSecret(name) then name, hidden = nil, true end
    if E.IsSecret(id) then id, hidden = nil, true end
    if type(id) ~= "number" then id = Core.TypeIdFromName(name) end
    local cl = E.UnitClassification(unit)
    if E.IsSecret(cl) or type(cl) ~= "string" then cl = nil end
    hidden = hidden and id == nil
    local info = { typeName = type(name) == "string" and name or nil, typeId = id, classif = cl }
    if unit == "target" then
        if not hidden then targetMemo = info
        elseif targetMemo then
            return { typeName = targetMemo.typeName, typeId = targetMemo.typeId, classif = cl or targetMemo.classif, kept = true }
        end
    end
    info.hidden = hidden or nil
    return info
end

-- Race / family of a unit (the author 2026-12-11: "dwarf, orc, troll?"). The game gives the creature type only; the
-- model file says more (D.MODEL_FAMILY, from the model folder: HYPOTHESIS), and beasts have a pet family.
-- -> list of labels (item families such as "Trolls", or races such as "Dwarf"), maybe empty.
Core.PET_FAMILY = {   -- UnitCreatureFamily (enUS) -> label; hypothesis, only the obvious ones
    Wolf = "Wolves", Boar = "Swine", Raptor = "Dinosaurs", Serpent = "Serpentine", ["Wind Serpent"] = "Serpentine",
    Spider = "Spider", Bear = "Bear", Crab = "Aquatic", Turtle = "Aquatic", Bat = "Winged", Owl = "Winged",
    ["Carrion Bird"] = "Winged", Hippogryph = "Winged", ["Dragonhawk"] = "Winged",
}
function Core.UnitFamilies(unit)
    local E = NS.Env
    local out = {}
    if not E.UnitExists(unit) or E.UnitIsPlayer(unit) then return out end
    local fid = E.UnitModelFile and E.UnitModelFile(unit)
    local idx = fid and D.MODEL_FAMILY and D.MODEL_FAMILY[fid]
    if idx then out[#out + 1] = D.MODEL_LABELS[idx] end
    local pf = E.UnitCreatureFamily and E.UnitCreatureFamily(unit)
    if E.IsSecret(pf) then pf = nil end
    local lab = type(pf) == "string" and Core.PET_FAMILY[pf]
    if lab and lab ~= out[1] then out[#out + 1] = lab end
    return out
end

-- Instance helpers -----------------------------------------------------------------------------------------
function Core.Instance(key)
    for _, inst in ipairs(D.INSTANCES) do if inst.key == key then return inst end end
end

function Core.InstanceByMap(map)
    for _, inst in ipairs(D.INSTANCES) do if inst.map == map then return inst end end
end

function Core.Wing(inst, key)
    for _, w in ipairs(inst.wings) do if w.key == key then return w end end
end

function Core.InstanceByArea(area)
    for _, inst in ipairs(D.INSTANCES) do if inst.area == area then return inst end end
end

-- a dungeon, or a raid open on Forever (D.AVAILABLE_RAIDS)
function Core.IsOpen(inst)
    return inst.kind ~= "raid" or (D.AVAILABLE_RAIDS and D.AVAILABLE_RAIDS[inst.key]) and true or false
end

-- the name shown for an instance: its area's (localized), else the data's
-- An instance cut in two (Blackrock Spire: part = "lower" | "upper", the author 2026-12-13): its English name, or the
-- client's area name + "(lower)" / "(upper)" in the client's language.
function Core.InstanceName(inst)
    if inst.part then
        local L = NS.L
        if L.LANG == "en" or not (inst.area and D.AREAS[inst.area]) then return inst.name end
        return Core.AreaName(inst.area) .. " (" .. (inst.part == "upper" and L.PART_UPPER or L.PART_LOWER) .. ")"
    end
    return (inst.area and D.AREAS[inst.area]) and Core.AreaName(inst.area) or inst.name
end

-- every instance of a map (Blackrock Spire: lower and upper share map 229)
function Core.InstancesByMap(map)
    local out = {}
    for _, inst in ipairs(D.INSTANCES) do if inst.map == map then out[#out + 1] = inst end end
    return out
end

-- every biome of an instance: its zone and all its wings, in D.BIOMES order
function Core.InstanceBiomes(inst)
    local out, seen = {}, {}
    local function add(list) for _, b in ipairs(list or {}) do if not seen[b] then seen[b] = true; out[#out + 1] = b end end end
    if inst.area then add(Core.AreaOwnBiomes(inst.area)) end
    for _, w in ipairs(inst.wings or {}) do if w.area then add(Core.AreaOwnBiomes(w.area)) end end
    table.sort(out, function(a, c) return (ORDER[a] or 99) < (ORDER[c] or 99) end)
    return out
end

-- Sorted instances: raids first, then dungeons, each by name.
function Core.SortedInstances()
    local l = {}
    for _, inst in ipairs(D.INSTANCES) do l[#l + 1] = inst end
    table.sort(l, function(a, b)
        if (a.kind == "raid") ~= (b.kind == "raid") then return a.kind == "raid" end
        return a.name < b.name
    end)
    return l
end

-- an open-world zone (map 0 / 1) of the same name holding all the biomes of this instanced copy, if any
function Core.WorldTwin(id)
    local a = area(id)
    if not a or a[3] == 0 or a[3] == 1 then return nil end
    for oid, o in pairs(D.AREAS) do
        if oid ~= id and o[2] == 0 and o[1] == a[1] and (o[3] == 0 or o[3] == 1) then
            local all = true
            for _, b in ipairs(a[4]) do
                local found = false
                for _, c in ipairs(o[4]) do if c == b then found = true end end
                if not found then all = false end
            end
            if all then return oid end
        end
    end
end

-- Top-level areas (zones, cities, instances) with their own biomes, filtered by biome, sorted by name.
-- Each entry: { id, name, biomes, subs = { { id, name, biomes } } } (subs: subzones with biomes of their own).
function Core.ZoneList(filter)
    local subsOf = {}
    for id, a in pairs(D.AREAS) do
        if a[2] ~= 0 and #a[4] > 0 then
            local l = subsOf[a[2]]
            if not l then l = {}; subsOf[a[2]] = l end
            l[#l + 1] = id
        end
    end
    local out = {}
    local seen = {}
    for id, a in pairs(D.AREAS) do
        if a[2] == 0 and (#a[4] > 0 or subsOf[id]) then
            local name = Core.AreaName(id)
            local key = name .. "\1" .. table.concat(a[4], ",")
            local subs = {}
            for _, s in ipairs(subsOf[id] or {}) do
                subs[#subs + 1] = { id = s, name = Core.AreaName(s), biomes = Core.Biomes(nil, s) }
            end
            table.sort(subs, function(x, y) return x.name < y.name end)
            local all = Core.Biomes(id, nil)
            local match = not filter
            if filter then
                for _, b in ipairs(all) do if b == filter then match = true end end
                for _, s in ipairs(subs) do
                    for _, b in ipairs(Core.Biomes(id, s.id)) do if b == filter then match = true end end
                end
            end
            -- same name and same biomes on another map (Naxxramas, Warsong Gulch): show once. A copy on an instanced map
            -- whose biomes the open-world zone already has (Blasted Lands 16115, Desolace 16017, the author's capture
            -- 2026-12-13) is left out too.
            if match and not seen[key] and Core.WorldTwin(id) then match = false end
            if match and not seen[key] then
                seen[key] = true
                out[#out + 1] = { id = id, name = name, biomes = all, subs = subs }
            end
        end
    end
    table.sort(out, function(x, y) if x.name == y.name then return x.id < y.id end return x.name < y.name end)
    return out
end

-- Learning (SavedVariables passed in): encounter -> subzone, npc -> type + subzone. -----------------------
function Core.LearnEncounter(db, encounterID, encounterName, here)
    if type(encounterID) ~= "number" then return end
    db.encounters = db.encounters or {}
    db.encounters[encounterID] = {
        name = encounterName, map = here.map, zone = here.zone, sub = here.sub,
        subText = here.subText, t = NS.Env.time(),
    }
end

function Core.LearnUnit(db, unit, here, encounterID)
    local E = NS.Env
    if not E.UnitExists(unit) or E.UnitIsPlayer(unit) then return nil end
    local npc = Core.NpcFromGUID(E.UnitGUID(unit))
    if not npc then return nil end
    local info = Core.UnitInfo(unit)
    local name = E.UnitName(unit)
    if E.IsSecret(name) then name = nil end
    db.npcs = db.npcs or {}
    local rec = db.npcs[npc] or {}
    rec.name = name or rec.name
    rec.typeId = info.typeId or rec.typeId
    rec.typeName = info.typeName or rec.typeName
    rec.classif = info.classif or rec.classif
    if here then
        rec.map, rec.zone, rec.sub, rec.subText = here.map, here.zone, here.sub, here.subText
    end
    rec.encounter = encounterID or rec.encounter
    rec.t = E.time()
    db.npcs[npc] = rec
    return npc, rec
end

-- key of a boss in the saved variables: "instance key:boss name"
function Core.BossKey(inst, boss) return inst.key .. ":" .. boss.name end

-- A boss as shown in the atlas: data first, what was learned in game fills the gaps.
-- Returns { types = {ids} | nil, typeSrc, wingName, wingArea, learnedSub }.
function Core.BossView(db, inst, boss)
    local v = { types = boss.types, typeSrc = boss.src, fams = boss.fam }
    -- a race picked by the player on a humanoid boss ("race?" button) when the data has none
    local race = not boss.fam and db and db.race and db.race[Core.BossKey(inst, boss)]
    if race then v.fams, v.famLearned = { race }, true end
    local learned = db and db.npcs and boss.npc and db.npcs[boss.npc]
    if not learned and db and db.npcs then
        for _, rec in pairs(db.npcs) do
            if rec.name == boss.name and rec.map == inst.map then learned = rec; break end
        end
    end
    local enc = db and db.encounters and boss.encounter and db.encounters[boss.encounter]
    if not enc and db and db.encounters then
        for _, rec in pairs(db.encounters) do
            if rec.name == boss.name and rec.map == inst.map then enc = rec; break end
        end
    end
    if not v.types and learned and learned.typeId then
        v.types = { learned.typeId }
        v.typeSrc = "learned"
    end
    local w = boss.wing and Core.Wing(inst, boss.wing)
    local learnedSub = (enc and enc.sub) or (learned and learned.sub)
    if w and boss.wingGuess and learnedSub then w = nil end   -- a deduced wing gives way to the one seen in game
    if w then
        v.wingGuess = boss.wingGuess
        v.wingHypo = boss.wingHypo
        v.wingName, v.wingArea = w.name, w.area
    else
        local sub = (enc and enc.sub) or (learned and learned.sub)
        if sub then
            for _, wg in ipairs(inst.wings) do
                if wg.area == sub then v.wingName, v.wingArea = wg.name, wg.area end
            end
            if not v.wingName then v.wingName, v.wingArea = Core.AreaName(sub), sub end
            v.wingLearned = true
        end
    end
    return v
end

-- Situational items (D.ITEMS, sado_Atlas_Items.lua) --------------------------------------------------------
local function has(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end

-- Display name: the data, else the game (GetItemInfo; nil while the game has not loaded the item).
function Core.ItemName(item)
    if item.name then return item.name end
    if not NS.Env.GetItemInfo then return nil end
    return (NS.Env.GetItemInfo(item.id))
end

function Core.ItemQuality(item)
    if item.q then return item.q end
    if not NS.Env.GetItemInfo then return nil end
    local _, _, q = NS.Env.GetItemInfo(item.id)
    return q
end

-- the names of a boss's families that items target (D.FAMILY_PARENT keys)
function Core.ItemFamilies(fams)
    local t = {}
    for _, f in ipairs(fams or {}) do if D.FAMILY_PARENT and D.FAMILY_PARENT[f] ~= nil then t[#t + 1] = f end end
    return t
end

local function byName(a, b)
    local na, nb = Core.ItemName(a) or "~", Core.ItemName(b) or "~"
    if na == nb then return a.id < b.id end
    return na < nb
end

-- Items for a boss: { vsType = {items}, vsFam = {items of a family confirmed for the boss (the author 2026-12-11)},
-- maybe = {items (family of the boss type, the server decides; only when the boss has no confirmed family)},
-- biome = {items for the biomes where the boss stands} }. types / biomes / fams: lists.
function Core.ItemsFor(types, biomes, fams)
    local out = { vsType = {}, vsFam = {}, maybe = {}, biome = {} }
    local known = fams and #fams > 0
    for _, it in ipairs(D.ITEMS or {}) do
        local sure = false
        for _, t in ipairs(types or {}) do if has(it.types, t) then sure = true end end
        if sure then
            out.vsType[#out.vsType + 1] = it
        elseif known then
            for _, f in ipairs(it.fam) do
                if has(fams, f) then out.vsFam[#out.vsFam + 1] = it; break end
            end
        else
            for _, f in ipairs(it.fam) do
                local p = D.FAMILY_PARENT and D.FAMILY_PARENT[f]
                if p and has(types, p) then out.maybe[#out.maybe + 1] = it; break end
            end
        end
        for _, b in ipairs(biomes or {}) do
            if has(it.biomes, b) then out.biome[#out.biome + 1] = it; break end
        end
    end
    table.sort(out.vsFam, byName)
    table.sort(out.vsType, byName); table.sort(out.maybe, byName); table.sort(out.biome, byName)
    return out
end

-- Biomes where a boss stands: its wing (zone + wing), else the instance zone.
function Core.BossBiomes(inst, view)
    if view and view.wingArea then return Core.Biomes(inst.area, view.wingArea) end
    return inst.area and Core.AreaOwnBiomes(inst.area) or {}
end

-- Items tab. mode "biome": items with a biome (filter = biome key); mode "type": items against a creature type
-- or a family (filter = type id; a family counts for the type it usually belongs to, flagged maybe).
-- Returns a list of { item, maybe }.
function Core.ItemList(mode, filter)
    local out = {}
    for _, it in ipairs(D.ITEMS or {}) do
        if mode == "biome" then
            if #it.biomes > 0 and (not filter or has(it.biomes, filter)) then out[#out + 1] = { item = it } end
        else
            if not filter then
                if #it.types > 0 or #it.fam > 0 then out[#out + 1] = { item = it } end
            elseif type(filter) == "string" then   -- a family (filter panel, 1.13.0)
                if has(it.fam, filter) then out[#out + 1] = { item = it } end
            elseif has(it.types, filter) then
                out[#out + 1] = { item = it }
            else
                for _, f in ipairs(it.fam) do
                    if D.FAMILY_PARENT and D.FAMILY_PARENT[f] == filter then out[#out + 1] = { item = it, maybe = true }; break end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if (a.maybe or false) ~= (b.maybe or false) then return not a.maybe end
        return byName(a.item, b.item)
    end)
    return out
end

-- Items the player can use: classic class proficiencies (armor and weapon skills from the trainers, level 40 for
-- mail / plate; Forever may differ: a hypothesis until seen in game). Item class 4 = armor, 2 = weapon (subclass ids:
-- warcraft.wiki.gg ItemType). Any other class (consumables, trinkets...) is usable; an unknown item is kept.
-- 1.15.0 (the author 2026-12-13): the detected spec too: an item whose stats are all for another spec is not
-- usable (NS.Interest.Useless).
local PROF = {
    WARRIOR = { a = { 0, 1, 2, 3, 4, 6 }, w = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 } },
    PALADIN = { a = { 0, 1, 2, 3, 4, 6, 7 }, w = { 0, 1, 4, 5, 6, 7, 8 } },
    HUNTER = { a = { 0, 1, 2, 3 }, w = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 } },
    ROGUE = { a = { 0, 1, 2 }, w = { 2, 3, 4, 7, 13, 15, 16, 18 } },
    PRIEST = { a = { 0, 1 }, w = { 4, 10, 15, 19 } },
    SHAMAN = { a = { 0, 1, 2, 3, 6, 9 }, w = { 0, 1, 4, 5, 10, 13, 15 } },
    MAGE = { a = { 0, 1 }, w = { 7, 10, 15, 19 } },
    WARLOCK = { a = { 0, 1 }, w = { 7, 10, 15, 19 } },
    DRUID = { a = { 0, 1, 2, 8 }, w = { 4, 5, 10, 13, 15 } },
}
Core.PROF = PROF
local LEVEL40 = { [3] = { HUNTER = true, SHAMAN = true }, [4] = { WARRIOR = true, PALADIN = true } }

function Core.CanUse(it)
    local E = NS.Env
    local cls = E.PlayerClassFile and E.PlayerClassFile()
    local p = cls and PROF[cls]
    if not p then return true end
    local c, sc = E.ItemClass(it.id)
    if c ~= 2 and c ~= 4 then return true end
    local list = c == 4 and p.a or p.w
    if not has(list, sc) then return false end
    local lv = c == 4 and LEVEL40[sc]
    if lv and lv[cls] and (E.PlayerLevel() or 60) < 40 then return false end
    if NS.Interest and NS.Interest.Useless(it) then return false end
    return true
end

-- in the bags or worn
function Core.Owned(it)
    local E = NS.Env
    return (E.GetItemCount(it.id) or 0) > 0 or (E.IsEquippedItem(it.id) and true or false)
end

-- Instances for the cards: kind "raid" | "dungeon". Raids: open ones first (D.AVAILABLE_RAIDS), then, with
-- classic = true, the others. Dungeons: by level.
function Core.Cards(kind, classic)
    local open, rest = {}, {}
    for _, inst in ipairs(D.INSTANCES) do
        if inst.kind == kind then
            if kind ~= "raid" or (D.AVAILABLE_RAIDS and D.AVAILABLE_RAIDS[inst.key]) then open[#open + 1] = inst
            else rest[#rest + 1] = inst end
        end
    end
    local function lo(i) return i.levels and i.levels[1] or 0 end
    local function hi(i) return i.levels and i.levels[#i.levels] or 0 end
    local function cmp(a, b)
        if lo(a) ~= lo(b) then return lo(a) < lo(b) end
        if hi(a) ~= hi(b) then return hi(a) < hi(b) end
        return a.name < b.name
    end
    table.sort(open, cmp); table.sort(rest, cmp)
    if classic then for _, i in ipairs(rest) do open[#open + 1] = i end end
    return open, #rest
end

return Core
