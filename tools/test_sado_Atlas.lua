-- test_sado_Atlas.lua -- out-of-game tests for sado_Atlas (Lua 5.1, like the client).
-- Run from the addon folder:   lua5.1 tools/test_sado_Atlas.lua
-- Loads every addon file in .toc order with a mocked WoW API, checks the data, Core (where am I, biomes,
-- unit info, learning) and drives the box, the minimap button, the atlas window and the slash command.

local ROOT = (arg and arg[1]) or "."
local passed, failed = 0, 0
local function ok(cond, name)
    if cond then passed = passed + 1 else failed = failed + 1; io.stdout:write("FAIL: " .. name .. "\n") end
end
local function eq(a, b, name)
    if a == b then passed = passed + 1
    else failed = failed + 1; io.stdout:write("FAIL: " .. name .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")\n") end
end
local function join(t) local s = {}; for i, v in ipairs(t or {}) do s[i] = tostring(v) end; return table.concat(s, ",") end

-------------------------------------------------------------------------------
-- WoW API mock
-------------------------------------------------------------------------------
local W = { zone = "Dun Morogh", sub = "", map = 0, units = {}, locale = "enUS", areaNames = {}, secret = {},
            prints = {}, time = 1000 }

local Obj = {}
Obj.__index = function(t, k)
    local v = rawget(Obj, k)
    if v ~= nil then return v end
    if type(k) == "string" and k:match("^[A-Z]") then return function() return nil end end
    return nil
