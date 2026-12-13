"""Refresh tools/src/*.json from the game files (run by hand when the client changes; gen_data.py reads only src/).

    python3 -I extract_sources.py --dbc <ForeverBots/server/data/dbc/enUS> --dbcache <_forever_/Cache/ADB/enUS/DBCache.bin>
        --dbd <WoWDBDefs/definitions> --creatures <creature_template.tsv> --instances src/Polestar_Codex_Instances1.lua

Inputs:
  * client DB2 (WDC5): AreaGroupMember, AreaTable, SpellCastingRequirements (biome = AreaGroup of the item spells).
  * DBCache.bin (live hotfixes, XFTH v9): AreaTable rows the DB2 copy lacks (new raids).
  * creature_template.tsv: entry, name, subname, type, family, classification, dumped from the local
    ForeverBots world.sql (journal/zone-atlas-data/dump_ct.py).
Outputs: src/area_biomes.json, src/areas.json, src/boss_types.json.
Area names the author read in game with C_Map.GetAreaInfo (ids the copy cannot decrypt) are in IN_GAME below.
"""
import argparse
import collections
import json
import os
import re
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wdc5  # noqa: E402

# AreaGroup -> biome key. Proof: the item spells that require them (journal/zone-atlas.md).
BIOME_GROUPS = [(9161, "forest"), (9162, "swamp"), (9163, "wasteland"), (9097, "desert"), (9164, "snowy"),
                (9165, "mountainous"), (9202, "haunted"), (9324, "underground"), (9326, "stronghold")]

# C_Map.GetAreaInfo(id) read in game by the author on 2026-12-11 (live client). Parent / map inferred.
IN_GAME = {
    17179: ("Shimmering Cavern", 16871, 3052), 17180: ("The Barrow Deeps", 16871, 3052),
    17181: ("Vor'danar Prison", 16871, 3052), 17182: ("Vault of Chains", 16871, 3052),
    17183: ("Blackmaw Den", 16871, 3052), 17184: ("Seat of the Raven", 16871, 3052),
    17185: ("Fungi Forest", 16871, 3052), 17186: ("Lucent Grotto", 16871, 3052),
    17187: ("Silken Hollow", 16871, 3052), 17188: ("Lair of the Seer", 16871, 3052),
    16587: ("Southern Peaks", 16597, 2981), 16805: ("The Undergrove", 16597, 2981),
    16870: ("Archimonde's Fall", 16597, 2981),
}
AREATABLE_HASH = 0x7253EB43


def dbcache_areas(path):
    d = open(path, "rb").read()
    assert d[:4] == b"XFTH"
    o = 44
    out = {}
    while True:
        o = d.find(b"XFTH", o)
        if o < 0 or o + 32 > len(d):
            break
        _reg, _push, _uniq, th, rid, size = struct.unpack_from("<6I", d, o + 4)
        status = d[o + 28]
        data = d[o + 32:o + 32 + size]
        o += 32 + size
        if th != AREATABLE_HASH or status != 1 or not data:
            continue
        e1 = data.index(b"\0")
        e2 = data.index(b"\0", e1 + 1)
        cont, par = struct.unpack_from("<HH", data, e2 + 1)
        out[rid] = dict(name=data[e1 + 1:e2].decode("utf-8"), parent=par, map=cont)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dbc", required=True)
    ap.add_argument("--dbcache", required=True)
    ap.add_argument("--dbd", required=True)
    ap.add_argument("--creatures", required=True)
    ap.add_argument("--instances", required=True)
    a = ap.parse_args()
    here = os.path.dirname(os.path.abspath(__file__))
    src = os.path.join(here, "src")

    def db(t):
        return wdc5.read(os.path.join(a.dbc, t + ".db2"), os.path.join(a.dbd, t + ".dbd"))

    agm = db("AreaGroupMember")
    at = {r["ID"]: r for r in db("AreaTable")}
    members = collections.defaultdict(list)
    for r in agm:
        members[r["AreaGroupID"]].append(r["AreaID"])
    biomes = collections.defaultdict(list)
    for g, key in BIOME_GROUPS:
        assert members[g], "AreaGroup %d empty: client changed?" % g
        for area in members[g]:
            if key not in biomes[area]:
                biomes[area].append(key)
    areas = {}

    def put(i, name, parent, m, source):
        areas[i] = dict(name=name, parent=parent, map=m, src=source)

    for i in biomes:
        if i in at:
            put(i, at[i]["AreaName_lang"], at[i]["ParentAreaID"], at[i]["ContinentID"], "AreaTable DB2")
    for i, r in dbcache_areas(a.dbcache).items():
        put(i, r["name"], r["parent"], r["map"], "DBCache.bin hotfix")
    for i in list(areas):
        p = areas[i]["parent"]
        while p and p not in areas and p in at:
            put(p, at[p]["AreaName_lang"], at[p]["ParentAreaID"], at[p]["ContinentID"], "AreaTable DB2")
            p = at[p]["ParentAreaID"]
    for i, (n, p, m) in IN_GAME.items():
        put(i, n, p, m, "C_Map.GetAreaInfo in game; parent/map inferred")
    missing = [i for i in biomes if i not in areas]
    if missing:
        sys.exit("areas without a name: %s (read them in game with C_Map.GetAreaInfo)" % missing)
    json.dump({str(k): v for k, v in sorted(biomes.items())}, open(os.path.join(src, "area_biomes.json"), "w"), indent=0)
    json.dump({str(k): v for k, v in sorted(areas.items())}, open(os.path.join(src, "areas.json"), "w"), indent=0)

    npcs = set()
    text = open(a.instances, encoding="utf-8").read()
    data = text.split('C.Register("instance", ')[1].split('", "', 1)[1].rstrip().rstrip(")").rstrip('"')
    for line in data.split("\\n"):
        for seg in line.split(";")[6:]:
            parts = seg.split(",")
            m = re.match(r"^(\d+)[rex]?$", parts[1]) if len(parts) > 1 else None
            if m:
                npcs.add(int(m.group(1)))
    types = {}
    for line in open(a.creatures, encoding="utf-8"):
        p = line.rstrip("\n").split("\t")
        e = int(p[0])
        if e in npcs:
            types[str(e)] = dict(name=p[1], type=int(p[3]), classification=int(p[5]))
    json.dump(types, open(os.path.join(src, "boss_types.json"), "w"), indent=0, sort_keys=True)
    print("areas %d, biome areas %d, creature types %d" % (len(areas), len(biomes), len(types)))


if __name__ == "__main__":
    main()
