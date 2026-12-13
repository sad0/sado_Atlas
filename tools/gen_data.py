"""Generate sado_Atlas_Data.lua from tools/src/*.json and raids_spec.py.

    python3 -I tools/gen_data.py sado_Atlas_Data.lua

Fails (exit 1) on any inconsistency: unknown biome key, area without a name, boss wing that is not
a wing of its raid, raid area without biomes.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import raids_spec  # noqa: E402
import raids_abilities  # noqa: E402
import raids_abilities_fr  # noqa: E402
# boss strats (Tank / Heal / DPS, announce), written in the thread "Écrire les TLDR de strat des raid boss":
# single source raid-strat/raids_strats.py in the shared folder (doc/raid-strat.md)
# Set aside by the author 2026-12-13 ("on verra pour mettre les strats plus tard"): only with --strat.
WITH_STRAT = "--strat" in sys.argv
if WITH_STRAT:
    sys.path.insert(0, os.path.join(HERE, "..", "..", "raid-strat"))
    import raids_strats  # noqa: E402

BIOMES = ["forest", "swamp", "wasteland", "desert", "snowy", "mountainous", "haunted", "underground",
          "stronghold", "volcanic"]


# Map.db2 MaxPlayers of the classic raids (client 1.60.1.70399, read 2026-12-11; the author: Onyxia is 40).
RAID_SIZE = {249: 40, 409: 40, 469: 40, 509: 20, 531: 40, 533: 40, 309: 20}

def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def load(name):
    return json.load(open(os.path.join(HERE, "src", name), encoding="utf-8"))


def polestar_instances():
    text = open(os.path.join(HERE, "src", "Polestar_Codex_Instances1.lua"), encoding="utf-8").read()
    body = text.split('C.Register("instance", ')[1]
    names_part, data_part = body.split('", "', 1)
    names = {}
    for line in names_part.strip('"').split("\\n"):
        if "\\t" in line:
            k, _, n = line.split("\\t", 2)
            names[k] = n.replace("\\'", "'")
    data_part = data_part.rstrip().rstrip(")").rstrip('"')
    out = []
    for line in data_part.split("\\n"):
        if "\\t" not in line:
            continue
        key, rest = line.split("\\t", 1)
        f = rest.split(";")
        lv = [int(x) for x in f[5].split(",") if x] if len(f) > 5 else []
        bosses = []
        for seg in f[6:]:
            parts = seg.split(",")
            m = re.match(r"^(o?)(\d*)([rex]?)$", parts[1] if len(parts) > 1 else "")
            name = parts[0].replace('\\"', '"').replace("\\'", "'")
            npc = int(m.group(2)) if m and m.group(2) and not m.group(1) else None
            role = {"r": "rare", "e": "event", "x": "optional"}.get(m.group(3)) if m else None
            bosses.append(dict(name=name, npc=npc, role=role))
        out.append(dict(key=key, name=names.get(key, key), kind=f[0], forever=f[1] == "1",
                        area=int(f[2]) if f[2] else None, map=int(f[3]) if f[3] else None,
                        levels=lv, bosses=bosses))
    return out


def main(out_path):
    fam_used = set()
    errors = []
    area_biomes = {int(k): v for k, v in load("area_biomes.json").items()}
    areas = {int(k): v for k, v in load("areas.json").items()}
    types = {int(k): v for k, v in load("boss_types.json").items()}
    for a, bs in area_biomes.items():
        for b in bs:
            if b not in BIOMES:
                errors.append("area %d: unknown biome %s" % (a, b))
        if a not in areas:
            errors.append("area %d has biomes but no name" % a)

    # instance without an area in Polestar: the top-level area of its map, when exactly one has biomes
    # (Forever dungeons Alcaz Prison, The Shaper's Terrace, Krol'dok Stronghold; the author 2026-12-12)
    def map_area(m):
        c = [a for a, v in areas.items() if v.get("map") == m and not v.get("parent") and a in area_biomes]
        return c[0] if len(c) == 1 else None

    raids = []
    for inst in polestar_instances():
        if inst["area"] is None and inst["map"]:
            inst["area"] = map_area(inst["map"])
        if inst["key"] in [r["key"] for r in raids_spec.RAIDS]:
            continue
        bosses = []
        for b in inst["bosses"]:
            t = types.get(b["npc"]) if b["npc"] else None
            bosses.append(dict(name=b["name"], npc=b["npc"], role=b["role"], wing=None,
                               types=[t["type"]] if t else None, src="world.sql" if t else None))
        raids.append(dict(key=inst["key"], name=inst["name"], kind=inst["kind"], forever=inst["forever"],
                          size=RAID_SIZE.get(inst["map"]) if inst["kind"] == "raid" else None, map=inst["map"], area=inst["area"], levels=inst["levels"], wings=[],
                          bosses=bosses))
    # Blackrock Spire in two (the author 2026-12-13: "séparer UBRS et LBRS"): same map 229 and area 1583, the bosses
    # split by the classic layout (wowhead classic zone guides; Firebrand rares and Mor Grayhoof placement: hypothesis).
    # LBRS keeps the old key so saved reminders stay; UBRS gets its own.
    UBRS = {"Pyroguard Emberseer", "Solakar Flamewreath", "Jed Runewatcher", "Goraluk Anvilcrack", "Warchief Rend Blackhand",
            "Gyth", "The Beast", "General Drakkisath", "Lord Valthalak", "Firebrand Legionnaire", "Firebrand Pyromancer",
            "Blackhand Assassin"}
    for i, r in enumerate(raids):
        if r["key"] == "blackrock-spire":
            names = {b["name"] for b in r["bosses"]}
            missing = UBRS - names
            if missing:
                sys.exit("UBRS split: bosses not in Blackrock Spire: %s" % sorted(missing))
            upper = dict(r, key="upper-blackrock-spire", name="Upper Blackrock Spire", size=10, part="upper", levels=[48, 58, 60],
                         bosses=[b for b in r["bosses"] if b["name"] in UBRS])
            lower = dict(r, name="Lower Blackrock Spire", part="lower", levels=[48, 55, 60],
                         bosses=[b for b in r["bosses"] if b["name"] not in UBRS])
            raids[i:i + 1] = [lower, upper]
            break
    else:
        sys.exit("UBRS split: no blackrock-spire instance")
    for r in raids_spec.RAIDS:
        wings = [w["key"] for w in r["wings"]]
        bosses = []
        for spec in r["bosses"]:
            name, npc, enc, wing, tlist, tsrc = spec[:6]
            role = spec[6] if len(spec) > 6 else None
            hypo = isinstance(wing, str) and wing.endswith("??")
            guess = isinstance(wing, str) and wing.endswith("?")
            if guess:
                wing = wing.rstrip("?")
            if wing is not None and wing not in wings:
                errors.append("%s: boss %s in unknown wing %s" % (r["key"], name, wing))
            bosses.append(dict(name=name, npc=npc, encounter=enc, wing=wing, wingGuess=guess, wingHypo=hypo, types=tlist, src=tsrc, role=role))
        for w in r["wings"]:
            if w["area"] is not None and w["area"] not in areas:
                errors.append("%s: wing area %s unknown" % (r["key"], w["area"]))
        if r["area"] not in area_biomes:
            errors.append("%s: raid area %d has no biome" % (r["key"], r["area"]))
        raids.append(dict(key=r["key"], name=r["name"], kind=r["kind"], forever=r["forever"], size=r["size"],
                          map=r["map"], area=r["area"], levels=[60, 60], wings=r["wings"], bosses=bosses))
    if errors:
        sys.exit("\n".join(errors))

    L = []
    w = L.append
    w("-- sado_Atlas_Data.lua -- GENERATED by tools/gen_data.py, do not edit.")
    w("-- Biomes: client AreaGroups used by the Forever biome items (AreaGroupMember); areas: AreaTable DB2,")
    w("-- DBCache.bin hotfixes, C_Map.GetAreaInfo in game; instances and bosses: Polestar_Codex (Instances1.lua)")
    w("-- + tools/raids_spec.py; creature types: ForeverBots world.sql creature_template. See doc/sado_Atlas.md.")
    w("local _, NS = ...")
    w("local D = {}")
    w("NS.Data = D")
    w("D.BIOMES = { " + ", ".join(lua_str(b) for b in BIOMES) + " }")
    w("-- [areaID] = { name (enUS), parent areaID, map id, biome keys }")
    w("D.AREAS = {")
    for a in sorted(areas):
        v = areas[a]
        bs = area_biomes.get(a, [])
        w("    [%d] = { %s, %d, %d, { %s } }," % (a, lua_str(v["name"]), v["parent"] or 0, v["map"],
                                                  ", ".join(lua_str(b) for b in bs)))
    w("}")
    zl = load("zone_levels.json")["levels"]
    w("-- [areaID] = { min level, max level } of top-level areas (wowhead.com/forever/zones, read 2026-12-13; see src/zone_levels.json).")
    w("-- Areas missing here have no level on Wowhead either (new Forever zones, cities of their own map...).")
    w("D.ZONE_LEVELS = {")
    for a in sorted(areas):
        lv = zl.get(str(a))
        if lv and not areas[a]["parent"]:
            w("    [%d] = { %d, %d }," % (a, lv[0], lv[1]))
    w("}")
    w("-- instances: key, name, kind, forever, size, map, area, levels, wings, bosses")
    w("-- boss: { name, npc, role, wing, wingGuess (wing deduced, a wing learned in game wins), types (CreatureType ids), source of the types, encounter,")
    w("--         fam (families / races confirmed by the author 2026-12-11, raids_spec.FAMILIES) }")
    w("D.INSTANCES = {")
    for r in raids:
        w("    {")
        w("        key = %s, name = %s, kind = %s, forever = %s, size = %s, map = %s, area = %s," % (
            lua_str(r["key"]), lua_str(r["name"]), lua_str(r["kind"]), "true" if r["forever"] else "false",
            r["size"] if r["size"] else "nil", r["map"] if r["map"] is not None else "nil",
            r["area"] if r["area"] is not None else "nil"))
        if r.get("part"):
            w("        part = %s," % lua_str(r["part"]))
        w("        levels = { %s }," % ", ".join(str(x) for x in r["levels"]))
        w("        wings = {")
        for wg in r["wings"]:
            w("            { key = %s, name = %s, area = %s }," % (lua_str(wg["key"]), lua_str(wg["name"]),
                                                                 wg["area"] if wg["area"] else "nil"))
        w("        },")
        w("        bosses = {")
        for b in r["bosses"]:
            fam = raids_spec.FAMILIES.get(b["name"])
            if fam:
                fam_used.add(b["name"])
            # every unit of a multi-unit encounter is the boss for the reminder (Battalion, Council, Ravus and Darlissa)
            others = [u[1] for u in raids_abilities.UNITS.get(b["name"], [])
                      if u[2] == "boss" and u[1] and u[1] != b["npc"]]
            npcs = (" npcs = { " + ", ".join(str(n) for n in others) + " },") if others else ""
            w("            { name = %s, npc = %s,%s role = %s, wing = %s,%s types = %s, src = %s, encounter = %s%s }," % (
                lua_str(b["name"]), b["npc"] or "nil", npcs, lua_str(b["role"]) if b.get("role") else "nil",
                lua_str(b["wing"]) if b.get("wing") else "nil", (" wingGuess = true," + (" wingHypo = true," if b.get("wingHypo") else "")) if b.get("wingGuess") else "",
                ("{ " + ", ".join(str(t) for t in b["types"]) + " }") if b.get("types") else "nil",
                lua_str(b["src"]) if b.get("src") else "nil", b.get("encounter") or "nil",
                (", fam = { " + ", ".join(lua_str(f) for f in fam) + " }") if fam else ""))
        w("        },")
        w("    },")
    w("}")
    # abilities and extra units of the open raids' bosses (tools/raids_abilities.py, the author 2026-12-12)
    all_bosses = {b["name"] for r in raids for b in r["bosses"]}
    unknown = (set(raids_abilities.ABILITIES) | set(raids_abilities.UNITS) | raids_abilities.DATAMINED) - all_bosses
    if unknown:
        sys.exit("raids_abilities: unknown boss names: %s" % sorted(unknown))
    w("")
    w("-- boss abilities (name, spell id, caster, summary) and extra units (other bosses, adds; npc ids)")
    w("-- sources: tools/raids_abilities.py (combat logs, method.gg, talentsforever, umbralmarket, conquestcapped)")
    w("D.BOSS_EXTRA = {")
    for name in sorted(set(raids_abilities.ABILITIES) | set(raids_abilities.UNITS)):
        w("    [%s] = {" % lua_str(name))
        if name in raids_abilities.DATAMINED:
            w("        datamined = true,")
        w("        units = {")
        for spec in raids_abilities.UNITS.get(name, []):
            un, npc, role = spec[:3]
            types = spec[3] if len(spec) > 3 else None
            if role not in ("boss", "add"):
                sys.exit("raids_abilities: bad role %s" % role)
            w("            { name = %s, npc = %s, role = %s, types = %s }," % (
                lua_str(un), npc or "nil", lua_str(role),
                ("{ " + ", ".join(str(t) for t in types) + " }") if types else "nil"))
        w("        },")
        w("        abil = {")
        for an, sid, by, summ in raids_abilities.ABILITIES.get(name, []):
            fr = raids_abilities_fr.TEXT_FR.get(summ)
            if not fr:
                sys.exit("raids_abilities_fr: no French text for %r" % summ)
            w("            { name = %s, spell = %s, by = %s, text = %s, text_fr = %s }," % (
                lua_str(an), sid or "nil", lua_str(by) if by else "nil", lua_str(summ), lua_str(fr)))
        w("        },")
        w("    },")
    w("}")
    if WITH_STRAT:
        write_strat(w, all_bosses)
    missing = set(raids_spec.FAMILIES) - fam_used
    if missing:
        sys.exit("FAMILIES: unknown boss names: %s" % sorted(missing))
    open(out_path, "w", encoding="utf-8").write("\n".join(L) + "\n")
    print("areas %d, instances %d, bosses %d" % (len(areas), len(raids), sum(len(r["bosses"]) for r in raids)))


def write_strat(w, all_bosses):
    # strats: same boss names as the data (raid-strat tests check them too)
    unknown = (set(raids_strats.SHORT) | set(raids_strats.ANNOUNCE) | set(raids_strats.CONF)) - all_bosses
    if unknown:
        sys.exit("raids_strats: unknown boss names: %s" % sorted(unknown))

    def lua_list(items):
        return "{ " + ", ".join(lua_str(x) for x in items) + " }" if items else "{}"
    w("")
    w("-- boss strats in French (the author 2026-12-12): short Tank / Heal / DPS lines, detail on mouse-over, raid chat lines;")
    w("-- conf = log (checked on our logs), guides, files (nobody killed it: hypothesis). Source: raid-strat/raids_strats.py")
    w("D.STRAT = {")
    for name in sorted(raids_strats.SHORT):
        sh = raids_strats.SHORT[name]
        de = raids_strats.DETAIL.get(name, {})
        conf = raids_strats.CONF.get(name)
        if conf not in ("log", "guides", "files"):
            sys.exit("raids_strats: bad CONF for %s: %r" % (name, conf))
        w("    [%s] = {" % lua_str(name))
        w("        conf = %s," % lua_str(conf))
        for role in ("tank", "heal", "dps"):
            w("        %s = %s," % (role, lua_list(sh.get(role, []))))
        w("        detail = {")
        for k in ("fight", "tank", "heal", "dps"):
            w("            %s = %s," % (k, lua_list(de.get(k, []))))
        w("        },")
        w("        announce = %s," % lua_list(raids_strats.ANNOUNCE.get(name, [])))
        w("    },")
    w("}")


if __name__ == "__main__":
    main([a for a in sys.argv[1:] if not a.startswith("--")][0])