end
local frames = {}
local function NewObj(kind, name)
    local o = setmetatable({ _kind = kind, _shown = true, _w = 0, _h = 0, _text = "", _points = {} }, Obj)
    frames[#frames + 1] = o
    if name then _G[name] = o end
    return o
end
function Obj:Show() self._shown = true end
function Obj:Hide() self._shown = false end
function Obj:SetShown(v) self._shown = v and true or false end
function Obj:IsShown() return self._shown ~= false end
function Obj:IsVisible() return self._shown ~= false end
function Obj:SetScript(k, fn) self._scripts = self._scripts or {}; self._scripts[k] = fn end
function Obj:GetScript(k) return self._scripts and self._scripts[k] end
function Obj:SetText(t) self._text = t end
function Obj:GetText() return self._text end
function Obj:GetStringWidth() return #(self._text or "") * 5 end
function Obj:GetStringHeight() local n = 1; for _ in (self._text or ""):gmatch("\n") do n = n + 1 end; return n * 12 end
function Obj:SetWidth(w) self._w = w end
function Obj:GetWidth() return self._w end
function Obj:SetHeight(h) self._h = h end
function Obj:GetHeight() return self._h end
function Obj:SetSize(w, h) self._w, self._h = w, h end
function Obj:SetPoint(...) self._points[#self._points + 1] = { ... } end
function Obj:ClearAllPoints() self._points = {} end
function Obj:GetPoint(i) local p = self._points[i or 1]; if p then return p[1], p[2], p[3], p[4], p[5] end end
function Obj:CreateFontString() return NewObj("FontString") end
function Obj:CreateTexture() return NewObj("Texture") end
function Obj:GetFontString() self._fs = self._fs or NewObj("FontString"); return self._fs end
function Obj:RegisterEvent(e) self._events = self._events or {}; self._events[e] = true end
function Obj:SetScrollChild(c) self._child = c end
function Obj:SetVerticalScroll(v) self._scroll = v end
function Obj:LockHighlight() self._hl = true end
function Obj:UnlockHighlight() self._hl = false end
function Obj:GetCenter() return 100, 100 end
function Obj:GetEffectiveScale() return 1 end
function Obj:SetAlpha(a) self._alpha = a end
function Obj:GetAlpha() return self._alpha or 1 end
function Obj:GetModelFileID() return W.modelFile end
function Obj:SetMinMaxValues(a, b) self._min, self._max = a, b end
function Obj:SetValue(v) self._value = v; local f = self:GetScript("OnValueChanged"); if f then f(self, v) end end
function Obj:GetValue() return self._value end
function UnitCreatureFamily(u) return W.petFamily end
function Obj:Click(button) local f = self:GetScript("OnClick"); if f then f(self, button or "LeftButton") end end

function CreateFrame(kind, name, parent, template) local o = NewObj(kind, name); o._parent = parent; o._template = template; return o end
UIParent = NewObj("Frame")
Minimap = NewObj("Frame")
GameTooltip = NewObj("GameTooltip")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) W.prints[#W.prints + 1] = m end }
SlashCmdList = {}
UISpecialFrames = {}
tinsert = table.insert
function GetLocale() return W.locale end
W.side, W.done, W.log = "Alliance", {}, {}
function UnitFactionGroup() return W.side end
C_QuestLog = {
    IsQuestFlaggedCompleted = function(id) return W.done[id] == true end,
    GetLogIndexForQuestID = function(id) return W.log[id] and 1 or nil end,
    GetQuestObjectives = function(id) return W.log[id] end,
}
function GetZoneText() return W.zone end
function GetRealZoneText() return W.zone end
function GetSubZoneText() return W.sub end
W.itype = "none"
function GetInstanceInfo() return W.zone, W.itype, 0, "", 0, 0, false, W.map end
-- reminder mocks
W.bags, W.equipped, W.loc, W.use, W.combat, W.equipCalls = {}, {}, {}, {}, false, {}
W.dual = true
function UnitFullName() return "Sado", "Forever" end
function GetRealmName() return "Forever" end
function UnitClass() return "Warrior", "WARRIOR", 1 end
function InCombatLockdown() return W.combat end
function UnitAffectingCombat() return W.combat end
function UnitCanAttack(_, u) local x = W.units[u]; return x ~= nil and not x.friendly end
function UnitIsDead(u) local x = W.units[u]; return x and x.dead or false end
function UnitLevel(u) local x = W.units[u]; return x and x.level or 60 end
function GetItemCount(id) return W.bags[id] or 0 end
function IsEquippedItem(id) for _, v in pairs(W.equipped) do if v == id then return true end end return false end
function GetItemInfoInstant(id) return id, "Armor", "Misc", W.loc[id] or "" end
function GetItemSpell(id) return W.use[id] and "Use" or nil end
function GetInventoryItemID(_, slot) return W.equipped[slot] end
function EquipItemByName(id, slot)
    W.equipCalls[#W.equipCalls + 1] = { id, slot }
    local prev = W.equipped[slot]
    W.equipped[slot] = id
    W.bags[id] = (W.bags[id] or 1) - 1
    if prev then W.bags[prev] = (W.bags[prev] or 0) + 1 end
end
function CanDualWield() return W.dual end
C_Map = { GetAreaInfo = function(id) return W.areaNames[id] end }
function UnitExists(u) return W.units[u] ~= nil end
function UnitIsPlayer(u) return W.units[u] and W.units[u].player or false end
function UnitCreatureType(u) local x = W.units[u]; if x then return x.typeName, x.typeId end end
function UnitClassification(u) local x = W.units[u]; return x and x.classif or "normal" end
function UnitGUID(u) local x = W.units[u]; return x and x.guid end
function UnitName(u) local x = W.units[u]; return x and x.name end
function issecretvalue(v) return W.secret[v] == true end
function GetCursorPosition() return 150, 100 end
function time() return W.time end
function strsplit(sep, s)
    if W.secret[s] then error("attempt to perform string conversion on a secret string value") end  -- like the game
    local out = {}
    for piece in (s .. sep):gmatch("(.-)" .. sep:gsub("%-", "%%-")) do out[#out + 1] = piece end
    return unpack(out)
end
W.faux = {}
W.itemInfo = {}     -- id -> { name, link, quality }
function GetItemInfo(id) local x = W.itemInfo[id]; if x then return x[1], x[2], x[3] end end
function GetItemIcon(id) return 134400 + (id % 7) end
C_Timer = { After = function(_, fn) fn() end }
function IsModifiedClick() return W.modified end
W.inserted = {}
function ChatEdit_InsertLink(l) W.inserted[#W.inserted + 1] = l end
function FauxScrollFrame_Update(f, n, shown, h) f._faux = { n = n, shown = shown, h = h } end
function FauxScrollFrame_GetOffset(f) return f._offset or 0 end
function FauxScrollFrame_SetOffset(f, o) f._offset = o end
function FauxScrollFrame_OnVerticalScroll(f, value, h, fn) f._offset = math.floor(value / h + 0.5); fn() end
function Obj:SetTexture(t) self._tex = t end
function Obj:GetParent() return self._parent end
function Obj:SetChecked(v) self._checked = v and true or false end
function Obj:GetChecked() return self._checked end
function Obj:SetText(s) self._text = s end
function Obj:GetText() return self._text end
function Obj:SetAttribute(k, v) self._attr = self._attr or {}; self._attr[k] = v end
function Obj:GetAttribute(k) return self._attr and self._attr[k] end
function Obj:GetTexture() return self._tex end
function Obj:SetDesaturated(v) self._desat = v end
function Obj:SetAlpha(a) self._alpha = a end
function Obj:SetColorTexture(r, g, b, a) self._color = { r, g, b, a } end
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

-------------------------------------------------------------------------------
-- Load the addon in .toc order
-------------------------------------------------------------------------------
local NS = {}
local function load(file)
    local chunk, err = loadfile(ROOT .. "/" .. file)
    if not chunk then error(err) end
    chunk("sado_Atlas", NS)
end
for line in io.lines(ROOT .. "/sado_Atlas.toc") do
    if line:match("%.lua$") then load(line) end
end
-- both .toc files list the same files
do
    local a, b = {}, {}
    for l in io.lines(ROOT .. "/sado_Atlas.toc") do a[#a + 1] = l end
    for l in io.lines(ROOT .. "/sado_Atlas_Camelot.toc") do b[#b + 1] = l end
    eq(table.concat(a, "\n"), table.concat(b, "\n"), "Camelot .toc identical")
end

local D, Core, L = NS.Data, NS.Core, NS.L

-------------------------------------------------------------------------------
-- Data integrity
-------------------------------------------------------------------------------
local biomeSet = {}
for _, b in ipairs(D.BIOMES) do biomeSet[b] = true end
eq(#D.BIOMES, 10, "10 biomes")
for _, code in ipairs({ "enUS", "frFR" }) do
    local loc = NS.LOCALES[code]
    for _, b in ipairs(D.BIOMES) do ok(loc.BIOMES[b], code .. " biome name " .. b) end
    for _, t in ipairs({ 1, 2, 3, 4, 5, 6, 7, 9, 10, 15 }) do ok(loc.TYPES[t], code .. " type name " .. t) end
    for k in pairs(NS.LOCALES.enUS) do ok(loc[k] ~= nil, code .. " has " .. k) end
end
local nAreas, badBiome, badParent = 0, 0, 0
for id, a in pairs(D.AREAS) do
    nAreas = nAreas + 1
    ok(type(a[1]) == "string" and a[1] ~= "", "area name " .. id)
    for _, b in ipairs(a[4]) do if not biomeSet[b] then badBiome = badBiome + 1 end end
    if a[2] ~= 0 and not D.AREAS[a[2]] then badParent = badParent + 1 end
end
ok(nAreas >= 150, "areas loaded (" .. nAreas .. ")")
eq(badBiome, 0, "every area biome is known")
eq(badParent, 0, "every parent area is in the data")
local volcanic = 0
for _, a in pairs(D.AREAS) do for _, b in ipairs(a[4]) do if b == "volcanic" then volcanic = volcanic + 1 end end end
eq(volcanic, 0, "volcanic has no area yet (client 1.60.1.70399)")

local nBoss, typed = 0, 0
for _, inst in ipairs(D.INSTANCES) do
    ok(inst.kind == "raid" or inst.kind == "dungeon", inst.key .. " kind")
    local wings = {}
    for _, w in ipairs(inst.wings) do wings[w.key] = true; if w.area then ok(D.AREAS[w.area], inst.key .. " wing area " .. w.key) end end
    for _, b in ipairs(inst.bosses) do
        nBoss = nBoss + 1
        if b.types then typed = typed + 1; for _, t in ipairs(b.types) do ok(L.TYPES[t], "type name " .. t) end end
        if b.wing then ok(wings[b.wing], inst.key .. " boss wing " .. b.name) end
    end
end
eq(#D.INSTANCES, 37, "37 instances (35 Polestar + Hyjal + Barrow)")
ok(nBoss >= 440, "bosses (" .. nBoss .. ")")
ok(typed / nBoss > 0.85, "most bosses have a type (" .. typed .. "/" .. nBoss .. ")")
local hy, bd = Core.Instance("hyjal-summit"), Core.Instance("the-barrow-deeps")
ok(hy and #hy.bosses == 13, "Hyjal 13 bosses")
ok(bd and #bd.bosses == 9, "Barrow 8 bosses + Umbrinoth")
for _, b in ipairs(bd.bosses) do ok(b.npc and b.types and b.src == "WT_WOWHEAD", "Barrow boss typed (Wowhead): " .. b.name) end
eq(bd.bosses[9].role, "optional", "Umbrinoth optional")
eq(join(Core.AreaOwnBiomes(16597)), "forest,mountainous", "Hyjal Summit zone biomes")
eq(join(Core.AreaOwnBiomes(16590)), "haunted", "Verdant Labyrinth biomes")
eq(join(Core.AreaOwnBiomes(16871)), "underground", "Barrow Deeps zone biomes")
eq(join(Core.AreaOwnBiomes(17181)), "wasteland,underground,stronghold", "Vor'danar Prison biomes")
eq(join(Core.AreaOwnBiomes(16587)), "snowy", "Southern Peaks biomes")
eq(join(Core.AreaOwnBiomes(1)), "forest,snowy,mountainous", "Dun Morogh biomes")

-------------------------------------------------------------------------------
-- Where am I
-------------------------------------------------------------------------------
Core.BuildIndex()
local function at(zone, sub, map) W.zone, W.sub, W.map = zone, sub, map; return Core.Here() end
local h = at("Dun Morogh", "", 0)
eq(h.zone, 1, "Dun Morogh map 0")
eq(h.sub, nil, "no subzone")
eq(join(h.biomes), "forest,snowy,mountainous", "Dun Morogh biomes")
h = at("Hyjal Summit", "Verdant Labyrinth", 2981)
eq(h.zone, 16597, "Hyjal Summit zone")
eq(h.sub, 16590, "Verdant Labyrinth sub")
eq(join(h.biomes), "forest,mountainous,haunted", "Hyjal + Verdant = union")
h = at("Hyjal Summit", "The Rootspire", 2981)
eq(h.sub, nil, "Rootspire unknown subzone")
eq(join(h.biomes), "forest,mountainous", "Rootspire inherits the zone")
h = at("The Barrow Deeps", "The Barrow Deeps", 3052)
eq(h.zone, 16871, "Barrow zone")
eq(h.sub, 17180, "Barrow subzone of the same name")
eq(join(h.biomes), "haunted,underground", "Barrow sub biomes")
h = at("The Barrow Deeps", "", 3052)
eq(h.sub, nil, "Barrow without subzone")
eq(join(h.biomes), "underground", "Barrow zone only")
h = at("The Barrow Deeps", "Silken Hollow", 3052)
eq(join(h.biomes), "swamp,underground", "Silken Hollow + zone")
h = at("Naxxramas", "", 533)
eq(h.zone, 3456, "Naxxramas classic map")
h = at("Naxxramas", "", 2921)
eq(h.zone, 16394, "Naxxramas Forever map")
h = at("Warsong Gulch", "", 2996)
eq(h.zone, 16603, "Warsong Gulch Forever map")
h = at("Stranglethorn Vale", "Booty Bay", 0)
eq(h.zone, 33, "STV")
eq(join(h.biomes), "forest,mountainous,stronghold", "Booty Bay adds stronghold")
h = at("Nowhere", "Nothing", 0)
eq(h.zone, nil, "unknown zone")
eq(#h.biomes, 0, "unknown zone no biome")
-- French client: names come from C_Map.GetAreaInfo
W.areaNames[16597] = "Sommet d'Hyjal"
W.areaNames[16590] = "Labyrinthe verdoyant"
Core.BuildIndex()
h = at("Sommet d'Hyjal", "Labyrinthe verdoyant", 2981)
eq(h.zone, 16597, "French zone name")
eq(h.sub, 16590, "French subzone name")
eq(Core.AreaName(16597), "Sommet d'Hyjal", "localized area name")
W.areaNames = {}
Core.BuildIndex()
eq(Core.AreaName(16597), "Hyjal Summit", "fallback enUS name")

-------------------------------------------------------------------------------
-- Units
-------------------------------------------------------------------------------
eq(Core.NpcFromGUID("Creature-0-6843-2981-16634-250076-00001AFCF5"), 250076, "npc from GUID")
eq(Core.NpcFromGUID("Player-6948-03EFC5E8"), nil, "player GUID")
eq(Core.NpcFromGUID(nil), nil, "nil GUID")
ok(Core.UnitInfo("target").none, "no target")
W.units.target = { player = true }
ok(Core.UnitInfo("target").player, "player target")
W.units.target = { typeName = "Elemental", typeId = 4, classif = "elite", guid = "Creature-0-1-2981-1-250076-1", name = "Ancient of Decay" }
local u = Core.UnitInfo("target")
eq(u.typeId, 4, "type id")
eq(u.classif, "elite", "classification")
W.units.target = { typeName = "Élémentaire", classif = "worldboss" }
eq(Core.UnitInfo("target").typeId, 4, "type id from French name")
W.units.target = { typeName = "SECRET", typeId = 7 }
W.secret["SECRET"] = true
u = Core.UnitInfo("target")
eq(u.typeName, nil, "secret type name dropped")
eq(u.typeId, 7, "id kept")
-- in combat the game hides the type (Dire Maul, the author 2026-12-13): the type read before is kept for the same target
W.units.target = { typeName = "Elemental", typeId = 4, classif = "elite" }
Core.TargetChanged()
eq(Core.UnitInfo("target").typeId, 4, "read out of combat")
W.secret["SECRET_ID"] = true
W.units.target = { typeName = "SECRET", typeId = "SECRET_ID", classif = "elite" }
u = Core.UnitInfo("target")
ok(u.kept and u.typeId == 4 and not u.hidden, "same target in combat: type kept")
Core.TargetChanged()
u = Core.UnitInfo("target")
ok(u.hidden and u.typeId == nil, "new target in combat: type hidden")
eq(u.classif, "elite", "classification still read")
W.units.target = nil
Core.TargetChanged()

-------------------------------------------------------------------------------
-- Addon load, box, learning, atlas, slash
-------------------------------------------------------------------------------
local ev = NS.eventFrame
local function fire(e, ...) ev:GetScript("OnEvent")(ev, e, ...) end
fire("ADDON_LOADED", "Other")
ok(NS.DB == nil, "ignores other addons")
fire("ADDON_LOADED", "sado_Atlas")
ok(NS.DB and NS.DB.box and NS.DB.learned, "DB defaults")
ok(ev._events.ENCOUNTER_START and ev._events.ZONE_CHANGED_INDOORS, "events registered")
W.zone, W.sub, W.map = "Hyjal Summit", "Southern Peaks", 2981
fire("PLAYER_ENTERING_WORLD")
local box = NS.box
ok(box.line1:GetText():find("Hyjal Summit") and box.line1:GetText():find("Southern Peaks"), "box line 1")
ok(box.line2:GetText():find(L.BIOMES.snowy, 1, true), "box shows Snowy")
ok(box.line2:GetText():find("|T" .. NS.BiomeIcon("snowy"), 1, true), "box shows the Snowy icon")
eq(table.concat(Core.Biomes(nil, 16805), ","), "swamp,haunted,underground", "subzone biomes without a zone")
ok(box.line2:GetText():find(L.BIOMES.forest, 1, true), "box shows zone Forest")
ok(box.line2:GetText():find("\n", 1, true), "box: one biome per line")
ok(box.line3 == nil, "box: no target line (the author 2026-12-13)")
W.units.target = { typeName = "Undead", typeId = 6, classif = "worldboss" }
fire("PLAYER_TARGET_CHANGED")
do -- box: a target picked in combat says the type is hidden by the game
    local keep = W.units.target
    W.units.target = { typeName = "SECRET", typeId = "SECRET_ID", classif = "elite" }
    fire("PLAYER_TARGET_CHANGED")
    ok(not box.line2:GetText():find("SECRET", 1, true), "box: nothing about the target in combat")
    W.units.target = keep
    fire("PLAYER_TARGET_CHANGED")
end
ok(not box.line1:GetText():find("Undead") and not box.line2:GetText():find("Undead"), "box: target type not shown")
W.units.target = nil
W.zone, W.sub, W.map = "Nowhere", "", 0
fire("ZONE_CHANGED_NEW_AREA")
eq(box.line1:GetText(), "Nowhere", "unknown zone text kept")
ok(box.line2:GetText():find(L.BOX_NO_BIOME, 1, true), "no biome")

-- learning in Barrow: encounter in Silken Hollow, boss1 unit
W.zone, W.sub, W.map = "The Barrow Deeps", "Silken Hollow", 3052
W.units.boss1 = { typeName = "Beast", typeId = 1, classif = "worldboss", name = "Khalith the Dreadspinner",
                  guid = "Creature-0-1-3052-1-261111-00001" }
fire("ENCOUNTER_START", 3490, "Khalith the Dreadspinner", 16, 10)
local enc = NS.DB.learned.encounters[3490]
ok(enc and enc.sub == 17187, "encounter subzone learned")
local rec = NS.DB.learned.npcs[261111]
ok(rec and rec.typeId == 1 and rec.sub == 17187, "boss npc type + subzone learned")
fire("ENCOUNTER_END", 3490)
W.units.boss1 = nil
local khalith
for _, b in ipairs(bd.bosses) do if b.name == "Khalith the Dreadspinner" then khalith = b end end
local v = Core.BossView(NS.DB.learned, bd, khalith)
eq(join(v.types), "1", "BossView type from data")
eq(v.typeSrc, "WT_WOWHEAD", "data type wins over learned")
local vl = Core.BossView(NS.DB.learned, bd, { name = "Untyped test boss", npc = 261111 })
eq(join(vl.types), "1", "BossView type learned when the data has none")
eq(vl.typeSrc, "learned", "BossView learned type source")
eq(v.wingName, "Silken Hollow", "BossView wing learned")
ok(v.wingLearned, "wing flagged as learned")
local chill
for _, b in ipairs(bd.bosses) do if b.name == "Chillhowl" then chill = b end end
v = Core.BossView(NS.DB.learned, bd, chill)
eq(join(v.types), "1", "Chillhowl beast (Wowhead)")
eq(v.wingName, "Shimmering Cavern", "Chillhowl wing deduced from the map")
ok(v.wingGuess and not v.wingLearned, "Chillhowl wing flagged as deduced")
local ame
for _, b in ipairs(bd.bosses) do if b.name == "Amethrax" then ame = b end end
local va = Core.BossView({ npcs = { [259907] = { name = "Amethrax", map = 3052, sub = 17179 } }, encounters = {} }, bd, ame)
eq(va.wingName, "Shimmering Cavern", "a wing learned in game beats the deduced one")
ok(va.wingLearned and not va.wingGuess, "learned wing flag")
eq(Core.BossView(nil, bd, ame).wingName, "Lucent Grotto", "Amethrax deduced wing")
local vw
for _, b in ipairs(bd.bosses) do if b.name == "Well of Sorrow" then vw = Core.BossView(NS.DB.learned, bd, b) end end
eq(vw.wingName, "The Barrow Deeps", "Well of Sorrow: hypothesis from the WCL boss position (2026-12-12)")
ok(vw.wingHypo, "Well of Sorrow wing marked ?? (not sure)")
do
    local ume
    for _, b in ipairs(bd.bosses) do if b.name == "Umbrinoth" then ume = Core.BossView(NS.DB.learned, bd, b) end end
    eq(ume.wingName, nil, "Umbrinoth wing still unknown")
end
-- Barrow adds from the WCL kills: Arrax has his model, Amethrax has no add (Crystal Revenant is trash)
do
    local x = NS.Data.BOSS_EXTRA
    local arrax
    for _, u in ipairs(x["Khalith the Dreadspinner"].units) do if u.name == "Broodweaver Arrax" then arrax = u end end
    eq(arrax and arrax.npc, 271308, "Broodweaver Arrax npc from the log")
    eq(x["Amethrax"].units == nil or #x["Amethrax"].units == 0, true, "Amethrax: no add")
end
local aod = hy.bosses[2]
v = Core.BossView(NS.DB.learned, hy, aod)
eq(v.wingName, "Verdant Labyrinth", "data wing")
eq(join(v.types), "4", "data type")

-- atlas window
local Book = NS.Book
W.zone, W.sub, W.map = "Dun Morogh", "", 0
fire("ZONE_CHANGED")
Book.Toggle()
ok(Book.IsShown(), "atlas opens")
eq(Book.Mode(), "zones", "zones tab first")
local function rowsText(rows)
    local out = {}
    for _, r in ipairs(rows) do
        local parts = { (r.here and "> " or "") .. (r.text or ""), r.right or "" }
        for _, l in ipairs(r.tip or {}) do
            if type(l) == "table" then for _, x in ipairs(l) do parts[#parts + 1] = x end else parts[#parts + 1] = l end
        end
        out[#out + 1] = table.concat(parts, " | ")
    end
    return table.concat(out, "\n")
end
local function zonesText(f) return rowsText(Book.ZoneRows(f)) end
local zrows = Book.ZoneRows(nil)
local zt = rowsText(zrows)
ok(zt:find("Dun Morogh", 1, true) and zt:find("> ", 1, true), "zones list marks current zone")
ok(zt:find("Hyjal Summit", 1, true) and zt:find("Verdant Labyrinth", 1, true), "raid wings listed as subzones")
for _, r in ipairs(zrows) do
    eq(#r.cells, 10, "one cell per biome: " .. tostring(r.id)); break
end
-- Hyjal zone row: forest + mountainous icons in columns 1 and 6; Undergrove row: own swamp, inherited forest dimmed
local hyRow, ugRow
for _, r in ipairs(zrows) do
    if r.id == 16597 then hyRow = r elseif r.id == 16805 then ugRow = r end
end
ok(hyRow and hyRow.cells[1] and hyRow.cells[6] and not hyRow.cells[2], "Hyjal row cells forest + mountainous")
ok(ugRow and ugRow.cells[2] and not ugRow.cells[2].dim and not ugRow.cells[2].inherited, "Undergrove own swamp")
ok(ugRow and ugRow.cells[1] and ugRow.cells[1].inherited and not ugRow.cells[1].dim, "Undergrove inherited forest, not dimmed")
eq(hyRow.cells[1].icon, NS.BiomeIcon("forest"), "forest icon")
local snowy = zonesText("snowy")
ok(snowy:find("Winterspring", 1, true) and not snowy:find("Tanaris", 1, true), "snowy filter")
ok(snowy:find("The Barrow Deeps", 1, true), "Barrow listed under snowy (snowy wings)")
local desert = zonesText("desert")
ok(desert:find("Tanaris", 1, true) and not desert:find("Winterspring", 1, true), "desert filter")
eq(zonesText("volcanic"), "", "volcanic empty")
-- the virtual table renders the visible rows only
local zTab, bossListTab, bossSheetTab, itemTab = Book.Tables()
eq(zTab.scroll._faux.n, #zrows, "faux scroll knows all rows")
ok(zTab.lines[1]:IsShown() and zTab.lines[1].row.id == zrows[1].id, "first line rendered")
zTab.scroll:GetScript("OnVerticalScroll")(zTab.scroll, 18 * 3)
ok(zTab.lines[1].row.id == zrows[4].id, "scroll moves the rows")
-- filter by clicking a biome header, again to clear
Book.SetFilter("snowy"); eq(Book.Filter(), "snowy", "filter set")
eq(FauxScrollFrame_GetOffset(zTab.scroll), 0, "filter resets the scroll")
ok(zTab.scroll._faux.n < #zrows, "filtered rows")
Book.SetFilter(nil)
-- tooltip on a row
zTab.lines[1]:GetScript("OnEnter")(zTab.lines[1])
Book.Toggle()
ok(not Book.IsShown(), "atlas closes")
-- inside a raid the atlas opens on it
W.zone, W.sub, W.map = "The Barrow Deeps", "", 3052
fire("ZONE_CHANGED_NEW_AREA")
Book.Toggle()
eq(Book.Mode(), "raids", "opens on the raids tab inside a raid")
eq((Book.Selected()), bd.key, "Barrow page open")
ok(bossListTab.shown and bossSheetTab.shown and not zTab.shown, "instance page shows the boss list and sheet")
local brows = Book.InstanceRows(bd)
local it = rowsText(brows)
ok(it:find("Khalith the Dreadspinner", 1, true) and it:find("Silken Hollow", 1, true), "learned wing shown")
ok(it:find(L.NO_WING, 1, true), "unknown wings shown as unknown")
ok(it:find(L.WING_GUESS, 1, true), "deduced wing explained in the tooltip")
do
    local untyped
    for _, inst in ipairs(D.INSTANCES) do
        for _, b in ipairs(inst.bosses) do if not b.types and not untyped then untyped = inst end end
    end
    ok(untyped and rowsText(Book.InstanceRows(untyped)):find(L.TYPE_UNKNOWN, 1, true), "unknown types shown as unknown")
end
-- grouped by wing: Khalith sits right under the Silken Hollow wing row
local silk
for i, r in ipairs(brows) do if r.kind == "wing" and r.text:find("Silken Hollow", 1, true) then silk = i end end
ok(silk and brows[silk + 1].kind == "boss" and brows[silk + 1].text:find("Khalith", 1, true), "boss under its wing")
eq(brows[silk + 1].cells[1].icon, NS.TypeIcon(1), "boss type icon")
eq(brows[1].kind, "title", "title row first")
local nboss = 0
for _, r in ipairs(brows) do if r.kind == "boss" then nboss = nboss + 1 end end
eq(nboss, #bd.bosses, "every Barrow boss listed once")
local hrows = Book.InstanceRows(hy)
local ht = rowsText(hrows)
ok(ht:find("Ancient of Decay", 1, true) and ht:find("Elemental", 1, true), "Hyjal boss type")
ok(ht:find(L.INHERITS, 1, true), "Rootspire inherits")
ok(ht:find("~|r", 1, true), "web source flagged")
-- boss rows: type icon only, no type name on the row; names one per line in the tooltip (the author 2026-12-12)
for _, r in ipairs(hrows) do
    if r.kind == "boss" then
        ok(not (r.right or ""):find("Humanoid", 1, true) and not (r.right or ""):find("Elemental", 1, true),
           "no type name on the boss row: " .. r.text)
        ok(type(r.tip[2]) == "table" and r.tip[2][1]:find(tostring(r.cells[1].icon), 1, true) ~= nil,
           "type lines in the boss tooltip, icon first: " .. r.text)
    end
    if r.kind == "wing" and r.tip and r.tip[2] then
        ok(type(r.tip[2]) == "table", "wing tooltip: one biome per line")
    end
end
do
    local bl = Book.BiomeLines({ "forest", "snowy" })
    eq(#bl, 2, "two biomes, two lines")
    ok(bl[1]:find(NS.BiomeIcon("forest"), 1, true) and bl[1]:find(L.BIOMES.forest, 1, true), "biome line: icon then name")
    local tl = Book.TypeLines({ 7, 4 })
    ok(tl[1]:find(NS.TypeIcon(7), 1, true) and tl[2]:find(L.TYPES[4], 1, true), "type lines: icon then name")
end
ok(not ht:find(L.SOURCE .. ": ", 1, true), "no source line in tooltips (the author 2026-12-12)")
ok(ht:find("npc 250076", 1, true), "npc id in tooltip")
local verdant
for i, r in ipairs(hrows) do if r.kind == "wing" and r.text:find("Verdant Labyrinth", 1, true) then verdant = i end end
ok(verdant and hrows[verdant + 1].text:find("Ancient of Decay", 1, true), "Ancient of Decay under Verdant Labyrinth")
ok(hrows[verdant].cells[1].inherited and not hrows[verdant].cells[1].dim, "wing: inherited zone biome first, not dimmed")
do
    local own
    for _, c in ipairs(hrows[verdant].cells) do if c.icon == NS.BiomeIcon("haunted") and not c.inherited then own = true end end
    ok(own, "wing biome icon (own haunted after the inherited ones)")
end
-- Barrow: every wing line starts with the zone biome(s), even when the wing lists them too (Vor'danar)
do
    local zb = Core.AreaOwnBiomes(bd.area)
    ok(#zb > 0, "Barrow zone has biomes")
    for _, r in ipairs(brows) do
        if r.kind == "wing" and r.cells and #r.cells > 0 then
            for k, b in ipairs(zb) do
                eq(r.cells[k] and r.cells[k].icon, NS.BiomeIcon(b), "zone biome first: " .. r.text)
            end
            local seen = {}
            for _, c in ipairs(r.cells) do ok(not seen[c.icon], "no doubled icon: " .. r.text); seen[c.icon] = true end
        end
    end
    local bi = Book.BossSheet(bd, 1)
    if bi then
        for _, r in ipairs(bi) do
            if r.text == L.WING and #r.cells > 0 then eq(r.cells[1].icon, NS.BiomeIcon(zb[1]), "boss wing line: zone biome first") end
        end
    end
end
-- card biome icons: zone first, every instance biome once
do
    local cb = Book.CardBiomes(bd)
    local zb = Core.AreaOwnBiomes(bd.area)
    eq(cb[1], zb[1], "card: zone biome first")
    eq(#cb, #Book.InstanceBiomes(bd), "card: every Barrow biome once")
    ok(Book.CardBiomesText(bd):find(NS.BiomeIcon(zb[1]), 1, true) ~= nil, "card biome text has icons")
    do
        local n = #Book.CardBiomes(bd)
        local txt = Book.CardBiomesText(bd)
        local lines = 1
        for _ in txt:gmatch("\n") do lines = lines + 1 end
        eq(lines, n > 4 and 2 or 1, "card biomes: two lines above 4 icons (" .. n .. ")")
        local first = txt:match("^[^\n]*")
        local k = 0
        for _ in first:gmatch("|T") do k = k + 1 end
        ok(k <= 4, "card biomes: at most 4 icons on a line")
    end
end
nboss = 0
for _, r in ipairs(hrows) do if r.kind == "boss" then nboss = nboss + 1 end end
eq(nboss, #hy.bosses, "every Hyjal boss listed once")
for _, inst in ipairs(D.INSTANCES) do
    local okc, rows = pcall(Book.InstanceRows, inst)
    local n = 0
    if okc then for _, r in ipairs(rows) do if r.kind == "boss" then n = n + 1 end end end
    ok(okc and n == #inst.bosses, "instance rows " .. inst.key)
end
-- instance page: first boss selected, its sheet; click another boss
local _, sel = Book.Selected()
ok(sel ~= nil, "a boss is selected")
local brow
for _, l in ipairs(bossListTab.lines) do if l.row and l.row.boss == 2 then brow = l end end
ok(brow, "boss 2 has a line")
brow:Click()
eq(select(2, Book.Selected()), 2, "click selects the boss")
ok(bossSheetTab.rows[1].text:find(bd.bosses[2].name, 1, true), "sheet of the clicked boss")
Book.Back()
eq((Book.Selected()), nil, "back to the cards")
eq(table.concat(Book.CardKeys(), ","), "hyjal-summit,onyxias-lair,the-barrow-deeps", "raid cards: the open raids")
Book.ToggleClassic()
eq(#Book.CardKeys(), 9, "classic raids added (9 raids in all)")
Book.ToggleClassic()
eq(#Book.CardKeys(), 3, "classic raids hidden again")
Book.OpenInstance(hy.key)
eq(bossListTab.scroll._faux.n, #hrows, "instance table rows")
ok(bossListTab.lines[1].row.kind == "title", "instance table renders")
-- confirmed boss families (the author 2026-12-11): family items become sure, no "maybe" section
do
    local function boss(inst, name) for i, b in ipairs(inst.bosses) do if b.name == name then return i, b end end end
    local ci, cb = boss(hy, "Council of Thorns")
    eq(table.concat(cb.fam, ","), "Elves", "Council family")
    local it = Core.ItemsFor(cb.types, {}, cb.fam)
    local prism
    for _, x in ipairs(it.vsFam) do if x.id == 278304 then prism = true end end
    ok(prism, "Prism of Duality sure against the Council (Elves)")
    eq(#it.maybe, 0, "no maybe items when the family is known")
    local sheet = rowsText(Book.BossSheet(hy, ci))
    ok(sheet:find(L.FAMILY, 1, true) and sheet:find("Elves", 1, true), "sheet shows the family")
    ok(not sheet:find(L.ITEMS_MAYBE, 1, true), "sheet: no maybe section")
    local _, ad = boss(hy, "Ancient of Decay")
    local ia = Core.ItemsFor(ad.types, {}, ad.fam)
    local bane
    for _, x in ipairs(ia.vsFam) do if x.id == 18538 then bane = true end end
    ok(bane, "Treant's Bane sure against Ancient of Decay (Plants)")
    eq(table.concat(Core.ItemFamilies(ad.fam), ","), "Plants", "item families only")
    -- a boss without confirmed family keeps the maybe list
    local rag = Core.Instance("molten-core")
    if rag then
        for _, b in ipairs(rag.bosses) do ok(b.fam == nil, "no family for " .. b.name) end
    end
    -- reminder: family items have reason "family", shown as text
    local c = { item = { id = 1 }, reason = "family", match = { "Elves" } }
    eq(NS.ReminderUI.WhyText(c), L.REMIND_WORKS_VS:format("Elves"), "why text: family name")
end
-- boss 3D model window: shown for a boss with an npc id, hidden without one, closable, back with the 3D button
do
    local function idxOf(name) for i, b in ipairs(hy.bosses) do if b.name == name then return i end end end
    Book.SelectBoss(idxOf("Ancient of Decay"))
    eq(Book.ModelShown(), 250076, "model window: Ancient of Decay")
    eq(_G.sado_AtlasModel.title:GetText(), "Ancient of Decay", "model window title")
    Book.SelectBoss(idxOf("Sylvestris Dusksong"))
    eq(Book.ModelShown(), 257638, "Sylvestris: her own model (npc from the WCL report)")
    -- every enemy side by side, each with its own abilities (the author 2026-12-12)
    local function tip(tile)
        local said, add = {}, GameTooltip.AddLine
        GameTooltip.AddLine = function(_, l) said[#said + 1] = l end
        tile.model:GetScript("OnEnter")(tile.model)
        GameTooltip.AddLine = add
        return table.concat(said, "\n")
    end
    Book.SelectBoss(idxOf("Council of Thorns"))
    local tiles = Book.ModelTiles()
    eq(#tiles, 5, "Council of Thorns: 4 members + Treant side by side, Elder Sendariel once")
    eq(tiles[1].name:GetText(), "Elder Sendariel", "boss tile named after the unit sharing its npc")
    eq(tiles[2].name:GetText(), "Lady Starsong", "second tile")
    -- each council member carries the spells it cast in the WCL log (the author 2026-12-12)
    local se, st, ba, ma = tip(tiles[1]), tip(tiles[2]), tip(tiles[3]), tip(tiles[4])
    ok(se:find("Hurricane", 1, true) and not se:find("Arcane Wrath", 1, true), "Sendariel: Hurricane, not Starsong's spells")
    ok(st:find("Arcane Wrath", 1, true) and st:find("Mass Insect Swarm", 1, true) and not st:find("Hurricane", 1, true), "Starsong: her spells")
    ok(ba:find("Maul", 1, true) and ba:find("Rip", 1, true) and not ba:find("Sunfire", 1, true), "Baelin: feral spells")
    ok(ma:find("Tranquility", 1, true) and ma:find("Sunfire", 1, true) and not ma:find("Maul", 1, true), "Mave: her spells")
    ok(tip(tiles[5]):find("Savage Guidance", 1, true), "Treant: the Guidance buffs")
    Book.SelectBoss(idxOf("Bandalar"))
    tiles = Book.ModelTiles()
    eq(#tiles, 2, "Bandalar + Treant")
    local t1 = tip(tiles[1])
    ok(t1:find("Wild Slash", 1, true) and t1:find("Force of Nature", 1, true), "Bandalar's abilities on his model")
    ok(tip(tiles[2]):find("No ability known", 1, true), "Treant: no ability of its own")
    Book.SelectBoss(idxOf("Time-Lost Battalion"))
    tiles = Book.ModelTiles()
    local names = {}
    for i, t in ipairs(tiles) do names[i] = t.name:GetText() end
    eq(table.concat(names, ","), "Vaelorian,Basaltus,Astraea,Huntress,Archer,Dryad,Druid of the Claw,Treant Sapling,Arcane Bloom Stalker,Boulder",
       "Battalion enemies (WCL report)")
    local v, bz, as = tip(tiles[1]), tip(tiles[2]), tip(tiles[3])
    ok(v:find("Chaotic Attack", 1, true) and not v:find("Boulder Toss", 1, true), "Vaelorian: only his abilities")
    ok(bz:find("Boulder Toss", 1, true) and not bz:find("Chaotic Attack", 1, true), "Basaltus: only his abilities")
    ok(as:find("Prismatic Aegis", 1, true), "Astraea: her abilities, even without model")
    ok(not tiles[3].none:IsShown(), "Astraea has her model now (npc 261790)")
    ok(tip(tiles[6]):find("Poison Spear", 1, true), "Dryad: Poison Spear")
    ok(tip(tiles[5]):find("Time-Lost Arrow", 1, true), "Archer: Time-Lost Arrow")
    -- creature types beside each model (the author 2026-12-12)
    ok(tiles[1].types:GetText():find(NS.TypeIcon(7), 1, true) and not tiles[1].types:GetText():find(NS.TypeIcon(5), 1, true),
       "Vaelorian: Humanoid only (not the Battalion's Giant)")
    ok(tiles[2].types:GetText():find(NS.TypeIcon(5), 1, true), "Basaltus: Giant")
    ok(tiles[3].types:GetText():find(NS.TypeIcon(2), 1, true), "Astraea: Dragonkin")
    ok(v:find("Humanoid", 1, true), "type name in the abilities tooltip")
    ok(not v:find("Sources", 1, true), "no sources in the abilities tooltip")
    Book.SelectBoss(idxOf("Nythus the Dreambound"))
    tiles = Book.ModelTiles()
    ok(tiles[2].none:IsShown() and not tiles[1].none:IsShown(), "no-model text only where there is no npc")
    -- every ability lands on exactly one enemy, for every open raid boss
    for _, key in ipairs({ "hyjal-summit", "the-barrow-deeps", "onyxias-lair" }) do
        local inst = NS.Core.Instance(key)
        for i, b in ipairs(inst.bosses) do
            local x = NS.Data.BOSS_EXTRA[b.name]
            local got = 0
            for _, u in ipairs(Book.ModelUnits(inst, i)) do got = got + #u.abil end
            eq(got, x and #x.abil or 0, "all abilities placed: " .. b.name)
        end
    end
    Book.SelectBoss(idxOf("Elder Tangleclaw") or 1)
    Book.SelectBoss(idxOf("The Wild King"))
    eq(Book.ModelShown(), 250079, "model window: The Wild King (Valdrus Blackthorne)")
    _G.sado_AtlasModel.close:Click()
    eq(Book.ModelShown(), nil, "model window closed")
    ok(NS.DB.hideModel, "closed state saved")
    Book.ToggleModel()
    eq(Book.ModelShown(), 250079, "3D button brings it back")
    Book.ShowTab("dungeons"); Book.ShowTab("raids")
    eq(Book.ModelShown(), nil, "model hidden on the cards page")
    Book.OpenInstance(hy.key)
end
Book.ShowTab("dungeons")
local dk = Book.CardKeys()
ok(#dk >= 20, "dungeon cards")
do
    local prev = 0
    for _, k in ipairs(dk) do
        local lv = Core.Instance(k).levels[1] or 0
        ok(lv >= prev, "dungeon cards sorted by level: " .. k); prev = lv
    end
end
Book.ShowTab("items")
eq(Book.Mode(), "items", "items tab")
ok(itemTab.shown and not zTab.shown, "items table shown")
Book.Toggle()

-- situational items: data, lists, boss sheet
ok(#D.ITEMS > 100, "items data loaded")
local function find(list, id) for _, x in ipairs(list) do if (x.item or x).id == id then return true end end return false end
local function byId(id) for _, x in ipairs(D.ITEMS) do if x.id == id then return x end end end
ok(byId(278211) and byId(278211).biomes[1] == "forest", "Grovewalker Treads: forest")
ok(byId(13209) and byId(13209).types[1] == 6, "Seal of the Dawn: undead")
ok(byId(10455) and byId(10455).fam[1] == "Trolls", "Chained Essence of Eranikus: Trolls")
ok(byId(280032) and byId(280032).fam[1] == "Dinosaurs", "Bolt's Charged Eyeball: Dinosaurs")
ok(byId(249470) and byId(249470).biomes[1] == "volcanic", "Molten Heart: volcanic")
local snowyItems = Core.ItemList("biome", "snowy")
ok(#snowyItems >= 5 and find(snowyItems, 278316), "snowy items (Froststride Sabatons)")
for _, e in ipairs(snowyItems) do local okb = false; for _, b in ipairs(e.item.biomes) do if b == "snowy" then okb = true end end; ok(okb, "snowy filter " .. e.item.id) end
local undeadItems = Core.ItemList("type", 6)
ok(find(undeadItems, 13209) and not find(undeadItems, 278211), "undead items")
local humanoid = Core.ItemList("type", 7)
local trollMaybe
for _, e in ipairs(humanoid) do if e.item.id == 10455 then trollMaybe = e.maybe end end
ok(trollMaybe, "Trolls item offered as maybe against humanoids")
do
    local seenMaybe, bad = false, false
    for _, e in ipairs(Core.ItemList("type", 3)) do
        if e.maybe then seenMaybe = true elseif seenMaybe then bad = true end
    end
    ok(not bad, "sure items before maybe items")
end
-- Bandalar (humanoid, Rootspire = zone biomes forest + mountainous)
local f = Core.ItemsFor({ 7 }, { "forest", "mountainous" })
ok(find(f.biome, 278211) and find(f.maybe, 10455), "items for a humanoid in a forest")
ok(not find(f.vsType, 13209), "no undead item against a humanoid")
-- the sheet of Gharalis (undead, Undergrove)
local ghar
for i, b in ipairs(hy.bosses) do if b.name == "Gharalis the Abyssal" then ghar = i end end
local sheet = Book.BossSheet(hy, ghar)
local st = rowsText(sheet)
ok(st:find("Gharalis", 1, true) and st:find(L.TYPES[6], 1, true), "sheet: name and type")
ok(st:find("The Undergrove", 1, true), "sheet: wing")
local nItems = 0
for _, r in ipairs(sheet) do if r.item then nItems = nItems + 1 end end
ok(nItems > 10, "sheet lists items (" .. nItems .. ")")
local sawSeal
for _, r in ipairs(sheet) do if r.item == 13209 then sawSeal = true end end
ok(sawSeal, "Seal of the Dawn against an undead boss")
-- an item the data cannot name: the game names it, or "loading"
local nameless
for _, x in ipairs(D.ITEMS) do if not x.name then nameless = x end end
ok(nameless, "some items have no name in the data")
ok(Book.ItemRows("biome", nil) and Core.ItemName(nameless) == nil, "unnamed until the game knows it")
W.itemInfo[nameless.id] = { "Test Name", "|Hitem:" .. nameless.id .. "|h[Test Name]|h", 4 }
eq(Core.ItemName(nameless), "Test Name", "name from the game")
eq(Core.ItemQuality(nameless), 4, "quality from the game")
-- item rows: tooltip and shift-click link
Book.Toggle(); Book.ShowTab("items")
local line1 = itemTab.lines[1]
ok(line1.row and line1.row.item, "item row rendered")
line1:GetScript("OnEnter")(line1)
W.itemInfo[line1.row.item] = W.itemInfo[line1.row.item] or { "X", "|Hitem:1|h[X]|h", 2 }
W.modified = true; line1:Click(); W.modified = false
eq(#W.inserted, 1, "shift-click links the item")
Book.SetItemMode("type"); Book.SetItemFilter(6)
eq(select(2, Book.ItemState()), 6, "type filter")
for _, r in ipairs(itemTab.rows) do
    local x = byId(r.item); local okt = false
    for _, t in ipairs(x.types) do if t == 6 then okt = true end end
    if not okt then for _, fm in ipairs(x.fam) do if D.FAMILY_PARENT[fm] == 6 then okt = true end end end
    ok(okt, "type filter row " .. r.item)
end
Book.SetItemFilter(6); eq(select(2, Book.ItemState()), nil, "click again clears the filter")
fire("GET_ITEM_INFO_RECEIVED", 1, true)
Book.Toggle()
-- media
for _, inst in ipairs(D.INSTANCES) do
    if inst.kind == "raid" then ok(inst.size and inst.size >= 10, "raid size for " .. inst.key) end
    local tex, c = NS.InstanceImage(inst.key)
    ok((type(tex) == "string" or type(tex) == "number") and #c == 4, "picture for " .. inst.key)
    if inst.forever then ok(D.MEDIA[inst.key], "own picture (not the generic Grim Batol one) for " .. inst.key) end
end

-- icons and the picker
eq(NS.TypeIcon(1), "Interface\\Icons\\Ability_Tracking", "beast = hunter Track Beasts icon")
eq(NS.TypeIcon(7), "Interface\\Icons\\Spell_Holy_PrayerOfHealing", "humanoid = Track Humanoids icon")
eq(NS.TypeIcon(nil), "Interface\\Icons\\INV_Misc_QuestionMark", "unknown type icon")
for _, b in ipairs(D.BIOMES) do ok(NS.BiomeIcon(b), "icon for biome " .. b) end
for _, id in ipairs({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 15 }) do ok(NS.ICON_CANDIDATES.type[id], "icon for type " .. id) end
ok(NS.IconTag("x", 12) == "|Tx:12|t", "icon tag")
local slash0 = SlashCmdList.SADOATLAS
slash0("icons"); ok(NS.IconPickerShown(), "/satlas icons opens the picker")
local picked
for _, btn in ipairs(NS.__pickerButtons and NS.__pickerButtons() or {}) do
    if btn.kind == "type" and btn.key == 1 and btn.idx == 2 then picked = btn end
end
ok(picked, "picker has the beast candidates")
if picked then
    picked:Click()
    eq(NS.DB.icons.type[1], 2, "choice saved")
    eq(NS.TypeIcon(1), "Interface\\Icons\\Ability_Hunter_BeastTaming", "choice used")
    ok(picked.sel:IsShown(), "choice highlighted")
    NS.DB.icons.type[1] = nil
end
slash0("icons"); ok(not NS.IconPickerShown(), "picker closes")

-- minimap button and slash
local mini = NS.mini
local shown = box:IsShown()
mini:Click("RightButton")
eq(box:IsShown(), not shown, "right click toggles the box")
mini:Click("RightButton")
mini:Click("LeftButton")
ok(Book.IsShown(), "left click opens the atlas")
mini:Click("LeftButton")
mini:GetScript("OnDragStart")(mini)
mini:GetScript("OnUpdate")(mini)
ok(NS.DB.minimap.angle ~= 200, "drag moves the minimap button")
mini:GetScript("OnDragStop")(mini)
local slash = SlashCmdList.SADOATLAS
do -- /satlas target runs without error and says what the reminder thinks
    local okc, err = pcall(slash, "target"); ok(okc, "slash target: " .. tostring(err))
end
slash("lock"); ok(NS.DB.box.locked, "lock")
slash("lock"); ok(not NS.DB.box.locked, "unlock")
slash("minimap"); ok(not mini:IsShown(), "minimap hidden")
slash("minimap"); ok(mini:IsShown(), "minimap shown")
slash("box"); ok(not box:IsShown(), "box hidden")
slash("box"); ok(box:IsShown(), "box shown")
W.prints = {}
slash("learned"); ok(#W.prints >= 2, "learned lists encounters and npcs")
slash("reset"); eq(NS.DB.minimap.angle, 200, "reset")
W.prints = {}
slash("help"); ok(W.prints[1] and W.prints[1]:find("/satlas", 1, true), "help")
slash(""); ok(Book.IsShown(), "/satlas opens the atlas")
box:Click(); ok(not Book.IsShown(), "click on the box toggles the atlas")
-- box drag saves the position
box:GetScript("OnDragStart")(box)
box:SetPoint("CENTER", UIParent, "CENTER", 10, 20)
box._points = { { "CENTER", UIParent, "CENTER", 10, 20 } }
box:GetScript("OnDragStop")(box)
eq(NS.DB.box.point, "CENTER", "box position saved")


-- item origins (D.SOURCES + Origins)
do
    local O = NS.Origins
    local function texts(id) local t = {}; for i, l in ipairs(O.Lines(id)) do t[i] = l[1] end; return t end
    local function has(t, s) for _, x in ipairs(t) do if x:find(s, 1, true) then return true end end return false end
    local itemIds = {}
    for _, it in ipairs(D.ITEMS) do itemIds[it.id] = true end
    local nsrc = 0
    for id, s in pairs(D.SOURCES) do
        nsrc = nsrc + 1
        ok(itemIds[id], "source for a listed item " .. id)
        eq(s.n, #s.list, "source count " .. id)
        for _, e in ipairs(s.list) do ok(e.type, "source type " .. id) end
        local lines = O.Lines(id)
        ok(#lines >= 2, "origin lines for " .. id)
    end
    ok(nsrc >= 100, "most items have an origin (" .. nsrc .. ")")
    -- world drop: only that line
    local t = texts(11302)
    eq(#t, 2, "world drop: title + one line"); ok(has(t, "World drop") and has(t, "46-63"), "world drop levels")
    -- drop with zone and chance, web mark
    t = texts(278211); ok(has(t, "Drop: Bandalar (Hyjal Summit) 6.4% ~"), "web drop line: " .. (t[2] or ""))
    -- quest chain: not started, then step, in the log, done
    W.done, W.log = {}, {}
    t = texts(744); ok(has(t, "Quest: Sweet Amber - Grimbooze Thunderbrew (Westfall)"), "quest line")
    ok(has(t, "Step 1/5: Sweet Amber"), "chain first step")
    W.done[48], W.done[49] = true, true
    t = texts(744); ok(has(t, "Step 3/5"), "chain step 3/5")
    W.log[50] = { { text = "Sweet Amber: 0/1" } }
    t = texts(744); ok(has(t, "Step 3/5: Sweet Amber - in your log: Sweet Amber: 0/1"), "step in the log with objectives")
    for _, q in ipairs({ 48, 49, 50, 51, 53 }) do W.done[q] = true end
    t = texts(744); ok(has(t, "Done"), "quest done")
    W.done, W.log = {}, {}
    -- single quest started from an item
    t = texts(19287); ok(has(t, "starts from Warlords Deck"), "quest from an item"); ok(has(t, "Not started"), "not started")
    -- faction filter: Alliance sees its vendor only
    W.side = "Alliance"; t = texts(21565)
    ok(has(t, "Illiyana Moonblaze") and not has(t, "Kelm Hargunth"), "Alliance vendor only")
    ok(has(t, "Requires Silverwing Sentinels Friendly"), "vendor reputation")
    W.side = "Horde"; t = texts(21565); ok(has(t, "Kelm Hargunth") and not has(t, "Illiyana"), "Horde vendor only")
    W.side = "Alliance"
    -- 3 best then "and N more"
    t = texts(9224); ok(has(t, "and 7 more"), "and N more (" .. (t[#t] or "") .. ")")
    ok(has(t, "Craft: Alchemy (250)"), "craft line")
    -- combine, summon
    t = texts(9372); ok(has(t, "Combine: Jang'thraze the Protector + Sang'thraze the Deflector"), "combine")
    ok(has(t, "Chief Ukorz Sandscalp (Zul'Farrak)"), "combine part source")
    t = texts(8708); ok(has(t, "Summoned by: Signet of Expertise") and has(t, "Expert Blacksmith!"), "summon + quest")
    -- unknown
    t = texts(278223); ok(has(t, "Origin unknown"), "unknown origin")
    -- tooltip of an item row
    local added = {}
    GameTooltip.AddLine = function(_, s) added[#added + 1] = s end
    O.AddTo(GameTooltip, 278211)
    ok(has(added, "Origin") and has(added, "Bandalar"), "tooltip gets the origin")
    GameTooltip.AddLine = nil
    -- French
    NS.SetLocale("frFR"); t = texts(278211); ok(has(t, "Butin : Bandalar"), "French origin"); NS.SetLocale("enUS")
end

-- item reminders + profiles (EXPERIMENTAL)
do
    local R, UI, P = NS.Reminder, NS.ReminderUI, NS.Profiles
    ok(UI.WizardShown(), "wizard shown at first login")
    local wiz = UI.Wizard()
    eq(NS.CharDB.reminder.raidBoss, true, "raid bosses on by default")
    eq(NS.CharDB.reminder.dungeonBoss, false, "dungeon bosses off by default")
    eq(NS.CharDB.reminder.dungeonTrash, false, "dungeon trash off by default")
    eq(NS.CharDB.reminder.worldBoss, false, "world bosses off by default")
    eq(NS.CharDB.reminder.worldTrash, false, "world trash off by default")
    eq(NS.CharDB.reminder.raidTrash, false, "raid trash off by default")
    eq(NS.CharDB.reminder.raidBiome, true, "raid biome on by default")
    eq(NS.CharDB.reminder.dungeonBiome, false, "dungeon biome off by default")
    eq(NS.CharDB.reminder.worldBiome, true, "world biome on by default")
    ok(NS.CharDB.reminder.putBackRaid and not NS.CharDB.reminder.putBackDungeon and not NS.CharDB.reminder.putBackWorld,
       "put back: raid on, dungeon and world off (the author 1.8.1)")
    eq(NS.CharDB.reminder.dungeonTrashElite, true, "only elite on by default (dungeon trash)")
    eq(NS.CharDB.reminder.worldTrashElite, true, "only elite on by default (world trash)")
    do
        local n = 0
        for _, tl in ipairs(wiz.checks) do if tl.elite then n = n + 1 end end
        eq(n, 2, "two tiles have an Only elite box")
        for _, tl in ipairs(wiz.checks) do
            if tl.key == "worldTrash" then
                tl.elite:SetChecked(false); tl.elite:GetScript("OnClick")(tl.elite)
                eq(NS.CharDB.reminder.worldTrashElite, false, "only elite box writes the profile")
                tl.elite:SetChecked(true); tl.elite:GetScript("OnClick")(tl.elite)
            end
        end
    end
    eq(#wiz.checks, 11, "wizard: 9 grid cells + Maybe + Consumables")
    eq(#wiz.putBackBoxes, 3, "put back: one box per place")
    for _, t in ipairs(wiz.checks) do
        GameTooltip._lines = nil
        local fn = t:GetScript("OnEnter")
        ok(fn ~= nil, "wizard tile has a tooltip: " .. tostring(t.key or (t.opt and t.opt[1])))
    end
    do
        local cons = wiz.checks[11]
        local said = {}
        local add = GameTooltip.AddLine
        GameTooltip.AddLine = function(_, l) said[#said + 1] = l end
        cons:GetScript("OnEnter")(cons)
        GameTooltip.AddLine = add
        ok(said[2] and said[2]:find("Potion of Demon Slaying", 1, true), "consumables tip: Demon Slaying example")
        said = {}
        GameTooltip.AddLine = function(_, l) said[#said + 1] = l end
        wiz.checks[10]:GetScript("OnEnter")(wiz.checks[10])
        GameTooltip.AddLine = add
        ok(said[2] and said[2]:find("trolls", 1, true), "maybe tip: sub-types")
    end
    for _, tl in ipairs(wiz.checks) do
        if tl.key == "maybe" or tl.key == "consumables" then ok(tl.desc:GetText() ~= "", "tile has a description: " .. tl.key)
        else ok(tl:GetScript("OnEnter") ~= nil, "grid cell has a tooltip: " .. tl.key) end
    end
    for _, cb in ipairs(wiz.putBackBoxes) do
        if cb.key == "putBackWorld" then
            cb:SetChecked(true); cb:GetScript("OnClick")(cb)
            eq(NS.CharDB.reminder.putBackWorld, true, "put back world box writes the profile")
            cb:SetChecked(false); cb:GetScript("OnClick")(cb)
        end
    end
    ok(wiz.feedback:GetText():find("_sad0", 1, true), "wizard: feedback Discord")
    wiz.done:Click()
    ok(not UI.WizardShown() and NS.CharDB.reminder.wizardDone, "wizard done")
    -- profiles
    eq(P.Current(), "Warrior - Sado", "default profile = Class - Name")
    ok(P.Set("Raid"), "new profile"); eq(P.Current(), "Raid", "profile chosen")
    eq(NS.CharDB.reminder.wizardDone, false, "a new profile starts from defaults")
    NS.CharDB.reminder.worldTrash = true
    ok(P.Set("Warrior - Sado"), "back to own profile"); eq(NS.CharDB.reminder.worldTrash, false, "profiles are separate")
    ok(P.CopyFrom("Raid"), "copy from"); eq(NS.CharDB.reminder.worldTrash, true, "copied")
    P.Reset(); eq(NS.CharDB.reminder.worldTrash, false, "reset")
    NS.DB.profileKeys["Alt - Forever"] = "Raid"
    eq(P.Users("Raid"), 1, "a profile used by another character")
    ok(not P.Delete("Warrior - Sado"), "cannot delete the active profile")
    ok(P.Delete("Raid"), "delete"); eq(NS.DB.profileKeys["Alt - Forever"], nil, "its users go back to their default")
    -- 1.4.0 default name "Name - Realm" is renamed once
    do
        local saved = NS.DB.profiles["Warrior - Sado"]
        NS.DB.profiles["Warrior - Sado"] = nil
        NS.DB.profiles["Sado - Forever"] = saved
        NS.DB.profileKeys["Sado - Forever"] = "Sado - Forever"
        P.Init()
        ok(NS.DB.profiles["Sado - Forever"] == nil and NS.DB.profiles["Warrior - Sado"] == saved and P.Current() == "Warrior - Sado",
           "old default profile renamed to Class - Name")
    end
    NS.CharDB.reminder.wizardDone = true
    -- wizard checkboxes write the profile
    UI.ShowWizard()
    for _, cb in ipairs(wiz.checks) do if cb.key == "worldTrash" then cb:Click() end end
    eq(NS.CharDB.reminder.worldTrash, true, "wizard tile turns the option on")
    for _, cb in ipairs(wiz.checks) do if cb.key == "worldTrash" then ok(cb:GetChecked() and cb.mark:IsShown(), "tile checked look"); cb:Click() end end
    eq(NS.CharDB.reminder.worldTrash, false, "wizard tile turns it off again")
    -- settings saved before 1.7.0 are migrated
    do
        -- the author 2026-12-12: no carry-over, older settings become the defaults (reminders stay off if they were off)
        local s = { world = true, biome = true, dungeonTrash = true, wizardDone = true }
        NS.Reminder.Migrate(s)
        ok(s.v == 3 and s.world == nil and s.biome == nil and s.dungeonTrash == false and s.raidBoss == true
           and s.wizardDone == false, "old settings -> defaults, wizard shown again")
        local s2 = { enabled = false, world = true }
        NS.Reminder.Migrate(s2)
        eq(s2.enabled, false, "reminders turned off stay off")
        local s3 = { v = 3, raidBoss = false }
        NS.Reminder.Migrate(s3)
        eq(s3.raidBoss, false, "current settings untouched")
        local s4 = { v = 2, raidBoss = false, putBackDungeon = true, worldTrash = true, wizardDone = true }
        NS.Reminder.Migrate(s4)
        ok(s4.v == 3 and s4.putBackDungeon == false and s4.raidBoss == false and s4.worldTrash == true
           and s4.wizardDone == true, "1.8.0 settings kept, only dungeon put back unchecked")
    end
    wiz.done:Click()

    -- raid boss: Kathris the Haunted (Undead) in Hyjal; bags: Seal of the Dawn (trinket), Wraith Scythe (1H),
    -- Stratholme Holy Water (use), Potion of Demon Slaying (demons, not shown)
    W.zone, W.sub, W.map, W.itype = "Hyjal Summit", "The Undergrove", 2981, "raid"
    fire("ZONE_CHANGED")
    W.bags = { [13209] = 1, [11920] = 1, [13180] = 5, [9224] = 2 }
    W.loc = { [13209] = "INVTYPE_TRINKET", [11920] = "INVTYPE_WEAPON" }
    W.use = { [13180] = true, [9224] = true }
    W.equipped = { [13] = 1001, [14] = 1002, [16] = 1003, [17] = 1004 }
    W.equipCalls = {}
    W.units.target = { typeName = "Undead", typeId = 6, classif = "elite", name = "Kathris the Haunted",
                       guid = "Creature-0-1-2981-1-250999-0001", level = -1 }
    fire("PLAYER_TARGET_CHANGED")
    ok(UI.IsShown(), "popup on the raid boss")
    ok(not UI.Frame().never:IsShown(), "boss popup: no Never here")
    local ctx, sel, rows = UI.State()
    eq(ctx.key, "hyjal-summit:Kathris the Haunted", "boss key")
    eq(ctx.fams and ctx.fams[1], "Ghost / banshee", "target context carries the boss families")
    eq(ctx.scope, "raidBoss", "raid boss scope")
    local ids = {}
    for _, c in ipairs(ctx.cands) do ids[#ids + 1] = c.item.id end
    eq(table.concat(ids, ","), "11920,13180,13209", "candidates: undead items in the bags, not the demon potion")
    local byItem = {}
    for _, r in ipairs(rows) do if r.cand then byItem[r.cand.item.id] = r end end
    ok(byItem[13180].use:IsShown() and byItem[13180].use:GetAttribute("item") == "item:13180", "Use button for the holy water")
    eq(#byItem[13209].cand.slots, 2, "trinket: two slots")
    eq(byItem[13209].why:GetText(), "Works vs |T" .. NS.TypeIcon(6) .. ":14|t", "row: Works vs <type icon>")
    -- trinket instead of slot 14, scythe: click on the icon = first free slot (16)
    byItem[13209].slotBtns[2]:Click()
    eq(sel[14], 13209, "trinket instead of slot 14")
    byItem[13209].slotBtns[1]:Click()
    ok(sel[13] == 13209 and sel[14] == nil, "one copy: same item moves to the other slot (OR)")
    byItem[11920].btn:Click()
    ok(sel[16] == 11920 and sel[13] == 13209, "different slots: both (AND)")
    UI.Frame().equip:Click()
    ok(not UI.IsShown(), "popup closes after equip")
    eq(W.equipped[13], 13209, "trinket equipped"); eq(W.equipped[16], 11920, "weapon equipped")
    -- same target again: no second popup this try
    fire("PLAYER_TARGET_CHANGED"); ok(not UI.IsShown(), "no second popup on the same try")
    -- pull, then wipe: put back popup after the encounter, out of combat
    W.combat = true; fire("PLAYER_REGEN_DISABLED")
    fire("ENCOUNTER_END", 3346, "Kathris the Haunted", 16, 20, 0)
    ok(not UI.PutBackShown(), "no put back in combat")
    W.combat = false; fire("PLAYER_REGEN_ENABLED")
    ok(UI.PutBackShown(), "put back popup after the wipe")
    eq(#UI.PutBackList(), 2, "two items to put back")
    W.equipCalls = {}
    local back = _G.sado_AtlasPutBack
    back.yes:Click()
    eq(W.equipped[13], 1001, "old trinket back"); eq(W.equipped[16], 1003, "old weapon back")
    -- next try: popup again; skip this try, then skip this boss for good
    W.units.target = nil; fire("PLAYER_TARGET_CHANGED")
    W.units.target = { typeName = "Undead", typeId = 6, name = "Kathris the Haunted", guid = "Creature-0-1-2981-1-250999-0001", level = -1 }
    fire("PLAYER_TARGET_CHANGED"); ok(UI.IsShown(), "popup again on a new try")
    UI.Frame().skipTry:Click(); ok(not UI.IsShown(), "skip this try")
    fire("PLAYER_TARGET_CHANGED"); ok(not UI.IsShown(), "skipped for this try")
    W.combat = true; fire("PLAYER_REGEN_DISABLED"); W.combat = false; fire("PLAYER_REGEN_ENABLED")
    ok(UI.IsShown(), "after a pull the reminder comes back")
    UI.Frame().skipBoss:Click()
    ok(not R.IsTracked("boss", "hyjal-summit:Kathris the Haunted"), "skip this boss: untracked for good")
    W.combat = true; fire("PLAYER_REGEN_DISABLED"); W.combat = false; fire("PLAYER_REGEN_ENABLED")
    ok(not UI.IsShown(), "skipped boss stays quiet")
    R.SetTracked("boss", "hyjal-summit:Kathris the Haunted", true)
    -- untracked item is left out
    R.SetTracked("item", 11920, false)
    local c2 = R.Candidates({ 6 }, {})
    for _, c in ipairs(c2) do ok(c.item.id ~= 11920, "untracked item left out") end
    R.SetTracked("item", 11920, true)
    -- confirmed family: Prism of Duality (Elves) is a sure candidate against the Council
    W.bags[278304] = 1; W.loc[278304] = "INVTYPE_TRINKET"
    do
        local f
        for _, c in ipairs(R.Candidates({ 7 }, {}, { "Elves" })) do if c.item.id == 278304 then f = c end end
        ok(f and f.reason == "family" and f.match[1] == "Elves", "family candidate")
        local m
        for _, c in ipairs(R.Candidates({ 7 }, {}, nil)) do if c.item.id == 278304 then m = c end end
        ok(m and m.reason == "maybe", "same item is only maybe without a confirmed family")
    end
    W.bags[278304] = nil
    -- in combat: nothing
    W.combat = true
    local cx, why = R.CheckTarget("target"); ok(cx == nil and why == "combat", "never in combat")
    W.combat = false
    do -- every unit of a multi-unit raid boss is the boss; a known boss counts while still friendly
        local keep = W.units.target
        W.units.target = { typeName = "Humanoid", typeId = 7, name = "Lady Starsong", guid = "Creature-0-1-2981-1-250083-0001", level = -1 }
        local x = R.TargetContext("target")
        ok(x and x.boss and x.boss.name == "Council of Thorns" and x.scope == "raidBoss", "Council member -> Council of Thorns")
        W.units.target = { typeName = "Giant", typeId = 5, name = "Basaltus", guid = "Creature-0-1-2981-1-250080-0001", level = -1, friendly = true }
        x = R.TargetContext("target")
        ok(x and x.boss and x.boss.name == "Time-Lost Battalion", "friendly Basaltus -> Time-Lost Battalion")
        W.units.target = { typeName = "SECRET", typeId = "SECRET_ID", name = "Basaltus", guid = "Creature-0-1-2981-1-250080-0001", level = -1 }
        x = R.TargetContext("target")
        ok(x and #x.types > 0, "raid boss types come from the data, even when the game hides the type")
        do -- GUID, name and level secret (seen in Dire Maul, 2026-12-13): no error, the boss is just not recognized
            local g = "Creature-0-1-2981-1-250080-0002"
            W.secret[g], W.secret["Basaltus?"], W.secret[-2] = true, true, true
            local keep2 = W.units.target
            W.units.target = { typeName = "SECRET", typeId = "SECRET_ID", name = "Basaltus?", guid = g, level = -2, classif = "elite" }
            local okc, res = pcall(R.TargetContext, "target"); ok(okc, "secret GUID: no error " .. tostring(res))
            eq(Core.NpcFromGUID(g), nil, "secret GUID -> no npc id")
            local oke, ex2 = pcall(R.Explain, "target")
            ok(oke and tostring(ex2):find("GUID hidden", 1, true), "explain says the GUID is hidden: " .. tostring(ex2))
            local okt = pcall(SlashCmdList.SADOATLAS, "target"); ok(okt, "slash target with a secret GUID")
            W.units.target = keep2
        end
        local ex = R.Explain("target")
        ok(ex:find("boss Time-Lost Battalion", 1, true) and ex:find("raidBoss", 1, true), "explain: " .. ex)
        ok(not R.state.shown["hyjal-summit:Time-Lost Battalion"], "explain shows and remembers nothing")
        W.units.target = { typeName = "Undead", typeId = 6, name = "Ghoul", guid = "Creature-0-1-2981-1-1-0001", level = 60, friendly = true }
        eq(R.TargetContext("target"), nil, "friendly unknown unit: nothing")
        W.units.target = keep
    end
    -- trash in a raid: nothing; dungeon boss off by default, on with the option
    W.units.target = { typeName = "Undead", typeId = 6, name = "Ghoul", guid = "Creature-0-1-2981-1-1-0001", level = 60 }
    cx, why = R.CheckTarget("target"); eq(why, "scope", "raid trash: off by default")
    W.itype, W.map = "party", 429
    W.units.target = { typeName = "Undead", typeId = 6, name = "Magister Kalendris", guid = "Creature-0-1-429-1-11487-0001", level = 62, classif = "elite" }
    W.zone = "Dire Maul"; fire("ZONE_CHANGED")
    cx, why = R.CheckTarget("target"); eq(why, "scope", "dungeon boss off by default")
    NS.CharDB.reminder.dungeonBoss = true
    R.state.shown, R.state.skipTry = {}, {}
    cx, why = R.CheckTarget("target"); ok(cx and cx.scope == "dungeonBoss", "dungeon boss with the option " .. tostring(why))
    NS.CharDB.reminder.dungeonBoss = false
    -- one-hand weapon without dual wield: one slot
    W.dual = false; eq(#R.SlotsFor("INVTYPE_WEAPON"), 1, "no dual wield: main hand only"); W.dual = true
    -- biome reminder when entering a snowy wing of a raid
    W.itype, W.map, W.zone, W.sub = "raid", 2981, "Hyjal Summit", "Southern Peaks"
    W.units.target = nil
    W.bags[249469] = 1; W.loc[249469] = "INVTYPE_TRINKET"
    UI.Hide()
    fire("ZONE_CHANGED")
    ctx = UI.State()
    ok(UI.IsShown() and ctx.isBiome and ctx.cands[1].item.id == 249469, "biome popup: Frozen Heart in a snowy wing")
    ok(not UI.Frame().skipBoss:IsShown(), "biome popup has no skip boss")
    ok(UI.Frame().sub:GetText():find(NS.BiomeIcon("snowy"), 1, true), "biome subtitle: icon next to the name")
    local _, _, brows = UI.State()
    eq(brows[1].why:GetText(), "Works in |T" .. NS.BiomeIcon("snowy") .. ":14|t", "row: Works in <biome icon>")
    ok(UI.Frame().never:IsShown(), "biome popup: Never here button")
    ok(not UI.Frame().never:IsShown() == false, "never here shown")
    UI.Frame().never:Click()
    ok(not UI.IsShown(), "never here closes")
    eq(#R.MutedZones(), 1, "zone muted")
    R.state.biomeKey = nil
    fire("ZONE_CHANGED"); ok(not UI.IsShown(), "muted zone stays quiet")
    UI.ShowWizard()
    local wz = UI.Wizard()
    ok(wz.muted:GetText():find("1", 1, true), "options list the muted zone")
    wz.muted:Click()
    local mb = UI.Menu().btns[1]; mb:Click()
    eq(#R.MutedZones(), 0, "re-enabled from the options")
    wz.done:Click()
    R.state.biomeKey = nil
    fire("ZONE_CHANGED"); ok(UI.IsShown(), "reminder back after re-enabling")
    UI.Frame().skipTry:Click()
    fire("ZONE_CHANGED"); ok(not UI.IsShown(), "same biome: once")
    -- a biome popup goes away when we move to other biomes (Stormwind -> Stockade)
    W.itype, W.map, W.zone, W.sub = "raid", 2981, "Hyjal Summit", "Southern Peaks"
    R.state.biomeKey, R.state.skipTry = nil, {}
    fire("ZONE_CHANGED"); ok(UI.IsShown(), "biome popup in the snowy wing")
    W.sub = "The Undergrove"; fire("ZONE_CHANGED")
    ok(not UI.IsShown() or UI.State().key ~= R.BiomeKey({ "forest", "mountainous", "snowy" }), "old biome popup gone")
    UI.Hide()
    W.itype, W.map, W.zone, W.sub = "none", 0, "Nowhere", ""
    fire("ZONE_CHANGED")
    -- instance whose zone text is not the area name: Stockade
    W.itype, W.map, W.zone, W.sub = "party", 34, "Stormwind Stockade", "Stormwind Stockade"
    fire("ZONE_CHANGED")
    eq(NS.here.zone, 717, "Stockade resolved by its map")
    ok(NS.box.line2:GetText():find(L.BIOMES.underground, 1, true), "Stockade biomes shown")
    ok(not NS.box.line1:GetText():find("Stockade - ", 1, true), "no doubled zone name: " .. NS.box.line1:GetText())
    W.itype, W.map, W.zone, W.sub = "none", 0, "Nowhere", ""
    fire("ZONE_CHANGED")
    -- slash
    slash("reminder"); eq(NS.CharDB.reminder.enabled, false, "/satlas reminder off")
    slash("reminder"); eq(NS.CharDB.reminder.enabled, true, "/satlas reminder on")
    slash("setup"); ok(UI.WizardShown(), "/satlas setup"); UI.Wizard().done:Click()
    -- atlas checkboxes
    Book.OpenInstance("hyjal-summit")
    local _, bossListT = Book.Tables()
    local found
    for _, line in ipairs(bossListT.lines) do
        if line.row and line.row.track and line.row.track.key == "hyjal-summit:Kathris the Haunted" then found = line end
    end
    ok(found and found.check:IsShown() and found.check:GetChecked(), "boss row has a checked box")
    found.check:SetChecked(false); found.check:GetScript("OnClick")(found.check)
    ok(not R.IsTracked("boss", "hyjal-summit:Kathris the Haunted"), "unchecking the box untracks the boss")
    found.check:SetChecked(true); found.check:GetScript("OnClick")(found.check)
    ok(R.IsTracked("boss", "hyjal-summit:Kathris the Haunted"), "checking it tracks again")
    Book.Toggle()
    -- header: every biome of the raid
    local bs = Book.InstanceBiomes(Core.Instance("the-barrow-deeps"))
    ok(#bs >= 5, "Barrow: all its biomes (" .. table.concat(bs, ",") .. ")")
    local txt = Book.InstanceBiomesText(Core.Instance("the-barrow-deeps"))
    for _, b in ipairs(bs) do ok(txt:find(L.BIOMES[b], 1, true) and txt:find(NS.BiomeIcon(b), 1, true), "header shows " .. b) end
end

do
    local db = { icons = { biome = { snowy = 3, desert = 1, swamp = 2 } } }
    NS.MigrateIcons(db)
    ok(db.icons.biome.snowy == nil and db.icons.biome.desert == 2 and db.icons.biome.swamp == 2 and db.iconsV == 2,
       "icon choices migrated (the author's choices are now the defaults)")
    eq(NS.BiomeIcon("snowy"), "Interface\\Icons\\Spell_Frost_ArcticWinds", "the author's snowy icon is the default")
end
-- reminder cost: API calls per event (guards against heavy scans; the author 2026-12-11)
do
    local R = NS.Reminder
    local E = NS.Env
    local counts, orig = {}, {}
    for k, f in pairs(E) do
        if type(f) == "function" then
            orig[k] = f
            E[k] = function(...) counts[k] = (counts[k] or 0) + 1; return f(...) end
        end
    end
    local function total() local n = 0; for _, v in pairs(counts) do n = n + v end; return n end
    local function run(label, fn, n)
        counts = {}
        local t0 = os.clock()
        for _ = 1, n do R.state.shown, R.state.skipTry = {}, {}; fn() end
        local dt = (os.clock() - t0) / n * 1000
        io.stdout:write(("BENCH %-34s %3d API calls, %.4f ms Lua per event\n"):format(label, total() / n, dt))
        local parts = {}
        for k, v in pairs(counts) do parts[#parts + 1] = k .. "=" .. (v / n) end
        table.sort(parts)
        io.stdout:write("      " .. table.concat(parts, " ") .. "\n")
        return total() / n
    end
    W.combat = false
    -- city, world off: target changes
    W.itype, W.map = "none", 0
    W.units.target = { typeName = "Humanoid", typeId = 7, name = "Guard", guid = "Creature-0-1-0-1-68-0001", level = 60, friendly = true }
    local c = run("target change, world off", function() R.CheckTarget("target") end, 2000)
    ok(c <= 2, "world off: at most 2 API calls per target change (" .. c .. ")")
    -- raid trash
    W.itype, W.map = "raid", 2981
    W.units.target = { typeName = "Undead", typeId = 6, name = "Ghoul", guid = "Creature-0-1-2981-1-1-0001", level = 60 }
    c = run("target change, raid trash", function() R.CheckTarget("target") end, 2000)
    ok(c <= 20, "raid trash: about 20 cheap API calls, no bag scan (" .. c .. ")"); eq(counts.GetItemCount, nil, "raid trash: bags never read")
    -- raid boss, full scan
    W.units.target = { typeName = "Undead", typeId = 6, name = "Kathris the Haunted", guid = "Creature-0-1-2981-1-250999-0001", level = -1 }
    W.bags = { [13209] = 1, [11920] = 1, [13180] = 5 }
    c = run("target change, raid boss (scan)", function() R.CheckTarget("target") end, 2000)
    ok(c <= 50, "boss scan: bounded (" .. c .. ")"); eq(counts.GetItemCount / 2000, 18, "bags read only for the 18 undead items, not all 131")
    -- zone change, world off
    NS.CharDB.reminder.worldBiome = false
    W.itype = "none"
    c = run("zone change, world off", function() R.CheckHere({ biomes = { "forest" } }) end, 2000)
    ok(c <= 2, "zone change world off (" .. c .. ")")
    for k, f in pairs(orig) do E[k] = f end
    W.itype, W.map, W.units.target = "none", 0, nil
end

-- race / family from the model file (experimental) and the pet family
do
    local trollFile
    for fid, idx in pairs(D.MODEL_FAMILY) do if D.MODEL_LABELS[idx] == "Trolls" then trollFile = fid; break end end
    ok(trollFile ~= nil, "a troll model in the table")
    eq(D.MODEL_LABELS[D.MODEL_FAMILY[122560]], "Trolls", "trollmale.m2 -> Trolls")
    eq(D.MODEL_LABELS[D.MODEL_FAMILY[118355]], "Dwarf", "dwarfmale.m2 -> Dwarf")
    W.units.target = { typeName = "Humanoid", typeId = 7, name = "Witherbark Troll", guid = "Creature-0-1-0-1-2552-0001", level = 40 }
    W.modelFile = 122560
    eq(table.concat(Core.UnitFamilies("target"), ","), "Trolls", "target family read from its model")
    do
        local pm, n = NS.probeModel, 0
        local orig = NS.OnTargetModel
        NS.OnTargetModel = function() n = n + 1; Core.UnitFamilies("target") end
        local f = pm:GetScript("OnModelLoaded")
        f(pm); f(pm)
        eq(n, 1, "model loaded: one refresh per unit, no loop")
        NS.OnTargetModel = orig
    end
    W.modelFile, W.petFamily = nil, "Wolf"
    W.units.target = { typeName = "Beast", typeId = 1, name = "Timber Wolf", guid = "Creature-0-1-0-1-69-0001", level = 5 }
    eq(table.concat(Core.UnitFamilies("target"), ","), "Wolves", "beast family from the pet family")
    W.petFamily = nil
    eq(#Core.UnitFamilies("target"), 0, "nothing known")
    -- world monster: a troll and Prism-like troll item -> sure family candidate
    local R = NS.Reminder
    NS.CharDB.reminder.worldTrash = true
    W.itype = "none"
    W.units.target = { typeName = "Humanoid", typeId = 7, name = "Witherbark Troll", guid = "Creature-0-1-0-1-2552-0001", level = 40 }
    W.modelFile = 122560
    W.bags[9372] = 1; W.loc[9372] = "INVTYPE_2HWEAPON"
    R.state.shown, R.state.skipTry = {}, {}
    eq(R.CheckTarget("target"), nil, "only elite: a normal troll is left out")
    W.units.target.classif = "elite"
    R.state.shown = {}
    local ctx = R.CheckTarget("target")
    local sul
    for _, c in ipairs(ctx and ctx.cands or {}) do if c.item.id == 9372 then sul = c end end
    ok(sul and sul.reason == "family" and sul.match[1] == "Trolls", "Sul'thraze sure against a troll (model)")
    NS.ReminderUI.Hide()
    W.bags[9372] = nil; W.modelFile = nil
    NS.CharDB.reminder.worldTrash = false
    -- world biome: off -> no popup outside instances; on -> popup
    W.bags[249469] = 1; W.loc[249469] = "INVTYPE_TRINKET"
    R.state.biomeKey, R.state.skipTry = nil, {}
    NS.CharDB.reminder.worldBiome = false
    ok(R.CheckHere({ biomes = { "snowy" } }) == nil, "world biome off: no popup")
    NS.CharDB.reminder.worldBiome = true
    R.state.biomeKey = nil
    local bc = R.CheckHere({ biomes = { "snowy" } })
    ok(bc and bc.cands[1].item.id == 249469, "world biome on: popup")
    NS.CharDB.reminder.worldBiome = false
    -- dungeons: biome follows the dungeon options
    W.itype = "party"
    R.state.biomeKey = nil
    ok(R.CheckHere({ biomes = { "snowy" } }) == nil, "dungeon options off: no biome popup")
    NS.CharDB.reminder.dungeonTrash = true
    R.state.biomeKey = nil
    ok(R.CheckHere({ biomes = { "snowy" } }) == nil, "dungeon trash alone: no biome popup")
    NS.CharDB.reminder.dungeonTrash = false
    NS.CharDB.reminder.dungeonBiome = true
    R.state.biomeKey = nil
    ok(R.CheckHere({ biomes = { "snowy" } }) ~= nil, "dungeon biome on: biome popup in dungeons")
    NS.CharDB.reminder.dungeonBiome = false
    W.itype, W.units.target = "none", nil
    W.bags[249469] = nil
end

-- put back: after a boss only, per place (the author 2026-12-12)
do
    local R = NS.Reminder
    W.combat = false
    W.bags[249469] = 1; W.loc[249469] = "INVTYPE_TRINKET"
    W.equipped[13] = 1001
    -- trash swap: never offered back
    R.state.swaps = nil
    R.Equip({ [13] = 249469 }, { place = "dungeon", isBoss = false, scope = "dungeonTrash" })
    R.OnCombatStart(); eq(R.OnCombatEnd(), nil, "no put back after trash")
    eq(R.state.swaps, nil, "trash swaps forgotten")
    -- world boss with put back world off (default): nothing
    W.equipped[13] = 1001; W.bags[249469] = 1
    R.Equip({ [13] = 249469 }, { place = "world", isBoss = true, scope = "worldBoss" })
    R.OnCombatStart(); eq(R.OnCombatEnd(), nil, "world boss: put back off by default")
    -- world boss with the box on: offered after the fight
    NS.CharDB.reminder.putBackWorld = true
    W.equipped[13] = 1001; W.bags[249469] = 1
    R.Equip({ [13] = 249469 }, { place = "world", isBoss = true, scope = "worldBoss" })
    R.OnCombatStart()
    local back = R.OnCombatEnd()
    ok(back and back[1].prev == 1001, "world boss: put back offered with the box on")
    NS.CharDB.reminder.putBackWorld = false
    -- raid boss with put back raid off: nothing at the encounter end
    NS.CharDB.reminder.putBackRaid = false
    W.equipped[13] = 1001; W.bags[249469] = 1
    R.Equip({ [13] = 249469 }, { place = "raid", isBoss = true, scope = "raidBoss" })
    eq(R.OnEncounterEnd(), nil, "raid boss: put back raid off")
    NS.CharDB.reminder.putBackRaid = true
    R.state.swaps = nil
    W.bags[249469] = nil
end

-- box opacity when the mouse is away
do
    slash("alpha 40")
    eq(NS.DB.box.alpha, 0.4, "/satlas alpha 40")
    eq(NS.box:GetAlpha(), 0.4, "box faded when the mouse is away")
    NS.box:GetScript("OnEnter")(NS.box)
    eq(NS.box:GetAlpha(), 1, "opaque under the mouse")
    NS.box:GetScript("OnLeave")(NS.box)
    eq(NS.box:GetAlpha(), 0.4, "faded again")
    slash("alpha 0"); eq(NS.DB.box.alpha, 0, "opacity down to 0% (the author 2026-12-12)")
    slash("alpha 100"); eq(NS.box:GetAlpha(), 1, "back to opaque")
    -- wizard slider: same setting, synced when the wizard opens
    slash("alpha 60")
    local UI = NS.ReminderUI
    UI.ShowWizard()
    local sl = UI.Wizard().alphaSlider
    eq(sl:GetValue(), 60, "wizard slider shows the current opacity")
    eq(NS.DB.box.alpha, 0.6, "opening the wizard does not change the opacity")
    eq(sl.value:GetText(), "60%", "wizard slider value text")
    sl:SetValue(30)
    eq(NS.DB.box.alpha, 0.3, "wizard slider sets the box opacity")
    eq(NS.box:GetAlpha(), 0.3, "box follows the slider")
    sl:SetValue(100)
    UI.Wizard():Hide()
    -- tooltip beside the box, never over it
    local w, h = UIParent._w, UIParent._h
    UIParent._w, UIParent._h = 1000, 800
    NS.box.GetCenter = function() return 900, 100 end
    NS.box:GetScript("OnEnter")(NS.box)
    local p = GameTooltip._points[#GameTooltip._points]
    ok(p[1] == "BOTTOMRIGHT" and p[3] == "TOPRIGHT" and p[5] > 0, "box low right: tooltip above, right aligned")
    NS.box.GetCenter = function() return 100, 700 end
    NS.box:GetScript("OnEnter")(NS.box)
    p = GameTooltip._points[#GameTooltip._points]
    ok(p[1] == "TOPLEFT" and p[3] == "BOTTOMLEFT" and p[5] < 0, "box high left: tooltip below, left aligned")
    NS.box:GetScript("OnLeave")(NS.box)
    NS.box.GetCenter = nil
    UIParent._w, UIParent._h = w, h
end

-- every dungeon has an area, so its card shows biomes (Forever dungeons included, the author 2026-12-12)
do
    local missing = {}
    for _, inst in pairs(NS.Data.INSTANCES) do
        if inst.kind == "dungeon" and not inst.area then missing[#missing + 1] = inst.key end
    end
    eq(#missing, 0, "dungeons without area: " .. table.concat(missing, ", "))
    for _, inst in pairs(NS.Data.INSTANCES) do
        if inst.key == "kroldok-stronghold" then
            ok(#NS.Book.CardBiomes(inst) == 3, "Krol'dok Stronghold: 3 biomes")
        end
    end
end

-- every open raid boss has abilities; datamined ones flagged; every unit role valid
do
    local n, miss = 0, {}
    for _, key in ipairs({ "hyjal-summit", "the-barrow-deeps", "onyxias-lair" }) do
        local inst = NS.Core.Instance(key)
        if inst then
            for _, b in ipairs(inst.bosses) do
                local x = NS.Data.BOSS_EXTRA[b.name]
                if x and #x.abil > 0 then n = n + 1 else miss[#miss + 1] = b.name end
            end
        end
    end
    eq(#miss, 0, "open raid bosses without abilities: " .. table.concat(miss, ", "))
    ok(n >= 23, "abilities for the 23 open raid bosses (" .. n .. ")")
    ok(NS.Data.BOSS_EXTRA["Sonya Darkhallow"].datamined and not NS.Data.BOSS_EXTRA["Bandalar"].datamined, "datamined flag")
end

-- Barrow wings "not sure yet" (the author 2026-12-12): Ravus and Darlissa + Del'lynar -> prison, Sonya -> Seat of the Raven
do
    local bd2 = NS.Core.Instance("the-barrow-deeps")
    local rows = NS.Book.InstanceRows(bd2)
    local txt = {}
    for _, r in ipairs(rows) do txt[#txt + 1] = (r.text or "") .. "|" .. (r.right or "") end
    txt = table.concat(txt, "\n")
    local function under(boss, wing)
        local w
        for _, r in ipairs(rows) do
            if r.kind == "wing" then w = r.text end
            if r.kind == "boss" and r.text:find(boss, 1, true) then return w and w:find(wing, 1, true) ~= nil, r end
        end
    end
    local okR, rr = under("Ravus and Darlissa", "Vor'danar Prison")
    ok(okR and rr.text:find("??", 1, true), "Ravus and Darlissa under the prison, marked ??")
    ok((under("Del'lynar Songwood", "Vor'danar Prison")), "Del'lynar under the prison")
    ok((under("Sonya Darkhallow", "Seat of the Raven")), "Sonya under Seat of the Raven")
    local _, ws = under("Well of Sorrow", "")
    ok(ws ~= nil, "Well of Sorrow still listed")
end

-- Bandalar is an elf (the author 2026-12-12)
do
    local found
    for _, inst in pairs(NS.Data.INSTANCES or {}) do
        for _, b in ipairs(inst.bosses or {}) do if b.name == "Bandalar" then found = b end end
    end
    ok(found and found.fam and #found.fam == 1 and found.fam[1] == "Elves", "Bandalar family = Elves")
end

-- French UI
NS.SetLocale("frFR")
eq(NS.L.BIOMES.wasteland, "Terres désertiques", "French biome name")
-- complete French translation (the author 2026-12-13): ability summaries, family names
do
    for boss, x in pairs(NS.Data.BOSS_EXTRA) do
        for _, ab in ipairs(x.abil) do
            ok(type(ab.text_fr) == "string" and ab.text_fr ~= "" and ab.text_fr ~= ab.text, "French summary: " .. boss .. " / " .. ab.name)
        end
    end
    local ab = NS.Data.BOSS_EXTRA["Bandalar"].abil[1]
    eq(NS.Book.AbilityLines({ ab })[1].text, ab.text_fr, "French client: French summary")
    eq(NS.FamilyText("Elves"), "Elfes", "French family name")
    local gt = C_QuestLog.GetTitleForQuestID
    C_QuestLog.GetTitleForQuestID = function(id) return id == 2765 and "Expert forgeron !" or nil end
    eq(NS.QuestTitle(2765, "Expert Blacksmith!"), "Expert forgeron !", "French client: quest title from the client")
    eq(NS.QuestTitle(1, "Some Quest"), "Some Quest", "quest not cached: English title kept")
    C_QuestLog.GetTitleForQuestID = gt
    eq(NS.FamilyList({ "Mountain Giants", "Unknown" }), "Géants des montagnes, Unknown", "unknown family kept as is")
    for _, lab in ipairs(NS.Data.MODEL_LABELS) do ok(NS.L.FAMILY_NAMES[lab] ~= nil, "French name for model family " .. lab) end
    for f in pairs(NS.Data.FAMILY_PARENT) do ok(NS.L.FAMILY_NAMES[f] ~= nil, "French name for item family " .. f) end
    for _, lab in pairs(NS.Core.PET_FAMILY) do ok(NS.L.FAMILY_NAMES[lab] ~= nil, "French name for pet family " .. lab) end
    for _, inst in ipairs(NS.Data.INSTANCES) do
        for _, b in ipairs(inst.bosses) do
            for _, f in ipairs(b.fam or {}) do ok(NS.L.FAMILY_NAMES[f] ~= nil, "French name for boss family " .. f) end
        end
    end
end
NS.SetLocale("enUS")


-- the Strat tab is set aside (the author 2026-12-13): not in the addon, kept in raid-strat/addon/
ok(NS.Strat == nil and NS.Data.STRAT == nil, "no Strat tab in the published addon")
io.stdout:write(("%d passed, %d failed\n"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
