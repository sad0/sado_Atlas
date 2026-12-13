"""Situational items of WoW Forever, read from the client files.

Usage: python3 -I items.py <dbc enUS dir> <dbd dir> <DBCache.bin> <Polestar_Codex dir> <out.json>

Sources, merged in this order (later wins):
  1. DB2 files of the client build 1.60.1.70399 (ForeverBots server data, dbc/enUS)
  2. live hotfixes of the client (Cache/ADB/enUS/DBCache.bin, build 71346): rows added, changed or deleted
  3. item names: ItemSparse (DB2 + hotfix), else Polestar_Codex Items*.lua (many ItemSparse sections are
     encrypted in the DB2 file).

Kinds found:
  biome   : a spell of the item, or a spell it leads to (EffectTriggerSpell or a $<id> reference in its
            description, depth <= 3), has SpellCastingRequirements.RequiredAreasID = a biome AreaGroup
            (9161 forest ... 9326 stronghold), or a description names a biome ("doubled in Volcanic areas":
            Volcanic has no AreaGroup).
  type    : an aura "versus creature type" (59 MOD_DAMAGE_DONE_CREATURE, 102 MOD_MELEE_ATTACK_POWER_VERSUS,
            131 MOD_RANGED_ATTACK_POWER_VERSUS, 168 MOD_DAMAGE_DONE_VERSUS, 180 MOD_FLAT_SPELL_DAMAGE_VERSUS;
            TrinityCore SpellAuraDefines.h); EffectMiscValue = creature type mask (bit type-1).
  family  : the description says "... damage to <A>, <B> and <C>" (Trolls, Dinosaurs ...). DUMMY effect: the
            server decides who counts, the client cannot tell. Families that are a whole creature type
            (Undead, Demons, Beasts, Dragonkin, Elementals) are also given that type.
"""
import glob
import json
import os
import re
import sys
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wdc5      # noqa: E402
import hotfix    # noqa: E402

U, DBD, CACHE, PC, OUT = sys.argv[1:6]


def db2(t):
    return os.path.join(U, t + ".db2"), os.path.join(DBD, t + ".dbd")


def merged(t, reader=None):
    """{id: row} from the DB2, then the hotfix rows (None = deleted)."""
    if reader:
        rows = reader(*db2(t))
    else:
        rows = {r["ID"]: r for r in wdc5.read(*db2(t))}
    for rid, r in hotfix.rows(CACHE, *db2(t)).items():
        if r is None:
            rows.pop(rid, None)
        else:
            rows[rid] = r
    return rows


GROUPS = {9161: "forest", 9162: "swamp", 9163: "wasteland", 9097: "desert", 9164: "snowy",
          9165: "mountainous", 9202: "haunted", 9324: "underground", 9326: "stronghold"}
BIOME_WORDS = {"forest": r"Forest(?:s)? (?:and|or|&) Grassland", "swamp": r"Marsh(?:es)? and Swamps?|Swamp",
               "wasteland": r"Wasteland", "desert": r"Desert", "snowy": r"Snowy", "mountainous": r"Mountainous",
               "haunted": r"Haunted", "underground": r"Cavernous(?: or Underground)?|Underground",
               "stronghold": r"Strongholds?(?: (?:and|or) Cit(?:y|ies))?", "volcanic": r"Volcanic"}
VERSUS = {59: "damage", 102: "melee attack power", 131: "ranged attack power", 168: "damage %",
          180: "spell damage"}
# family words -> canonical family; families that are a whole creature type
FAMILY_CANON = {"aquatic enemies": "Aquatic", "aquatic": "Aquatic", "undead enemies": "Undead", "undead": "Undead",
                "beast": "Beasts", "beasts": "Beasts", "demon": "Demons", "demons": "Demons", "dragons": "Dragonkin", "dragonkin": "Dragonkin",
                "elementals": "Elementals"}
NOT_FAMILY = {"Frozen"}   # states, not creatures ("damage to Frozen targets")
FAMILY_TYPE = {"Undead": 6, "Beasts": 1, "Demons": 3, "Dragonkin": 2, "Elementals": 4}

spell_name = {i: r.get("Name_lang") for i, r in merged("SpellName").items()}
spell_text = {}
for i, parts in wdc5.read_offsetmap_strings(os.path.join(U, "Spell.db2")).items():
    spell_text[i] = " ".join(x for x in parts if x)
for i, r in hotfix.rows(CACHE, *db2("Spell")).items():
    if r is None:
        spell_text.pop(i, None)
    else:
        spell_text[i] = " ".join(x for x in (r.get("Description_lang"), r.get("AuraDescription_lang")) if x)
eff = merged("SpellEffect")
scr = merged("SpellCastingRequirements")
ie = merged("ItemEffect")
ixe = merged("ItemXItemEffect")
sparse = merged("ItemSparse", reader=wdc5.read_offsetmap)

codex = {}
for f in sorted(glob.glob(os.path.join(PC, "Items*.lua"))):
    t = open(f, encoding="utf-8").read()
    for m in re.finditer(r'C\.Register\("item", "((?:[^"\\]|\\.)*)"\s*[,)]', t, re.S):
        for line in m.group(1).split("\\n"):
            parts = line.split("\\t")
            if len(parts) >= 3 and parts[0].isdigit():
                q = re.match(r"\d+", parts[1])
                codex[int(parts[0])] = (int(q.group(0)) if q else None, parts[2].replace('\\"', '"'))


