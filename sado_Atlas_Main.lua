-- sado_Atlas_Main.lua -- client glue: NS.Env, SavedVariables, events, the info box, the minimap button, slash.
local ADDON, NS = ...
local Core = NS.Core
local L = NS.L
local D = NS.Data

-- Client access (the only place that touches the WoW API for Core) -----------------------------------------
local issecret = _G.issecretvalue
NS.Env = {
    GetZoneText = function() return GetRealZoneText and GetRealZoneText() or GetZoneText() end,
    GetSubZoneText = function() return GetSubZoneText() end,
    GetInstanceMap = function() return (select(8, GetInstanceInfo())) end,
    GetAreaName = function(id)
        if C_Map and C_Map.GetAreaInfo then return C_Map.GetAreaInfo(id) end
    end,
    UnitExists = function(u) return UnitExists(u) end,
    -- the file of the unit's 3D model, read from a hidden PlayerModel (race / family lookup, D.MODEL_FAMILY);
    -- nil while the model loads (OnModelLoaded then calls NS.OnTargetModel)
    UnitModelFile = function(u)
        local pm = NS.probeModel
        if not pm then
            pm = CreateFrame("PlayerModel", nil, UIParent)
            pm:SetSize(4, 4)
            pm:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", -50, -50)
            pm:SetAlpha(0)
            pm:SetScript("OnModelLoaded", function(self)
                if self.called or not self.unit then return end
                self.called = true
                if NS.OnTargetModel then NS.OnTargetModel(self.unit) end
            end)
            NS.probeModel = pm
        end
        -- one SetUnit per unit seen (no loop: OnModelLoaded refreshes the box, which asks again)
        local guid = UnitGUID(u)
        if issecret and issecret(guid) then guid = nil end
        if not guid then return nil end
        if pm.guid ~= guid then
            pm.guid, pm.unit, pm.fid, pm.called = guid, u, nil, false
            if not pcall(pm.SetUnit, pm, u) then return nil end
        end
        if not pm.fid and pm.GetModelFileID then
            local ok2, fid = pcall(pm.GetModelFileID, pm)
            if ok2 and type(fid) == "number" and fid > 0 then pm.fid = fid end
        end
        return pm.fid
    end,
    UnitCreatureFamily = function(u) return UnitCreatureFamily and UnitCreatureFamily(u) end,
    UnitIsPlayer = function(u) return UnitIsPlayer(u) end,
    UnitCreatureType = function(u) return UnitCreatureType(u) end,
    UnitClassification = function(u) return UnitClassification(u) end,
    UnitGUID = function(u) return UnitGUID(u) end,
    UnitName = function(u) return (UnitName(u)) end,
    IsSecret = function(v) return issecret and v ~= nil and issecret(v) or false end,
    time = function() return time() end,
    GetItemInfo = function(id)
        if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(id) end
        return GetItemInfo(id)
    end,
    GetItemIcon = function(id)
        if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
        return GetItemIcon and GetItemIcon(id)
    end,
    PlayerSide = function()
        local f = UnitFactionGroup("player")
        return f == "Alliance" and "A" or f == "Horde" and "H" or nil
    end,
    IsQuestDone = function(id)
        if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then return C_QuestLog.IsQuestFlaggedCompleted(id) == true end
        return IsQuestFlaggedCompleted and IsQuestFlaggedCompleted(id) == true or false
    end,
    -- objectives { { text } } of a quest in the log, nil when it is not in the log
    QuestObjectives = function(id)
        local idx = (C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id))
            or (GetQuestLogIndexByID and GetQuestLogIndexByID(id))
        if not idx or idx == 0 then return nil end
        if C_QuestLog and C_QuestLog.GetQuestObjectives then return C_QuestLog.GetQuestObjectives(id) or {} end
        local out = {}
        for i = 1, (GetNumQuestLeaderBoards and GetNumQuestLeaderBoards(idx) or 0) do
            out[i] = { text = (GetQuestLogLeaderBoard(i, idx)) }
        end
        return out
    end,
    Money = function(c) return GetCoinTextureString and GetCoinTextureString(c) or nil end,
    -- reminder
    PlayerName = function()
        local n, r
        if UnitFullName then n, r = UnitFullName("player") end
        return n or UnitName("player"), (r and r ~= "" and r) or (GetRealmName and GetRealmName()) or "?"
    end,
    PlayerClass = function() return (UnitClass("player")) end,
    InstanceType = function() return (select(2, GetInstanceInfo())) end,
    InCombat = function()
        return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
    end,
    UnitCanAttack = function(u) return UnitCanAttack("player", u) end,
    UnitIsDead = function(u) return UnitIsDead(u) end,
    UnitLevel = function(u) return UnitLevel(u) end,
    GetItemCount = function(id)
        if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) end
        return GetItemCount(id)
    end,
    IsEquippedItem = function(id)
        if C_Item and C_Item.IsEquippedItem then return C_Item.IsEquippedItem(id) end
        return IsEquippedItem(id)
    end,
    ItemEquipLoc = function(id)
        local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if not f then return nil end
        return (select(4, f(id)))
    end,
    ItemHasUse = function(id)
        local f = (C_Item and C_Item.GetItemSpell) or GetItemSpell
        return f and f(id) ~= nil or false
    end,
    GetInventoryItemID = function(u, slot) return GetInventoryItemID(u, slot) end,
    EquipItemByName = function(id, slot)
        local f = (C_Item and C_Item.EquipItemByName) or EquipItemByName
        return f(id, slot)
    end,
    CanDualWield = function()
        if CanDualWield then return CanDualWield() and true or false end
        return IsPlayerSpell and IsPlayerSpell(674) or false   -- Dual Wield
    end,
}

