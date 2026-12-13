-- sado_Atlas_Book.lua -- the atlas window, inspired by the Encounter Journal and AtlasLoot.
-- 1.12.0 (the author 2026-12-13): flat and dark, tabs on top: Zones (one column per biome, click a header icon to
-- filter), Dungeons and Raids (the instances on the left, open raids first and a button for the classic ones; the
-- bosses grouped by wing in the middle; on the right the selected boss: 3D models of every enemy, then its sheet
-- with the items that work against it and where it stands), Items (by biome or by type, "in my bags", "usable by
-- me"). A search box finds zones, bosses and items.
-- Rows are virtual (FauxScrollFrameTemplate): only the visible rows exist as frames.
local _, NS = ...
local Core = NS.Core
local L = NS.L
local D = NS.Data

local Book = {}
NS.Book = Book

local ROW_H = 18

local function grey(s) return "|cff808080" .. s .. "|r" end
local function gold(s) return "|cffffd100" .. s .. "|r" end

-- Row builders (pure: no frames; tested) -----------------------------------------------------------------
-- A row: { kind, text, indent, cells = { { icon, dim, tip } | false }, packed, right, here, tip = { lines } }
local function BiomeCells(own, inherited)
    local has, inh = {}, {}
    for _, b in ipairs(own or {}) do has[b] = true end
    for _, b in ipairs(inherited or {}) do inh[b] = true end
    local cells = {}
    for i, b in ipairs(D.BIOMES) do
        if has[b] then cells[i] = { icon = NS.BiomeIcon(b), tip = L.BIOMES[b] }
        elseif inh[b] then cells[i] = { icon = NS.BiomeIcon(b), inherited = true, tip = L.BIOMES[b] .. " (" .. L.INHERITS .. ")" }
        else cells[i] = false end
    end
    return cells
end

-- zone (common) biomes always first on each line, not dimmed (the author 2026-12-11), whether the wing
-- also lists them or only inherits them; then the wing's other biomes
local function PackedBiomes(biomes, inherited)
    local cells, has, done = {}, {}, {}
    for _, b in ipairs(biomes or {}) do has[b] = true end
    for _, b in ipairs(inherited or {}) do
        if not done[b] then
            done[b] = true
            cells[#cells + 1] = has[b] and { icon = NS.BiomeIcon(b), tip = L.BIOMES[b] }
                or { icon = NS.BiomeIcon(b), inherited = true, tip = L.BIOMES[b] .. " (" .. L.INHERITS .. ")" }
        end
    end
    for _, b in ipairs(biomes or {}) do
        if not done[b] then
            done[b] = true
            cells[#cells + 1] = { icon = NS.BiomeIcon(b), tip = L.BIOMES[b] }
        end
    end
    return cells
end

local function BiomeNames(biomes)
    if not biomes or #biomes == 0 then return grey(L.BOX_NO_BIOME) end
    local t = {}
    for i, b in ipairs(biomes) do t[i] = NS.BiomeText(b) end
    return table.concat(t, ", ")
end

-- Tooltips: one biome per line, its icon first (the author 2026-12-12). A table in a tip = one line per entry.
local function BiomeLines(biomes)
    if not biomes or #biomes == 0 then return { grey(L.BOX_NO_BIOME) } end
    local t = {}
    for i, b in ipairs(biomes) do t[i] = NS.IconTag(NS.BiomeIcon(b), 14) .. " " .. NS.BiomeText(b) end
    return t
end
Book.BiomeLines = BiomeLines

function Book.ZoneRows(f)
    local rows = {}
    local here = NS.here or {}
    for _, z in ipairs(Core.ZoneList(f)) do
        local own = Core.AreaOwnBiomes(z.id)
        rows[#rows + 1] = {
            kind = "zone", id = z.id, text = gold(z.name), cells = BiomeCells(own),
            here = (here.zone == z.id),
            tip = { z.name, BiomeLines(own), grey("area " .. z.id) },
        }
        for _, s in ipairs(z.subs) do
            local sown = Core.Biomes(nil, s.id)
            local all = Core.Biomes(z.id, s.id)
            rows[#rows + 1] = {
                kind = "sub", id = s.id, text = s.name, indent = 14, cells = BiomeCells(sown, own),
                here = (here.sub == s.id),
                tip = { s.name, BiomeLines(all), grey(L.ZONE_BIOMES .. ":"), BiomeLines(own), grey("area " .. s.id) },
            }
        end
    end
    return rows
end

local function TypeCells(ids)
    local cells = {}
    for i, id in ipairs(ids or {}) do cells[i] = { icon = NS.TypeIcon(id), tip = L.TYPES[id] or tostring(id) } end
    if #cells == 0 then cells[1] = { icon = NS.TypeIcon(nil), dim = true, tip = L.TYPE_UNKNOWN } end
    return cells
end

local function TypeNames(ids)
    if not ids then return grey(L.TYPE_UNKNOWN) end
    local t = {}
    for i, id in ipairs(ids) do t[i] = L.TYPES[id] or tostring(id) end
    return table.concat(t, " + ")
end

-- one creature type per line, its icon first
local function TypeLines(ids)
    if not ids or #ids == 0 then return { NS.IconTag(NS.TypeIcon(nil), 14) .. " " .. grey(L.TYPE_UNKNOWN) } end
    local t = {}
    for i, id in ipairs(ids) do t[i] = NS.IconTag(NS.TypeIcon(id), 14) .. " " .. (L.TYPES[id] or tostring(id)) end
    return t
end
Book.TypeLines = TypeLines

local function SourceText(src)
    if src == "learned" then return L.LEARNED end
    if src and src:match("^WT_") then return L.SOURCE_WEB end
    if src then return L.SOURCE_GAME end
    return nil
end

local function BossRow(inst, boss, v, n, idx)
    local s = ("%d. |cffffffff%s|r"):format(n, boss.name)
    if boss.role == "rare" then s = s .. " |cffa335ee" .. L.BOSS_RARE .. "|r"
    elseif boss.role == "event" then s = s .. " |cff1eff00" .. L.BOSS_EVENT .. "|r"
    elseif boss.role == "optional" then s = s .. " " .. grey(L.BOSS_OPTIONAL) end
    -- the row shows the type icons only, the names are in the tooltip (the author 2026-12-12); the * / ~ marks stay
    local right = ""
    if v.typeSrc == "learned" then right = grey("*")
    elseif v.typeSrc and v.typeSrc:match("^WT_") then right = grey("~") end
    local tip = { boss.name, TypeLines(v.types) }
    -- no source line in tooltips (the author 2026-12-12: "ça les surcharge"); the * / ~ marks stay on the row
    if v.wingName then
        local how = v.wingLearned and (" (" .. L.LEARNED .. ")")
            or (v.wingHypo and (" (" .. L.WING_HYPO .. ")")) or (v.wingGuess and (" (" .. L.WING_GUESS .. ")")) or ""
        tip[#tip + 1] = grey(L.WING .. ": ") .. v.wingName .. grey(how)
    end
    if v.wingGuess then s = s .. grey(v.wingHypo and " ??" or " ?") end
    if boss.npc then tip[#tip + 1] = grey("npc " .. boss.npc) end
    if boss.encounter then tip[#tip + 1] = grey("encounter " .. boss.encounter) end
    return { kind = "boss", boss = idx, text = s, indent = 14, cells = TypeCells(v.types), packed = true, right = right, tip = tip,
             track = { kind = "boss", key = NS.Reminder.BossKey(inst, boss) } }
end

function Book.InstanceRows(inst)
    local db = NS.DB and NS.DB.learned
    local here = NS.here or {}
    local rows = {}
    local hasArea = inst.area and D.AREAS[inst.area]
    local name = Core.InstanceName(inst)
    local info = { inst.kind == "raid" and L.RAID or L.DUNGEON }
    if inst.size then info[#info + 1] = L.PLAYERS:format(inst.size) end
    if inst.levels and #inst.levels > 0 then
        local lo, hi = inst.levels[#inst.levels - 1] or inst.levels[1], inst.levels[#inst.levels]
        info[#info + 1] = L.LEVELS:format(lo == hi and tostring(hi) or (lo .. "-" .. hi))
    end
    if inst.forever then info[#info + 1] = "|cff66ccff" .. L.FOREVER .. "|r" end
    local zoneBiomes = hasArea and Core.AreaOwnBiomes(inst.area) or {}
    rows[#rows + 1] = { kind = "title", text = gold(name), cells = PackedBiomes(zoneBiomes), packed = true,
                        right = grey(table.concat(info, ", ")), tip = { name, BiomeLines(zoneBiomes) } }

    local views = {}
    for i, boss in ipairs(inst.bosses) do views[i] = Core.BossView(db, inst, boss) end

    local function WingRow(label, area, learned)
        local own = area and Core.AreaOwnBiomes(area) or {}
        local biomes = area and Core.Biomes(inst.area, area) or zoneBiomes
        local txt = "|cffffffff" .. label .. "|r" .. (learned and grey(" *") or "")
        if not area then txt = txt .. " " .. grey("(" .. L.INHERITS .. ")") end
        return { kind = "wing", text = txt, cells = PackedBiomes(own, zoneBiomes), packed = true,
                 here = (area ~= nil and here.sub == area), tip = { label, BiomeLines(biomes) } }
    end

    if #inst.wings == 0 then
        for i, boss in ipairs(inst.bosses) do rows[#rows + 1] = BossRow(inst, boss, views[i], i, i) end
        return rows
    end
    local used = {}
    local n = 0
    for _, w in ipairs(inst.wings) do
        local label = w.area and Core.AreaName(w.area) or w.name
        local group = {}
        for i, boss in ipairs(inst.bosses) do
            local v = views[i]
            if not used[i] and v.wingName and ((w.area and v.wingArea == w.area) or v.wingName == w.name) then
                used[i] = true; group[#group + 1] = i
            end
        end
        rows[#rows + 1] = WingRow(label, w.area, false)
        for _, i in ipairs(group) do n = n + 1; rows[#rows + 1] = BossRow(inst, inst.bosses[i], views[i], n, i) end
    end
    -- learned wings that are not in the data
    local extra, order = {}, {}
    for i, v in ipairs(views) do
        if not used[i] and v.wingName then
            local k = v.wingArea or v.wingName
            if not extra[k] then extra[k] = { name = v.wingName, area = v.wingArea, list = {} }; order[#order + 1] = k end
            table.insert(extra[k].list, i); used[i] = true
        end
    end
    for _, k in ipairs(order) do
        local e = extra[k]
        rows[#rows + 1] = WingRow(e.name, e.area, true)
        for _, i in ipairs(e.list) do n = n + 1; rows[#rows + 1] = BossRow(inst, inst.bosses[i], views[i], n, i) end
    end
    local unknown = {}
    for i in ipairs(inst.bosses) do if not used[i] then unknown[#unknown + 1] = i end end
    if #unknown > 0 then
        rows[#rows + 1] = { kind = "wing", text = grey(L.NO_WING), cells = {}, packed = true, tip = { L.NO_WING } }
        for _, i in ipairs(unknown) do n = n + 1; rows[#rows + 1] = BossRow(inst, inst.bosses[i], views[i], n, i) end
    end
    return rows
end


-- Items: rows and boss sheet (pure) ----------------------------------------------------------------------
local QUALITY_HEX = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff" }

local function ItemText(it)
    local name = Core.ItemName(it)
    if not name then return grey(L.ITEM_LOADING .. " " .. it.id) end
    return "|cff" .. (QUALITY_HEX[Core.ItemQuality(it) or 1] or "ffffff") .. name .. "|r"
end

local function ItemCells(it)
    local cells = {}
    for _, b in ipairs(it.biomes) do cells[#cells + 1] = { icon = NS.BiomeIcon(b), tip = L.BIOMES[b] } end
    for _, t in ipairs(it.types) do cells[#cells + 1] = { icon = NS.TypeIcon(t), tip = L.TYPES[t] } end
    return cells
end

local function ItemRow(it, maybe, indent)
    local right = #it.fam > 0 and grey(NS.FamilyList(it.fam)) or ""
    if maybe then right = right .. grey(" ?") end
    return { kind = "item", item = it.id, it = it, text = ItemText(it), indent = indent or 0, cells = ItemCells(it), packed = true,
             right = right, maybe = maybe, track = { kind = "item", key = it.id } }
end


-- The sheet of a boss: type, wing and biomes, then the items that work against it and where it stands.
local function FamilyLines(fams)
    local t = {}
    for i, f in ipairs(fams or {}) do t[i] = NS.FamilyText(f) end
    return t
end

function Book.BossSheet(inst, idx)
    local boss = inst.bosses[idx]
    if not boss then return {} end
    local db = NS.DB and NS.DB.learned
    local v = Core.BossView(db, inst, boss)
    local biomes = Core.BossBiomes(inst, v)
    local rows = {}
    rows[#rows + 1] = { kind = "title", text = gold(boss.name), cells = {}, packed = true,
                        right = boss.npc and grey("npc " .. boss.npc) or "" }
    local src = SourceText(v.typeSrc)
    rows[#rows + 1] = { kind = "info", text = L.TYPE, cells = TypeCells(v.types), packed = true,
                        right = TypeNames(v.types) .. (src and grey(" (" .. src .. ")") or "") }
    local wing = v.wingName and (v.wingName .. (v.wingLearned and grey(" *") or v.wingHypo and grey(" ??") or v.wingGuess and grey(" ?") or ""))
        or grey(#inst.wings > 0 and L.NO_WING or L.ZONE_BIOMES)
    local zoneBiomes = inst.area and Core.AreaOwnBiomes(inst.area) or {}
    rows[#rows + 1] = { kind = "info", text = L.WING, cells = PackedBiomes(biomes, zoneBiomes), packed = true, right = wing,
                        tip = { L.WING, BiomeLines(biomes), v.wingHypo and grey(L.WING_HYPO) or v.wingGuess and grey(L.WING_GUESS) or nil } }
    if v.fams and #v.fams > 0 then
        rows[#rows + 1] = { kind = "info", text = L.FAMILY, cells = {}, packed = true,
                            right = NS.FamilyList(v.fams) .. (v.famLearned and grey(" *") or ""),
                            tip = { L.FAMILY, FamilyLines(v.fams), grey(v.famLearned and L.RACE_TIP or L.FAMILY_TIP) } }
    end
    local items = Core.ItemsFor(v.types, biomes, v.fams)
    local function section(title, list, maybe, tip)
        rows[#rows + 1] = { kind = "wing", text = title .. grey(" (" .. #list .. ")"), cells = {}, packed = true, tip = tip }
        if #list == 0 then
            rows[#rows + 1] = { kind = "note", text = grey(L.ITEMS_NONE), indent = 14, cells = {} }
        end
        for _, it in ipairs(list) do rows[#rows + 1] = ItemRow(it, maybe, 14) end
    end
    section(L.ITEMS_VS_TYPE:format(TypeNames(v.types)), items.vsType, nil, { L.TYPE, TypeLines(v.types) })
    local ifam = Core.ItemFamilies(v.fams)
    if #ifam > 0 then section(L.ITEMS_VS_TYPE:format(NS.FamilyList(ifam)), items.vsFam) end
    if not (v.fams and #v.fams > 0) then section(L.ITEMS_MAYBE, items.maybe, true, { L.ITEMS_MAYBE, L.ITEMS_MAYBE_TIP }) end
    section(L.ITEMS_BIOME:format(BiomeNames(biomes)), items.biome, nil, { L.WIZ_COL_BIOME, BiomeLines(biomes) })
    return rows
end

-- Virtual table ------------------------------------------------------------------------------------------
-- opts: { colX, colW, ncols, iconSize, onClick(row) }
local function NewTable(parent, x, y, w, h, opts)
    local t = { rows = {}, opts = opts, lines = {}, visible = math.floor(h / ROW_H) }
    local sf = CreateFrame("ScrollFrame", nil, parent, "FauxScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", x, y)
    sf:SetSize(w - 24, t.visible * ROW_H)
    t.scroll = sf
    local function update() Book.RenderTable(t) end
    t.update = update
    sf:SetScript("OnVerticalScroll", function(self, offset) FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, update) end)
    for i = 1, t.visible do
        local r = CreateFrame("Button", nil, parent)
        r:SetSize(w - 24, ROW_H)
        r:SetPoint("TOPLEFT", sf, "TOPLEFT", 0, -(i - 1) * ROW_H)   -- rows follow the scroll frame when it moves
        r:RegisterForClicks("LeftButtonUp")
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.cells = {}
        for c = 1, opts.ncols do
            local tex = r:CreateTexture(nil, "ARTWORK")
            tex:SetSize(opts.iconSize, opts.iconSize)
            tex:SetPoint("LEFT", opts.colX + (c - 1) * opts.colW + math.floor((opts.colW - opts.iconSize) / 2), 0)
            tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            r.cells[c] = tex
        end
        r.right = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.right:SetJustifyH("LEFT")
        if r.right.SetWordWrap then r.right:SetWordWrap(false) end
        -- reminder tracking checkbox (boss and item rows)
        r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
        r.check:SetSize(18, 18)
        r.check:SetPoint("RIGHT", -2, 0)
        r.check:SetScript("OnClick", function(self)
            local row = self:GetParent().row
            if row and row.track then NS.Reminder.SetTracked(row.track.kind, row.track.key, self:GetChecked() and true or false) end
        end)
        r.check:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L.REMINDERS_BUTTON)
            GameTooltip:AddLine(L.TRACK_TIP, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        r.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            local row = self.row
            if not row then return end
            if row.item and IsModifiedClick and IsModifiedClick("CHATLINK") then
                local _, link = NS.Env.GetItemInfo(row.item)
                if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                return
            end
            if opts.onClick then opts.onClick(row) end
        end)
        r:SetScript("OnEnter", function(self)
            local row = self.row
            if not row then return end
            if row.crea and Book.ShowCreatureTip(self, row.crea, row.tip and row.tip[3]) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if row.item then
                GameTooltip:SetHyperlink("item:" .. row.item)
                if row.maybe then GameTooltip:AddLine(L.ITEMS_MAYBE_TIP, 0.6, 0.6, 0.6, true) end
                if row.extra and #row.extra > 0 then
                    GameTooltip:AddLine(" ")
                    for _, l in ipairs(row.extra) do GameTooltip:AddLine(l, 1, 1, 1) end
                end
                NS.Origins.AddTo(GameTooltip, row.item)
            elseif row.tip then
                for k, line in ipairs(row.tip) do
                    if k == 1 then GameTooltip:AddLine(line)
                    elseif type(line) == "table" then
                        for _, l in ipairs(line) do GameTooltip:AddLine(l, 1, 1, 1) end
                    else GameTooltip:AddLine(line, 1, 1, 1, true) end
                end
            else
                return
            end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        t.lines[i] = r
    end
    return t
end

function Book.RenderTable(t)
    local o = t.opts
    local offset = FauxScrollFrame_GetOffset(t.scroll) or 0
    local vis = t.limit or t.visible       -- a table can show fewer rows than it has lines (the boss sheet)
    if t.scroll.SetHeight then t.scroll:SetHeight(vis * ROW_H) end
    FauxScrollFrame_Update(t.scroll, #t.rows, vis, ROW_H)
    -- the scroll bar of a hidden table stays on screen in game (the author's capture 2026-12-13): hide it by hand
    local bar = t.scroll.ScrollBar
    if type(bar) == "table" and bar.Hide and not t.shown then bar:Hide() end
    for i, r in ipairs(t.lines) do
        local row = i <= vis and t.rows[offset + i] or nil
        r.row = row
        if not row or not t.shown then
            r:Hide()
        else
            r:Show()
            local indent = row.indent or 0
            local x = 4 + indent
            if row.item then
                r.icon:ClearAllPoints()
                r.icon:SetPoint("LEFT", x, 0)
                r.icon:SetTexture(NS.Env.GetItemIcon(row.item) or "Interface\\Icons\\INV_Misc_QuestionMark")
                r.icon:Show()
                x = x + 20
            else
                r.icon:Hide()
            end
            r.name:ClearAllPoints()
            r.name:SetPoint("LEFT", x, 0)
            r.name:SetWidth(math.max(20, o.colX - 4 - x))
            r.name:SetText((row.here and "|cff00ff00> |r" or "") .. row.text)
            if row.selected then r.bg:SetColorTexture(1, 0.82, 0, 0.18)
            elseif row.here then r.bg:SetColorTexture(0.1, 0.5, 0.1, 0.25)
            elseif row.kind == "title" or row.kind == "zone" then r.bg:SetColorTexture(1, 0.82, 0, 0.07)
            elseif row.kind == "wing" then r.bg:SetColorTexture(1, 1, 1, 0.06)
            else r.bg:SetColorTexture(0, 0, 0, 0) end
            local used = 0
            for c, tex in ipairs(r.cells) do
                local cell = row.cells and row.cells[c]
                if cell then
                    used = c
                    tex:SetTexture(cell.icon)
                    tex:SetDesaturated(cell.dim and true or false)
                    tex:SetAlpha(cell.dim and 0.35 or 1)
                    tex:Show()
                else
                    tex:Hide()
                end
            end
            r.right:ClearAllPoints()
            local rx = o.colX + (row.packed and used or o.ncols) * o.colW + 6
            r.right:SetPoint("LEFT", rx, 0)
            if row.track then
                r.check:SetChecked(NS.Reminder.IsTracked(row.track.kind, row.track.key))
                r.check:Show()
                r.right:SetPoint("RIGHT", -24, 0)
            else
                r.check:Hide()
                r.right:SetPoint("RIGHT", -4, 0)
            end
            r.right:SetText(row.right or "")
        end
    end
end

local function SetTableShown(t, shown)
    t.shown = shown
    t.scroll:SetShown(shown)
    local bar = t.scroll.ScrollBar
    if type(bar) == "table" and bar.SetShown then bar:SetShown(shown) end
    Book.RenderTable(t)
end

local function ResetScroll(t)
    FauxScrollFrame_SetOffset(t.scroll, 0)
    local sb = t.scroll.ScrollBar
    if type(sb) == "table" and sb.SetValue then sb:SetValue(0) end
end


-- Window state -------------------------------------------------------------------------------------------
-- 1.12.0 (the author 2026-12-13, proposal A): flat dark window, same size, tabs on top (Zones / Dungeons / Raids /
-- Items), a search box for zones, bosses and items. Dungeons and Raids: the list of instances on the left, the
-- bosses by wing in the middle, the boss on the right (3D models of every enemy, then its sheet).
local W, H = 860, 580
local frame, legend
local tab = "zones"
local tabs, pages = {}, {}
local zoneFilter
local itemMode, itemFilter = "biome", nil
local itemBags, itemMine = false, false
local search = ""
local collapsed = {}          -- search sections folded by a click on their header
local itemPage                -- item id of the item page (search results area), nil when closed
local searchHeader, suggest
local Create
local raidsClassic = false
local instKey, bossIdx
local zoneTable, bossList, bossSheet, itemTable, instList, searchTable
local zoneHeader, itemHeader
local detail, models
local pickHint
local modelPage = 1
local ZONE_OPTS = { colX = 220, colW = 42, ncols = 10, iconSize = 16 }
local LIST_OPTS = { colX = 136, colW = 17, ncols = 4, iconSize = 15 }
local SHEET_OPTS = { colX = 150, colW = 18, ncols = 6, iconSize = 16 }
local ITEM_OPTS = { colX = 260, colW = 20, ncols = 10, iconSize = 16 }
local LISTI_OPTS = { colX = 126, colW = 0, ncols = 0, iconSize = 16 }
local SEARCH_OPTS = { colX = 330, colW = 20, ncols = 10, iconSize = 16 }

-- Instance helpers (pure) ------------------------------------------------------------------------------
-- every biome of an instance: its zone and all its wings (the author: all of them, icons and names, in the header)
function Book.InstanceBiomes(inst) return Core.InstanceBiomes(inst) end
-- zone biomes first (as on every line of the atlas), then the wings' other biomes
function Book.CardBiomes(inst)
    local zone = inst.area and Core.AreaOwnBiomes(inst.area) or {}
    local out, seen = {}, {}
    for _, b in ipairs(zone) do if not seen[b] then seen[b] = true; out[#out + 1] = b end end
    for _, b in ipairs(Book.InstanceBiomes(inst)) do if not seen[b] then seen[b] = true; out[#out + 1] = b end end
    return out
end
-- at most 4 icons per line (the author 2026-12-12): above 4 the icons take two lines, zone biomes on the first
Book.CARD_BIOMES_PER_LINE = 4
function Book.CardBiomesText(inst)
    local lines, cur = {}, {}
    for _, b in ipairs(Book.CardBiomes(inst)) do
        if #cur == Book.CARD_BIOMES_PER_LINE then lines[#lines + 1] = table.concat(cur, " "); cur = {} end
        cur[#cur + 1] = NS.IconTag(NS.BiomeIcon(b), 16)
    end
    if #cur > 0 then lines[#lines + 1] = table.concat(cur, " ") end
    return table.concat(lines, "\n")
end
function Book.InstanceBiomesText(inst)
    local t = {}
    for i, b in ipairs(Book.InstanceBiomes(inst)) do t[i] = NS.IconTag(NS.BiomeIcon(b), 16) .. " " .. L.BIOMES[b] end
    return table.concat(t, "   ")
end
-- Boss 3D models, in a window beside the atlas (the author 2026-12-11: see what each boss is).
-- 1.9.1 (the author 2026-12-12): every enemy of the encounter side by side (boss, other bosses, adds), and the mouse
-- over one model shows that enemy's own abilities only. SetCreature asks the server for the creature, so it also
-- fills the client's creature cache.
function Book.BossExtra(inst, idx)
    local boss = inst and inst.bosses[idx]
    return boss and D.BOSS_EXTRA and D.BOSS_EXTRA[boss.name] or nil
end
-- Enemies of a boss sheet: the boss first (with the names of units sharing its npc, e.g. Vaelorian for the
-- Battalion), then the other bosses and adds, then every other caster named by an ability (without model).
-- Each enemy gets the abilities it casts; abilities without caster belong to the boss.
function Book.ModelUnits(inst, idx)
    local boss = inst and inst.bosses[idx]
    if not boss then return {} end
    local x = D.BOSS_EXTRA and D.BOSS_EXTRA[boss.name]
    local main = { name = boss.name, npc = boss.npc, role = "main", types = boss.types, names = { [boss.name] = true },
                   abil = {} }
    local out, byName, seen = { main }, {}, {}
    if boss.npc then seen[boss.npc] = main end
    for _, u in ipairs(x and x.units or {}) do
        if u.npc and seen[u.npc] then
            local m = seen[u.npc]
            m.names[u.name] = true
            if m == main then main.alias = u.name; main.types = u.types or main.types end
        else
            local t = { name = u.name, npc = u.npc, role = u.role, types = u.types, names = { [u.name] = true }, abil = {} }
            out[#out + 1] = t
            if u.npc then seen[u.npc] = t end
        end
    end
    for _, t in ipairs(out) do for n in pairs(t.names) do byName[n] = t end end
    for _, ab in ipairs(x and x.abil or {}) do
        local t = ab.by and byName[ab.by] or (not ab.by and main) or nil
        if not t then
            t = { name = ab.by, role = "add", names = { [ab.by] = true }, abil = {} }
            out[#out + 1] = t
            byName[ab.by] = t
        end
        t.abil[#t.abil + 1] = ab
    end
    -- the boss itself without model nor ability (e.g. a sheet with only adds): drop it
    if not main.npc and #main.abil == 0 and #out > 1 then table.remove(out, 1) end
    return out
end
function Book.ModelNpc(inst, idx)
    for _, u in ipairs(Book.ModelUnits(inst, idx)) do if u.npc then return u.npc end end
    return nil
end
function Book.AbilityLines(abil)
    local lines = {}
    for _, a in ipairs(abil or {}) do
        local icon = a.spell and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(a.spell)
        -- French client: the summary in French and the spell name the client gives (English data names otherwise)
        local fr = NS.L.LANG == "fr"
        local name = a.name
        if fr and a.spell and C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(a.spell) or name end
        lines[#lines + 1] = { head = (icon and NS.IconTag(icon, 16) .. " " or "") .. name, text = fr and a.text_fr or a.text }
    end
    return lines
end
function Book.ShowAbilities(tile)
    local u = tile.unitData
    if not u then return end
    local inst = instKey and Core.Instance(instKey)
    local x = Book.BossExtra(inst, bossIdx)
    GameTooltip:SetOwner(tile, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", tile, "TOPRIGHT", 2, 0)
    GameTooltip:AddLine(L.ABILITIES:format(u.alias or u.name))
    if u.types then
        for _, l in ipairs(TypeLines(u.types)) do GameTooltip:AddLine(l, 1, 1, 1) end
    end
    if x and x.datamined then GameTooltip:AddLine(L.ABILITIES_DATAMINED, 1, 0.5, 0.25, true) end
    local lines = Book.AbilityLines(u.abil)
    if #lines == 0 then GameTooltip:AddLine(L.ABILITIES_NONE, 0.6, 0.6, 0.6, true) end
    for _, ln in ipairs(lines) do
        GameTooltip:AddLine(ln.head, 1, 0.82, 0)
        GameTooltip:AddLine(ln.text, 1, 1, 1, true)
    end
    GameTooltip:Show()
end

-- Creature tooltip (the author 2026-12-13: mouse over a creature line in the search or on an item page shows the
-- mob's tooltip with its model in it). c = { inst, idx, unit = unit name or nil for the boss }.
-- Pure part: the unit of the model view, its lines and its npc id.
function Book.CreatureTip(c)
    local inst = c and c.inst
    local boss = inst and inst.bosses[c.idx]
    if not boss then return nil end
    local units = Book.ModelUnits(inst, c.idx)
    local u
    for _, x in ipairs(units) do
        if (c.unit and x.names[c.unit]) or (not c.unit and x.role == "main") then u = x end
    end
    if not u and not c.unit then u = units[1] end
    local v = Core.BossView(NS.DB and NS.DB.learned, inst, boss)
    local name = c.unit or boss.name
    local where = Core.InstanceName(inst) .. ((v.wingName and v.wingName ~= "") and (" - " .. v.wingName) or "")
    local out = { title = name, lines = {}, npc = u and u.npc or (not c.unit and boss.npc) or nil }
    local function add(text, r, g, b, wrap) out.lines[#out.lines + 1] = { text, r or 1, g or 1, b or 1, wrap } end
    if c.unit then add(L.MODEL_ADD .. " - " .. boss.name, 0.7, 0.7, 0.7) end
    add(where, 0.7, 0.7, 0.7)
    local types = (u and u.types) or (not c.unit and v.types) or nil
    for _, l in ipairs(TypeLines(types or {})) do add(l) end
    if not c.unit then for _, l in ipairs(FamilyLines(v.fams)) do add(l) end end
    local ab = Book.AbilityLines(u and u.abil or {})
    if #ab > 0 then
        local names = {}
        for i, ln in ipairs(ab) do if i <= 6 then names[#names + 1] = ln.head end end
        add(L.ABILITIES:format(name), 1, 0.82, 0)
        add(table.concat(names, ", ") .. (#ab > 6 and (" +" .. (#ab - 6)) or ""), 1, 1, 1, true)
    end
    return out
end

-- UI: the lines, then room for the model inside the tooltip (blank lines under a PlayerModel parented to it)
local tipModel
local TIP_MODEL_LINES, TIP_MODEL_H, TIP_MODEL_W = 11, 150, 200
function Book.ShowCreatureTip(owner, c, extra)
    local t = Book.CreatureTip(c)
    if not t then return false end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(t.title)
    for _, l in ipairs(t.lines) do GameTooltip:AddLine(l[1], l[2], l[3], l[4], l[5]) end
    if extra and #extra > 0 then
        GameTooltip:AddLine(" ")
        for _, l in ipairs(extra) do GameTooltip:AddLine(l, 1, 1, 1) end
    end
    if t.npc and not (NS.DB and NS.DB.hideModel) and CreateFrame then
        if not tipModel then
            tipModel = CreateFrame("PlayerModel", nil, GameTooltip)
            tipModel:SetSize(TIP_MODEL_W, TIP_MODEL_H)
            GameTooltip:HookScript("OnHide", function()
                tipModel:Hide(); tipModel.npc = nil
                if GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(0) end
            end)
        end
        for _ = 1, TIP_MODEL_LINES do GameTooltip:AddLine(" ") end
        if GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(TIP_MODEL_W + 10) end
        tipModel:ClearAllPoints()
        tipModel:SetPoint("BOTTOM", GameTooltip, "BOTTOM", 0, 8)
        local npc = t.npc
        tipModel.npc = npc
        tipModel:ClearModel()
        tipModel:SetCreature(npc)
        tipModel:SetFacing(0.4)
        tipModel:Show()
        -- the first SetCreature only asks the server for the creature: once more when it has answered
        if C_Timer and C_Timer.After then
            C_Timer.After(0.6, function() if tipModel.npc == npc and tipModel:IsShown() then tipModel:SetCreature(npc) end end)
        end
    end
    GameTooltip:Show()
    return true
end
function Book.TipModel() return tipModel end

-- Flat look --------------------------------------------------------------------------------------------------
local FLAT = "Interface\\Buttons\\WHITE8x8"
local GOLD = { 0.54, 0.43, 0.18 }
local function Flat(f, r, g, b, a, border)
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    if f.SetBackdropColor then f:SetBackdropColor(r, g, b, a) end
    local bc = border or GOLD
    if f.SetBackdropBorderColor then f:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4] or 1) end
end
Book.Flat = Flat

local function FlatButton(parent, w, h, label, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w, h)
    Flat(b, 0.12, 0.09, 0.06, 1, { 0.29, 0.23, 0.11 })
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    b.SetText = function(self, t) self.label:SetText(t) end
    b.GetText = function(self) return self.label:GetText() end
    b:SetHighlightTexture(FLAT, "ADD")
    local hl = b.GetHighlightTexture and b:GetHighlightTexture()
    if hl and hl.SetVertexColor then hl:SetVertexColor(1, 0.82, 0, 0.12) end
    b:SetScript("OnClick", onClick)
    return b
end
Book.FlatButton = FlatButton

-- a button that stays lit while on (tabs, filters)
local function SetLit(b, on)
    b.lit = on and true or false
    if b.SetBackdropColor then
        if on then b:SetBackdropColor(0.16, 0.12, 0.07, 1) else b:SetBackdropColor(0.12, 0.09, 0.06, 1) end
    end
    if b.SetBackdropBorderColor then
        if on then b:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1) else b:SetBackdropBorderColor(0.29, 0.23, 0.11, 1) end
    end
    if b.label and b.label.SetTextColor then
        if on then b.label:SetTextColor(1, 0.82, 0) else b.label:SetTextColor(0.75, 0.7, 0.6) end
    end
end

-- creature types in the order of the filters
local TYPE_KEYS = { 1, 2, 3, 4, 5, 6, 7, 9, 15, 8 }
-- Filter panel (the author 2026-12-13): a vertical band on the left, icons a bit larger with their name under them,
-- 2 columns x 5 rows; no "All" button (a second click on the lit icon clears). Items: Biome / Type on top switch the
-- grid (biome by default, 10 types); the families go with their nearest type (D.FAMILY_PARENT); "in my bags" /
-- "usable by me" stay top right (the author's answers 2026-12-13).
local PANEL_W, TILE_PW, TILE_PH = 150, 72, 50
Book.PANEL_W = PANEL_W

local function NewFilterPanel(parent, x, y, h, onPick, gridY)
    local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    p:SetPoint("TOPLEFT", x, y)
    p:SetSize(PANEL_W, h)
    Flat(p, 0.06, 0.05, 0.035, 1, { 0.2, 0.16, 0.08 })
    p.tiles = {}
    for i = 1, 10 do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(TILE_PW, TILE_PH)
        b:SetPoint("TOPLEFT", 3 + ((i - 1) % 2) * TILE_PW, -(gridY or 4) - math.floor((i - 1) / 2) * TILE_PH)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetSize(26, 26)
        b.tex:SetPoint("TOP", 0, -2)
        b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.sel = b:CreateTexture(nil, "OVERLAY")
        b.sel:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        b.sel:SetBlendMode("ADD")
        b.sel:SetPoint("TOPLEFT", b.tex, "TOPLEFT", -5, 5)
        b.sel:SetPoint("BOTTOMRIGHT", b.tex, "BOTTOMRIGHT", 5, -5)
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.label:SetPoint("TOP", b.tex, "BOTTOM", 0, -1)
        b.label:SetWidth(TILE_PW - 2)
        b.label:SetJustifyH("CENTER")
        if b.label.SetMaxLines then b.label:SetMaxLines(2) end
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnClick", function(self) onPick(self.key) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.full or "")
            GameTooltip:AddLine(L.FILTER_HINT, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        p.tiles[i] = b
    end
    return p
end

-- short names under the icons (the full name in the tooltip)
local function ShortBiome(b)
    local n = NS.BiomeText(b):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return (L.BIOME_SHORT and L.BIOME_SHORT[b]) or n
end

local function FillPanel(p, kind, current)
    local keys = kind == "biome" and D.BIOMES or TYPE_KEYS
    for i, b in ipairs(p.tiles) do
        local k = keys[i]
        b.key = k
        if k then
            if kind == "biome" then
                b.tex:SetTexture(NS.BiomeIcon(k)); b.full = L.BIOMES[k]; b.label:SetText(ShortBiome(k))
            else
                b.tex:SetTexture(NS.TypeIcon(k)); b.full = L.TYPES[k]; b.label:SetText(L.TYPES[k] or tostring(k))
            end
            local on = (current == nil) or (k == current)
            b.tex:SetDesaturated(not on)
            b.tex:SetAlpha(on and 1 or 0.45)
            b.label:SetAlpha(on and 1 or 0.6)
            b.sel:SetShown(current ~= nil and k == current)
        end
        b:SetShown(k ~= nil)
    end
end
Book.FillPanel = FillPanel

-- Search (pure) ----------------------------------------------------------------------------------------------
-- NS.Search does the matching; here the rows: one header per section (click folds it), the reason of each result
-- on its line and in its tooltip (the author 2026-12-13: grouped results, highlight and reason)
local function instName(inst) return Core.InstanceName(inst) end
local SECTION_LABEL = { zone = "TAB_ZONES", inst = "TAB_INSTANCES", crea = "SR_CREATURES", item = "TAB_ITEMS" }

local function ReasonLines(r, words)
    local S = NS.Search
    local lines = {}
    for _, f in ipairs(r.reasons) do
        local label, value, show = S.ReasonText(f, words)
        local icon = ""
        if type(show) == "table" and show[1] == "type" then icon = NS.IconTag(NS.TypeIcon(show[2]), 14) .. " "
        elseif type(show) == "table" and show[1] == "biome" then icon = NS.IconTag(NS.BiomeIcon(show[2]), 14) .. " " end
        lines[#lines + 1] = icon .. grey(label .. ": ") .. value
    end
    return lines
end

local function LevelText(d)
    if d.sec == "item" then return d.lo > 1 and L.SR_ITEM_REQ:format(d.lo) or nil end
    if d.lo and d.hi then return L.SR_LEVELS:format(d.lo, d.hi) end
end

local function ResultRow(r, words)
    local S = NS.Search
    local d = r.doc
    local lines = ReasonLines(r, words)
    local right = ""
    if #lines > 0 then
        local label, value = S.ReasonText(r.reasons[1], words)
        right = grey(label .. ": ") .. "|cffd0d0d0" .. value .. "|r" .. (#lines > 1 and grey("  +" .. (#lines - 1)) or "")
    end
    local lit = S.Highlight(d.name, words, nil, "ffffffff")
    local tip = { d.name, LevelText(d), lines }
    if d.sec == "item" then
        local row = ItemRow(d.ref, nil, 14)
        local q = Core.ItemQuality(d.ref) or 1
        if Core.ItemName(d.ref) then row.text = S.Highlight(d.name, words, nil, "ff" .. (QUALITY_HEX[q] or "ffffff")) end
        row.right, row.extra, row.go = right, lines, { item = d.ref.id }
        return row
    end
    local row = { kind = d.kind == "zone" and "zone" or "result", indent = 14, packed = true, right = right, tip = tip, go = d.go }
    if d.sec == "zone" then
        row.text = d.kind == "zone" and gold(S.Highlight(d.name, words, nil, "ffffd100"))
            or ("|cffffffff" .. lit .. "|r" .. grey("  " .. (d.parent or "")))
        row.cells = BiomeCells(Core.Biomes(nil, d.id))
        row.kind = "sub"
    elseif d.sec == "inst" then
        row.text = "|cffffffff" .. lit .. "|r" .. grey("  " .. (d.raid and L.RAID or L.DUNGEON))
        row.cells = BiomeCells(Book.CardBiomes(d.ref))
    else
        local ctx = d.kind == "unit" and (L.MODEL_ADD .. ", " .. d.boss) or instName(d.inst)
        row.text = "|cffffffff" .. lit .. "|r" .. grey("  " .. ctx)
        row.cells = TypeCells(d.types)
        if d.inst and d.go then row.crea = { inst = d.inst, idx = d.go.boss, unit = d.kind == "unit" and d.name or nil } end
    end
    return row
end

function Book.SearchOpts()
    local db = NS.DB or {}
    local o = { openOnly = db.searchOpen and true or false }
    if db.searchMyLevel then o.myLevel = NS.Env.PlayerLevel and NS.Env.PlayerLevel() or nil end
    return o
end

function Book.SearchRows(text)
    local S = NS.Search
    local res = S.Run(text, Book.SearchOpts())
    Book.lastResult = res
    local words = res.query.lit
    local rows = {}
    if #words == 0 and not res.query.lo then return rows end
    for _, sec in ipairs(S.SECTIONS) do
        local list = res.sections[sec]
        local fold = collapsed[sec]
        rows[#rows + 1] = { kind = "wing", toggle = sec, cells = {}, packed = true,
                            text = grey(fold and "+ " or "- ") .. "|cffffd100" .. L[SECTION_LABEL[sec]] .. "|r" .. grey(" (" .. #list .. ")") }
        if not fold then
            if #list == 0 then rows[#rows + 1] = { kind = "note", text = grey(L.SEARCH_NONE), indent = 14, cells = {} } end
            for _, r in ipairs(list) do rows[#rows + 1] = ResultRow(r, words) end
        end
    end
    return rows
end
function Book.ToggleSection(sec) collapsed[sec] = not collapsed[sec] end

-- Item page (pure): what an item works against and where that is (the author 2026-12-13: a click on an item opens
-- its page with the zones and bosses where it helps)
function Book.ItemPageRows(id)
    local it
    for _, x in ipairs(D.ITEMS or {}) do if x.id == id then it = x end end
    if not it then return {} end
    local rows = {}
    local function head(label, n)
        rows[#rows + 1] = { kind = "wing", cells = {}, packed = true, text = "|cffffd100" .. label .. "|r" .. (n and grey(" (" .. n .. ")") or "") }
    end
    local top = ItemRow(it, nil, 0)
    top.kind = "title"
    rows[#rows + 1] = top
    if it.req and it.req > 1 then rows[#rows + 1] = { kind = "note", indent = 14, cells = {}, text = grey(L.SR_ITEM_REQ:format(it.req)) } end
    -- works against: each line starts a search on it
    head(L.ITEM_WORKS)
    for _, t in ipairs(it.types) do
        rows[#rows + 1] = { kind = "result", indent = 14, cells = {}, packed = true, search = NS.LOCALES.enUS.TYPES[t],
                            text = NS.IconTag(NS.TypeIcon(t), 14) .. " " .. (L.TYPES[t] or t) }
    end
    for _, f in ipairs(it.fam) do
        rows[#rows + 1] = { kind = "result", indent = 14, cells = {}, packed = true, search = f, text = NS.FamilyText(f) }
    end
    for _, b in ipairs(it.biomes) do
        rows[#rows + 1] = { kind = "result", indent = 14, cells = {}, packed = true, search = NS.LOCALES.enUS.BIOMES[b],
                            text = NS.IconTag(NS.BiomeIcon(b), 14) .. " " .. NS.BiomeText(b) }
    end
    -- bosses (type or confirmed family), instances (those bosses or the biome), zones (the biome)
    local bosses, insts, zones = {}, {}, {}
    local function has(list, v) for _, x in ipairs(list or {}) do if x == v then return true end end return false end
    for _, inst in ipairs(D.INSTANCES) do
        local hit = false
        for _, b in ipairs(Core.InstanceBiomes(inst)) do if has(it.biomes, b) then hit = true end end
        for i, boss in ipairs(inst.bosses) do
            local v = Core.BossView(NS.DB and NS.DB.learned, inst, boss)
            local why
            for _, t in ipairs(v.types or {}) do if has(it.types, t) then why = L.TYPES[t] end end
            for _, f in ipairs(v.fams or {}) do if has(it.fam, f) then why = NS.FamilyText(f) end end
            if why then
                hit = true
                bosses[#bosses + 1] = { kind = "result", indent = 14, packed = true, cells = TypeCells(v.types), go = { inst = inst.key, boss = i },
                                        crea = { inst = inst, idx = i },
                                        text = "|cffffffff" .. boss.name .. "|r" .. grey("  " .. instName(inst)), right = grey(why),
                                        open = Core.IsOpen(inst) }
            end
        end
        if hit then
            insts[#insts + 1] = { kind = "result", indent = 14, packed = true, cells = BiomeCells(Book.CardBiomes(inst)), go = { inst = inst.key },
                                  text = "|cffffffff" .. instName(inst) .. "|r" .. grey("  " .. (inst.kind == "raid" and L.RAID or L.DUNGEON)),
                                  open = Core.IsOpen(inst) }
        end
    end
    if #it.biomes > 0 then
        for _, z in ipairs(Core.ZoneList(nil)) do
            local hit = false
            for _, b in ipairs(Core.Biomes(z.id, nil)) do if has(it.biomes, b) then hit = true end end
            if hit and not Core.InstanceByArea(z.id) then
                zones[#zones + 1] = { kind = "result", indent = 14, packed = true, cells = BiomeCells(Core.AreaOwnBiomes(z.id)), go = { zone = z.id },
                                      text = gold(z.name) }
            end
        end
    end
    -- open content first (open raids, dungeons), classic raids after
    local function openFirst(l) table.sort(l, function(a, b) if a.open ~= b.open then return a.open end return a.text < b.text end) end
    openFirst(bosses); openFirst(insts)
    if #bosses > 0 then head(L.SR_CREATURES, #bosses); for _, r in ipairs(bosses) do rows[#rows + 1] = r end end
    if #insts > 0 then head(L.TAB_INSTANCES, #insts); for _, r in ipairs(insts) do rows[#rows + 1] = r end end
    if #zones > 0 then head(L.TAB_ZONES, #zones); for _, r in ipairs(zones) do rows[#rows + 1] = r end end
    -- where the item comes from
    local orig = NS.Origins.Lines(id)
    if #orig > 0 then
        head(L.SR_ORIGIN)
        for _, l in ipairs(orig) do rows[#rows + 1] = { kind = "note", indent = 14, cells = {}, text = l[1] } end
    end
    return rows
end

-- Instance list (pure) ---------------------------------------------------------------------------------------
-- open raids first, then (button) the classic ones; dungeons by level
function Book.ListRows(kind, classic)
    local list = Core.Cards(kind, classic)
    local rows = {}
    local headerDone
    for _, inst in ipairs(list) do
        local open = kind ~= "raid" or (D.AVAILABLE_RAIDS and D.AVAILABLE_RAIDS[inst.key])
        if kind == "raid" and not open and not headerDone then
            headerDone = true
            rows[#rows + 1] = { kind = "wing", text = grey(L.RAIDS_CLASSIC_HEAD), cells = {}, packed = true }
        end
        local name = Core.InstanceName(inst)
        local info = {}
        if inst.kind == "raid" and inst.size then info[#info + 1] = L.PLAYERS:format(inst.size) end
        if inst.levels and #inst.levels > 0 then
            local lo, hi = inst.levels[#inst.levels - 1] or inst.levels[1], inst.levels[#inst.levels]
            info[#info + 1] = lo == hi and tostring(hi) or (lo .. "-" .. hi)
        end
        rows[#rows + 1] = { kind = "inst", key = inst.key, text = open and ("|cffffffff" .. name .. "|r") or grey(name),
                            cells = {}, packed = true, right = grey(table.concat(info, " ")),
                            tip = { name, BiomeLines(Book.CardBiomes(inst)), open and nil or grey(L.NOT_OPEN) } }
    end
    return rows
end

-- Items (pure): the tab's rows with the two filters
function Book.ItemRows(mode, f, bags, mine)
    local rows = {}
    for _, e in ipairs(Core.ItemList(mode, f)) do
        if (not bags or Core.Owned(e.item)) and (not mine or Core.CanUse(e.item)) then
            rows[#rows + 1] = ItemRow(e.item, e.maybe)
        end
    end
    return rows
end

-- Boss models, in the boss panel (the author 2026-12-13: in the sheet, not a window of their own) -------------
-- Every enemy of the encounter side by side (1.9.1), 3 at a time with < > when there are more. Mouse over a model:
-- that enemy's own abilities. SetCreature asks the server for the creature (fills the client's creature cache).
local TILE_W, TILE_H, TILE_N = 124, 150, 3
local function NewModelTile(m)
    local t = CreateFrame("Frame", nil, m, "BackdropTemplate")
    t:SetSize(TILE_W, TILE_H)
    Flat(t, 0.08, 0.06, 0.04, 1, { 0.23, 0.18, 0.09 })
    t.name = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.name:SetPoint("BOTTOMLEFT", 4, 4)
    t.name:SetPoint("RIGHT", -4, 0)
    t.name:SetJustifyH("CENTER")
    -- creature type icons, top right of the model (the author 2026-12-12)
    t.types = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t.types:SetPoint("TOPRIGHT", -4, -4)
    t.types:SetJustifyH("RIGHT")
    t.sub = t:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    t.sub:SetPoint("TOPLEFT", 4, -4)
    t.model = CreateFrame("PlayerModel", nil, t)
    t.model:SetPoint("TOPLEFT", 2, -2)
    t.model:SetPoint("BOTTOMRIGHT", -2, 18)
    t.model:EnableMouse(true)
    t.model:SetScript("OnMouseDown", function(self) self.dragX = GetCursorPosition() end)
    t.model:SetScript("OnMouseUp", function(self) self.dragX = nil end)
    t.model:SetScript("OnUpdate", function(self)
        if not self.dragX then return end
        local x = GetCursorPosition()
        self:SetFacing((self:GetFacing() or 0) + (x - self.dragX) / 80)
        self.dragX = x
    end)
    t.model:SetScript("OnEnter", function() Book.ShowAbilities(t) end)
    t.model:SetScript("OnLeave", function() GameTooltip:Hide() end)
    t.none = t:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    t.none:SetPoint("CENTER", 0, 6)
    t.none:SetText(L.NO_MODEL)
    return t
end

local function UpdateModel(inst)
    if not models then return end
    local units = (instKey and bossIdx and inst) and Book.ModelUnits(inst, bossIdx) or {}
    local any = false
    for _, u in ipairs(units) do if u.npc then any = true end end
    local want = any and not (NS.DB and NS.DB.hideModel)
    models:SetShown(want and true or false)
    models.units = want and units or nil
    models.npc = want and Book.ModelNpc(inst, bossIdx) or nil
    local pagesN = math.max(1, math.ceil(#units / TILE_N))
    if modelPage > pagesN then modelPage = 1 end
    models.prev:SetShown(want and pagesN > 1)
    models.next:SetShown(want and pagesN > 1)
    models.page:SetText(pagesN > 1 and (modelPage .. "/" .. pagesN) or "")
    local first = (modelPage - 1) * TILE_N
    for k = 1, TILE_N do
        local t = models.tiles[k]
        local u = want and units[first + k] or nil
        t.unitData = u
        if not u then t:Hide()
        else
            t.name:SetText(u.alias or u.name)
            t.sub:SetText(grey(u.role == "add" and L.MODEL_ADD or L.MODEL_BOSS))
            t.none:SetShown(not u.npc)
            local ic = {}
            for j, id in ipairs(u.types or {}) do ic[j] = NS.IconTag(NS.TypeIcon(id), 16) end
            t.types:SetText(table.concat(ic, "\n"))
            if t.npc ~= u.npc then
                t.npc = u.npc
                t.model:ClearModel()
                if u.npc then
                    local npc = u.npc
                    t.model:SetCreature(npc)
                    t.model:SetFacing(0.4)
                    if C_Timer and C_Timer.After then
                        C_Timer.After(0.6, function() if t.npc == npc then t.model:SetCreature(npc) end end)
                    end
                end
            end
            t:Show()
        end
    end
end
function Book.ModelShown() return models and models:IsShown() and models.npc or nil end
-- the tiles shown (the current page of 3)
function Book.ModelTiles()
    local out = {}
    if models and models:IsShown() then
        for _, tile in ipairs(models.tiles) do if tile:IsShown() then out[#out + 1] = tile end end
    end
    return out
end
function Book.ModelPage(d)
    modelPage = modelPage + d
    if models and models.units then
        local n = math.max(1, math.ceil(#models.units / TILE_N))
        if modelPage < 1 then modelPage = n elseif modelPage > n then modelPage = 1 end
    end
    UpdateModel(instKey and Core.Instance(instKey))
end
-- the 3D button folds the models away (more room for the sheet) and brings them back
function Book.ToggleModel()
    if not NS.DB then return end
    NS.DB.hideModel = not NS.DB.hideModel
    if frame and frame:IsShown() then Book.Refresh() end
end

-- "race?" on humanoid bosses: the item races (families whose nearest type is Humanoid), saved in
-- NS.DB.learned.race["instance:boss"] and read by Core.BossView (search, sheet, reminder)
function Book.RaceChoices()
    local out = {}
    for f, p in pairs(D.FAMILY_PARENT or {}) do if p == 7 then out[#out + 1] = f end end
    table.sort(out, function(a, b) return NS.FamilyText(a) < NS.FamilyText(b) end)
    return out
end
function Book.CanPickRace(inst, boss)
    if boss.fam then return false end
    for _, t in ipairs(boss.types or {}) do if t == 7 then return true end end
    return false
end
function Book.LearnedRace(inst, boss)
    local db = NS.DB and NS.DB.learned
    return db and db.race and db.race[Core.BossKey(inst, boss)]
end
function Book.SetRace(inst, boss, race)
    if not (NS.DB and NS.DB.learned) then return end
    local db = NS.DB.learned
    db.race = db.race or {}
    db.race[Core.BossKey(inst, boss)] = race
    NS.Search.Invalidate()
    Book.Refresh()
end

-- Pages ------------------------------------------------------------------------------------------------------
local function RefreshZones()
    zoneTable.rows = Book.ZoneRows(zoneFilter)
    Book.RenderTable(zoneTable)
    FillPanel(zoneHeader, "biome", zoneFilter)
end
function Book.SetFilter(f)
    if f ~= nil and f == zoneFilter then zoneFilter = nil else zoneFilter = f end   -- a second click clears
    if zoneTable then ResetScroll(zoneTable); RefreshZones() end
end
function Book.Filter() return zoneFilter end

local function RefreshItems()
    itemTable.rows = Book.ItemRows(itemMode, itemFilter, itemBags, itemMine)
    Book.RenderTable(itemTable)
    FillPanel(itemHeader, itemMode, itemFilter)
    SetLit(itemHeader.byBiome, itemMode == "biome")
    SetLit(itemHeader.byType, itemMode == "type")
    itemHeader.bags:SetChecked(itemBags)
    itemHeader.mine:SetChecked(itemMine)
end
function Book.SetItemMode(m)
    if m ~= itemMode then itemMode, itemFilter = m, nil end
    if itemTable then ResetScroll(itemTable); RefreshItems() end
end
function Book.SetItemFilter(f)
    if f ~= nil and f == itemFilter then itemFilter = nil else itemFilter = f end   -- a second click clears
    if itemTable then ResetScroll(itemTable); RefreshItems() end
end
function Book.SetItemOnly(bags, mine)
    if bags ~= nil then itemBags = bags and true or false end
    if mine ~= nil then itemMine = mine and true or false end
    if itemTable then ResetScroll(itemTable); RefreshItems() end
end
function Book.ItemState() return itemMode, itemFilter, itemBags, itemMine end

local function RefreshList()
    local kind = tab == "raids" and "raid" or "dungeon"
    local rows = Book.ListRows(kind, raidsClassic)
    for _, r in ipairs(rows) do r.selected = (r.key ~= nil and r.key == instKey) end
    instList.rows = rows
    Book.RenderTable(instList)
    local _, nClassic = Core.Cards(kind, raidsClassic)
    instList.classicBtn:SetShown(kind == "raid" and nClassic > 0)
    instList.classicBtn:SetText(raidsClassic and L.RAIDS_CLASSIC_HIDE or L.RAIDS_CLASSIC)
end

local function RefreshInstance()
    local inst = instKey and Core.Instance(instKey)
    pickHint:SetShown(inst == nil)
    detail:SetShown(inst ~= nil)
    SetTableShown(bossList, inst ~= nil)
    if not inst then SetTableShown(bossSheet, false); UpdateModel(nil); return end
    local rows = Book.InstanceRows(inst)
    if not bossIdx then
        for _, r in ipairs(rows) do if r.boss then bossIdx = r.boss; break end end
    end
    for _, r in ipairs(rows) do r.selected = (r.boss ~= nil and r.boss == bossIdx) end
    bossList.rows = rows
    Book.RenderTable(bossList)
    local boss = bossIdx and inst.bosses[bossIdx]
    detail.title:SetText(boss and boss.name or "")
    local v = boss and Core.BossView(NS.DB and NS.DB.learned, inst, boss)
    detail.sub:SetText(v and ((v.wingName and (v.wingName .. "  ") or "") .. NS.BiomeIconList(Core.BossBiomes(inst, v), "  ")) or "")
    -- discreet "race?" button on a humanoid boss whose race the data does not know (the author 2026-12-13)
    local canRace = boss and Book.CanPickRace(inst, boss)
    detail.race:SetShown(canRace and true or false)
    if canRace then
        local r = Book.LearnedRace(inst, boss)
        detail.race:SetText(r and NS.FamilyText(r) or L.RACE_BUTTON)
    end
    UpdateModel(inst)
    -- the sheet takes the room the models leave
    local top = (models:IsShown() and -(46 + TILE_H + 8)) or -46
    bossSheet.scroll:ClearAllPoints()
    bossSheet.scroll:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, top)
    bossSheet.rows = bossIdx and Book.BossSheet(inst, bossIdx) or {}
    local fit = math.floor((detail:GetHeight() + top) / ROW_H)
    bossSheet.limit = (fit > 0 and fit < #bossSheet.lines) and fit or nil
    SetTableShown(bossSheet, true)
end

function Book.SelectBoss(i)
    bossIdx = i
    modelPage = 1
    if bossSheet then ResetScroll(bossSheet); RefreshInstance() end
end
function Book.Selected() return instKey, bossIdx end

-- Tabs -------------------------------------------------------------------------------------------------------
local function ShowPage()
    local searching = #search >= 2 or itemPage ~= nil
    local inst = (tab == "dungeons" or tab == "raids") and not searching
    for k, p in pairs(pages) do p:SetShown(not searching and k == tab) end
    SetTableShown(zoneTable, not searching and tab == "zones")
    SetTableShown(itemTable, not searching and tab == "items")
    SetTableShown(searchTable, searching)
    SetTableShown(instList, inst)
    if not inst then
        instList.classicBtn:Hide()
        SetTableShown(bossList, false); SetTableShown(bossSheet, false)
        detail:Hide(); pickHint:Hide()
        if models then models:Hide(); models.npc = nil end
    end
    for k, b in pairs(tabs) do SetLit(b, not searching and k == tab) end
    if searchHeader then searchHeader:SetShown(searching) end
    if searching then
        if itemPage then
            searchTable.rows = Book.ItemPageRows(itemPage)
        else
            searchTable.rows = Book.SearchRows(search)
        end
        if searchHeader then
            searchHeader.back:SetShown(itemPage ~= nil)
            searchHeader.open:SetShown(itemPage == nil)
            searchHeader.mine:SetShown(itemPage == nil)
            local q = not itemPage and Book.lastResult and Book.lastResult.query
            searchHeader.levels:SetText(q and q.lo and grey(L.SR_LEVELS:format(q.lo, q.hi)) or "")
        end
        Book.RenderTable(searchTable)
    elseif tab == "zones" then RefreshZones()
    elseif tab == "items" then RefreshItems()
    else RefreshList(); RefreshInstance() end
end

function Book.ShowTab(t)
    if t ~= tab then instKey, bossIdx = nil, nil end
    tab = t
    itemPage = nil
    if frame then
        if frame.search and #search > 0 then search = ""; frame.search:SetText("") end
        ShowPage()
    end
end
function Book.Mode() return itemPage and "item" or (#search >= 2 and "search") or tab end

function Book.OpenInstance(key, boss)
    local inst = Core.Instance(key)
    if not inst then return end
    tab = inst.kind == "raid" and "raids" or "dungeons"
    if not (D.AVAILABLE_RAIDS and D.AVAILABLE_RAIDS[key]) and inst.kind == "raid" then raidsClassic = true end
    instKey, bossIdx, modelPage = key, boss, 1
    itemPage = nil
    if frame then
        if #search > 0 then search = ""; if frame.search then frame.search:SetText("") end end
        ResetScroll(bossList); ResetScroll(bossSheet); ShowPage()
    end
end

function Book.Back()
    instKey, bossIdx = nil, nil
    if frame then ShowPage() end
end

-- the list's keys (open raids, or all with the classic ones; dungeons by level)
function Book.CardKeys()
    local t = {}
    for _, r in ipairs(Book.ListRows(tab == "raids" and "raid" or "dungeon", raidsClassic)) do
        if r.key then t[#t + 1] = r.key end
    end
    return t
end
function Book.ToggleClassic()
    raidsClassic = not raidsClassic
    if frame and frame:IsShown() then ShowPage() end
end

function Book.SetSearch(text)
    search = text or ""
    if frame then
        if searchTable then ResetScroll(searchTable) end
        ShowPage()
    end
end
function Book.Search() return search end

-- a search result: go where it points
local function OpenResult(row)
    if row.toggle then
        Book.ToggleSection(row.toggle)
        ShowPage()
        return
    end
    if row.search then Book.OpenSearch(row.search); return end
    local g = row.go
    if not g then return end
    if #search >= 2 and not itemPage then NS.Search.AddRecent(NS.DB, search) end
    if g.item then Book.OpenItem(g.item)
    elseif g.inst then Book.OpenInstance(g.inst, g.boss)
    elseif g.zone then
        itemPage = nil
        search = ""
        if frame.search then frame.search:SetText("") end
        zoneFilter = nil
        tab = "zones"
        ShowPage()
        for i, r in ipairs(zoneTable.rows) do
            if r.id == g.zone then
                FauxScrollFrame_SetOffset(zoneTable.scroll, math.max(0, i - 1))
                local sb = zoneTable.scroll.ScrollBar
                if type(sb) == "table" and sb.SetValue then sb:SetValue((i - 1) * ROW_H) end
                break
            end
        end
        Book.RenderTable(zoneTable)
    end
end
Book.OpenResult = OpenResult

-- the item page, in the search area; Back returns to the search or the tab it came from
function Book.OpenItem(id)
    if not frame then Create() end
    itemPage = id
    if searchTable then ResetScroll(searchTable) end
    ShowPage()
end
function Book.CloseItem()
    itemPage = nil
    if frame then ShowPage() end
end
function Book.ItemPage() return itemPage end

-- open the atlas on a search (/satlas <words>, a click on a biome or type of an item page)
function Book.OpenSearch(text)
    if not frame then Create() end
    if not frame:IsShown() then frame:Show() end
    itemPage = nil
    search = text or ""
    if frame.search then frame.search:SetText(search) end
    if searchTable then ResetScroll(searchTable) end
    ShowPage()
end

-- Enter in the search box: the first result
function Book.OpenFirst()
    if #search < 2 or not Book.lastResult then return false end
    local r = NS.Search.First(Book.lastResult)
    if not r then return false end
    NS.Search.AddRecent(NS.DB, search)
    OpenResult({ go = r.doc.go })
    return true
end

-- suggestions under the search box: completions of the word typed, or the recent searches when the box is empty
function Book.SuggestList(text)
    text = text or ""
    if text:match("^%s*$") then
        local out = {}
        for _, r in ipairs(NS.Search.Recent(NS.DB)) do out[#out + 1] = { text = r, label = r, recent = true } end
        return out
    end
    return NS.Search.Suggest(text, 6)
end
local function ShowSuggest(focused)
    if not suggest then return end
    local list = focused and Book.SuggestList(frame.search:GetText() or "") or {}
    for i, b in ipairs(suggest.buttons) do
        local e = list[i]
        b.entry = e
        if e then b.label:SetText((e.recent and grey(L.SR_RECENT .. ": ") or "") .. e.label); b:Show() else b:Hide() end
    end
    suggest:SetHeight(4 + math.max(1, #list) * 18)
    suggest:SetShown(#list > 0)
end
Book.ShowSuggest = ShowSuggest

local function NewTab(key, label, prev)
    local b = FlatButton(frame, 96, 24, label, function() Book.ShowTab(key) end)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -32) end
    tabs[key] = b
    return b
end

function Create()   -- local, declared with the window state
    frame = CreateFrame("Frame", "sado_AtlasBook", UIParent, "BackdropTemplate")
    frame:SetSize(W, H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    Flat(frame, 0.06, 0.05, 0.035, 0.97)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "sado_AtlasBook")
    -- title bar
    frame.bar = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    frame.bar:SetPoint("TOPLEFT", 1, -1)
    frame.bar:SetPoint("TOPRIGHT", -1, -1)
    frame.bar:SetHeight(28)
    frame.bar:SetColorTexture(0.12, 0.09, 0.06, 1)
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", 12, -8)
    frame.title:SetText(L.TITLE)
    frame.close = FlatButton(frame, 22, 20, "x", function() frame:Hide() end)
    frame.close:SetPoint("TOPRIGHT", -5, -4)
    local iconsBtn = FlatButton(frame, 70, 20, L.ICONS_BUTTON, function() NS.ToggleIconPicker() end)
    iconsBtn:SetPoint("RIGHT", frame.close, "LEFT", -6, 0)
    local remBtn = FlatButton(frame, 80, 20, L.REMINDERS_BUTTON, function() NS.ReminderUI.ShowWizard() end)
    remBtn:SetPoint("RIGHT", iconsBtn, "LEFT", -6, 0)
    frame.remBtn = remBtn
    -- the legend of the marks (* ~ ? ??), in a tooltip: no room for it on one line
    legend = FlatButton(frame, 20, 20, "?", function() end)
    legend:SetPoint("LEFT", frame.title, "RIGHT", 8, 0)
    legend:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(L.TITLE)
        GameTooltip:AddLine(L.LEGEND, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    legend:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.legend = legend
    -- search box (zones, bosses, items)
    local sb = CreateFrame("EditBox", "sado_AtlasSearch", frame, "BackdropTemplate")
    sb:SetSize(200, 20)
    sb:SetPoint("RIGHT", remBtn, "LEFT", -10, 0)
    Flat(sb, 0.03, 0.025, 0.02, 1, { 0.29, 0.23, 0.11 })
    if sb.SetFontObject then sb:SetFontObject("GameFontHighlightSmall") end
    if sb.SetTextInsets then sb:SetTextInsets(6, 6, 0, 0) end
    if sb.SetAutoFocus then sb:SetAutoFocus(false) end
    sb.hint = sb:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sb.hint:SetPoint("LEFT", 6, 0)
    sb.hint:SetText(L.SEARCH)
    sb:SetScript("OnTextChanged", function(self, user)
        local t = self:GetText() or ""
        self.hint:SetShown(t == "")
        if t ~= search then itemPage = nil; Book.SetSearch(t) end
        if self.HasFocus and self:HasFocus() then ShowSuggest(true) end
    end)
    sb:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus(); ShowSuggest(false) end)
    sb:SetScript("OnEnterPressed", function(self) self:ClearFocus(); ShowSuggest(false); Book.OpenFirst() end)
    sb:SetScript("OnEditFocusGained", function() ShowSuggest(true) end)
    sb:SetScript("OnEditFocusLost", function()
        -- later, so a click on a suggestion lands first
        if C_Timer and C_Timer.After then C_Timer.After(0.2, function() ShowSuggest(false) end) else ShowSuggest(false) end
    end)
    sb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L.SEARCH)
        GameTooltip:AddLine(L.SR_TIP, 1, 1, 1, true)
        GameTooltip:AddLine(L.SR_ENTER, 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    sb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.search = sb
    -- suggestions / recent searches
    suggest = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    suggest:SetPoint("TOPLEFT", sb, "BOTTOMLEFT", 0, -2)
    suggest:SetSize(240, 22)
    if suggest.SetFrameStrata then suggest:SetFrameStrata("DIALOG") end
    Flat(suggest, 0.05, 0.04, 0.03, 0.98, GOLD)
    suggest.buttons = {}
    for i = 1, 6 do
        local b = CreateFrame("Button", nil, suggest)
        b:SetSize(232, 18)
        b:SetPoint("TOPLEFT", 4, -2 - (i - 1) * 18)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.label:SetPoint("LEFT", 4, 0)
        b.label:SetJustifyH("LEFT")
        b:SetScript("OnClick", function(self)
            if not self.entry then return end
            local t = self.entry.text
            sb:SetText(t)
            Book.SetSearch(t)
            if not self.entry.recent then sb:SetFocus() else ShowSuggest(false) end
        end)
        suggest.buttons[i] = b
    end
    suggest:Hide()
    frame.suggest = suggest
    -- tabs on top (the author 2026-12-13)
    local t1 = NewTab("zones", L.TAB_ZONES)
    local t2 = NewTab("dungeons", L.TAB_DUNGEONS, t1)
    local t3 = NewTab("raids", L.TAB_RAIDS, t2)
    NewTab("items", L.TAB_ITEMS, t3)
    frame.line = frame:CreateTexture(nil, "ARTWORK")
    frame.line:SetPoint("TOPLEFT", 1, -57)
    frame.line:SetPoint("TOPRIGHT", -1, -57)
    frame.line:SetHeight(1)
    frame.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)

    local top, bottom = -64, 10          -- content area
    local ch = H + top - bottom

    -- zones
    pages.zones = CreateFrame("Frame", nil, frame)
    pages.zones:SetAllPoints()
    zoneHeader = NewFilterPanel(pages.zones, 8, top, ch, Book.SetFilter, 6)
    zoneTable = NewTable(frame, 8 + PANEL_W + 8, top, W - PANEL_W - 24, ch, ZONE_OPTS)

    -- items
    pages.items = CreateFrame("Frame", nil, frame)
    pages.items:SetAllPoints()
    itemHeader = NewFilterPanel(pages.items, 8, top, ch, Book.SetItemFilter, 30)
    itemHeader.byBiome = FlatButton(itemHeader, 70, 22, L.BY_BIOME_SHORT, function() Book.SetItemMode("biome") end)
    itemHeader.byBiome:SetPoint("TOPLEFT", 4, -4)
    itemHeader.byType = FlatButton(itemHeader, 70, 22, L.BY_TYPE_SHORT, function() Book.SetItemMode("type") end)
    itemHeader.byType:SetPoint("LEFT", itemHeader.byBiome, "RIGHT", 2, 0)
    -- "in my bags" / "usable by me": top right (1.15.0: "filter by interest" removed, the author 2026-12-13)
    local function Check(label, onClick)
        local c = CreateFrame("CheckButton", nil, itemHeader, "UICheckButtonTemplate")
        c:SetSize(20, 20)
        c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        c.text:SetPoint("LEFT", c, "RIGHT", 2, 0)
        c.text:SetText(label)
        c:SetScript("OnClick", onClick)
        return c
    end
    itemHeader.mine = Check(L.FILTER_MINE, function(self) Book.SetItemOnly(nil, self:GetChecked()) end)
    itemHeader.mine:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12 - 130, -34)
    itemHeader.mine:SetScript("OnEnter", function(self)
        local I = NS.Interest
        local spec, _, tree = I.Spec()
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine(L.FILTER_MINE)
        GameTooltip:AddLine(L.MINE_TIP:format(I.TreeName(tree)), 1, 1, 1, true)
        if spec and spec.borrowed then GameTooltip:AddLine(L.INTEREST_BORROWED, 0.6, 0.6, 0.6, true) end
        GameTooltip:Show()
    end)
    itemHeader.mine:SetScript("OnLeave", function() GameTooltip:Hide() end)
    itemHeader.bags = Check(L.FILTER_BAGS, function(self) Book.SetItemOnly(self:GetChecked(), nil) end)
    itemHeader.bags:SetPoint("RIGHT", itemHeader.mine, "LEFT", -100, 0)
    ITEM_OPTS.onClick = function(row) if row.item then Book.OpenItem(row.item) end end
    itemTable = NewTable(frame, 8 + PANEL_W + 8, top, W - PANEL_W - 24, ch, ITEM_OPTS)

    -- search results: filters on top (the author: open raids only, my level), Back on the item page
    searchHeader = CreateFrame("Frame", nil, frame)
    searchHeader:SetPoint("TOPLEFT", 12, top)
    searchHeader:SetSize(W - 24, 24)
    local function SCheck(label, key)
        local c = CreateFrame("CheckButton", nil, searchHeader, "UICheckButtonTemplate")
        c:SetSize(20, 20)
        c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        c.text:SetPoint("LEFT", c, "RIGHT", 2, 0)
        c.text:SetText(label)
        c:SetScript("OnClick", function(self)
            if NS.DB then NS.DB[key] = self:GetChecked() and true or false end
            ShowPage()
        end)
        c:SetChecked(NS.DB and NS.DB[key] and true or false)
        return c
    end
    searchHeader.open = SCheck(L.SR_OPEN, "searchOpen")
    searchHeader.open:SetPoint("LEFT", 0, 0)
    searchHeader.mine = SCheck(L.SR_MYLEVEL, "searchMyLevel")
    searchHeader.mine:SetPoint("LEFT", searchHeader.open, "RIGHT", 170, 0)
    searchHeader.back = FlatButton(searchHeader, 80, 20, L.SR_BACK, function() Book.CloseItem() end)
    searchHeader.back:SetPoint("LEFT", 0, 0)
    searchHeader.levels = searchHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    searchHeader.levels:SetPoint("RIGHT", -4, 0)
    searchHeader:Hide()
    SEARCH_OPTS.onClick = OpenResult
    searchTable = NewTable(frame, 12, top - 28, W - 24, ch - 28, SEARCH_OPTS)

    -- dungeons and raids: list | bosses by wing | boss
    pages.dungeons = CreateFrame("Frame", nil, frame)
    pages.raids = CreateFrame("Frame", nil, frame)
    LISTI_OPTS.onClick = function(row) if row.key then Book.OpenInstance(row.key) end end
    instList = NewTable(frame, 8, top, 196, ch - 24, LISTI_OPTS)
    instList.classicBtn = FlatButton(frame, 172, 20, L.RAIDS_CLASSIC, function() Book.ToggleClassic() end)
    instList.classicBtn:SetPoint("BOTTOMLEFT", 10, bottom + 2)
    LIST_OPTS.onClick = function(row) if row.boss then Book.SelectBoss(row.boss) end end
    bossList = NewTable(frame, 206, top, 238, ch, LIST_OPTS)
    pickHint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    pickHint:SetPoint("CENTER", frame, "CENTER", 100, 0)
    pickHint:SetText(L.PICK_INSTANCE)
    pickHint:Hide()
    detail = CreateFrame("Frame", nil, frame)
    detail:SetPoint("TOPLEFT", 446, top)
    detail:SetSize(W - 446 - 8, ch)
    detail.title = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    detail.title:SetPoint("TOPLEFT", 4, -2)
    detail.title:SetPoint("RIGHT", -50, 0)
    detail.title:SetJustifyH("LEFT")
    detail.sub = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    detail.sub:SetPoint("TOPLEFT", 4, -24)
    detail.sub:SetPoint("RIGHT", -4, 0)
    detail.sub:SetJustifyH("LEFT")
    detail.model = FlatButton(detail, 36, 20, L.MODEL_BUTTON, function() Book.ToggleModel() end)
    detail.model:SetPoint("TOPRIGHT", -4, 0)
    detail.race = FlatButton(detail, 64, 20, L.RACE_BUTTON, function(self)
        local inst = instKey and Core.Instance(instKey)
        local boss = inst and bossIdx and inst.bosses[bossIdx]
        if not boss then return end
        local m = detail.raceMenu
        if m:IsShown() then m:Hide(); return end
        local list = Book.RaceChoices()
        list[#list + 1] = false            -- clear
        for i, b in ipairs(m.buttons) do
            local r = list[i]
            b.race = r
            if r ~= nil then
                b.label:SetText(r and NS.FamilyText(r) or grey(L.RACE_CLEAR))
                b:Show()
            else b:Hide() end
        end
        m:SetHeight(6 + #list * 16)
        m:Show()
    end)
    detail.race:SetPoint("RIGHT", detail.model, "LEFT", -4, 0)
    detail.race:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine(L.RACE_BUTTON)
        GameTooltip:AddLine(L.RACE_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    detail.race:SetScript("OnLeave", function() GameTooltip:Hide() end)
    detail.race:Hide()
    local rm = CreateFrame("Frame", nil, detail, "BackdropTemplate")
    rm:SetPoint("TOPRIGHT", detail.race, "BOTTOMRIGHT", 0, -2)
    rm:SetSize(150, 20)
    if rm.SetFrameStrata then rm:SetFrameStrata("DIALOG") end
    Flat(rm, 0.05, 0.04, 0.03, 0.98, GOLD)
    rm.buttons = {}
    for i = 1, 12 do
        local b = CreateFrame("Button", nil, rm)
        b:SetSize(142, 16)
        b:SetPoint("TOPLEFT", 4, -3 - (i - 1) * 16)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.label:SetPoint("LEFT", 4, 0)
        b:SetScript("OnClick", function(self)
            local inst = instKey and Core.Instance(instKey)
            local boss = inst and bossIdx and inst.bosses[bossIdx]
            rm:Hide()
            if boss then Book.SetRace(inst, boss, self.race or nil) end
        end)
        rm.buttons[i] = b
    end
    rm:Hide()
    detail.raceMenu = rm
    models = CreateFrame("Frame", "sado_AtlasModel", detail)
    models:SetPoint("TOPLEFT", 0, -46)
    models:SetSize(W - 446 - 8, TILE_H)
    models.tiles = {}
    for k = 1, TILE_N do
        local t = NewModelTile(models)
        t:SetPoint("TOPLEFT", (k - 1) * (TILE_W + 4), 0)
        models.tiles[k] = t
    end
    models.prev = FlatButton(models, 18, 40, "<", function() Book.ModelPage(-1) end)
    models.prev:SetPoint("TOPRIGHT", -2, -20)
    models.next = FlatButton(models, 18, 40, ">", function() Book.ModelPage(1) end)
    models.next:SetPoint("TOPRIGHT", -2, -64)
    models.page = models:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    models.page:SetPoint("TOPRIGHT", -2, -108)
    models:Hide()
    bossSheet = NewTable(detail, 0, -46 - TILE_H - 8, W - 446 - 8, ch - 46, SHEET_OPTS)


    frame:Hide()
end

function Book.Toggle()
    if not frame then Create() end
    if frame:IsShown() then frame:Hide(); return end
    frame:Show()
    -- inside an instance: open on it
    local here = NS.here or {}
    local inst = here.map and Core.InstanceByMap(here.map)
    if inst then Book.OpenInstance(inst.key) else ShowPage() end
end

function Book.Refresh()
    if frame and frame:IsShown() then ShowPage() end
end

function Book.OnHereChanged() if tab == "zones" then Book.Refresh() end end

function Book.IsShown() return frame and frame:IsShown() or false end
function Book.Tables() return zoneTable, bossList, bossSheet, itemTable, instList, searchTable end