def fld(r, k):
    v = r.get(k)
    return v[0] if isinstance(v, list) else v


effects_of, leads = {}, {}
for r in eff.values():
    s = r.get("SpellID")
    effects_of.setdefault(s, []).append(r)
    t = fld(r, "EffectTriggerSpell")
    if t:
        leads.setdefault(s, set()).add(t)
for s, t in spell_text.items():
    for ref in re.findall(r"\$(\d{3,})", t):
        if int(ref) != s:
            leads.setdefault(s, set()).add(int(ref))
req = {r["SpellID"]: r["RequiredAreasID"] for r in scr.values() if r.get("RequiredAreasID")}

items_of_spell = {}
for x in ixe.values():
    e = ie.get(x.get("ItemEffectID"))
    # TriggerType 6 = ITEM_SPELLTRIGGER_LEARN_SPELL_ID (Libram, Formula: the item teaches the spell)
    if e and e.get("SpellID") and e.get("TriggerType") != 6:
        items_of_spell.setdefault(e["SpellID"], set()).add(x["ItemID"])


def chain(s, depth=3):
    out, todo = [s], [s]
    for _ in range(depth):
        nxt = []
        for a in todo:
            for t in leads.get(a, ()):
                if t not in out:
                    out.append(t)
                    nxt.append(t)
        todo = nxt
    return out


def families(text):
    out = []
    for m in re.finditer(r"(?:as much damage|additional damage|more damage|damage) (?:to|against) ([^.]+?)(?:\.|$| targets| units)", text):
        for w in re.split(r",\s*(?:and\s+|or\s+)?|\s+and\s+|\s+or\s+", m.group(1)):
            w = re.sub(r"^(?:an?|all|the)\s+", "", w.strip())
            w = re.match(r"[A-Z][A-Za-z'\-]+(?: [A-Z][A-Za-z'\-]+)*", w)   # "Demon target" -> "Demon"
            if not w or w.group(0) in NOT_FAMILY:
                continue
            w = w.group(0)
            out.append(FAMILY_CANON.get(w.lower(), w))
    return out


res, unnamed = {}, set()


def add(item, kind, key, spell, how):
    sp, cx = sparse.get(item), codex.get(item)
    if sp:
        name, q, ilvl, rq = fld(sp, "Display_lang"), sp.get("OverallQualityID"), sp.get("ItemLevel"), sp.get("RequiredLevel")
    elif cx:
        name, q, ilvl, rq = cx[1], cx[0], None, None
    else:
        # no name in the client files we read (encrypted section, or an item not in Forever): kept, the addon
        # asks the game (GetItemInfo) and hides it if the game does not know it either
        unnamed.add(item)
        name, q, ilvl, rq = None, None, None, None
    rec = res.setdefault(item, dict(id=item, name=name, quality=q, ilvl=ilvl, req=rq, slot=sp and sp.get("InventoryType"),
                                    spells={}, biomes=[], types=[], families=[], how={}))
    rec["spells"][spell] = dict(name=spell_name.get(spell), text=spell_text.get(spell, ""))
    lst = {"biome": rec["biomes"], "type": rec["types"], "family": rec["families"]}[kind]
    if key not in lst:
        lst.append(key)
    rec["how"].setdefault("%s:%s" % (kind, key), how)


LEARN_SPELL = 36     # an item that teaches a spell (Libram, Formula) is not itself situational
NOT_ITEM = re.compile(r"^(?:Aura Proc|zz|Test |\[PH\])", re.I)
for s0, items in items_of_spell.items():
    if any(r.get("Effect") == LEARN_SPELL for r in effects_of.get(s0, ())):
        continue
    items = {it for it in items if not NOT_ITEM.search(fld(sparse.get(it, {}), "Display_lang") or (codex.get(it) or (0, ""))[1] or "")}
    for s in chain(s0):
        t = spell_text.get(s, "")
        g = req.get(s)
        if g in GROUPS:
            for it in items:
                add(it, "biome", GROUPS[g], s0, "AreaGroup %d on spell %d" % (g, s))
        if True:
            for b, w in BIOME_WORDS.items():
                if re.search(r"\b(?:in|In) (?:an? )?(?:" + w + r")\b", t) or re.search(r"(?:" + w + r")[^.]{0,12}\bareas?\b", t):
                    for it in items:
                        add(it, "biome", b, s0, "text of spell %d" % s)
        for r in effects_of.get(s, ()):
            a = r.get("EffectAura")
            if a in VERSUS:
                mask = fld(r, "EffectMiscValue") or 0
                for ty in range(1, 16):
                    if mask & (1 << (ty - 1)):
                        for it in items:
                            add(it, "type", ty, s0, "aura %d (%s) type mask %d on spell %d" % (a, VERSUS[a], mask, s))
        for fam in families(t):
            for it in items:
                add(it, "family", fam, s0, "text of spell %d" % s)
                if fam in FAMILY_TYPE:
                    add(it, "type", FAMILY_TYPE[fam], s0, "text of spell %d (%s)" % (s, fam))

out = sorted(res.values(), key=lambda r: r["id"])
json.dump(out, open(OUT, "w"), indent=1, default=list)
print("items", len(out), "without a name (kept, named in game)", len(unnamed), sorted(unnamed))
print("biomes", Counter(b for r in out for b in r["biomes"]))
print("types", Counter(t for r in out for t in r["types"]))
print("families", Counter(f for r in out for f in r["families"]))
