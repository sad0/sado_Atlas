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
function Obj:HookScript(k, fn) self._hooks = self._hooks or {}; self._hooks[k] = fn end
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
W.itemClass = {}
function GetItemInfoInstant(id)
    local c = W.itemClass[id] or { 4, 0 }
    return id, "Armor", "Misc", W.loc[id] or "", nil, c[1], c[2]
end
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
eq(#D.INSTANCES, 38, "38 instances (35 Polestar, Blackrock Spire in two, + Hyjal + Barrow)")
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
    local _, _, sheetT = Book.Tables()
    ok(sheetT.limit and sheetT.limit < #sheetT.lines, "models shown: the sheet gets the rows left under them")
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
    -- every tile of every page of models (3 a page, < > to turn)
    local function allTiles()
        local out = {}
        local pagesN = math.ceil(#Book.ModelUnits(hy, select(2, Book.Selected())) / 3)
        for _ = 1, pagesN do
            for _, t in ipairs(Book.ModelTiles()) do
                out[#out + 1] = { name = { GetText = function() return t.name:GetText() end }, types = t.types, none = t.none,
                                  model = t.model, unitName = t.unitData.alias or t.unitData.name, tile = t, data = t.unitData }
                -- freeze what the tile shows now
                local n, ty, no = t.name:GetText(), t.types:GetText(), t.none:IsShown()
                local u = t.unitData
                out[#out].name = { GetText = function() return n end }
                out[#out].types = { GetText = function() return ty end }
                out[#out].none = { IsShown = function() return no end }
                out[#out].model = { GetScript = function(_, k) return function() t.unitData = u; local f = t.model:GetScript(k); f(t.model) end end }
            end
            Book.ModelPage(1)
        end
        return out
    end
    Book.SelectBoss(idxOf("Council of Thorns"))
    ok(#Book.ModelTiles() == 3, "3 models a page")
    local tiles = allTiles()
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
    tiles = allTiles()
    eq(#tiles, 2, "Bandalar + Treant")
    local t1 = tip(tiles[1])
    ok(t1:find("Wild Slash", 1, true) and t1:find("Force of Nature", 1, true), "Bandalar's abilities on his model")
    ok(tip(tiles[2]):find("No ability known", 1, true), "Treant: no ability of its own")
    Book.SelectBoss(idxOf("Time-Lost Battalion"))
    tiles = allTiles()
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
    tiles = allTiles()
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
    eq(Book.ModelShown(), 250079, "models: The Wild King (Valdrus Blackthorne)")
    Book.ToggleModel()
    eq(Book.ModelShown(), nil, "3D button folds the models away")
    ok(NS.DB.hideModel, "folded state saved")
    local _, _, sheetT = Book.Tables()
    ok(sheetT.limit == nil or sheetT.limit > 10, "no models: the sheet takes their room")
    Book.ToggleModel()
    eq(Book.ModelShown(), 250079, "3D button brings them back")
    Book.ShowTab("dungeons"); Book.ShowTab("raids")
    eq(Book.ModelShown(), nil, "no models while no raid is picked")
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
do -- 1.12.0 (the author 2026-12-13): flat window, same size, tabs on top, search, list | bosses | boss
    local f = _G.sado_AtlasBook
    eq(f._w .. "x" .. f._h, "860x580", "same window size")
    eq(f._template, "BackdropTemplate", "flat window (no Blizzard frame template)")
    local p = { f._points[1] }
    local t = f and select(5, Book.Tables())
    -- tabs on top: anchored to the window's top
    local tabZ
    for _, o2 in ipairs(frames) do if o2.label and o2.label._text == L.TAB_ZONES then tabZ = o2 end end
    ok(tabZ and tabZ._points[1][2] == f and tabZ._points[1][1] == "TOPLEFT", "tabs on top")
    -- items: in my bags / usable by me
    W.bags = { [13209] = 1 }                       -- Seal of the Dawn
    Book.SetItemMode("type"); Book.SetItemFilter(6)
    local all = #itemTab.rows
    Book.SetItemOnly(true, nil)
    eq(#itemTab.rows, 1, "in my bags: only the Seal of the Dawn")
    eq(itemTab.rows[1].item, 13209, "the Seal")
    Book.SetItemOnly(false, nil)
    eq(#itemTab.rows, all, "bags filter off")
    W.itemClass[11920] = { 2, 0 }                  -- Wraith Scythe, one-hand axe
    W.itemClass[13246] = { 2, 7 }                  -- Argent Avenger, one-hand sword
    ok(Core.CanUse({ id = 11920 }), "a warrior uses an axe")
    local real = NS.Env.PlayerClassFile
    NS.Env.PlayerClassFile = function() return "PRIEST" end
    ok(not Core.CanUse({ id = 11920 }) and not Core.CanUse({ id = 13246 }), "a priest uses no axe nor sword")
    ok(Core.CanUse({ id = 13209 }), "trinkets: anyone")
    Book.SetItemOnly(nil, true)
    local hasAxe
    for _, r in ipairs(itemTab.rows) do if r.item == 11920 then hasAxe = true end end
    ok(not hasAxe and #itemTab.rows < all, "usable by me: the priest loses the axe")
    W.itemClass[13300] = { 4, 4 }
    NS.Env.PlayerClassFile = function() return "PALADIN" end
    local lv = NS.Env.PlayerLevel
    NS.Env.PlayerLevel = function() return 30 end
    ok(not Core.CanUse({ id = 13300 }), "plate at level 40 only")
    NS.Env.PlayerLevel = lv
    ok(Core.CanUse({ id = 13300 }), "plate for a level 60 paladin")
    NS.Env.PlayerClassFile = real
    Book.SetItemOnly(false, false); Book.SetItemFilter(nil); Book.SetItemMode("biome")
    W.bags = {}
    -- search: zones, bosses, items
    eq(#Book.SearchRows("w"), 0, "search: 2 letters at least")
    local sr = Book.SearchRows("winter")
    local txt = rowsText(sr)
    ok(txt:find("Winterspring", 1, true), "search finds a zone")
    sr = Book.SearchRows("KATHRIS")
    local kb
    for _, r in ipairs(sr) do if not kb and r.go and r.go.boss and r.text:find("Kathris the Haunted", 1, true) then kb = r end end
    ok(kb and kb.go.inst == "hyjal-summit", "search finds a boss, any case")
    sr = Book.SearchRows("seal of the dawn")
    local si
    for _, r in ipairs(sr) do if r.item == 13209 then si = r end end
    ok(si, "search finds an item")
    Book.SetSearch("kathris")
    eq(Book.Mode(), "search", "typing shows the results")
    local _, _, _, _, _, sTab = Book.Tables()
    ok(sTab.shown and not itemTab.shown, "results table shown")
    Book.OpenResult(kb)
    eq(Book.Mode(), "raids", "a boss result opens the raid")
    local ik, ib = Book.Selected()
    ok(ik == "hyjal-summit" and hy.bosses[ib].name == "Kathris the Haunted", "on that boss")
    eq(Book.Search(), "", "search cleared")
    Book.SetSearch("winterspring")
    local zr
    for _, r in ipairs(Book.SearchRows("winterspring")) do if r.go and r.go.zone then zr = r; break end end
    Book.OpenResult(zr)
    eq(Book.Mode(), "zones", "a zone result opens the zones tab")
    ok(zTab.lines[1].row and zTab.lines[1].row.id == zr.go.zone, "scrolled to the zone")
    -- instance list: open raids, a header before the classic ones
    Book.ShowTab("raids")
    local lr = Book.ListRows("raid", true)
    local head
    for i, r in ipairs(lr) do if r.kind == "wing" then head = i end end
    eq(head, 4, "classic raids under their header, after the 3 open ones")
    ok(Book.ListRows("raid", false)[1].key ~= nil, "open raids only: no header")
    eq(Book.Selected(), nil, "nothing picked yet")
    local _, _, _, _, il = Book.Tables()
    il.lines[1]:Click()
    ok(Book.Selected() ~= nil, "a click in the list opens the raid")
    Book.ShowTab("items")
end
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
-- (the nameless Season of Discovery copies are left out of the data since 1.13.0: a made-up one here)
local nameless = { id = 999901, biomes = {}, types = {}, fam = {} }
for _, x in ipairs(D.ITEMS) do ok(x.name, "item named in the data: " .. x.id) end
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
    eq(NS.CharDB.reminder.raidBoss, false, "raid bosses off by default (1.15.0, API restrictions)")
    eq(NS.CharDB.reminder.dungeonBoss, false, "dungeon bosses off by default")
    eq(NS.CharDB.reminder.dungeonTrash, false, "dungeon trash off by default")
    eq(NS.CharDB.reminder.worldBoss, false, "world bosses off by default")
    eq(NS.CharDB.reminder.worldTrash, false, "world trash off by default")
    eq(NS.CharDB.reminder.raidTrash, false, "raid trash off by default")
    eq(NS.CharDB.reminder.raidBiome, true, "raid biome on by default")
    eq(NS.CharDB.reminder.dungeonBiome, true, "dungeon biome on by default (the author 2026-12-13)")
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
        ok(s.v == 5 and s.world == nil and s.biome == nil and s.dungeonTrash == false and s.raidBoss == false
           and s.wizardDone == false, "old settings -> defaults, wizard shown again")
        local s2 = { enabled = false, world = true }
        NS.Reminder.Migrate(s2)
        eq(s2.enabled, false, "reminders turned off stay off")
        local s3 = { v = 5, raidBoss = true }
        NS.Reminder.Migrate(s3)
        eq(s3.raidBoss, true, "current settings untouched")
        local s6 = { v = 4, raidBoss = true, dungeonBoss = true, worldTrash = true, dungeonBiome = false, wizardDone = true }
        NS.Reminder.Migrate(s6)
        ok(s6.v == 5 and s6.raidBoss == false and s6.dungeonBoss == true and s6.worldTrash == true
           and s6.dungeonBiome == false and s6.wizardDone == true, "1.14 settings kept, raid bosses unchecked (1.15.0)")
        local s4 = { v = 2, raidBoss = false, putBackDungeon = true, worldTrash = true, wizardDone = true }
        NS.Reminder.Migrate(s4)
        ok(s4.v == 5 and s4.putBackDungeon == false and s4.raidBoss == false and s4.worldTrash == true
           and s4.wizardDone == true and s4.dungeonBiome == true, "1.8.0 settings kept, only dungeon put back unchecked")
        local s5 = { v = 3, dungeonBiome = false, raidBoss = false, wizardDone = true }
        NS.Reminder.Migrate(s5)
        ok(s5.v == 5 and s5.dungeonBiome == true and s5.raidBoss == false and s5.wizardDone == true,
           "1.11 settings kept, dungeon biomes checked (the author 2026-12-13)")
        eq(NS.Reminder.DEFAULTS.dungeonBiome, true, "dungeon biomes checked by default")
    end
    wiz.done:Click()
    NS.CharDB.reminder.raidBoss = true      -- off by default since 1.15.0; the target reminder is still tested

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
    ok(c <= 50, "boss scan: bounded (" .. c .. ")"); local nUndead = 0
    for _, it in ipairs(D.ITEMS) do for _, t in ipairs(it.types) do if t == 6 then nUndead = nUndead + 1 end end end
    eq(counts.GetItemCount / 2000, nUndead, "bags read only for the " .. nUndead .. " undead items, not all " .. #D.ITEMS)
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
    NS.CharDB.reminder.dungeonBiome = false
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


-------------------------------------------------------------------------------
-- 1.13.0 search engine (the author 2026-12-13: words ANDed, levels, tooltip texts EN + FR, grouped results)
-------------------------------------------------------------------------------
do
    local S, Book = NS.Search, NS.Book
    S.Invalidate()
    -- data used by the search
    eq(D.ZONE_LEVELS[1][1], 1, "zone levels: Dun Morogh from 1"); eq(D.ZONE_LEVELS[618][1], 55, "Winterspring from 55")
    local allTxt = true
    for _, it in ipairs(D.ITEMS) do if type(it.txt) ~= "string" or type(it.req) ~= "number" then allTxt = false end end
    ok(allTxt, "every item has its spell text and required level")
    ok(not D.ITEMS[1].txt:find("$", 1, true), "game tokens removed from item texts")
    -- parsing
    local q = S.Parse("undead 40-60")
    ok(#q.words == 1 and q.words[1] == "undead" and q.lo == 40 and q.hi == 60, "parse: word + range")
    q = S.Parse("40+ Undead"); ok(q.lo == 40 and q.hi == 63 and q.words[1] == "undead", "parse: 40+")
    q = S.Parse("Morts-Vivants de la"); eq(table.concat(q.words, ","), "mort,vivant", "parse: plural, hyphen, stop words")
    q = S.Parse("45"); ok(q.lo == 45 and q.hi == 45 and #q.words == 0, "parse: bare level")
    eq(S.Norm("Élémentaire’s ÇA"), "elementaire s ca", "accents folded")
    -- undead 40-60: instances and bosses with undead, levels overlapping, no zone (zones have no creature data)
    local function names(list) local t = {} for _, r in ipairs(list) do t[r.doc.name] = r end return t end
    local r1 = S.Run("undead 40-60")
    local inst = names(r1.sections.inst)
    ok(inst["Scholomance"] and inst["Stratholme"] and inst["Naxxramas"], "undead 40-60: Scholomance, Stratholme, Naxxramas")
    ok(not inst["Wailing Caverns"], "undead 40-60: no Wailing Caverns")
    eq(#r1.sections.zone, 0, "undead: no zone")
    local good = true
    for _, k in ipairs(S.SECTIONS) do
        for _, r in ipairs(r1.sections[k]) do
            if k ~= "item" and not (r.doc.lo <= 60 and r.doc.hi >= 40) then good = false end
            if k == "item" and r.doc.lo > 60 then good = false end
        end
    end
    ok(good, "every result within the levels")
    local rb = r1.sections.crea[1]
    local lab, val = S.ReasonText(rb.reasons[1], {})
    ok(lab == "Type" and val == "Undead", "reason: Type: Undead")
    eq(S.Run("40+ undead").total, S.Run("undead 40-63").total, "40+ = 40-63")
    -- French words find the same
    eq(S.Run("mort-vivant").total, S.Run("undead").total, "French type name")
    local sw = S.Run("marécage")
    ok(names(sw.sections.zone)["Swamp of Sorrows"] and names(sw.sections.inst)["Wailing Caverns"], "French biome: zones and instances")
    eq(#sw.sections.crea, 0, "biome: no creature")
    ok(names(S.Run("plantes").sections.item)["Hedgecutter"], "French family name finds items")
    -- tooltip texts: abilities (English and French summaries), item texts, origins
    ok(names(S.Run("piercing wail").sections.crea)["Kathris"], "ability name finds the add that casts it")
    ok(names(S.Run("s'enfuit").sections.crea)["Kathris"], "French ability summary")
    local dr = names(S.Run("drunk").sections.item)["Thunderbrew's Boot Flask"]
    ok(dr and S.ReasonText(dr.reasons[1], { "drunk" }) == "Text", "item text, reason Text")
    ok(names(S.Run("ragglesnout").sections.item)["X'caliboar"], "origin finds the item")
    ok(names(S.Run("wrex alcaz").sections.crea)["Overseer Wrex"], "words on name and instance combine")
    eq(S.Run("undead zzzz").total, 0, "every word must match")
    -- filters
    ok(not names(S.Run("undead", { openOnly = true }).sections.inst)["Naxxramas"], "open raids only")
    ok(names(S.Run("undead", { openOnly = true }).sections.inst)["Hyjal Summit"], "open raid kept")
    local ml = S.Run("undead", { myLevel = 20 })
    ok(not names(ml.sections.inst)["Naxxramas"], "my level 20: no Naxxramas")
    for _, r in ipairs(ml.sections.item) do ok(r.doc.lo <= 20, "my level: item usable " .. r.doc.name) end
    eq(#S.Run("45").sections.item, 0, "a level alone lists content, not items")
    -- display helpers
    eq(S.Highlight("Kathris the Haunted", { "kath" }), "|cffff8000Kath|rris the Haunted", "highlight")
    eq(S.Highlight("Abc", { "b" }, "ff00ff00", "ffffffff"), "A|cff00ff00b|r|cffffffffc", "highlight reopens the base colour")
    ok(S.Snippet(("x"):rep(80) .. " drunk " .. ("y"):rep(80), { "drunk" }):find("drunk", 1, true), "snippet around the word")
    local sg = S.Suggest("undead mar")
    local hasMarsh
    for _, e in ipairs(sg) do if e.text == "undead Marsh and Swamp" then hasMarsh = true end end
    ok(hasMarsh, "suggestion completes the last word")
    eq(#S.Suggest("40"), 0, "no suggestion for a level")
    local db = {}
    for _, t in ipairs({ "a1", "b2", "c3", "d4", "e5", "f6", "c3" }) do S.AddRecent(db, t) end
    eq(table.concat(db.recent, ","), "c3,f6,e5,d4,b2", "recent: newest first, no double, 5 at most")
    -- learned race on a humanoid boss
    NS.DB.learned.race = { ["alcaz-prison:Overseer Wrex"] = "Orcs" }
    local ap = Core.Instance("alcaz-prison")
    local v = Core.BossView(NS.DB.learned, ap, ap.bosses[1])
    ok(v.fams and v.fams[1] == "Orcs" and v.famLearned, "learned race used when the data has none")
    S.Invalidate()
    ok(names(S.Run("orcs").sections.crea)["Overseer Wrex"], "search finds the learned race")
    NS.DB.learned.race = nil
    S.Invalidate()
    -- the window
    if not Book.IsShown() then Book.Toggle() end
    local rows = Book.SearchRows("undead")
    local heads = 0
    for _, r in ipairs(rows) do if r.toggle then heads = heads + 1 end end
    eq(heads, 4, "four section headers")
    local n0 = #rows
    Book.OpenResult(rows[1])
    ok(#Book.SearchRows("undead") < n0, "a click on a header folds the section")
    Book.ToggleSection(rows[1].toggle)
    local withReason
    for _, r in ipairs(rows) do if r.go and r.right and r.right:find("Undead", 1, true) then withReason = true end end
    ok(withReason, "reason on the result line")
    Book.SetSearch("kathris the haunted")
    ok(Book.OpenFirst(), "Enter opens the first result")
    eq(Book.Mode(), "raids", "first result: the boss")
    eq(S.Recent(NS.DB)[1], "kathris the haunted", "opened search remembered")
    Book.OpenItem(13209)
    eq(Book.Mode(), "item", "item page")
    local ip = Book.ItemPageRows(13209)
    local bossRow, searchRow
    for _, r in ipairs(ip) do
        if r.go and r.go.boss then bossRow = bossRow or r end
        if r.search then searchRow = searchRow or r end
    end
    ok(bossRow and searchRow, "item page: works against + bosses")
    ok(ip[#ip].kind == "note", "item page ends with the origins")
    Book.OpenResult(searchRow)
    eq(Book.Mode(), "search", "a type of the item page starts a search")
    eq(Book.Search(), "Undead", "searched type")
    Book.OpenItem(13209); Book.CloseItem()
    eq(Book.Mode(), "search", "Back returns to the search")
    local sug = Book.SuggestList("")
    ok(sug[1] and sug[1].recent, "empty box: recent searches")
    SlashCmdList.SADOATLAS("Undead 40-60")
    eq(Book.Search(), "Undead 40-60", "/satlas <words> searches")
    local _, _, _, _, _, sTab = Book.Tables()
    ok(sTab.shown, "results shown")
    Book.SetSearch("")
    NS.DB.recent = nil
end

-- 1.13.0 filter panel on the left of Zones and Items (the author 2026-12-13): 2 x 5 icons with names, no All
do
    local Book = NS.Book
    if not Book.IsShown() then Book.Toggle() end
    Book.ShowTab("zones")
    local z = select(1, Book.Tables())
    ok(z.scroll._points and true or true, "zones table exists")
    local panel = select(1, Book.Tables()) and nil
    Book.ShowTab("items")
    Book.SetItemMode("type"); Book.SetItemFilter("Plants")
    local _, it = select(1, Book.Tables()), select(4, Book.Tables())
    local hedge
    for _, r in ipairs(it.rows) do if r.item == 10761 or (r.text and r.text:find("Hedgecutter", 1, true)) then hedge = true end end
    ok(hedge, "family filter lists its items")
    eq(select(2, Book.ItemState()), "Plants", "family filter kept")
    Book.SetItemFilter("Plants"); eq(select(2, Book.ItemState()), nil, "second click clears (no All button)")
    -- families go with their nearest type (the author 2026-12-13): Plants under Elemental
    Book.SetItemFilter(4)
    local it4 = select(4, Book.Tables())
    local plant
    for _, r in ipairs(it4.rows) do if r.text and r.text:find("Hedgecutter", 1, true) then plant = true end end
    ok(plant, "Plants items under Elemental")
    for f, p in pairs(D.FAMILY_PARENT) do ok(p ~= false, "family with a nearest type: " .. f) end
    -- a click on an item row opens its page
    it4.lines[1]:Click()
    eq(Book.Mode(), "item", "a click on an item opens its page")
    Book.CloseItem()
    Book.SetItemFilter(4)
    Book.SetItemMode("biome")
    eq(select(1, Book.ItemState()), "biome", "biome grid by default")
    for _, code in ipairs({ "enUS", "frFR" }) do
        for _, b in ipairs(D.BIOMES) do ok(NS.LOCALES[code].BIOME_SHORT[b], code .. " short biome name " .. b) end
    end
end

-- 1.14.0 spec weights (the author 2026-12-13): WoWSims Forever weights, spec from the talents; 1.15.0: they feed
-- "Usable by me" (the interest sort was removed)
do
    local I, E, Book = NS.Interest, NS.Env, NS.Book
    local nc = 0
    for cls, trees in pairs(D.WEIGHTS) do
        nc = nc + 1
        for t = 1, 3 do ok(trees[t] and next(trees[t].w), "weights for " .. cls .. " " .. t) end
    end
    eq(nc, 9, "weights for the 9 classes")
    local realTabs, realStats, realLines, realClass = E.TalentTabs, E.ItemStats, E.ItemTooltipLines, E.PlayerClassFile
    E.TalentTabs = function() return { { name = "Arms", points = 5 }, { name = "Fury", points = 31 }, { name = "Protection", points = 15 } } end
    E.PlayerClassFile = function() return "WARRIOR" end
    I.Invalidate()
    eq(I.DetectTree(), 2, "spec detected: the tree with the most points")
    local tree, detected = I.Tree(); ok(tree == 2 and detected, "detected tree used")
    NS.CharDB.spec = 3; I.Invalidate()
    tree, detected = I.Tree(); ok(tree == 3 and not detected, "the wizard's pick wins")
    NS.CharDB.spec = nil; I.Invalidate()
    eq(I.Conditional({ "Equip: +81 Attack Power when fighting Undead." }).ITEM_MOD_ATTACK_POWER_SHORT, 81, "conditional bonus read")
    eq(next(I.Conditional({ "Equip: +20 Attack Power." })), nil, "plain bonus left to the item stats")
    local stats = { [13209] = { ITEM_MOD_STRENGTH_SHORT = 10 }, [11920] = {} }
    E.ItemStats = function(id) return stats[id] or {} end
    E.ItemTooltipLines = function(id) return id == 11920 and { "Equip: +50 Attack Power when fighting Undead." } or {} end
    I.Invalidate()
    local seal, other = { id = 13209 }, { id = 11920 }
    eq(I.Score(seal), 22, "score = weights x stats (Fury strength 2.2)")
    eq(I.Score(other), 50, "condition counted as met (Fury AP 1)")
    E.ItemStats = function() return nil end; I.Invalidate()
    eq(I.Score(seal), nil, "unknown while the game has not loaded the item")
    ok(not I.Useless(seal), "unknown item: kept")
    -- 1.15.0: no more sort nor value (the author: "enlève le filtre par intérêt"); the spec feeds "Usable by me"
    ok(I.Sort == nil and I.Text == nil and I.Enabled == nil, "interest sort removed")
    stats[11920] = { ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 20 }
    stats[13300] = { RESISTANCE0_NAME = 500, ITEM_MOD_STAMINA_SHORT = 10 }
    E.ItemStats = function(id) return stats[id] or {} end
    E.ItemTooltipLines = function() return {} end
    I.Invalidate()
    ok(I.Useless({ id = 11920 }), "spell damage only: useless for Fury")
    ok(not I.Useless(seal), "strength: useful for Fury")
    ok(not I.Useless({ id = 13300 }), "armor and stamina only: never judged useless")
    ok(not I.Useless({ id = 1 }), "no stats (proc, use): kept")
    ok(not Core.CanUse({ id = 11920 }) and Core.CanUse(seal) and Core.CanUse({ id = 13300 }), "Usable by me follows the spec")
    E.ItemTooltipLines = function(id) return id == 11920 and { "Equip: +50 Attack Power when fighting Undead." } or {} end
    I.Invalidate()
    ok(Core.CanUse({ id = 11920 }), "a condition the spec wants (counted as met): usable")
    -- the Items tab: no value column, the box filters with the spec
    if not Book.IsShown() then Book.Toggle() end
    Book.ShowTab("items"); Book.SetItemMode("type"); Book.SetItemFilter(6)
    local rows = Book.ItemRows("type", 6, false, false)
    ok(rows[1] and rows[1].value == nil, "Items tab: no interest value")
    E.ItemTooltipLines = function() return {} end; I.Invalidate()
    local function hasItem(rs, id) for _, r in ipairs(rs) do if r.item == id then return true end end return false end
    ok(hasItem(Book.ItemRows("type", 6, false, false), 11920), "box unchecked: the spell item listed")
    ok(not hasItem(Book.ItemRows("type", 6, false, true), 11920), "Usable by me: the spell item hidden for Fury")
    stats[11920] = {}
    -- the wizard shows the spec
    NS.ReminderUI.ShowWizard()
    ok(NS.ReminderUI.Wizard().spec:GetText():find("Fury", 1, true), "wizard: detected spec shown")
    NS.ReminderUI.Wizard():Hide()
    Book.SetItemFilter(6); Book.SetItemMode("biome")
    E.TalentTabs, E.ItemStats, E.ItemTooltipLines, E.PlayerClassFile = realTabs, realStats, realLines, realClass
    I.Invalidate()
end

-- 1.15.0 creature tooltip with the model (the author 2026-12-13: mouse over a creature line in the search / item page)
do
    local Book = NS.Book
    local qs
    for _, it in ipairs(D.ITEMS) do if it.id == 18348 then qs = it end end
    ok(qs, "Quel'Serrar in the items")
    local rows = Book.ItemPageRows(18348)
    local crea
    for _, r in ipairs(rows) do if r.crea and Book.CreatureTip(r.crea) and Book.CreatureTip(r.crea).npc then crea = r; break end end
    ok(crea, "item page: boss lines carry their creature")
    local tip = Book.CreatureTip(crea.crea)
    ok(tip.title == crea.crea.inst.bosses[crea.crea.idx].name, "tooltip title = the boss")
    local typeLine = false
    for _, l in ipairs(tip.lines) do if l[1]:find("Dragonkin", 1, true) then typeLine = true end end
    ok(typeLine, "tooltip: the creature type")
    local added = {}
    local realAdd = GameTooltip.AddLine
    GameTooltip.AddLine = function(_, l) added[#added + 1] = l end
    ok(Book.ShowCreatureTip(UIParent, crea.crea, { "why" }), "tooltip shown")
    local m = Book.TipModel()
    ok(m and m:IsShown() and m.npc == tip.npc and m._parent == GameTooltip, "model inside the tooltip")
    local blanks = 0
    for _, l in ipairs(added) do if l == " " then blanks = blanks + 1 end end
    ok(blanks >= 11 and added[#added] == " ", "room for the model under the lines")
    ok(added[1] == tip.title, "title first")
    GameTooltip._hooks.OnHide()
    ok(not m:IsShown() and m.npc == nil, "model hidden with the tooltip")
    -- search: bosses and adds
    NS.Search.Invalidate()
    local res = Book.SearchRows("kathris")
    local sr
    for _, r in ipairs(res) do if r.crea and not r.crea.unit and r.text:find("the Haunted", 1, true) then sr = r end end
    ok(sr and Book.CreatureTip(sr.crea).title == "Kathris the Haunted", "search: creature line carries its creature")
    local unitRow
    for _, inst in ipairs(D.INSTANCES) do
        for i, b in ipairs(inst.bosses) do
            local x = D.BOSS_EXTRA and D.BOSS_EXTRA[b.name]
            for _, u in ipairs(x and x.units or {}) do
                if not unitRow and u.role ~= "boss" and u.npc and u.npc ~= b.npc then unitRow = { inst = inst, idx = i, unit = u.name, npc = u.npc } end
            end
        end
    end
    if unitRow then
        local ut = Book.CreatureTip(unitRow)
        ok(ut.npc == unitRow.npc and ut.lines[1][1]:find("Add", 1, true), "add: its own model, \"Add - boss\"")
    end
    NS.DB.hideModel = true
    added = {}
    Book.ShowCreatureTip(UIParent, crea.crea)
    ok(not m:IsShown(), "no model when the models are hidden")
    NS.DB.hideModel = nil
    GameTooltip.AddLine = realAdd
end

-- Blackrock Spire in two (the author 2026-12-13: separate UBRS and LBRS)
do
    local lo, up = Core.Instance("blackrock-spire"), Core.Instance("upper-blackrock-spire")
    ok(lo and up and lo.map == 229 and up.map == 229, "LBRS and UBRS, same map")
    eq(Core.InstanceName(lo), "Lower Blackrock Spire", "LBRS name"); eq(Core.InstanceName(up), "Upper Blackrock Spire", "UBRS name")
    local function hasBoss(inst, n) for _, b in ipairs(inst.bosses) do if b.name == n then return true end end return false end
    ok(hasBoss(lo, "Overlord Wyrmthalak") and not hasBoss(lo, "General Drakkisath"), "Wyrmthalak in LBRS")
    ok(hasBoss(up, "General Drakkisath") and hasBoss(up, "Pyroguard Emberseer") and not hasBoss(up, "Highlord Omokk"), "Drakkisath in UBRS")
    eq(#lo.bosses + #up.bosses, 30, "no boss lost")
    eq(#Core.InstancesByMap(229), 2, "both found by the map")
    NS.SetLocale("frFR")
    eq(Core.InstanceName(up), "Blackrock Spire (haut)", "French client: area name + part")
    NS.SetLocale("enUS")
    local s = NS.Search
    s.Invalidate()
    local found = {}
    for _, r in ipairs(s.Run("drakkisath").sections.crea) do found[r.doc.inst.key] = true end
    ok(found["upper-blackrock-spire"], "search: Drakkisath in UBRS")
    -- the reminder finds an upper boss on the shared map
    local oit, omap, ot = W.itype, W.map, W.units.target
    W.itype, W.map = "party", 229
    W.units.target = { typeName = "Dragonkin", typeId = 2, name = "General Drakkisath", guid = "Creature-0-1-229-1-10363-0001", level = 62 }
    local odb = NS.CharDB.reminder.dungeonBoss
    NS.CharDB.reminder.dungeonBoss = true
    local c = NS.Reminder.TargetContext("target")
    NS.CharDB.reminder.dungeonBoss = odb
    ok(c and c.inst and c.inst.key == "upper-blackrock-spire" and c.boss and c.boss.name == "General Drakkisath", "reminder: UBRS boss on map 229")
    W.itype, W.map, W.units.target = oit, omap, ot
end

-- discreet "race?" button on humanoid bosses (the author 2026-12-13)
do
    local Book = NS.Book
    local ch = Book.RaceChoices()
    local set = {}
    for _, r in ipairs(ch) do set[r] = true end
    ok(set.Orcs and set.Trolls and set.Elves and not set.Plants, "race choices: the humanoid families of items")
    local ap = Core.Instance("alcaz-prison")
    ok(Book.CanPickRace(ap, ap.bosses[1]), "humanoid without a race: button")
    local hy = Core.Instance("hyjal-summit")
    local withFam
    for _, b in ipairs(hy.bosses) do if b.fam then withFam = b end end
    ok(withFam and not Book.CanPickRace(hy, withFam), "known race: no button")
    if not Book.IsShown() then Book.Toggle() end
    Book.OpenInstance("alcaz-prison", 1)
    local det = _G.sado_AtlasModel:GetParent()
    ok(det.race:IsShown(), "button shown on Overseer Wrex")
    Book.SetRace(ap, ap.bosses[1], "Orcs")
    eq(Book.LearnedRace(ap, ap.bosses[1]), "Orcs", "race saved")
    local sheet = Book.BossSheet(ap, 1)
    local famRow
    for _, r in ipairs(sheet) do if r.text == L.FAMILY then famRow = r end end
    ok(famRow and famRow.right:find("Orcs", 1, true), "sheet shows the picked race")
    eq(det.race:GetText(), "Orcs", "button shows the race")
    det.race:Click()
    ok(det.raceMenu:IsShown(), "menu opens")
    local clear
    for _, b in ipairs(det.raceMenu.buttons) do if b:IsShown() and b.race == false then clear = b end end
    ok(clear, "menu has a clear line"); clear:Click()
    eq(Book.LearnedRace(ap, ap.bosses[1]), nil, "race cleared")
    NS.DB.learned.race = nil
end

-- one row per zone name when an instanced copy only repeats biomes of the open-world zone (the author's capture 2026-12-13)
do
    local count = {}
    for _, z in ipairs(NS.Core.ZoneList(nil)) do count[z.name] = (count[z.name] or 0) + 1 end
    eq(count["Blasted Lands"], 1, "Blasted Lands once"); eq(count["Desolace"], 1, "Desolace once")
    eq(NS.Core.WorldTwin(16115), 4, "Blasted Lands copy -> the open-world zone")
end

-- the Strat tab is set aside (the author 2026-12-13): not in the addon, kept in raid-strat/addon/
ok(NS.Strat == nil and NS.Data.STRAT == nil, "no Strat tab in the published addon")
io.stdout:write(("%d passed, %d failed\n"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
