-- sado_Atlas_Origins.lua -- where an item comes from, for the item tooltips of the atlas (D.SOURCES).
-- Origins.Lines(id) is pure (game state through NS.Env) and returns { text, r, g, b } lines; Origins.AddTo(tt, id)
-- writes them to a tooltip. Rules (the author 2026-12-11): the 3 best sources then "and N more"; a world drop shows only
-- "World drop"; a quest shows its giver, zone and how far the player is (done, in the log with objectives, chain
-- step n/N); vendors and recipes in the same format; ~ marks a web source (new raids).
local _, NS = ...
local D = NS.Data
local L = setmetatable({}, { __index = function(_, k) return NS.L[k] end }) -- follows NS.SetLocale

local Origins = {}
NS.Origins = Origins

local SHOWN = 3
local GOLD, WHITE, GREY, GREEN, YELLOW = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.6, 0.6, 0.6 }, { 0.25, 1, 0.25 }, { 1, 1, 0.3 }
local DONE_ICON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t"

local function line(out, text, c, indent)
    out[#out + 1] = { (indent and "   " or "") .. text, c[1], c[2], c[3] }
end

local function place(name, zone)
    if name and zone then return name .. " (" .. zone .. ")" end
    return name or zone or "?"
end

local function chance(e)
    if not e.chance then return "" end
    local c = e.chance
    local s = c >= 10 and string.format("%.0f%%", c) or c >= 1 and string.format("%.1f%%", c) or string.format("%.2f%%", c)
    return " " .. s
end

local function web(e) return e.web and " ~" or "" end

local function standing(n)
    return n and (_G["FACTION_STANDING_LABEL" .. n] or L.STANDINGS[n]) or ""
end

-- quest progress lines: done / in the log (objectives) / chain step / not started
-- quest title in the client's language when the client knows it (the data holds the English title)
local function QuestTitle(id, title)
    if NS.L.LANG ~= "en" and id and C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local t = C_QuestLog.GetTitleForQuestID(id)
        if type(t) == "string" and t ~= "" then return t end
    end
    return title or "?"
end
NS.QuestTitle = QuestTitle

local function questStatus(out, q)
    local E = NS.Env
    if E.IsQuestDone(q.id) then
        line(out, DONE_ICON .. " " .. L.ORIGIN_DONE, GREEN, true)
        return
    end
    local function inLog(id, label)
        local objs = E.QuestObjectives(id)
        if not objs then return false end
        local parts = {}
        for _, o in ipairs(objs) do
            if o.text and o.text ~= "" then parts[#parts + 1] = o.text end
        end
        line(out, label .. (#parts > 0 and (": " .. table.concat(parts, ", ")) or ""), YELLOW, true)
        return true
    end
    local chain = q.chain
    if chain then
        local k
        for i, step in ipairs(chain) do
            if not E.IsQuestDone(step.id) then k = i; break end
        end
        k = k or #chain
        local step = chain[k]
        local label = string.format(L.ORIGIN_STEP, k, #chain, QuestTitle(step.id, step.title))
        if not inLog(step.id, label .. " - " .. L.ORIGIN_IN_LOG) then
            line(out, label, k > 1 and YELLOW or GREY, true)
        end
        return
    end
    if not inLog(q.id, L.ORIGIN_IN_LOG) then line(out, L.ORIGIN_NOT_STARTED, GREY, true) end
end


local function questLine(out, q, prefix, indent)
    local who = q.giver and place(q.giver, q.zone)
        or q.startItemName and (string.format(L.ORIGIN_STARTS_FROM, q.startItemName) .. (q.zone and (", " .. q.zone) or ""))
        or q.zone
    line(out, prefix .. QuestTitle(q.id, q.title) .. (who and (" - " .. who) or "") .. (q.choice and (" " .. L.ORIGIN_CHOICE) or "") .. web(q),
        WHITE, indent)
    questStatus(out, q)
end

local function money(c)
    local E = NS.Env
    return E.Money and E.Money(c) or (math.floor(c / 10000) .. "g " .. math.floor(c / 100) % 100 .. "s " .. c % 100 .. "c")
end

local WRITE = {}
WRITE.drop = function(out, e) line(out, L.ORIGIN_DROP .. place(e.npc, e.zone) .. chance(e) .. web(e), WHITE) end
WRITE.world = function(out, e)
    line(out, L.ORIGIN_WORLD .. (e.lo and e.hi and (" (" .. string.format(L.ORIGIN_LEVELS, e.lo, e.hi) .. ")") or ""), WHITE)
end
WRITE.quest = function(out, e) questLine(out, e, L.ORIGIN_QUEST) end
WRITE.vendor = function(out, e)
    local s = L.ORIGIN_VENDOR .. place(e.npc, e.zone) .. (e.cost and (" " .. money(e.cost)) or "")
    if e.limited then s = s .. " " .. L.ORIGIN_LIMITED end
    line(out, s .. web(e), WHITE)
    if e.rep then line(out, string.format(L.ORIGIN_REQUIRES, e.rep .. " " .. standing(e.standing)), GREY, true) end
end
WRITE.rep = function(out, e)
    line(out, L.ORIGIN_REP .. e.rep .. " " .. standing(e.standing) .. (e.npc and (" - " .. place(e.npc, e.zone)) or ""), WHITE)
end
WRITE.craft = function(out, e)
    line(out, L.ORIGIN_CRAFT .. (e.prof or "?") .. (e.skill and (" (" .. e.skill .. ")") or ""), WHITE)
end
WRITE.object = function(out, e) line(out, L.ORIGIN_OBJECT .. place(e.name, e.zone) .. chance(e) .. web(e), WHITE) end
WRITE.container = function(out, e) line(out, L.ORIGIN_CONTAINER .. (e.name or ("item " .. tostring(e.item))) .. chance(e), WHITE) end
WRITE.gift = function(out, e) line(out, L.ORIGIN_GIFT .. place(e.npc, e.zone), WHITE) end
WRITE.pvp = function(out, e)
    line(out, L.ORIGIN_PVP .. (e.rank and (string.format(L.ORIGIN_RANK, e.rank) .. " ") or "") .. place(e.npc, e.zone), WHITE)
end
WRITE.combine = function(out, e)
    local names = {}
    for i, p in ipairs(e.parts) do names[i] = p.name or "?" end
    line(out, L.ORIGIN_COMBINE .. table.concat(names, " + ") .. web(e), WHITE)
    for _, p in ipairs(e.parts) do
        if p.npc then line(out, (p.name or "?") .. ": " .. place(p.npc, p.zone) .. chance(p), GREY, true) end
    end
end
WRITE.summon = function(out, e)
    line(out, L.ORIGIN_SUMMON .. (e.name or "?") .. web(e), WHITE)
    if e.quest then questLine(out, e.quest, L.ORIGIN_QUEST, true) end
end

-- the sources the player's side can use, in the data's order
function Origins.Visible(id)
    local s = D.SOURCES and D.SOURCES[id]
    if not s then return nil end
    local side = NS.Env.PlayerSide and NS.Env.PlayerSide()
    local list = {}
    for _, e in ipairs(s.list) do
        if not (side and e.side and e.side ~= side) then list[#list + 1] = e end
    end
    return list, s
end

function Origins.Lines(id)
    local out = {}
    line(out, L.ORIGIN_TITLE, GOLD)
    local list, s = Origins.Visible(id)
    if not list then
        line(out, L.ORIGIN_UNKNOWN, GREY)
        return out
    end
    if #list == 0 then
        line(out, L.ORIGIN_OTHER_SIDE, GREY)
        return out
    end
    for i = 1, math.min(SHOWN, #list) do WRITE[list[i].type](out, list[i]) end
    if #list > SHOWN then line(out, string.format(L.ORIGIN_MORE, #list - SHOWN), GREY) end
    if s.retired then line(out, L.ORIGIN_RETIRED, GREY) end
    return out
end

function Origins.AddTo(tt, id)
    tt:AddLine(" ")
    for _, l in ipairs(Origins.Lines(id)) do tt:AddLine(l[1], l[2], l[3], l[4], true) end
end