local DB            -- sado_AtlasDB (account): learned facts, box and minimap settings
local box, mini
local here = { biomes = {} }

local DEFAULTS = {
    -- alpha: opacity of the box when the mouse is not over it (the author 2026-12-11), 0 to 1 (0 allowed since 1.9.4)
    box = { shown = true, locked = false, point = "TOP", x = 0, y = -180, alpha = 1 },
    minimap = { shown = true, angle = 200 },
    learned = { encounters = {}, npcs = {} },
    icons = { biome = {}, type = {} },
}

local function deepDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            deepDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99sado_Atlas|r: " .. tostring(msg)) end
NS.Print = Print

-- Text helpers shared with the atlas window -------------------------------------------------------------
function NS.BiomeText(b)
    return "|cff" .. (NS.BIOME_COLORS[b] or "ffffff") .. (L.BIOMES[b] or b) .. "|r"
end

function NS.BiomeList(biomes)
    if not biomes or #biomes == 0 then return "|cff808080" .. L.BOX_NO_BIOME .. "|r" end
    local t = {}
    for i, b in ipairs(biomes) do t[i] = NS.BiomeText(b) end
    return table.concat(t, ", ")
end

-- family / race label in the client's language (keys are the English names of the data)
function NS.FamilyText(f)
    local t = NS.L.FAMILY_NAMES
    return t and t[f] or f
end
function NS.FamilyList(fams, sep)
    local t = {}
    for i, f in ipairs(fams or {}) do t[i] = NS.FamilyText(f) end
    return table.concat(t, sep or ", ")
end

function NS.TypeText(id, name)
    return (id and L.TYPES[id]) or name or L.BOX_UNKNOWN_TYPE
end

-- Biomes as icon + name, for the box
function NS.BiomeIconList(biomes, sep)
    if not biomes or #biomes == 0 then return "|cff808080" .. L.BOX_NO_BIOME .. "|r" end
    local t = {}
    for i, b in ipairs(biomes) do t[i] = NS.IconTag(NS.BiomeIcon(b), 14) .. " " .. NS.BiomeText(b) end
    return table.concat(t, sep or "  ")
end

-- The info box ---------------------------------------------------------------------------------------------
local function TargetLine()
    local info = Core.UnitInfo("target")
    if info.none then return "|cff808080" .. L.BOX_NO_TARGET .. "|r" end
    if info.player then return L.BOX_TARGET .. ": " .. L.BOX_PLAYER end
    if info.hidden then
        local c = info.classif and L.CLASSIF[info.classif]
        return L.BOX_TARGET .. ": |cff808080" .. L.BOX_TYPE_HIDDEN .. "|r" .. (c and (" (" .. c .. ")") or "")
    end
    local s = L.BOX_TARGET .. ": " .. NS.IconTag(NS.TypeIcon(info.typeId), 14) .. " |cffffd100"
        .. NS.TypeText(info.typeId, info.typeName) .. "|r"
    local fams = Core.UnitFamilies("target")
    if #fams > 0 then s = s .. " |cffffffff" .. NS.FamilyList(fams) .. "|r" end
    local c = info.classif and L.CLASSIF[info.classif]
    if c then s = s .. " (" .. c .. ")" end
    return s
end

-- the target's model finished loading: its race may be known now
function NS.OnTargetModel(unit)
    if unit ~= "target" then return end
    NS.RefreshBox()
    NS.RemindTarget()
end

