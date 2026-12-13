-- sado_Atlas_Search.lua -- the atlas search engine (pure: game state through NS.Env and NS.Core).
-- Words are ANDed (the author 2026-12-13, "undead 40-60" = all content with undead between levels 40 and 60).
-- A word matches a name or any text of a result: biomes, creature types, families, wings, boss abilities (names and
-- summaries), item spell texts and origins. Both the English and the French names are searched whatever the client
-- language (the author: a French client also finds the English texts). Level words: "40-60", "40+", "45".
-- Results come in sections (zones, dungeons and raids, creatures, items), each with the reasons it matched.
local _, NS = ...
local S = {}
NS.Search = S

local D = NS.Data
local Core = NS.Core

-- Text normalisation --------------------------------------------------------------------------------------------
-- lower case, French accents folded, colour codes and textures dropped, punctuation as spaces
local FOLD = {
    ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["À"] = "a", ["Â"] = "a", ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e",
    ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["î"] = "i", ["ï"] = "i", ["Î"] = "i", ["ô"] = "o", ["ö"] = "o", ["Ô"] = "o",
    ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["Û"] = "u", ["ç"] = "c", ["Ç"] = "c", ["œ"] = "oe", ["Œ"] = "oe",
    ["’"] = " ", ["«"] = " ", ["»"] = " ", ["…"] = " ",
}
function S.Norm(s)
    if type(s) ~= "string" then return "" end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    s = s:gsub("[\195\197\226][\128-\191]+", function(c) return FOLD[c] or c end)
    s = s:lower():gsub("%p", " "):gsub("%s+", " ")
    return s
end

-- plural "s" / "x" dropped from words longer than 3 letters ("beasts" finds "beast", "morts" finds "mort")
local function Stem(w)
    if #w > 3 and (w:sub(-1) == "s" or w:sub(-1) == "x") then return w:sub(1, -2) end
    return w
end

local STOP = { de = true, du = true, des = true, la = true, le = true, les = true, of = true, the = true, et = true,
               ["and"] = true, lvl = true, level = true, niveau = true, niv = true, ["in"] = true, en = true }
local MAX_LEVEL = 63

-- "undead 40-60" -> { words = { "undead" }, lo = 40, hi = 60 }. Several level words: the last one wins.
function S.Parse(text)
    local q = { words = {}, lit = {} }   -- lit: the words as typed (normalised, not stemmed), to light them
    for raw in (text or ""):gmatch("%S+") do
        local a, b = raw:match("^(%d+)%-(%d+)$")
        local p = raw:match("^(%d+)%+$")
        local n = raw:match("^(%d+)$")
        if a then
            q.lo, q.hi = math.min(tonumber(a), tonumber(b)), math.max(tonumber(a), tonumber(b))
        elseif p then
            q.lo, q.hi = tonumber(p), MAX_LEVEL
        elseif n and tonumber(n) >= 1 and tonumber(n) <= MAX_LEVEL then
            q.lo, q.hi = tonumber(n), tonumber(n)
        else
            for w in S.Norm(raw):gmatch("%S+") do
                if #w >= 2 and not STOP[w] then q.words[#q.words + 1] = Stem(w); q.lit[#q.lit + 1] = w end
            end
        end
    end
    return q
end

-- Index ---------------------------------------------------------------------------------------------------------
local EN, FR = NS.LOCALES.enUS, NS.LOCALES.frFR
local function both(enName, frName) return S.Norm((enName or "") .. " " .. (frName or "")) end
local function typeN(id) return both(EN.TYPES[id], FR.TYPES[id]) end
local function biomeN(b) return both(EN.BIOMES[b], FR.BIOMES[b]) end
local function famN(f) return both(f, FR.FAMILY_NAMES[f]) end

