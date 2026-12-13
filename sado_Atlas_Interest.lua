-- sado_Atlas_Interest.lua -- what the player's spec wants: the stat weights of the spec, used by "Usable by me".
-- Choices of the author (2026-12-13): WoWSims Forever weights only (D.WEIGHTS, tools/gen_weights.py), the highest
-- tier, precision not critical; spec detected from the talents (the tree with the most points, so the active talent
-- group with dual spec), changeable in the wizard; an item's condition (against a creature type, in a biome) counts
-- as met. 1.15.0: the "filter by interest" sort and its value were removed (the author: "enlève le filtre par
-- intérêt"); the detected spec now feeds "Usable by me" ("on peut quand même utiliser la spé détectée").
-- Pure: the game goes through NS.Env (TalentTabs, ItemStats, ItemTooltipLines).
local _, NS = ...
local I = {}
NS.Interest = I

local D = NS.Data
local cache = {}
local specMemo          -- { spec, cls, tree } until the next Invalidate (talents, wizard, item info)

function I.Invalidate() cache = {}; specMemo = nil end

-- talent trees { { name, points } } of the active group; the one with the most points (nil without points)
function I.DetectTree()
    local tabs = NS.Env.TalentTabs and NS.Env.TalentTabs() or {}
    local best, most = nil, 0
    for i, t in ipairs(tabs) do
        if (t.points or 0) > most then best, most = i, t.points end
    end
    return best
end

-- the tree used: the one picked in the wizard (NS.CharDB.spec), else the detected one, else the first
function I.Tree()
    local pick = NS.CharDB and NS.CharDB.spec
    if type(pick) == "number" and pick >= 1 and pick <= 3 then return pick, false end
    local t = I.DetectTree()
    return t or 1, t ~= nil
end

function I.TreeName(tree)
    local tabs = NS.Env.TalentTabs and NS.Env.TalentTabs() or {}
    return tabs[tree] and tabs[tree].name or ("#" .. tostring(tree))
end

function I.Spec()
    if specMemo then return specMemo[1], specMemo[2], specMemo[3] end
    local cls = NS.Env.PlayerClassFile and NS.Env.PlayerClassFile()
    local tree = I.Tree()
    local byClass = cls and D.WEIGHTS and D.WEIGHTS[cls]
    specMemo = { byClass and byClass[tree], cls, tree }
    return specMemo[1], cls, tree
end

-- Conditional bonuses of the tooltip ("Equip: +81 Attack Power when fighting Undead."), counted as met.
-- Only lines with a condition word: the plain bonuses are in the item stats already.
local COND = { "when fighting", "against", "versus", "while in", "when in", "contre", "lorsque", "quand vous combattez" }
local KEYS = {
    { "attack power", "ITEM_MOD_ATTACK_POWER_SHORT" }, { "puissance d'attaque", "ITEM_MOD_ATTACK_POWER_SHORT" },
    { "healing", "ITEM_MOD_SPELL_HEALING_DONE_SHORT" }, { "soins", "ITEM_MOD_SPELL_HEALING_DONE_SHORT" },
    { "spell damage", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" }, { "magical spells", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" },
    { "spell power", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" }, { "sorts", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" },
    { "critical strike", "ITEM_MOD_CRIT_RATING_SHORT" }, { "coup critique", "ITEM_MOD_CRIT_RATING_SHORT" },
    { "hit", "ITEM_MOD_HIT_RATING_SHORT" }, { "toucher", "ITEM_MOD_HIT_RATING_SHORT" },
    { "strength", "ITEM_MOD_STRENGTH_SHORT" }, { "force", "ITEM_MOD_STRENGTH_SHORT" },
    { "agility", "ITEM_MOD_AGILITY_SHORT" }, { "agilité", "ITEM_MOD_AGILITY_SHORT" },
    { "stamina", "ITEM_MOD_STAMINA_SHORT" }, { "endurance", "ITEM_MOD_STAMINA_SHORT" },
    { "armor", "RESISTANCE0_NAME" }, { "armure", "RESISTANCE0_NAME" },
}
function I.Conditional(lines)
    local out = {}
    for _, line in ipairs(lines or {}) do
        local low = type(line) == "string" and line:lower() or ""
        local cond = false
        for _, c in ipairs(COND) do if low:find(c, 1, true) then cond = true end end
        local n = cond and tonumber(low:match("%+?(%d+)"))
        if n then
            for _, k in ipairs(KEYS) do
                if low:find(k[1], 1, true) then out[k[2]] = (out[k[2]] or 0) + n; break end
            end
        end
    end
    return out
end

-- interest of an item for the current spec: a number (0 = no stat the spec wants), nil while the game has not
-- loaded the item
function I.Score(it)
    local spec, cls, tree = I.Spec()
    if not spec then return nil end
    local key = it.id .. ":" .. tostring(cls) .. ":" .. tree
    if cache[key] ~= nil then return cache[key] or nil end
    local stats = NS.Env.ItemStats and NS.Env.ItemStats(it.id)
    -- not in the game's cache yet: remembered as unknown until GET_ITEM_INFO_RECEIVED clears the cache (no API
    -- call per target change)
    if not stats then cache[key] = false; return nil end
    local w, s = spec.w, 0
    for k, v in pairs(stats) do s = s + (w[k] or 0) * (tonumber(v) or 0) end
    for k, v in pairs(I.Conditional(NS.Env.ItemTooltipLines and NS.Env.ItemTooltipLines(it.id))) do s = s + (w[k] or 0) * v end
    s = math.floor(s * 10 + 0.5) / 10
    cache[key] = s
    return s
end

-- Stats that do not make an item "for" a spec: armor and stamina are on every piece, so an item that gives only
-- those (or only a proc / a use effect) is never judged useless.
local NEUTRAL = { RESISTANCE0_NAME = true, ITEM_MOD_STAMINA_SHORT = true }

-- true when the item is for another spec: its stats are known, it gives at least one stat other than armor and
-- stamina (conditions counted as met), and none the spec wants (score 0). Unknown items and specs: false (kept).
function I.Useless(it)
    local spec = I.Spec()
    if not spec then return false end
    local s = I.Score(it)
    if s == nil or s > 0 then return false end
    local stats = NS.Env.ItemStats and NS.Env.ItemStats(it.id) or {}
    for k in pairs(stats) do if not NEUTRAL[k] then return true end end
    for k in pairs(I.Conditional(NS.Env.ItemTooltipLines and NS.Env.ItemTooltipLines(it.id))) do
        if not NEUTRAL[k] then return true end
    end
    return false
end

return I