function NS.RefreshBox()
    if not box or not box:IsShown() then return end
    local where
    if here.zone or here.sub then
        where = here.zone and Core.AreaName(here.zone) or (here.zoneText or "")
        if here.sub and here.sub ~= here.zone then where = where .. " - " .. Core.AreaName(here.sub) end
    else
        where = (here.zoneText and here.zoneText ~= "") and here.zoneText or L.BOX_NO_ZONE
        if here.subText and here.subText ~= "" and here.subText ~= here.zoneText then where = where .. " - " .. here.subText end
    end
    box.line1:SetText(where)
    -- one biome per line (the author 2026-12-11)
    local n = math.max(1, #(here.biomes or {}))
    box.line2:SetText(NS.BiomeIconList(here.biomes, "\n"))
    box.line3:SetText(TargetLine())
    local w = math.max(box.line1:GetStringWidth() or 0, box.line3:GetStringWidth() or 0)
    for _, b in ipairs(here.biomes or {}) do
        box.measure:SetText(NS.BiomeIconList({ b }))
        w = math.max(w, box.measure:GetStringWidth() or 0)
    end
    box:SetWidth(math.max(140, w + 22))
    box:SetHeight(48 + n * 16)
end

function NS.RefreshAll()
    NS.RefreshBox()
    if NS.Book and NS.Book.Refresh then NS.Book.Refresh() end
end

function NS.UpdateHere()
    here = Core.Here()
    NS.here = here
    NS.RefreshBox()
    if NS.Book and NS.Book.OnHereChanged then NS.Book.OnHereChanged(here) end
    if NS.CharDB then
        -- a biome popup from the previous place goes away when the biomes change (the author: Stormwind's stayed in the Stockade)
        local shown = NS.ReminderUI.IsShown() and NS.ReminderUI.State()
        if shown and shown.isBiome and shown.key ~= NS.Reminder.BiomeKey(here.biomes) then NS.ReminderUI.Hide() end
        local ctx = NS.Reminder.CheckHere(here)
        if ctx then NS.ReminderUI.Show(ctx) end
    end
end

local function SaveBoxPos()
    local p, _, _, x, y = box:GetPoint(1)
    DB.box.point, DB.box.x, DB.box.y = p, x, y
end

local function CreateBox()
    box = CreateFrame("Button", "sado_AtlasBox", UIParent, "BackdropTemplate")
    box:SetSize(180, 58)
    box:SetFrameStrata("MEDIUM")
    box:SetClampedToScreen(true)
    if box.SetBackdrop then
        -- same look as the reminder popups and the wizard (the author 2026-12-11): dark ground, gold border
        box:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
                          edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", tile = true, tileSize = 32,
                          edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    end
    box.line1 = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    box.line1:SetPoint("TOPLEFT", 11, -10)
    box.line2 = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.line2:SetPoint("TOPLEFT", box.line1, "BOTTOMLEFT", 0, -4)
    box.line2:SetJustifyH("LEFT")
    box.line2:SetSpacing(2)
    box.measure = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.measure:Hide()
    box.line3 = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.line3:SetPoint("TOPLEFT", box.line2, "BOTTOMLEFT", 0, -4)
    box:SetMovable(true)
    box:EnableMouse(true)
    box:RegisterForDrag("LeftButton")
    box:RegisterForClicks("LeftButtonUp")
    box:SetScript("OnDragStart", function(self) if not DB.box.locked then self:StartMoving() end end)
    box:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SaveBoxPos() end)
    box:SetScript("OnClick", function() if NS.Book then NS.Book.Toggle() end end)
    box:SetScript("OnEnter", function(self)
        self:SetAlpha(1)
        NS.AnchorBoxTooltip(self)
        GameTooltip:AddLine(L.TITLE)
        GameTooltip:AddLine(L.CLICK_HINT, 1, 1, 1, true)
        GameTooltip:AddLine(L.ALPHA_HINT:format(math.floor((DB.box.alpha or 1) * 100 + 0.5)), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", function(self) GameTooltip:Hide(); NS.ApplyBoxAlpha() end)
    -- Ctrl + mouse wheel: opacity when the mouse is not over the box
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(self, delta)
        if not (IsControlKeyDown and IsControlKeyDown()) then return end
        NS.SetBoxAlpha((DB.box.alpha or 1) + delta * 0.1)
        if self:GetScript("OnEnter") then self:GetScript("OnEnter")(self) end
    end)
    box:ClearAllPoints()
    box:SetPoint(DB.box.point, UIParent, DB.box.point, DB.box.x, DB.box.y)
    box:SetShown(DB.box.shown)
    NS.box = box
    NS.ApplyBoxAlpha()
end

-- The minimap button --------------------------------------------------------------------------------------
local function PlaceMini()
    local a = math.rad(DB.minimap.angle)
    mini:ClearAllPoints()
    mini:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
end

local function CreateMini()
    mini = CreateFrame("Button", "sado_AtlasMinimapButton", Minimap)
    mini:SetSize(31, 31)
    mini:SetFrameStrata("MEDIUM")
    mini:SetFrameLevel(8)
    mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mini:RegisterForDrag("LeftButton")
    mini:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = mini:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 7, -5)
    local border = mini:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    mini:SetScript("OnClick", function(_, button)
        if button == "RightButton" then NS.ToggleBox() else NS.Book.Toggle() end
    end)
    mini:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            DB.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            PlaceMini()
        end)
    end)
    mini:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mini:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L.TITLE)
        GameTooltip:AddLine(L.MINIMAP_HINT, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    mini:SetScript("OnLeave", function() GameTooltip:Hide() end)
    PlaceMini()
    mini:SetShown(DB.minimap.shown)
    NS.mini = mini
end

function NS.ToggleBox()
    DB.box.shown = not DB.box.shown
    box:SetShown(DB.box.shown)
    NS.RefreshBox()
end

-- Learning in raids: the subzone of each encounter, the npc / type / subzone of each boss unit. -----------
local currentEncounter
local itemRefreshPending
local wizardAsked

-- Item reminders (EXPERIMENTAL, sado_Atlas_Reminder.lua) ----------------------------------------------------
function NS.RemindTarget()
    local ctx = NS.Reminder.CheckTarget("target")
    if ctx then NS.ReminderUI.Show(ctx) end
end
local function LearnBosses()
    for i = 1, 5 do
        Core.LearnUnit(DB.learned, "boss" .. i, here, currentEncounter)
    end
end

-- Events --------------------------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
NS.eventFrame = ev
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        sado_AtlasDB = sado_AtlasDB or {}
        DB = sado_AtlasDB
        deepDefaults(DB, DEFAULTS)
        NS.DB = DB
        NS.MigrateIcons(DB)
        NS.Profiles.Init()
        CreateBox()
        CreateMini()
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
                              "ZONE_CHANGED_NEW_AREA", "PLAYER_TARGET_CHANGED", "UNIT_CLASSIFICATION_CHANGED",
                              "ENCOUNTER_START", "ENCOUNTER_END", "INSTANCE_ENCOUNTER_ENGAGE_UNIT",
                              "GET_ITEM_INFO_RECEIVED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
            ev:RegisterEvent(e)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        Core.BuildIndex()       -- area names are in the client's language once the world is loaded
        NS.UpdateHere()
        if not NS.CharDB.reminder.wizardDone and not wizardAsked then
            wizardAsked = true
            local function ask() if not NS.Env.InCombat() then NS.ReminderUI.ShowWizard() end end
            if C_Timer and C_Timer.After then C_Timer.After(3, ask) else ask() end
        end
    elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED_NEW_AREA" then
        NS.UpdateHere()
    elseif event == "PLAYER_TARGET_CHANGED" or event == "UNIT_CLASSIFICATION_CHANGED" then
        if event == "PLAYER_TARGET_CHANGED" then Core.TargetChanged() end
        NS.RefreshBox()
        if event == "PLAYER_TARGET_CHANGED" then NS.RemindTarget() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        NS.ReminderUI.Hide()     -- before the lockdown: the popup has secure Use buttons
        NS.Reminder.OnCombatStart()
    elseif event == "PLAYER_REGEN_ENABLED" then
        local back = NS.Reminder.OnCombatEnd()
        if back then NS.ReminderUI.ShowPutBack(back) else NS.RemindTarget() end
    elseif event == "ENCOUNTER_START" then
        local id, name = ...
        currentEncounter = id
        NS.UpdateHere()
        Core.LearnEncounter(DB.learned, id, name, here)
        LearnBosses()
    elseif event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
        LearnBosses()
    elseif event == "ENCOUNTER_END" then
        currentEncounter = nil
        local back = NS.Reminder.OnEncounterEnd()
        if back then NS.ReminderUI.ShowPutBack(back) end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- items load one by one: redraw the atlas once, a moment after the last one
        if not itemRefreshPending and NS.Book and NS.Book.IsShown() then
            itemRefreshPending = true
            local function go() itemRefreshPending = false; NS.Book.Refresh() end
            if C_Timer and C_Timer.After then C_Timer.After(0.2, go) else go() end
        end
    end
end)