-- a doc: { sec, kind, name, n (normalised names), lo, hi, fields = { { key, show, n } }, go, raid, open, ref }
local function field(doc, key, show, n) doc.fields[#doc.fields + 1] = { key = key, show = show, n = " " .. n .. " " } end
local function addTypes(doc, ids) for _, id in ipairs(ids or {}) do field(doc, "type", { "type", id }, typeN(id)) end end
local function addBiomes(doc, list) for _, b in ipairs(list or {}) do field(doc, "biome", { "biome", b }, biomeN(b)) end end
local function addFams(doc, list) for _, f in ipairs(list or {}) do field(doc, "family", { "family", f }, famN(f)) end end

local function instName(inst) return Core.InstanceName(inst) end
local function isOpen(inst) return Core.IsOpen(inst) end

-- every string of an item's origin record (npc, zone, quest titles, profession...), for the text search
local function originStrings(rec, out)
    for k, v in pairs(rec) do
        if type(v) == "string" and k ~= "type" and k ~= "side" then out[#out + 1] = v
        elseif type(v) == "table" then originStrings(v, out) end
    end
    return out
end

local function learnedDB() return NS.DB and NS.DB.learned end

function S.Build()
    local docs = {}
    local function new(sec, kind, name, names, lo, hi)
        local d = { sec = sec, kind = kind, name = name, n = " " .. S.Norm(table.concat(names, " ")) .. " ", lo = lo, hi = hi, fields = {} }
        docs[#docs + 1] = d
        return d
    end
    -- instances first, so their areas are not listed again as zones
    local instArea = {}
    for _, inst in ipairs(D.INSTANCES) do
        if inst.area then instArea[inst.area] = true end
        local name = instName(inst)
        -- recommended range = the last two numbers (Polestar: entry level first when there are three), as the list shows it
        local lv = inst.levels or {}
        local lo, hi = lv[#lv - 1] or lv[1], lv[#lv]
        local open = isOpen(inst)
        local idoc = new("inst", inst.kind, name, { name, inst.name }, lo, hi)
        idoc.go, idoc.raid, idoc.open, idoc.ref = { inst = inst.key }, inst.kind == "raid", open, inst
        field(idoc, "kind", { "kind", inst.kind }, inst.kind == "raid" and "raid" or "dungeon donjon instance")
        addBiomes(idoc, Core.InstanceBiomes(inst))
        for _, w in ipairs(inst.wings or {}) do field(idoc, "wing", w.name, S.Norm(w.name)) end
        local seenT, seenF = {}, {}
        for i, b in ipairs(inst.bosses) do
            local v = Core.BossView(learnedDB(), inst, b)
            for _, t in ipairs(v.types or {}) do
                if not seenT[t] then seenT[t] = true; field(idoc, "type", { "type", t }, typeN(t)) end
            end
            for _, f in ipairs(v.fams or {}) do
                if not seenF[f] then seenF[f] = true; field(idoc, "family", { "family", f }, famN(f)) end
            end
            local bdoc = new("crea", "boss", b.name, { b.name }, lo, hi)
            bdoc.go, bdoc.raid, bdoc.open, bdoc.ref, bdoc.inst = { inst = inst.key, boss = i }, idoc.raid, open, b, inst
            bdoc.types = v.types
            addTypes(bdoc, v.types)
            addFams(bdoc, v.fams)
            if v.wingName then field(bdoc, "wing", v.wingName, S.Norm(v.wingName)) end
            field(bdoc, "in", name, S.Norm(name .. " " .. inst.name))
            local x = D.BOSS_EXTRA and D.BOSS_EXTRA[b.name]
            if x then
                for _, ab in ipairs(x.abil or {}) do
                    if not ab.by or ab.by == b.name then
                        field(bdoc, "ability", ab.name, S.Norm(ab.name .. " " .. (ab.text or "") .. " " .. (ab.text_fr or "")))
                    end
                end
                for _, u in ipairs(x.units or {}) do
                    if u.role ~= "boss" then
                        local udoc = new("crea", "unit", u.name, { u.name }, lo, hi)
                        udoc.go, udoc.raid, udoc.open, udoc.ref, udoc.inst, udoc.boss = bdoc.go, idoc.raid, open, u, inst, b.name
                        udoc.types = u.types
                        addTypes(udoc, u.types)
                        field(udoc, "in", b.name, S.Norm(b.name .. " " .. name .. " " .. inst.name))
                        for _, ab in ipairs(x.abil or {}) do
                            if ab.by == u.name then
                                field(udoc, "ability", ab.name, S.Norm(ab.name .. " " .. (ab.text or "") .. " " .. (ab.text_fr or "")))
                            end
                        end
                    end
                end
            end
        end
    end
    -- zones and subzones with biomes of their own (instances are in their own section)
    for _, z in ipairs(Core.ZoneList(nil)) do
        if not instArea[z.id] then
            local lv = D.ZONE_LEVELS and D.ZONE_LEVELS[z.id]
            local zname = z.name
            local enName = D.AREAS[z.id] and D.AREAS[z.id][1]
            local zdoc = new("zone", "zone", zname, { zname, enName }, lv and lv[1], lv and lv[2])
            zdoc.go, zdoc.id = { zone = z.id }, z.id
            addBiomes(zdoc, Core.Biomes(z.id, nil))
            for _, s in ipairs(z.subs) do
                local sen = D.AREAS[s.id] and D.AREAS[s.id][1]
                local sdoc = new("zone", "sub", s.name, { s.name, sen }, lv and lv[1], lv and lv[2])
                sdoc.go, sdoc.id, sdoc.parent = { zone = z.id }, s.id, zname
                addBiomes(sdoc, Core.Biomes(z.id, s.id))
                field(sdoc, "in", zname, S.Norm(zname .. " " .. (enName or "")))
            end
        end
    end
    -- items: usable from their required level on
    for _, it in ipairs(D.ITEMS or {}) do
        local client = NS.Env.GetItemInfo and NS.Env.GetItemInfo(it.id)
        local name = Core.ItemName(it) or ("item " .. it.id)
        local idoc = new("item", "item", name, { it.name or "", type(client) == "string" and client or "" },
                         math.max(it.req or 0, 1), MAX_LEVEL)
        idoc.go, idoc.ref = { item = it.id }, it
        addTypes(idoc, it.types)
        addFams(idoc, it.fam)
        addBiomes(idoc, it.biomes)
        if it.txt and it.txt ~= "" then field(idoc, "text", it.txt, S.Norm(it.txt)) end
        local src = D.SOURCES and D.SOURCES[it.id]
        if src then
            local seen = {}
            for _, s in ipairs(originStrings(src.list or {}, {})) do
                if not seen[s] then seen[s] = true; field(idoc, "origin", s, S.Norm(s)) end
            end
        end
    end
    S.docs = docs
    return docs
end

function S.Invalidate() S.docs = nil end
function S.Docs() return S.docs or S.Build() end

-- Matching ------------------------------------------------------------------------------------------------------
local function overlap(d, lo, hi) return d.lo and d.hi and d.lo <= hi and d.hi >= lo end

-- one doc against a parsed query: nil, or { doc, nameHit, reasons = { field } }
local function match(d, q)
    local reasons, rseen, nameHit = {}, {}, false
    for _, w in ipairs(q.words) do
        if d.n:find(w, 1, true) then
            nameHit = true
        else
            local hit
            for _, f in ipairs(d.fields) do
                if f.n:find(w, 1, true) then hit = f; break end
            end
            if not hit then return nil end
            if not rseen[hit] then rseen[hit] = true; reasons[#reasons + 1] = hit end
        end
    end
    return { doc = d, nameHit = nameHit, reasons = reasons }
end

S.SECTIONS = { "zone", "inst", "crea", "item" }

-- opts: openOnly (raids not open on Forever left out), myLevel (player level: content within 2 levels of it,
-- items usable now). Returns { query, sections = { zone = {results}, ... }, total }.
function S.Run(text, opts)
    opts = opts or {}
    local q = S.Parse(text)
    local out = { query = q, sections = {}, total = 0 }
    for _, k in ipairs(S.SECTIONS) do out.sections[k] = {} end
    if #q.words == 0 and not q.lo then return out end
    for _, d in ipairs(S.Docs()) do
        local keep = true
        if q.lo then
            if d.sec == "item" then keep = (d.lo <= q.hi) else keep = overlap(d, q.lo, q.hi) and true or false end
        end
        if keep and opts.openOnly and d.open == false then keep = false end
        if keep and opts.myLevel then
            local pl = opts.myLevel
            if d.sec == "item" then keep = d.lo <= pl
            else keep = overlap(d, pl - 2, pl + 2) and true or false end
        end
        -- a level word alone lists content, not every item usable at that level
        if keep and #q.words == 0 and d.sec == "item" then keep = false end
        if keep then
            local r = match(d, q)
            if r then
                local l = out.sections[d.sec]
                l[#l + 1] = r
                out.total = out.total + 1
            end
        end
    end
    for _, l in pairs(out.sections) do
        table.sort(l, function(a, b)
            if a.nameHit ~= b.nameHit then return a.nameHit end
            if a.doc.name ~= b.doc.name then return a.doc.name < b.doc.name end
            return (a.doc.lo or 0) < (b.doc.lo or 0)
        end)
    end
    return out
end

-- the first result, in section order (Enter opens it)
function S.First(res)
    for _, k in ipairs(S.SECTIONS) do
        local r = res.sections[k][1]
        if r then return r end
    end
end

-- Display helpers -----------------------------------------------------------------------------------------------
-- the name with the searched words lit (plain ASCII match on the lower-case name). base: the colour (AARRGGBB)
-- the name is drawn in, opened again after each lit piece.
function S.Highlight(name, words, color, base)
    color = color or "ffff8000"
    local low = name:lower()
    local marks = {}
    for _, w in ipairs(words or {}) do
        local a, b = low:find(w, 1, true)
        if a then marks[#marks + 1] = { a, b } end
    end
    if #marks == 0 then return name end
    table.sort(marks, function(x, y) return x[1] < y[1] end)
    local out, pos = {}, 1
    for _, m in ipairs(marks) do
        if m[1] >= pos then
            out[#out + 1] = name:sub(pos, m[1] - 1)
            out[#out + 1] = "|c" .. color .. name:sub(m[1], m[2]) .. "|r" .. (base and ("|c" .. base) or "")
            pos = m[2] + 1
        end
    end
    out[#out + 1] = name:sub(pos)
    return table.concat(out)
end

-- a short piece of a long text around the first searched word
function S.Snippet(text, words, width)
    width = width or 48
    local low = text:lower()
    for _, w in ipairs(words or {}) do
        local a = low:find(w, 1, true)
        if a then
            local s = math.max(1, a - math.floor(width / 3))
            local e = math.min(#text, s + width)
            return (s > 1 and "…" or "") .. text:sub(s, e) .. (e < #text and "…" or "")
        end
    end
    if #text <= width then return text end
    return text:sub(1, width) .. "…"
end

-- why a result matched, one line per reason: "Type: Undead", "Ability: Shadow Bolt"...
function S.ReasonText(f, words)
    local L = NS.L
    local v = f.show
    if type(v) == "table" then
        if v[1] == "type" then return L.SR_TYPE, L.TYPES[v[2]] or tostring(v[2]), v end
        if v[1] == "biome" then return L.SR_BIOME, L.BIOMES[v[2]] or v[2], v end
        if v[1] == "family" then return L.SR_FAMILY, L.FAMILY_NAMES[v[2]] or v[2], v end
        if v[1] == "kind" then return L.SR_KIND, v[2] == "raid" and L.RAID or L.DUNGEON, v end
    end
    local label = ({ wing = L.SR_WING, ability = L.SR_ABILITY, text = L.SR_TEXT, origin = L.SR_ORIGIN, ["in"] = L.SR_IN })[f.key]
    if f.key == "text" then return label, S.Snippet(v, words) end
    return label or f.key, v
end

-- Suggestions on the word being typed: biomes, types, families, instances and zones (current language + English)
local function vocabulary()
    if S.vocab then return S.vocab end
    local L = NS.L
    local v, seen = {}, {}
    local function add(text)
        if type(text) ~= "string" or text == "" then return end
        local n = S.Norm(text)
        if not seen[n] then seen[n] = true; v[#v + 1] = { text = text, n = n } end
    end
    for _, b in ipairs(D.BIOMES) do add(L.BIOMES[b]); add(EN.BIOMES[b]) end
    local used = {}
    for _, it in ipairs(D.ITEMS or {}) do for _, t in ipairs(it.types) do used[t] = true end end
    for _, inst in ipairs(D.INSTANCES) do for _, b in ipairs(inst.bosses) do for _, t in ipairs(b.types or {}) do used[t] = true end end end
    for t in pairs(used) do add(L.TYPES[t]); add(EN.TYPES[t]) end
    for f in pairs(D.FAMILY_PARENT or {}) do add(L.FAMILY_NAMES[f] or f); add(f) end
    for _, inst in ipairs(D.INSTANCES) do add(instName(inst)) end
    for _, z in ipairs(Core.ZoneList(nil)) do add(z.name) end
    table.sort(v, function(a, b) return a.n < b.n end)
    S.vocab = v
    return v
end

-- up to n completions of the last word: { { text = full search text, label = the word } }
function S.Suggest(text, n)
    n = n or 6
    local head, last = (text or ""):match("^(.-)(%S+)$")
    if not last then return {} end
    local p = S.Norm(last):gsub("%s+$", "")
    if #p < 2 or p:match("^%d") then return {} end
    local out = {}
    for _, e in ipairs(vocabulary()) do
        if e.n:sub(1, #p) == p and e.n ~= p then
            out[#out + 1] = { text = head .. e.text, label = e.text }
            if #out >= n then break end
        end
    end
    return out
end

-- Recent searches (account wide, last 5) ------------------------------------------------------------------------
S.RECENT_MAX = 5
function S.AddRecent(db, text)
    text = (text or ""):match("^%s*(.-)%s*$")
    if not db or #text < 2 then return end
    db.recent = db.recent or {}
    for i = #db.recent, 1, -1 do if db.recent[i] == text then table.remove(db.recent, i) end end
    table.insert(db.recent, 1, text)
    while #db.recent > S.RECENT_MAX do table.remove(db.recent) end
end
function S.Recent(db) return db and db.recent or {} end

return S
