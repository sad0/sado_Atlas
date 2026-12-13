-- sado_Atlas_Icons.lua -- icons of the biomes and creature types, and the picker (/satlas icons).
-- The game has no icon of its own for a biome or a creature type (the biome items show gear icons), so
-- these are game icons chosen for their look. The first candidate is the default; the picker lets the
-- player choose another (sado_AtlasDB.icons). A candidate missing from the client shows as an empty square.
-- Creature types 1-7: the default is the icon of the hunter's tracking spell for that type (SpellMisc.db2
-- SpellIconFileDataID, build 70399): Track Beasts 1494, Track Dragonkin 19879, Track Demons 19878,
-- Track Elementals 19880, Track Giants 19882, Track Undead 19884, Track Humanoids 19883. No tracking
-- exists for Mechanical, Critter or Aberration. Every name was checked in the wowdev community listfile.
local _, NS = ...

local P = "Interface\\Icons\\"

-- 2026-12-11: the author's choices became the defaults (candidate swapped with the first). Saved choices are swapped the
-- same way once (NS.MigrateIcons, sado_AtlasDB.iconsV = 2) so everyone keeps the icon they see.
NS.ICON_SWAP_V2 = { biome = { wasteland = 3, mountainous = 2, snowy = 3, underground = 4, desert = 2, forest = 4 } }
function NS.MigrateIcons(db)
    if (db.iconsV or 1) >= 2 then return end
    for kind, swaps in pairs(NS.ICON_SWAP_V2) do
        local t = db.icons and db.icons[kind]
        if t then
            for key, i in pairs(swaps) do
                if t[key] == i then t[key] = nil elseif t[key] == 1 then t[key] = i end
            end
        end
    end
    db.iconsV = 2
end
NS.ICON_CANDIDATES = {
    biome = {
        forest = { "INV_Misc_Herb_02", "Ability_Druid_ForceofNature", "Spell_Nature_Tranquility", "Spell_Nature_ProtectionformNature", "Spell_Nature_ResistNature" },
        swamp = { "Spell_Nature_Drowsy", "Ability_Hunter_Pet_Crocolisk", "Spell_Nature_NullifyPoison", "INV_Misc_Herb_11", "Spell_Nature_AbolishMagic" },
        wasteland = { "Ability_Creature_Disease_02", "INV_Misc_Bone_HumanSkull_01", "Spell_Shadow_CreepingPlague", "Spell_Shadow_DeathScream", "INV_Misc_Dust_01" },
        desert = { "INV_Misc_Dust_02", "Spell_Nature_Earthquake", "Ability_Hunter_Pet_Scorpid", "INV_Misc_Bone_01", "Spell_Fire_SoulBurn" },
        snowy = { "Spell_Frost_ArcticWinds", "Spell_Frost_IceStorm", "Spell_Frost_FrostArmor02", "Spell_Frost_FrostNova", "Spell_Frost_WizardMark" },
        mountainous = { "INV_Stone_10", "Spell_Nature_StoneSkinTotem", "INV_Ore_Mithril_02", "Spell_Nature_EarthBindTotem", "Ability_Warrior_Sunder" },
        haunted = { "Spell_Shadow_Haunting", "Spell_Shadow_ShadeTrueSight", "Ability_Creature_Cursed_02", "Spell_Shadow_AuraOfDarkness", "Spell_Holy_SenseUndead" },
        underground = { "Spell_Nature_Earthquake", "Trade_Mining", "INV_Misc_Lantern_01", "INV_Pick_02", "INV_Stone_15" },
        stronghold = { "INV_BannerPVP_02", "Ability_Warrior_DefensiveStance", "Spell_Holy_DevotionAura", "INV_Shield_06", "INV_Misc_Key_03" },
        volcanic = { "Spell_Fire_Volcano", "Spell_Fire_LavaSpawn", "INV_Elemental_Primal_Fire", "Spell_Fire_Fire", "Spell_Fire_Incinerate" },
    },
    type = {
        [1] = { "Ability_Tracking", "Ability_Hunter_BeastTaming", "Ability_Hunter_Pet_Wolf", "Pet_Type_Beast", "Ability_Druid_CatForm" },
        [2] = { "INV_Misc_Head_Dragon_01", "INV_Misc_Head_Dragon_Black", "Pet_Type_Dragon", "Ability_Hunter_Pet_DragonHawk" },
        [3] = { "Spell_Shadow_SummonFelHunter", "Spell_Shadow_Metamorphosis", "Spell_Shadow_SummonImp", "Spell_Shadow_SummonVoidWalker" },
        [4] = { "Spell_Frost_SummonWaterElemental", "Pet_Type_Elemental", "INV_Elemental_Primal_Earth", "Spell_Nature_EarthElemental_Totem" },
        [5] = { "Ability_Racial_Avatar", "Ability_Warrior_Titansgrip", "INV_Stone_15", "Ability_Warrior_WarCry", "Spell_Nature_Strength" },
        [6] = { "Spell_Shadow_DarkSummoning", "Spell_Shadow_RaiseDead", "INV_Misc_Bone_HumanSkull_01", "Pet_Type_Undead", "Spell_Shadow_AnimateDead" },
        [7] = { "Spell_Holy_PrayerOfHealing", "INV_Misc_Head_Human_01", "Pet_Type_Humanoid", "Achievement_Character_Human_Male", "INV_Misc_Head_Orc_01" },
        [8] = { "Pet_Type_Critter", "Spell_Magic_PolymorphChicken", "Ability_Hunter_Pet_Boar", "INV_Misc_Food_15" },
        [9] = { "Trade_Engineering", "INV_Gizmo_02", "Pet_Type_Mechanical", "INV_Misc_Gear_01" },
        [10] = { "INV_Misc_QuestionMark" },
        [11] = { "Spell_Nature_StoneClawTotem", "Spell_Nature_ManaRegenTotem" },
        [12] = { "INV_Box_PetCarrier_01", "Pet_Type_Critter" },
        [13] = { "Spell_Nature_AbolishMagic", "Spell_Shadow_PlagueCloud" },
        [14] = { "Pet_Type_Beast", "INV_Box_PetCarrier_01" },
        [15] = { "INV_Misc_AhnQirajTrinket_05", "Spell_Shadow_UnholyFrenzy", "Spell_Shadow_ShadowWordDominate", "Spell_Shadow_Charm" },
    },
}

