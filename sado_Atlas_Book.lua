-- sado_Atlas_Book.lua -- the atlas window, inspired by the Encounter Journal and AtlasLoot.
-- Tabs at the bottom: Zones (one column per biome, click a header icon to filter), Dungeons and Raids (cards
-- with the game's own pictures; Raids shows the raids open on Forever, "Classic raids" adds the others; a card
-- opens the instance page: bosses grouped by wing on the left, the sheet of the selected boss on the right with
-- the items that work against it and where it stands), Items (every situational item, by biome or by type).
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
    local name = hasArea and Core.AreaName(inst.area) or inst.name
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
    return { kind = "item", item = it.id, text = ItemText(it), indent = indent or 0, cells = ItemCells(it), packed = true,
             right = right, maybe = maybe, track = { kind = "item", key = it.id } }
end

function Book.ItemRows(mode, f)
    local rows = {}
    for _, e in ipairs(Core.ItemList(mode, f)) do rows[#rows + 1] = ItemRow(e.item, e.maybe) end
    return rows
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
        rows[#rows + 1] = { kind = "info", text = L.FAMILY, cells = {}, packed = true, right = NS.FamilyList(v.fams),
                            tip = { L.FAMILY, FamilyLines(v.fams), grey(L.FAMILY_TIP) } }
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
        r:SetPoint("TOPLEFT", x, y - (i - 1) * ROW_H)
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
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if row.item then
                GameTooltip:SetHyperlink("item:" .. row.item)
                if row.maybe then GameTooltip:AddLine(L.ITEMS_MAYBE_TIP, 0.6, 0.6, 0.6, true) end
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
    FauxScrollFrame_Update(t.scroll, #t.rows, t.visible, ROW_H)
    for i, r in ipairs(t.lines) do
        local row = t.rows[offset + i]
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
    Book.RenderTable(t)
end

local function ResetScroll(t)
    FauxScrollFrame_SetOffset(t.scroll, 0)
    local sb = t.scroll.ScrollBar
    if type(sb) == "table" and sb.SetValue then sb:SetValue(0) end
end

-- Window and tabs ----------------------------------------------------------------------------------------
local W, H = 860, 580
local frame, legend
local tab = "zones"
local tabs, pages = {}, {}
local zoneFilter
local itemMode, itemFilter = "biome", nil
local raidsClassic = false
local instKey, bossIdx
local stratPanel -- the Strat panel (sado_Atlas_Strat.lua) takes the place of the boss sheet when asked
local zoneTable, bossList, bossSheet, itemTable
local zoneHeader, itemHeader
local cardPage, instPage
local cards = {}

local ZONE_OPTS = { colX = 264, colW = 44, ncols = 10, iconSize = 16 }
local LIST_OPTS = { colX = 250, colW = 20, ncols = 10, iconSize = 16 }
local SHEET_OPTS = { colX = 200, colW = 20, ncols = 10, iconSize = 16 }
local ITEM_OPTS = { colX = 330, colW = 20, ncols = 10, iconSize = 16 }

-- filter header: a row of icon buttons (biomes or creature types) + "All"
local function NewIconHeader(parent, x, y, colX, colW, onPick)
    local h = CreateFrame("Frame", nil, parent)
    h:SetSize(W - 40, 26)
    h:SetPoint("TOPLEFT", x, y)
    h.all = CreateFrame("Button", nil, h, "UIPanelButtonTemplate")
    h.all:SetSize(70, 22)
    h.all:SetPoint("LEFT", 0, 0)
    h.all:SetText(L.FILTER_ALL)
    h.all:SetScript("OnClick", function() onPick(nil) end)
    h.buttons = {}
    for i = 1, 10 do
        local b = CreateFrame("Button", nil, h)
        b:SetSize(22, 22)
        b:SetPoint("LEFT", colX + (i - 1) * colW + math.floor((colW - 22) / 2), 0)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.sel = b:CreateTexture(nil, "OVERLAY")
        b.sel:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        b.sel:SetBlendMode("ADD")
        b.sel:SetPoint("TOPLEFT", -4, 4)
        b.sel:SetPoint("BOTTOMRIGHT", 4, -4)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnClick", function(self) onPick(self.key) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self.label or "")
            GameTooltip:AddLine(L.FILTER_HINT, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        h.buttons[i] = b
    end
    return h
end

local TYPE_KEYS = { 1, 2, 3, 4, 5, 6, 7, 9, 15, 8 }

local function FillHeader(h, kind, current)
    for i, b in ipairs(h.buttons) do
        if kind == "biome" then
            b.key = D.BIOMES[i]
            b.label = NS.BiomeText(b.key)
            b.tex:SetTexture(NS.BiomeIcon(b.key))
        else
            b.key = TYPE_KEYS[i]
            b.label = L.TYPES[b.key]
            b.tex:SetTexture(NS.TypeIcon(b.key))
        end
        local on = (current == nil) or (b.key == current)
        b.tex:SetDesaturated(not on)
        b.tex:SetAlpha(on and 1 or 0.45)
        b.sel:SetShown(current ~= nil and b.key == current)
    end
    if current then h.all:UnlockHighlight() else h.all:LockHighlight() end
end

-- Zones ----------------------------------------------------------------------------------------------
local function RefreshZones()
    zoneTable.rows = Book.ZoneRows(zoneFilter)
    Book.RenderTable(zoneTable)
    FillHeader(zoneHeader, "biome", zoneFilter)
end

function Book.SetFilter(f)
    if f ~= nil and f == zoneFilter then zoneFilter = nil else zoneFilter = f end   -- a second click clears
    if zoneTable then ResetScroll(zoneTable); RefreshZones() end
end
function Book.Filter() return zoneFilter end

-- Items ----------------------------------------------------------------------------------------------
local function RefreshItems()
    itemTable.rows = Book.ItemRows(itemMode, itemFilter)
    Book.RenderTable(itemTable)
    FillHeader(itemHeader, itemMode, itemFilter)
    itemHeader.byBiome:SetEnabled(itemMode ~= "biome")
    itemHeader.byType:SetEnabled(itemMode ~= "type")
end

function Book.SetItemMode(m)
    if m ~= itemMode then itemMode, itemFilter = m, nil end
    if itemTable then ResetScroll(itemTable); RefreshItems() end
end
function Book.SetItemFilter(f)
    if f ~= nil and f == itemFilter then itemFilter = nil else itemFilter = f end   -- a second click clears
    if itemTable then ResetScroll(itemTable); RefreshItems() end
end
function Book.ItemState() return itemMode, itemFilter end

-- Cards (dungeons, raids) -------------------------------------------------------------------------------
local CARD_W, CARD_H, CARD_GAP = 258, 143, 14

local function CardInfo(inst)
    local info = { inst.kind == "raid" and inst.size and L.PLAYERS:format(inst.size) or nil }
    if inst.levels and #inst.levels > 0 then
        local lo, hi = inst.levels[#inst.levels - 1] or inst.levels[1], inst.levels[#inst.levels]
        info[#info + 1] = L.LEVELS:format(lo == hi and tostring(hi) or (lo .. "-" .. hi))
    end
    if inst.forever then info[#info + 1] = "|cff66ccff" .. L.FOREVER .. "|r" end
    local t = {}
    for _, v in pairs(info) do t[#t + 1] = v end
    return table.concat(t, "  ")
end

local function InstName(inst)
    return (inst.area and D.AREAS[inst.area]) and Core.AreaName(inst.area) or inst.name
end

local function NewCard(parent)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(CARD_W, CARD_H)
    c.img = c:CreateTexture(nil, "BACKGROUND")
    c.img:SetAllPoints()
    c.shade = c:CreateTexture(nil, "BORDER")
    c.shade:SetPoint("BOTTOMLEFT")
    c.shade:SetPoint("BOTTOMRIGHT")
    c.shade:SetHeight(42)
    c.shade:SetColorTexture(0, 0, 0, 0.65)
    c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    c.title:SetPoint("BOTTOMLEFT", 8, 20)
    c.title:SetPoint("RIGHT", -8, 0)
    c.title:SetJustifyH("LEFT")
    c.sub = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.sub:SetPoint("BOTTOMLEFT", 8, 6)
    c.sub:SetJustifyH("LEFT")
    -- biome icons, bottom right (the author 2026-12-11)
    c.biomes = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.biomes:SetPoint("BOTTOMRIGHT", -8, 6)
    c.biomes:SetJustifyH("RIGHT")
    if c.biomes.SetSpacing then c.biomes:SetSpacing(2) end
    c.closed = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.closed:SetPoint("TOPRIGHT", -6, -6)
    c:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    c:SetScript("OnClick", function(self) Book.OpenInstance(self.key) end)
    return c
end

local function RefreshCards()
    local kind = tab == "raids" and "raid" or "dungeon"
    local list, nClassic = Core.Cards(kind, raidsClassic)
    local child = cardPage.child
    for i, inst in ipairs(list) do
        local c = cards[i]
        if not c then c = NewCard(child); cards[i] = c end
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", col * (CARD_W + CARD_GAP), -row * (CARD_H + CARD_GAP))
        c.key = inst.key
        local tex, coord = NS.InstanceImage(inst.key)
        c.img:SetTexture(tex)
        c.img:SetTexCoord(coord[1], coord[2], coord[3], coord[4])
        local open = kind ~= "raid" or (D.AVAILABLE_RAIDS and D.AVAILABLE_RAIDS[inst.key])
        c.img:SetDesaturated(not open)
        c.img:SetAlpha(open and 1 or 0.6)
        c.title:SetText(InstName(inst))
        c.sub:SetText(CardInfo(inst))
        c.biomes:SetText(Book.CardBiomesText(inst))
        c.closed:SetText(open and "" or L.NOT_OPEN)
        c:Show()
    end
    for i = #list + 1, #cards do cards[i]:Hide() end
    local rows = math.ceil(#list / 3)
    child:SetHeight(math.max(10, rows * (CARD_H + CARD_GAP)))
    cardPage.classicBtn:SetShown(kind == "raid" and nClassic > 0)
    cardPage.classicBtn:SetText(raidsClassic and L.RAIDS_CLASSIC_HIDE or L.RAIDS_CLASSIC)
end

function Book.ToggleClassic()
    raidsClassic = not raidsClassic
    if cardPage then RefreshCards() end
end
function Book.CardKeys()
    local t = {}
    for _, c in ipairs(cards) do if c:IsShown() then t[#t + 1] = c.key end end
    return t
end

-- Instance page ------------------------------------------------------------------------------------------
-- every biome of an instance: its zone and all its wings (the author: all of them, icons and names, in the header)
function Book.InstanceBiomes(inst)
    local out, seen = {}, {}
    local function add(list) for _, b in ipairs(list or {}) do if not seen[b] then seen[b] = true; out[#out + 1] = b end end end
    if inst.area then add(Core.AreaOwnBiomes(inst.area)) end
    for _, w in ipairs(inst.wings or {}) do if w.area then add(Core.AreaOwnBiomes(w.area)) end end
    local order = {}
    for i, b in ipairs(D.BIOMES) do order[b] = i end
    table.sort(out, function(a, c) return (order[a] or 99) < (order[c] or 99) end)
    return out
end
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
local modelWin
local TILE_W, TILE_H, TILE_COLS = 160, 200, 3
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
local function NewModelTile(m)
    local t = CreateFrame("Frame", nil, m, "BackdropTemplate")
    t:SetSize(TILE_W, TILE_H)
    if t.SetBackdrop then
        t:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12,
                        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        if t.SetBackdropColor then t:SetBackdropColor(0, 0, 0, 0.6) end
        if t.SetBackdropBorderColor then t:SetBackdropBorderColor(0.5, 0.5, 0.5, 1) end
    end
    t.name = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t.name:SetPoint("TOPLEFT", 6, -6)
    t.name:SetPoint("RIGHT", -6, 0)
    t.name:SetJustifyH("CENTER")
    -- creature type icons, top right of the model (the author 2026-12-12)
    t.types = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t.types:SetPoint("TOPRIGHT", -6, -34)
    t.types:SetJustifyH("RIGHT")
    t.sub = t:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    t.sub:SetPoint("TOP", t.name, "BOTTOM", 0, -1)
    t.model = CreateFrame("PlayerModel", nil, t)
    t.model:SetPoint("TOPLEFT", 4, -34)
    t.model:SetPoint("BOTTOMRIGHT", -4, 4)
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
    t.none:SetPoint("CENTER", 0, -10)
    t.none:SetText(L.NO_MODEL)
    return t
end
local function UpdateModel(inst)
    if not modelWin then return end
    local units = (instKey and bossIdx and inst) and Book.ModelUnits(inst, bossIdx) or {}
    local any = false
    for _, u in ipairs(units) do if u.npc then any = true end end
    local want = any and not (NS.DB and NS.DB.hideModel)
    modelWin:SetShown(want and true or false)
    if not want then modelWin.npc = nil; modelWin.units = nil; return end
    modelWin.units = units
    modelWin.npc = Book.ModelNpc(inst, bossIdx)
    local n = #units
    local cols = math.min(n, TILE_COLS)
    local rows = math.ceil(n / cols)
    modelWin:SetSize(16 + cols * (TILE_W + 4), 54 + rows * (TILE_H + 4) + 18)
    modelWin.title:SetText(inst.bosses[bossIdx].name)
    for i, u in ipairs(units) do
        local t = modelWin.tiles[i]
        if not t then t = NewModelTile(modelWin); modelWin.tiles[i] = t end
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", 8 + ((i - 1) % cols) * (TILE_W + 4), -42 - math.floor((i - 1) / cols) * (TILE_H + 4))
        t.unitData = u
        t.name:SetText(u.alias or u.name)
        local role = u.role == "main" and L.MODEL_BOSS or (u.role == "add" and L.MODEL_ADD or L.MODEL_BOSS)
        t.sub:SetText(grey(role .. (u.npc and (" - npc " .. u.npc) or "")))
        t.model:SetShown(true)
        t.none:SetShown(not u.npc)
        local ic = {}
        for k, id in ipairs(u.types or {}) do ic[k] = NS.IconTag(NS.TypeIcon(id), 20) end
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
    for i = n + 1, #modelWin.tiles do modelWin.tiles[i]:Hide(); modelWin.tiles[i].unitData = nil end
end
function Book.ModelShown() return modelWin and modelWin:IsShown() and modelWin.npc or nil end
function Book.ModelTiles()
    local t = {}
    if modelWin then for _, tile in ipairs(modelWin.tiles) do if tile:IsShown() then t[#t + 1] = tile end end end
    return t
end
local function NewModelWin(parent)
    local m = CreateFrame("Frame", "sado_AtlasModel", parent, "BackdropTemplate")
    m:SetSize(230, 290)
    m:SetPoint("TOPLEFT", parent, "TOPRIGHT", 4, -24)
    if m.SetBackdrop then
        m:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
                        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 24,
                        insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    end
    m.title = m:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    m.title:SetPoint("TOPLEFT", 14, -14)
    m.title:SetPoint("RIGHT", -30, 0)
    m.title:SetJustifyH("LEFT")
    m.close = CreateFrame("Button", nil, m, "UIPanelCloseButton")
    m.close:SetPoint("TOPRIGHT", -2, -2)
    m.close:SetScript("OnClick", function() if NS.DB then NS.DB.hideModel = true end; m:Hide() end)
    m.hint = m:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    m.hint:SetPoint("BOTTOM", 0, 8)
    m.hint:SetText(L.MODEL_HINT)
    m.tiles = {}
    m:Hide()
    return m
end
-- the "3D" button brings the window back after it was closed
function Book.ToggleModel()
    if not NS.DB then return end
    NS.DB.hideModel = not NS.DB.hideModel
    if modelWin then modelWin.npc = nil; UpdateModel(instKey and Core.Instance(instKey)) end
end

local function RefreshInstance()
    local inst = instKey and Core.Instance(instKey)
    if not inst then return end
    local tex, coord = NS.InstanceImage(inst.key)
    instPage.banner:SetTexture(tex)
    -- a band from the middle of the picture
    local mid = (coord[3] + coord[4]) / 2
    local half = (coord[4] - coord[3]) * 0.22
    instPage.banner:SetTexCoord(coord[1], coord[2], mid - half, mid + half)
    instPage.title:SetText(InstName(inst))
    instPage.info:SetText(CardInfo(inst))
    instPage.biomes:SetText(Book.InstanceBiomesText(inst))
    local rows = Book.InstanceRows(inst)
    if not bossIdx then
        for _, r in ipairs(rows) do if r.boss then bossIdx = r.boss; break end end
    end
    for _, r in ipairs(rows) do r.selected = (r.boss ~= nil and r.boss == bossIdx) end
    bossList.rows = rows
    Book.RenderTable(bossList)
    -- Strat panel or boss sheet in the right column (Strat: raids with strats only)
    local hasStrat = NS.Strat ~= nil and NS.Strat.Has(inst)
    local strat = Book.StratOn(inst)
    instPage.strat:SetShown(hasStrat)
    instPage.strat:SetText(strat and L.STRAT_SHEET or L.STRAT_BUTTON)
    SetTableShown(bossSheet, not strat)
    bossSheet.rows = bossIdx and Book.BossSheet(inst, bossIdx) or {}
    Book.RenderTable(bossSheet)
    local boss = bossIdx and inst.bosses[bossIdx]
    if strat then NS.Strat.Show(boss and boss.name) elseif NS.Strat then NS.Strat.Hide() end
    UpdateModel(inst)
end

-- the Strat panel is shown in place of the sheet when the user chose it (kept in NS.DB.stratTab) and the raid has strats
function Book.StratOn(inst)
    return NS.DB and NS.DB.stratTab and NS.Strat ~= nil and NS.Strat.Has(inst) or false
end
function Book.ToggleStrat()
    if not NS.DB then return end
    NS.DB.stratTab = not NS.DB.stratTab
    if frame and frame:IsShown() then RefreshInstance() end
end

function Book.SelectBoss(i)
    bossIdx = i
    if bossSheet then ResetScroll(bossSheet); RefreshInstance() end
end
function Book.Selected() return instKey, bossIdx end

-- Tabs --------------------------------------------------------------------------------------------------
local function ShowPage()
    for k, p in pairs(pages) do p:SetShown(k == tab) end
    local inInst = (tab == "dungeons" or tab == "raids") and instKey ~= nil
    cardPage:SetShown((tab == "dungeons" or tab == "raids") and not inInst)
    instPage:SetShown(inInst)
    SetTableShown(zoneTable, tab == "zones")
    SetTableShown(itemTable, tab == "items")
    SetTableShown(bossList, inInst)
    SetTableShown(bossSheet, inInst)
    if modelWin and not inInst then modelWin:Hide() end
    if not inInst and NS.Strat then NS.Strat.Hide() end
    for k, b in pairs(tabs) do
        if k == tab then
            if PanelTemplates_SelectTab and b.isPanelTab then PanelTemplates_SelectTab(b) else b:LockHighlight() end
        else
            if PanelTemplates_DeselectTab and b.isPanelTab then PanelTemplates_DeselectTab(b) else b:UnlockHighlight() end
        end
    end
    if tab == "zones" then RefreshZones()
    elseif tab == "items" then RefreshItems()
    elseif inInst then RefreshInstance()
    else RefreshCards() end
end

function Book.ShowTab(t)
    if t ~= tab then instKey, bossIdx = nil, nil end
    tab = t
    if frame then ShowPage() end
end
function Book.Mode() return tab end

function Book.OpenInstance(key)
    local inst = Core.Instance(key)
    if not inst then return end
    tab = inst.kind == "raid" and "raids" or "dungeons"
    instKey, bossIdx = key, nil
    if frame then ResetScroll(bossList); ResetScroll(bossSheet); ShowPage() end
end

function Book.Back()
    instKey, bossIdx = nil, nil
    if frame then ShowPage() end
end

local function NewTab(key, label, i, prev)
    local ok, b = pcall(CreateFrame, "Button", "sado_AtlasBookTab" .. i, frame, "CharacterFrameTabButtonTemplate")
    if ok and b then
        b.isPanelTab = true
        b:SetID(i)
    else
        b = CreateFrame("Button", "sado_AtlasBookTab" .. i, frame, "UIPanelButtonTemplate")
        b:SetSize(120, 24)
    end
    b:SetText(label)
    if PanelTemplates_TabResize and b.isPanelTab then pcall(PanelTemplates_TabResize, b, 0) end
    if prev then b:SetPoint("LEFT", prev, "RIGHT", -14, 0) else b:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2) end
    b:SetScript("OnClick", function() Book.ShowTab(key) end)
    tabs[key] = b
    return b
end

local function Create()
    frame = CreateFrame("Frame", "sado_AtlasBook", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(W, H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "sado_AtlasBook")
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.title:SetPoint("TOP", 0, -5)
    frame.title:SetText(L.TITLE)
    local iconsBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    iconsBtn:SetSize(90, 20)
    iconsBtn:SetPoint("TOPRIGHT", -30, -28)
    iconsBtn:SetText(L.ICONS_BUTTON)
    iconsBtn:SetScript("OnClick", function() NS.ToggleIconPicker() end)
    local remBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    remBtn:SetSize(90, 20)
    remBtn:SetPoint("RIGHT", iconsBtn, "LEFT", -6, 0)
    remBtn:SetText(L.REMINDERS_BUTTON)
    remBtn:SetScript("OnClick", function() NS.ReminderUI.ShowWizard() end)
    frame.remBtn = remBtn

    local p1 = NewTab("zones", L.TAB_ZONES, 1)
    local p2 = NewTab("dungeons", L.TAB_DUNGEONS, 2, p1)
    local p3 = NewTab("raids", L.TAB_RAIDS, 3, p2)
    NewTab("items", L.TAB_ITEMS, 4, p3)
    if PanelTemplates_SetNumTabs and tabs.zones.isPanelTab then pcall(PanelTemplates_SetNumTabs, frame, 4) end

    -- zones
    pages.zones = CreateFrame("Frame", nil, frame)
    pages.zones:SetAllPoints()
    zoneHeader = NewIconHeader(pages.zones, 14, -52, ZONE_OPTS.colX, ZONE_OPTS.colW, Book.SetFilter)
    zoneTable = NewTable(frame, 14, -82, W - 28, H - 120, ZONE_OPTS)

    -- items
    pages.items = CreateFrame("Frame", nil, frame)
    pages.items:SetAllPoints()
    itemHeader = NewIconHeader(pages.items, 14, -52, ITEM_OPTS.colX, ITEM_OPTS.colW, Book.SetItemFilter)
    itemHeader.byBiome = CreateFrame("Button", nil, itemHeader, "UIPanelButtonTemplate")
    itemHeader.byBiome:SetSize(110, 22)
    itemHeader.byBiome:SetPoint("LEFT", itemHeader.all, "RIGHT", 8, 0)
    itemHeader.byBiome:SetText(L.BY_BIOME)
    itemHeader.byBiome:SetScript("OnClick", function() Book.SetItemMode("biome") end)
    itemHeader.byType = CreateFrame("Button", nil, itemHeader, "UIPanelButtonTemplate")
    itemHeader.byType:SetSize(110, 22)
    itemHeader.byType:SetPoint("LEFT", itemHeader.byBiome, "RIGHT", 4, 0)
    itemHeader.byType:SetText(L.BY_TYPE)
    itemHeader.byType:SetScript("OnClick", function() Book.SetItemMode("type") end)
    itemTable = NewTable(frame, 14, -82, W - 28, H - 120, ITEM_OPTS)

    -- cards
    pages.dungeons = CreateFrame("Frame", nil, frame)
    pages.raids = CreateFrame("Frame", nil, frame)
    cardPage = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    cardPage:SetPoint("TOPLEFT", 20, -56)
    cardPage:SetPoint("BOTTOMRIGHT", -34, 40)
    cardPage.child = CreateFrame("Frame", nil, cardPage)
    cardPage.child:SetSize(3 * CARD_W + 2 * CARD_GAP, 10)
    cardPage:SetScrollChild(cardPage.child)
    cardPage.classicBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    cardPage.classicBtn:SetSize(170, 22)
    cardPage.classicBtn:SetPoint("BOTTOMRIGHT", -14, 12)
    cardPage.classicBtn:SetScript("OnClick", function() Book.ToggleClassic() end)
    cardPage:SetScript("OnShow", function() if tab == "raids" then cardPage.classicBtn:Show() end end)
    cardPage:SetScript("OnHide", function() cardPage.classicBtn:Hide() end)

    -- instance page
    instPage = CreateFrame("Frame", nil, frame)
    instPage:SetPoint("TOPLEFT", 8, -24)
    instPage:SetPoint("BOTTOMRIGHT", -8, 8)
    instPage.banner = instPage:CreateTexture(nil, "BACKGROUND")
    instPage.banner:SetPoint("TOPLEFT", 4, -2)
    instPage.banner:SetPoint("TOPRIGHT", -4, -2)
    instPage.banner:SetHeight(84)
    instPage.shade = instPage:CreateTexture(nil, "BORDER")
    instPage.shade:SetAllPoints(instPage.banner)
    instPage.shade:SetColorTexture(0, 0, 0, 0.45)
    instPage.title = instPage:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    instPage.title:SetPoint("TOPLEFT", instPage.banner, "TOPLEFT", 110, -16)
    instPage.info = instPage:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    instPage.info:SetPoint("TOPLEFT", instPage.title, "BOTTOMLEFT", 0, -8)
    instPage.biomes = instPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    instPage.biomes:SetPoint("TOPLEFT", instPage.info, "BOTTOMLEFT", 0, -6)
    instPage.biomes:SetPoint("RIGHT", instPage.banner, "RIGHT", -8, 0)
    instPage.biomes:SetJustifyH("LEFT")
    instPage.back = CreateFrame("Button", nil, instPage, "UIPanelButtonTemplate")
    instPage.back:SetSize(90, 22)
    instPage.back:SetPoint("TOPLEFT", instPage.banner, "TOPLEFT", 8, -10)
    instPage.back:SetText(L.BACK)
    instPage.back:SetScript("OnClick", function() Book.Back() end)
    instPage.model = CreateFrame("Button", nil, instPage, "UIPanelButtonTemplate")
    instPage.model:SetSize(50, 22)
    instPage.model:SetPoint("TOPLEFT", instPage.back, "BOTTOMLEFT", 0, -4)
    instPage.model:SetText(L.MODEL_BUTTON)
    instPage.model:SetScript("OnClick", function() Book.ToggleModel() end)
    instPage.strat = CreateFrame("Button", nil, instPage, "UIPanelButtonTemplate")
    instPage.strat:SetSize(70, 22)
    instPage.strat:SetPoint("TOPLEFT", instPage.model, "BOTTOMLEFT", 0, -4)
    instPage.strat:SetText(L.STRAT_BUTTON)
    instPage.strat:SetScript("OnClick", function() Book.ToggleStrat() end)
    modelWin = NewModelWin(frame)
    LIST_OPTS.onClick = function(row) if row.boss then Book.SelectBoss(row.boss) end end
    bossList = NewTable(frame, 14, -118, 424, H - 156, LIST_OPTS)
    bossSheet = NewTable(frame, 446, -118, W - 460, H - 156, SHEET_OPTS)
    -- the Strat tab is set aside (the author 2026-12-13); sado_Atlas_Strat.lua lives in raid-strat/addon/ until then
    stratPanel = NS.Strat and NS.Strat.Create(frame, 446, -118, W - 460, H - 156)

    legend = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    legend:SetPoint("BOTTOMLEFT", 16, 12)
    legend:SetPoint("RIGHT", -200, 0)
    legend:SetJustifyH("LEFT")
    legend:SetText(L.LEGEND)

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
function Book.Tables() return zoneTable, bossList, bossSheet, itemTable end
