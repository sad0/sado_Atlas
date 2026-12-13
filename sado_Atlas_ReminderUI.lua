-- sado_Atlas_ReminderUI.lua -- the reminder popups (EXPERIMENTAL) and the setup wizard.
-- Popup: the items that work against the target (or in the biome), each with its icon (tooltip), the slot(s) it
-- can go to (the item it would replace, with its tooltip), a Use button for a potion; then Equip selected, Skip this
-- try, Skip this boss. Shown only out of combat, hidden when combat starts (secure Use buttons).
local _, NS = ...
local R = NS.Reminder
local L = setmetatable({}, { __index = function(_, k) return NS.L[k] end })

local UI = {}
NS.ReminderUI = UI

local MAX_ROWS = 6
local ROW_H = 40
local EMPTY_SLOT = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
local BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true, tileSize = 32, edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 },
}

local function Styled(name, w, h)
    local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(w, h)
    if f.SetBackdrop then f:SetBackdrop(BACKDROP) end
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        if NS.DB and self.posKey then NS.DB[self.posKey] = { point, x, y } end
    end)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(28, 28)
    f.icon:SetPoint("TOPLEFT", 14, -12)
    f.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, 0)
    f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -2)
    f.sub:SetJustifyH("LEFT")
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", -2, -2)
    f:Hide()
    return f
end

local function Place(f)
    f:ClearAllPoints()
    local p = NS.DB and NS.DB.reminderPos
    if p then f:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 120) end
end

local function Button(parent, text, w)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 120, 22)
    b:SetText(text)
    return b
end

local function ItemTip(owner, id, extra)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. id)
    if extra then GameTooltip:AddLine(extra, 0.6, 0.6, 0.6, true) end
    GameTooltip:Show()
end

-- Reminder popup -------------------------------------------------------------------------------------------
local pop, ctx, sel
local back
local rows = {}

local REASON = { type = "REMIND_REASON_TYPE", maybe = "REMIND_REASON_MAYBE", biome = "REMIND_REASON_BIOME" }

local function RefreshSel()
    if not pop then return end
    local any = false
    for _ in pairs(sel) do any = true end
    for _, r in ipairs(rows) do
        if r.cand then
            for k, sb in ipairs(r.slotBtns) do
                local slot = r.cand.slots and r.cand.slots[k]
                local on = slot and sel[slot] == r.cand.item.id
                sb.glow:SetShown(on and true or false)
            end
            local chosen = false
            for _, s in ipairs(r.cand.slots or {}) do if sel[s] == r.cand.item.id then chosen = true end end
            r.check:SetShown(chosen)
        end
    end
    if pop.equip.SetEnabled then pop.equip:SetEnabled(any) end
end