-- Slash ---------------------------------------------------------------------------------------------------
local function ShowLearned()
    local any = false
    for id, e in pairs(DB.learned.encounters) do
        any = true
        Print(L.LEARNED_ENC:format(tostring(e.name or id), e.sub and Core.AreaName(e.sub) or tostring(e.subText)))
    end
    for npc, r in pairs(DB.learned.npcs) do
        any = true
        Print(L.LEARNED_NPC:format(tostring(r.name), npc, NS.TypeText(r.typeId, r.typeName),
            r.sub and Core.AreaName(r.sub) or tostring(r.subText)))
    end
    if not any then Print(L.LEARNED_NONE) end
end

-- tooltip beside the box, never over it: above when the box sits in the lower half of the screen,
-- below otherwise; aligned on the box edge nearest the screen centre
function NS.AnchorBoxTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    local x, y = owner:GetCenter()
    local sw, sh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    local low = y and sh > 0 and y < sh / 2
    local right = x and sw > 0 and x > sw / 2
    local h = right and "RIGHT" or "LEFT"
    if low then
        GameTooltip:SetPoint("BOTTOM" .. h, owner, "TOP" .. h, 0, 6)
    else
        GameTooltip:SetPoint("TOP" .. h, owner, "BOTTOM" .. h, 0, -6)
    end