local function choice(kind, key)
    local db = NS.DB and NS.DB.icons
    local idx = db and db[kind] and db[kind][key] or 1
    local list = NS.ICON_CANDIDATES[kind][key]
    if not list then return nil end
    return P .. (list[idx] or list[1])
end
function NS.BiomeIcon(key) return choice("biome", key) end
function NS.TypeIcon(id) return id and choice("type", id) or (P .. "INV_Misc_QuestionMark") end

-- inline texture for FontStrings: |T path:size|t
function NS.IconTag(path, size) return path and ("|T" .. path .. ":" .. (size or 14) .. "|t") or "" end

-- Picker window -----------------------------------------------------------------------------------------
local picker
local function Build()
    local L = NS.L
    local D = NS.Data
    picker = CreateFrame("Frame", "sado_AtlasIconPicker", UIParent, "BasicFrameTemplateWithInset")
    picker:SetSize(460, 560)
    picker:SetPoint("CENTER", 0, 20)
    picker:SetFrameStrata("DIALOG")
    picker:SetMovable(true)
    picker:EnableMouse(true)
    picker:RegisterForDrag("LeftButton")
    picker:SetScript("OnDragStart", picker.StartMoving)
    picker:SetScript("OnDragStop", picker.StopMovingOrSizing)
    tinsert(UISpecialFrames, "sado_AtlasIconPicker")
    local t = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("TOP", 0, -5)
    t:SetText(L.ICONS_TITLE)
    local hint = picker:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", 14, -30)
    hint:SetText(L.ICONS_HINT)
    picker.buttons = {}
    local rows = {}
    for _, b in ipairs(D.BIOMES) do rows[#rows + 1] = { "biome", b, L.BIOMES[b] } end
    for _, id in ipairs({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 15 }) do rows[#rows + 1] = { "type", id, L.TYPES[id] } end
    for r, row in ipairs(rows) do
        local y = -48 - (r - 1) * 25
        local label = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("TOPLEFT", 14, y - 5)
        label:SetWidth(200)
        label:SetJustifyH("LEFT")
        label:SetText(row[3])
        for i, name in ipairs(NS.ICON_CANDIDATES[row[1]][row[2]]) do
            local btn = CreateFrame("Button", nil, picker)
            btn:SetSize(22, 22)
            btn:SetPoint("TOPLEFT", 220 + (i - 1) * 42, y)
            btn.tex = btn:CreateTexture(nil, "ARTWORK")
            btn.tex:SetAllPoints()
            btn.tex:SetTexture(P .. name)
            btn.sel = btn:CreateTexture(nil, "OVERLAY")
            btn.sel:SetTexture("Interface\\Buttons\\CheckButtonHilight")
            btn.sel:SetBlendMode("ADD")
            btn.sel:SetPoint("TOPLEFT", -4, 4)
            btn.sel:SetPoint("BOTTOMRIGHT", 4, -4)
            btn.num = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            btn.num:SetPoint("LEFT", btn, "RIGHT", 2, 0)
            btn.num:SetText(i)
            btn.kind, btn.key, btn.idx, btn.name = row[1], row[2], i, name
            btn:SetScript("OnClick", function(self)
                NS.DB.icons[self.kind] = NS.DB.icons[self.kind] or {}
                NS.DB.icons[self.kind][self.key] = self.idx
                NS.RefreshIconPicker()
                NS.RefreshAll()
            end)
            btn:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(self.name); GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
            picker.buttons[#picker.buttons + 1] = btn
        end
    end
    picker:Hide()   -- a new frame is shown; the toggle below opens it
end

function NS.RefreshIconPicker()
    if not picker then return end
    for _, b in ipairs(picker.buttons) do
        local cur = NS.DB.icons[b.kind] and NS.DB.icons[b.kind][b.key] or 1
        b.sel:SetShown(cur == b.idx)
    end
end

function NS.ToggleIconPicker()
    if not picker then Build() end
    if picker:IsShown() then picker:Hide() else picker:Show(); NS.RefreshIconPicker() end
end
function NS.IconPickerShown() return picker and picker:IsShown() or false end
function NS.__pickerButtons() return picker and picker.buttons or {} end