local function NewRow(i)
    local r = CreateFrame("Frame", nil, pop)
    r:SetSize(452, ROW_H - 4)
    r:SetPoint("TOPLEFT", 14, -56 - (i - 1) * ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0.08)
    r.btn = CreateFrame("Button", nil, r)
    r.btn:SetSize(32, 32)
    r.btn:SetPoint("LEFT", 2, 0)
    r.btn.tex = r.btn:CreateTexture(nil, "ARTWORK")
    r.btn.tex:SetAllPoints()
    r.btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    r.check = r.btn:CreateTexture(nil, "OVERLAY")
    r.check:SetSize(18, 18)
    r.check:SetPoint("BOTTOMRIGHT", 4, -4)
    r.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    r.btn:SetScript("OnEnter", function(self)
        local c = self:GetParent().cand
        if c then ItemTip(self, c.item.id, L[REASON[c.reason]]) end
    end)
    r.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.btn:SetScript("OnClick", function(self)
        local c = self:GetParent().cand
        if not (c and c.slots) then return end
        local chosen
        for _, s in ipairs(c.slots) do if sel[s] == c.item.id then chosen = s end end
        R.Toggle(sel, chosen or R.DefaultSlot(sel, c), c.item.id)
        RefreshSel()
    end)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    r.name:SetPoint("TOPLEFT", r.btn, "TOPRIGHT", 8, -2)
    r.name:SetWidth(250)
    r.name:SetJustifyH("LEFT")
    r.why = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.why:SetPoint("BOTTOMLEFT", r.btn, "BOTTOMRIGHT", 8, 2)
    r.why:SetJustifyH("LEFT")
    r.instead = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.instead:SetPoint("RIGHT", r, "RIGHT", -76, 0)
    r.slotBtns = {}
    for k = 1, 2 do
        local sb = CreateFrame("Button", nil, r)
        sb:SetSize(28, 28)
        sb:SetPoint("RIGHT", r, "RIGHT", -4 - (2 - k) * 34, 0)
        sb.tex = sb:CreateTexture(nil, "ARTWORK")
        sb.tex:SetAllPoints()
        sb.glow = sb:CreateTexture(nil, "OVERLAY")
        sb.glow:SetPoint("TOPLEFT", -6, 6)
        sb.glow:SetPoint("BOTTOMRIGHT", 6, -6)
        sb.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        sb.glow:SetBlendMode("ADD")
        sb:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        sb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local cur = NS.Env.GetInventoryItemID("player", self.slot)
            if cur then GameTooltip:SetInventoryItem("player", self.slot) else GameTooltip:AddLine(L.REMIND_EMPTY_SLOT, 1, 1, 1) end
            GameTooltip:AddLine(L.REMIND_INSTEAD_OF, 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        sb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        sb:SetScript("OnClick", function(self)
            local c = self:GetParent().cand
            R.Toggle(sel, self.slot, c.item.id)
            RefreshSel()
        end)
        r.slotBtns[k] = sb
    end
    -- a potion: secure Use button (set while out of combat only)
    r.use = CreateFrame("Button", nil, r, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    r.use:SetSize(70, 22)
    r.use:SetPoint("RIGHT", -4, 0)
    r.use:SetText(L.REMIND_USE)
    if r.use.RegisterForClicks then r.use:RegisterForClicks("AnyUp", "AnyDown") end
    r.use:SetAttribute("type", "item")
    return r
end

local function Create()
    pop = Styled("sado_AtlasReminder", 480, 140)
    pop.posKey = "reminderPos"
    pop.close:SetScript("OnClick", function() UI.SkipTry() end)
    pop.equip = Button(pop, L.REMIND_EQUIP, 140)
    pop.equip:SetPoint("BOTTOMLEFT", 14, 14)
    pop.equip:SetScript("OnClick", function()
        R.Equip(sel, ctx)
        pop:Hide()
    end)
    pop.skipTry = Button(pop, L.REMIND_SKIP_TRY, 140)
    pop.skipTry:SetPoint("LEFT", pop.equip, "RIGHT", 8, 0)
    pop.skipTry:SetScript("OnClick", function() UI.SkipTry() end)
    pop.skipBoss = Button(pop, L.REMIND_SKIP_BOSS, 150)
    pop.skipBoss:SetPoint("LEFT", pop.skipTry, "RIGHT", 8, 0)
    pop.skipBoss:SetScript("OnClick", function()
        if ctx then R.SkipBoss(ctx.key) end
        pop:Hide()
        if NS.Book and NS.Book.IsShown() then NS.Book.Refresh() end
    end)
    pop.never = Button(pop, L.REMIND_NEVER_HERE, 140)
    pop.never:SetPoint("LEFT", pop.skipTry, "RIGHT", 8, 0)
    pop.never:SetScript("OnClick", function()
        if ctx then R.MuteZone(ctx.place, ctx.placeName) end
        pop:Hide()
    end)
    pop.foot = pop:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    pop.foot:SetPoint("BOTTOMRIGHT", -14, 40)
    pop.foot:SetText(L.REMIND_EXPERIMENTAL)
    for i = 1, MAX_ROWS do rows[i] = NewRow(i) end
end

function UI.SkipTry()
    if ctx then R.SkipTry(ctx.key) end
    if pop then pop:Hide() end
end

local function SubText(c)
    if c.isBiome then return L.REMIND_BIOME:format(NS.BiomeIconList(c.biomes)) end
    local t = {}
    for i, id in ipairs(c.types) do t[i] = NS.IconTag(NS.TypeIcon(id), 14) .. " " .. NS.TypeText(id) end
    return c.name .. "  " .. (#t > 0 and table.concat(t, ", ") or (c.typeName or ""))
end

-- "Works in <biome icons>" / "Works vs <type icon>" (the author 2026-12-11: just that, with the icons)
function UI.WhyText(cand)
    local tags = {}
    for i, m in ipairs(cand.match or {}) do
        if cand.reason == "family" then tags[i] = NS.FamilyText(m)
        else tags[i] = NS.IconTag(cand.reason == "biome" and NS.BiomeIcon(m) or NS.TypeIcon(m), 14) end
    end
    local s = table.concat(tags, " ")
    if cand.reason == "biome" then return L.REMIND_WORKS_IN:format(s) end
    if cand.reason == "maybe" then return L.REMIND_WORKS_VS:format(s) .. " ?" end
    return L.REMIND_WORKS_VS:format(s)
end

function UI.Show(c)
    if NS.Env.InCombat() then return false end
    if not pop then Create() end
    ctx, sel = c, R.NewSelection()
    pop.title:SetText(L.REMIND_TITLE)
    pop.sub:SetText(SubText(c))
    pop.skipBoss:SetShown(not c.isBiome)
    pop.never:SetShown(c.isBiome and c.place ~= nil or false)
    pop.skipTry:SetText(c.isBiome and L.REMIND_NOT_NOW or L.REMIND_SKIP_TRY)
    local n = math.min(#c.cands, MAX_ROWS)
    for i, r in ipairs(rows) do
        local cand = c.cands[i]
        r.cand = cand
        if not cand or i > n then
            r:Hide()
        else
            r:Show()
            local id = cand.item.id
            r.btn.tex:SetTexture(NS.Env.GetItemIcon(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
            r.name:SetText(NS.Core.ItemName(cand.item) or ("item " .. id))
            r.why:SetText(UI.WhyText(cand))
            r.use:SetShown(cand.use and true or false)
            if cand.use then r.use:SetAttribute("item", "item:" .. id) end
            local two = cand.slots and #cand.slots == 2
            r.instead:SetText(cand.slots and (two and L.REMIND_INSTEAD_OF_2 or L.REMIND_INSTEAD_OF) or "")
            for k, sb in ipairs(r.slotBtns) do
                local slot = cand.slots and cand.slots[k]
                sb.slot = slot
                if slot then
                    local cur = NS.Env.GetInventoryItemID("player", slot)
                    sb.tex:SetTexture(cur and NS.Env.GetItemIcon(cur) or EMPTY_SLOT)
                    sb:Show()
                else
                    sb:Hide()
                end
                -- one slot: its button sits at the right end
                if cand.slots and #cand.slots == 1 and k == 1 then
                    sb:ClearAllPoints(); sb:SetPoint("RIGHT", r, "RIGHT", -38, 0)
                elseif k == 1 then
                    sb:ClearAllPoints(); sb:SetPoint("RIGHT", r, "RIGHT", -38, 0)
                end
            end
            if cand.slots and #cand.slots == 2 then
                r.slotBtns[1]:ClearAllPoints(); r.slotBtns[1]:SetPoint("RIGHT", r, "RIGHT", -38, 0)
                r.slotBtns[2]:ClearAllPoints(); r.slotBtns[2]:SetPoint("RIGHT", r, "RIGHT", -4, 0)
            end
        end
    end
    pop:SetHeight(56 + n * ROW_H + 58)
    Place(pop)
    pop:Show()
    RefreshSel()
    return true
end

function UI.Hide()
    if pop then pop:Hide() end
    if back then back:Hide() end
end

function UI.IsShown() return pop and pop:IsShown() or false end
function UI.State() return ctx, sel, rows end
function UI.Frame() return pop end

-- Put back popup -------------------------------------------------------------------------------------------
local backList
local backRows = {}

local function CreateBack()
    back = Styled("sado_AtlasPutBack", 360, 120)
    back.posKey = "reminderPos"
    back.title:SetText(L.REMIND_PUTBACK_TITLE)
    back.close:SetScript("OnClick", function() back:Hide() end)
    back.yes = Button(back, L.REMIND_PUTBACK_YES, 140)
    back.yes:SetPoint("BOTTOMLEFT", 14, 14)
    back.yes:SetScript("OnClick", function()
        if backList then R.PutBack(backList) end
        back:Hide()
    end)
    back.no = Button(back, L.REMIND_PUTBACK_NO, 140)
    back.no:SetPoint("LEFT", back.yes, "RIGHT", 8, 0)
    back.no:SetScript("OnClick", function() back:Hide() end)
end

local function BackRow(i)
    local r = CreateFrame("Frame", nil, back)
    r:SetSize(330, 32)
    r:SetPoint("TOPLEFT", 14, -50 - (i - 1) * 34)
    local function icon(x)
        local b = CreateFrame("Button", nil, r)
        b:SetSize(28, 28)
        b:SetPoint("LEFT", x, 0)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b:SetScript("OnEnter", function(self) if self.id then ItemTip(self, self.id) end end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    r.now = icon(0)
    r.arrow = r:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    r.arrow:SetPoint("LEFT", 36, 0)
    r.arrow:SetText(">")
    r.prev = icon(56)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", 92, 0)
    r.text:SetWidth(230)
    r.text:SetJustifyH("LEFT")
    return r
end

function UI.ShowPutBack(list)
    if NS.Env.InCombat() or not list or #list == 0 then return false end
    if not back then CreateBack() end
    backList = list
    for i, w in ipairs(list) do
        local r = backRows[i] or BackRow(i)
        backRows[i] = r
        r.now.id, r.prev.id = w.item, w.prev
        r.now.tex:SetTexture(NS.Env.GetItemIcon(w.item))
        r.prev.tex:SetTexture(NS.Env.GetItemIcon(w.prev))
        local name = NS.Env.GetItemInfo(w.prev)
        r.text:SetText(name or ("item " .. w.prev))
        r:Show()
    end
    for i = #list + 1, #backRows do backRows[i]:Hide() end
    back:SetHeight(50 + #list * 34 + 48)
    Place(back)
    back:Show()
    return true
end
function UI.PutBackShown() return back and back:IsShown() or false end
function UI.PutBackList() return backList end

-- Setup wizard ---------------------------------------------------------------------------------------------
local wiz
-- the author 2026-12-12: a grid Raid / Dungeon / Open World x Boss / Biome / Trash, then Maybe and Consumables, then the
-- put back line with one box per place. Each cell is a tile (icon, gold border when on).
local ROWS = { { "raid", "WIZ_ROW_RAID" }, { "dungeon", "WIZ_ROW_DUNGEON" }, { "world", "WIZ_ROW_WORLD" } }
local COLS = {
    { "Boss", "WIZ_COL_BOSS", "Interface\\Icons\\INV_Misc_Head_Dragon_Black" },
    { "Biome", "WIZ_COL_BIOME", "Interface\\Icons\\INV_Misc_Map_01" },
    { "Trash", "WIZ_COL_TRASH", "Interface\\Icons\\Ability_Warrior_Cleave" },
}
local OPTIONS = {}
for _, r in ipairs(ROWS) do
    for _, c in ipairs(COLS) do
        local key = r[1] .. c[1]
        -- "Only elite" on dungeon and world trash (raid trash is nearly all elite)
        local elite = (c[1] == "Trash" and r[1] ~= "raid") and (key .. "Elite") or nil
        OPTIONS[#OPTIONS + 1] = { key, c[2], c[3], elite, row = r, col = c, tip = "WIZ_TIP_" .. key:upper() }
    end
end
local EXTRA = {
    { "maybe", "WIZ_MAYBE", "Interface\\Icons\\INV_Misc_QuestionMark", tip = "WIZ_TIP_MAYBE" },
    { "consumables", "WIZ_CONSUMABLES", "Interface\\Icons\\INV_Potion_54", tip = "WIZ_TIP_CONSUMABLES" },
}
UI.OPTIONS = OPTIONS
local TILE_W, TILE_H, TILE_GAP = 236, 56, 8
local CELL_W, CELL_H, LABEL_W = 150, 46, 92
local TILE_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- a tile: icon, title, one line of help; gold border and a check mark when on
local function Tile(parent, opt, w, h)
    local t = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    t:SetSize(w or TILE_W, h or TILE_H)
    if opt.tip then
        t:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(opt.row and (L[opt.row[2]] .. " - " .. L[opt.col[2]]) or L[opt[2]])
            GameTooltip:AddLine(L[opt.tip] or "", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    if t.SetBackdrop then t:SetBackdrop(TILE_BACKDROP) end
    t.key = opt[1]
    t.icon = t:CreateTexture(nil, "ARTWORK")
    local isz = (h or TILE_H) - 18
    t.icon:SetSize(isz, isz)
    t.icon:SetPoint("LEFT", 9, 0)
    t.icon:SetTexture(opt[3])
    t.mark = t:CreateTexture(nil, "OVERLAY")
    t.mark:SetSize(20, 20)
    t.mark:SetPoint("BOTTOMRIGHT", t.icon, "BOTTOMRIGHT", 6, -6)
    t.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    t.title = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t.title:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 10, 0)
    t.title:SetPoint("RIGHT", -8, 0)
    t.title:SetJustifyH("LEFT")
    t.title:SetText(L[opt[2]])
    t.desc = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t.desc:SetPoint("TOPLEFT", t.title, "BOTTOMLEFT", 0, -3)
    t.desc:SetPoint("RIGHT", -8, 0)
    t.desc:SetJustifyH("LEFT")
    t.desc:SetJustifyV("TOP")
    t.desc:SetHeight(24)
    t.desc:SetText(L[opt[2] .. "_DESC"] or "")
    t:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    -- a small "Only elite" box at the bottom right (dungeon trash, open world monsters)
    if opt[4] then
        t.desc:SetHeight(18)
        local e = CreateFrame("CheckButton", nil, t, "UICheckButtonTemplate")
        e:SetSize(20, 20)
        e:SetPoint("BOTTOMRIGHT", -4, 3)
        e.key = opt[4]
        e.label = e:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        e.label:SetPoint("RIGHT", e, "LEFT", -1, 0)
        e.label:SetText(L.WIZ_ONLY_ELITE)
        e:SetScript("OnClick", function(self) NS.CharDB.reminder[self.key] = self:GetChecked() and true or false end)
        t.elite = e
    end
    function t:SetChecked(v)
        self.checked = v and true or false
        self.mark:SetShown(self.checked)
        self.icon:SetDesaturated(not self.checked)
        self.icon:SetAlpha(self.checked and 1 or 0.55)
        if self.SetBackdropBorderColor then
            if self.checked then self:SetBackdropBorderColor(1, 0.82, 0, 1) else self:SetBackdropBorderColor(0.4, 0.4, 0.4, 1) end
        end
        if self.SetBackdropColor then
            if self.checked then self:SetBackdropColor(0.18, 0.14, 0.02, 0.9) else self:SetBackdropColor(0.05, 0.05, 0.05, 0.8) end
        end
        if self.checked then self.title:SetTextColor(1, 0.82, 0) else self.title:SetTextColor(0.6, 0.6, 0.6) end
    end
    function t:GetChecked() return self.checked end
    function t:Refresh()
        self:SetChecked(NS.CharDB.reminder[self.key])
        if self.elite then
            self.elite:SetChecked(NS.CharDB.reminder[self.elite.key] and true or false)
            if self.elite.SetEnabled then self.elite:SetEnabled(self.checked) end
            self.elite.label:SetAlpha(self.checked and 1 or 0.4)
        end
    end
    t:SetScript("OnClick", function(self)
        NS.CharDB.reminder[self.key] = not self.checked
        self:Refresh()
    end)
    return t
end

-- a small list of names under a button (profiles)
local menu
local function ListMenu(anchor, names, onPick)
    if not menu then
        menu = CreateFrame("Frame", "sado_AtlasProfileMenu", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        if menu.SetBackdrop then menu:SetBackdrop(BACKDROP) end
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu.btns = {}
        menu:Hide()
    end
    if menu:IsShown() and menu.anchor == anchor then menu:Hide(); return end
    menu.anchor = anchor
    for i, name in ipairs(names) do
        local b = menu.btns[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            b:SetSize(200, 18)
            b:SetPoint("TOPLEFT", 12, -10 - (i - 1) * 18)
            b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.text:SetPoint("LEFT", 2, 0)
            menu.btns[i] = b
        end
        b.text:SetText(name)
        b:SetScript("OnClick", function() menu:Hide(); onPick(name) end)
        b:Show()
    end
    for i = #names + 1, #menu.btns do menu.btns[i]:Hide() end
    menu:SetSize(224, 20 + math.max(1, #names) * 18)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menu:Show()
end
function UI.Menu() return menu end

local function others()
    local t = {}
    for _, n in ipairs(NS.Profiles.List()) do if n ~= NS.Profiles.Current() then t[#t + 1] = n end end
    return t
end

local function CreateWizard()
    local GRID_W = LABEL_W + 3 * CELL_W + 2 * TILE_GAP
    local W = GRID_W + 32
    local gridH = 18 + #ROWS * (CELL_H + TILE_GAP)
    local extraH = TILE_H + TILE_GAP
    local pbH = 40
    local alphaH = 44
    local specH = 30
    wiz = Styled("sado_AtlasWizard", W, 116 + gridH + extraH + pbH + 8 + alphaH + 8 + specH + 124 + 70)
    wiz.title:SetText(L.WIZ_TITLE)
    wiz.sub:SetText(L.REMIND_EXPERIMENTAL)
    wiz.text = wiz:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    wiz.text:SetPoint("TOPLEFT", 16, -52)
    wiz.text:SetWidth(GRID_W)
    wiz.text:SetJustifyH("LEFT")
    wiz.text:SetText(L.WIZ_TEXT)
    wiz.checks = {}
    -- grid: column titles, then one row per place
    local y0 = -108
    for ci, c in ipairs(COLS) do
        local h = wiz:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        h:SetPoint("TOPLEFT", 16 + LABEL_W + (ci - 1) * (CELL_W + TILE_GAP), y0)
        h:SetWidth(CELL_W)
        h:SetText(L[c[2]])
    end
    for ri, r in ipairs(ROWS) do
        local y = y0 - 18 - (ri - 1) * (CELL_H + TILE_GAP)
        local lab = wiz:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        lab:SetPoint("TOPLEFT", 16, y - 14)
        lab:SetWidth(LABEL_W - 6)
        lab:SetJustifyH("LEFT")
        lab:SetText(L[r[2]])
        for ci = 1, #COLS do
            local o = OPTIONS[(ri - 1) * #COLS + ci]
            local t = Tile(wiz, o, CELL_W, CELL_H)
            t:SetPoint("TOPLEFT", 16 + LABEL_W + (ci - 1) * (CELL_W + TILE_GAP), y)
            wiz.checks[#wiz.checks + 1] = t
        end
    end
    -- maybe, consumables
    local yE = y0 - gridH - 4
    local ew = (GRID_W - TILE_GAP) / 2
    for i, o in ipairs(EXTRA) do
        local t = Tile(wiz, o, ew, TILE_H)
        t:SetPoint("TOPLEFT", 16 + (i - 1) * (ew + TILE_GAP), yE)
        wiz.checks[#wiz.checks + 1] = t
    end
    -- put back after the boss: one box per place
    local yP = yE - extraH
    wiz.putBack = CreateFrame("Frame", nil, wiz, BackdropTemplateMixin and "BackdropTemplate" or nil)
    wiz.putBack:SetPoint("TOPLEFT", 16, yP)
    wiz.putBack:SetSize(GRID_W, pbH)
    if wiz.putBack.SetBackdrop then
        wiz.putBack:SetBackdrop(TILE_BACKDROP)
        if wiz.putBack.SetBackdropColor then wiz.putBack:SetBackdropColor(0.05, 0.05, 0.05, 0.8) end
        if wiz.putBack.SetBackdropBorderColor then wiz.putBack:SetBackdropBorderColor(0.4, 0.4, 0.4, 1) end
    end
    local pbIcon = wiz.putBack:CreateTexture(nil, "ARTWORK")
    pbIcon:SetSize(26, 26)
    pbIcon:SetPoint("LEFT", 8, 0)
    pbIcon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
    local pbText = wiz.putBack:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pbText:SetPoint("LEFT", pbIcon, "RIGHT", 8, 0)
    pbText:SetText(L.WIZ_PUTBACK)
    -- room left of the 3 boxes; a longer text wraps on 2 lines
    pbText:SetWidth(GRID_W - 42 - 290)
    pbText:SetJustifyH("LEFT")
    if pbText.SetWordWrap then pbText:SetWordWrap(true) end
    wiz.putBackBoxes = {}
    local prev
    for i = #ROWS, 1, -1 do
        local r = ROWS[i]
        local cb = CreateFrame("CheckButton", nil, wiz.putBack, "UICheckButtonTemplate")
        cb:SetSize(22, 22)
        if prev then cb:SetPoint("RIGHT", prev.label, "LEFT", -10, 0) else cb:SetPoint("RIGHT", -6, 0) end
        cb.key = "putBack" .. (r[1] == "raid" and "Raid" or r[1] == "dungeon" and "Dungeon" or "World")
        cb.label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cb.label:SetPoint("RIGHT", cb, "LEFT", -1, 0)
        cb.label:SetText(L[r[2]])
        cb:SetScript("OnClick", function(self) NS.CharDB.reminder[self.key] = self:GetChecked() and true or false end)
        wiz.putBackBoxes[#wiz.putBackBoxes + 1] = cb
        prev = cb
    end
    -- info box opacity when the mouse is away (same setting as Ctrl + wheel and /satlas alpha)
    local yA = yP - pbH - 8
    wiz.alpha = CreateFrame("Frame", nil, wiz, BackdropTemplateMixin and "BackdropTemplate" or nil)
    wiz.alpha:SetPoint("TOPLEFT", 16, yA)
    wiz.alpha:SetSize(GRID_W, alphaH)
    if wiz.alpha.SetBackdrop then
        wiz.alpha:SetBackdrop(TILE_BACKDROP)
        if wiz.alpha.SetBackdropColor then wiz.alpha:SetBackdropColor(0.05, 0.05, 0.05, 0.8) end
        if wiz.alpha.SetBackdropBorderColor then wiz.alpha:SetBackdropBorderColor(0.4, 0.4, 0.4, 1) end
    end
    local aIcon = wiz.alpha:CreateTexture(nil, "ARTWORK")
    aIcon:SetSize(26, 26)
    aIcon:SetPoint("LEFT", 8, 0)
    aIcon:SetTexture("Interface\\Icons\\Spell_Nature_Invisibilty")
    local aText = wiz.alpha:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    aText:SetPoint("LEFT", aIcon, "RIGHT", 8, 0)
    aText:SetText(L.WIZ_ALPHA)
    -- plain slider built by hand (no template: OptionsSliderTemplate differs between client generations)
    local sl = CreateFrame("Slider", nil, wiz.alpha, BackdropTemplateMixin and "BackdropTemplate" or nil)
    sl:SetOrientation("HORIZONTAL")
    sl:SetSize(200, 17)
    sl:SetPoint("RIGHT", -56, 0)
    if sl.SetBackdrop then
        sl:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
                         edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
                         tile = true, tileSize = 8, edgeSize = 8,
                         insets = { left = 3, right = 3, top = 6, bottom = 6 } })
    end
    sl:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    sl:SetMinMaxValues(0, 100)
    sl:SetValueStep(10)
    if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
    sl:EnableMouseWheel(true)
    sl:SetScript("OnMouseWheel", function(self, d) self:SetValue(math.max(0, math.min(100, (self:GetValue() or 100) + d * 10))) end)
    sl.value = wiz.alpha:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sl.value:SetPoint("LEFT", sl, "RIGHT", 10, 0)
    sl:SetScript("OnValueChanged", function(self, v)
        if self.syncing then return end
        local a = NS.SetBoxAlpha and NS.SetBoxAlpha((tonumber(v) or 100) / 100)
        if a then self.value:SetText(math.floor(a * 100 + 0.5) .. "%") end
    end)
    wiz.alphaSlider = sl
    -- spec for "Usable by me": detected from the talents, or picked here (the author 2026-12-13)
    local yS = yA - alphaH - 8
    wiz.spec = wiz:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    wiz.spec:SetPoint("TOPLEFT", 20, yS - 5)
    wiz.specBtn = Button(wiz, L.PROFILE_CHOOSE, 110)
    wiz.specBtn:SetPoint("TOPRIGHT", wiz, "TOPLEFT", 16 + GRID_W, yS)
    wiz.specBtn:SetScript("OnClick", function(self)
        local I = NS.Interest
        local names = { L.WIZ_SPEC_AUTO }
        for t = 1, 3 do names[#names + 1] = I.TreeName(t) end
        ListMenu(self, names, function(n)
            NS.CharDB.spec = nil
            for t = 1, 3 do if n == I.TreeName(t) then NS.CharDB.spec = t end end
            I.Invalidate()
            if NS.Book and NS.Book.Refresh then NS.Book.Refresh() end
            UI.ShowWizard()
        end)
    end)
    -- profiles (AceDB style), in a quieter box of their own
    local py = yS - specH
    wiz.pbox = CreateFrame("Frame", nil, wiz, BackdropTemplateMixin and "BackdropTemplate" or nil)
    wiz.pbox:SetPoint("TOPLEFT", 16, py)
    wiz.pbox:SetSize(GRID_W, 124)
    if wiz.pbox.SetBackdrop then
        wiz.pbox:SetBackdrop(TILE_BACKDROP)
        if wiz.pbox.SetBackdropColor then wiz.pbox:SetBackdropColor(0, 0, 0, 0.5) end
        if wiz.pbox.SetBackdropBorderColor then wiz.pbox:SetBackdropBorderColor(0.35, 0.35, 0.35, 1) end
    end
    local pb = wiz.pbox
    wiz.profile = pb:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    wiz.profile:SetPoint("TOPLEFT", 12, -10)
    local function refresh() UI.ShowWizard() end
    wiz.choose = Button(pb, L.PROFILE_CHOOSE, 110)
    wiz.choose:SetPoint("TOPLEFT", 10, -30)
    wiz.choose:SetScript("OnClick", function(self)
        ListMenu(self, NS.Profiles.List(), function(n) NS.Profiles.Set(n); refresh() end)
    end)
    wiz.copy = Button(pb, L.PROFILE_COPY, 110)
    wiz.copy:SetPoint("LEFT", wiz.choose, "RIGHT", 6, 0)
    wiz.copy:SetScript("OnClick", function(self)
        ListMenu(self, others(), function(n) NS.Profiles.CopyFrom(n); refresh() end)
    end)
    wiz.delete = Button(pb, L.PROFILE_DELETE, 110)
    wiz.delete:SetPoint("LEFT", wiz.copy, "RIGHT", 6, 0)
    wiz.delete:SetScript("OnClick", function(self)
        ListMenu(self, others(), function(n) NS.Profiles.Delete(n); refresh() end)
    end)
    wiz.reset = Button(pb, L.PROFILE_RESET, 110)
    wiz.reset:SetPoint("LEFT", wiz.delete, "RIGHT", 6, 0)
    wiz.reset:SetScript("OnClick", function() NS.Profiles.Reset(); refresh() end)
    wiz.newBox = CreateFrame("EditBox", nil, pb, "InputBoxTemplate")
    wiz.newBox:SetSize(220, 20)
    wiz.newBox:SetPoint("TOPLEFT", 16, -60)
    wiz.newBox:SetAutoFocus(false)
    wiz.newBox:SetMaxLetters(50)
    wiz.new = Button(pb, L.PROFILE_NEW, 110)
    wiz.new:SetPoint("LEFT", wiz.newBox, "RIGHT", 6, 0)
    local function create()
        local n = wiz.newBox:GetText()
        if NS.Profiles.Set(n) then wiz.newBox:SetText(""); wiz.newBox:ClearFocus(); refresh() end
    end
    wiz.new:SetScript("OnClick", create)
    wiz.newBox:SetScript("OnEnterPressed", create)
    wiz.newBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    wiz.muted = Button(pb, "", 230)
    wiz.muted:SetPoint("TOPLEFT", 10, -90)
    wiz.muted:SetScript("OnClick", function(self)
        local list, names = R.MutedZones(), {}
        for i, z in ipairs(list) do names[i] = z.name end
        ListMenu(self, names, function(n)
            for _, z in ipairs(list) do if z.name == n then R.UnmuteZone(z.key) end end
            refresh()
        end)
    end)

    wiz.done = Button(wiz, L.WIZ_DONE, 140)
    wiz.done:SetPoint("BOTTOMLEFT", 14, 14)
    wiz.done:SetScript("OnClick", function()
        NS.CharDB.reminder.enabled = true
        NS.CharDB.reminder.wizardDone = true
        wiz:Hide()
    end)
    wiz.off = Button(wiz, L.WIZ_OFF, 160)
    wiz.off:SetPoint("LEFT", wiz.done, "RIGHT", 8, 0)
    wiz.off:SetScript("OnClick", function()
        NS.CharDB.reminder.enabled = false
        NS.CharDB.reminder.wizardDone = true
        wiz:Hide()
    end)
    wiz.close:SetScript("OnClick", function()
        NS.CharDB.reminder.wizardDone = true
        wiz:Hide()
    end)
    wiz.feedback = wiz:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    wiz.feedback:SetPoint("BOTTOMLEFT", 16, 44)
    wiz.feedback:SetText(L.WIZ_FEEDBACK)
end

function UI.ShowWizard()
    if not wiz then CreateWizard() end
    for _, cb in ipairs(wiz.checks) do cb:Refresh() end
    for _, cb in ipairs(wiz.putBackBoxes) do cb:SetChecked(NS.CharDB.reminder[cb.key] and true or false) end
    local a = (NS.DB and NS.DB.box and NS.DB.box.alpha) or 1
    wiz.alphaSlider.syncing = true
    wiz.alphaSlider:SetValue(math.floor(a * 100 + 0.5))
    wiz.alphaSlider.syncing = false
    wiz.alphaSlider.value:SetText(math.floor(a * 100 + 0.5) .. "%")
    do
        local I = NS.Interest
        local tree, detected = I.Tree()
        local name = I.TreeName(tree)
        wiz.spec:SetText(L.WIZ_SPEC:format(detected and L.WIZ_SPEC_DETECTED:format(name) or name))
    end
    local cur = NS.Profiles.Current()
    wiz.profile:SetText(L.PROFILE_CURRENT:format(cur, NS.Profiles.Users(cur)))
    local nm = #R.MutedZones()
    wiz.muted:SetText(L.MUTED_ZONES:format(nm))
    if wiz.muted.SetEnabled then wiz.muted:SetEnabled(nm > 0) end
    wiz:ClearAllPoints()
    wiz:SetPoint("CENTER")
    wiz:Show()
end
function UI.WizardShown() return wiz and wiz:IsShown() or false end
function UI.Wizard() return wiz end