end

-- box opacity when the mouse is not over it
function NS.SetBoxAlpha(a)
    a = tonumber(a)
    if not a then return end
    a = math.max(0, math.min(1, math.floor(a * 10 + 0.5) / 10))  -- 0 allowed (the author 2026-12-12)
    DB.box.alpha = a
    NS.ApplyBoxAlpha()
    return a
end
function NS.ApplyBoxAlpha()
    if not box then return end
    if box.IsMouseOver and box:IsMouseOver() then box:SetAlpha(1) else box:SetAlpha(DB.box.alpha or 1) end
end

SLASH_SADOATLAS1 = "/satlas"
SlashCmdList.SADOATLAS = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "" then NS.Book.Toggle()
    elseif msg == "box" then NS.ToggleBox()
    elseif msg:match("^alpha") then
        local n = tonumber(msg:match("^alpha%s+(%d+)"))
        if n then Print(L.ALPHA_SET:format(math.floor(NS.SetBoxAlpha(n / 100) * 100 + 0.5)))
        else Print(L.ALPHA_SET:format(math.floor((DB.box.alpha or 1) * 100 + 0.5))) end
    elseif msg == "lock" then
        DB.box.locked = not DB.box.locked
        Print(DB.box.locked and L.LOCKED or L.UNLOCKED)
    elseif msg == "minimap" then
        DB.minimap.shown = not DB.minimap.shown
        mini:SetShown(DB.minimap.shown)
    elseif msg == "learned" then ShowLearned()
    elseif msg == "icons" then NS.ToggleIconPicker()
    elseif msg == "setup" then NS.ReminderUI.ShowWizard()
    elseif msg == "target" then
        -- what the game gives about the target (to understand an "Unknown type")
        local n, id = UnitCreatureType("target")
        local issec = _G.issecretvalue
        Print(("UnitCreatureType: %s (%s), id %s (%s), classification %s, guid %s"):format(
            issec and issec(n) and "<secret>" or tostring(n), type(n), issec and issec(id) and "<secret>" or tostring(id),
            type(id), tostring(UnitClassification("target")), tostring(UnitGUID("target"))))
        local fid = NS.Env.UnitModelFile("target")
        Print(("Model file: %s -> %s; creature family: %s; families: %s"):format(tostring(fid),
            tostring(fid and D.MODEL_FAMILY and D.MODEL_LABELS[D.MODEL_FAMILY[fid] or 0] or "unknown"),
            tostring(NS.Env.UnitCreatureFamily("target")), table.concat(Core.UnitFamilies("target"), ", ")))
    elseif msg == "reminder" then
        local r = NS.CharDB.reminder
        r.enabled = not r.enabled
        Print(r.enabled and L.REMIND_ON or L.REMIND_OFF)
    elseif msg == "reset" then
        DB.box.point, DB.box.x, DB.box.y = DEFAULTS.box.point, DEFAULTS.box.x, DEFAULTS.box.y
        DB.minimap.angle = DEFAULTS.minimap.angle
        box:ClearAllPoints()
        box:SetPoint(DB.box.point, UIParent, DB.box.point, DB.box.x, DB.box.y)
        PlaceMini()
        Print(L.RESET_DONE)
    else Print(L.HELP) end
end
