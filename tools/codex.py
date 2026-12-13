"""Read the Polestar_Codex data pack (C.Register blobs) into Python dicts.

Format: Polestar/Lookup/Codex.lua (decoders mirrored below). Used only at build time:
sado_Atlas never loads Polestar or its pack in game (the author, 2026-12-11).
"""
import glob
import os
import re

REG = re.compile(r'C\.Register\("(\w+)",\s*"((?:[^"\\]|\\.)*)"\s*,\s*(?:"((?:[^"\\]|\\.)*)"|nil)')
ESC = {"n": "\n", "t": "\t", '"': '"', "\\": "\\"}


def lua_unescape(s):
    out, i = [], 0
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            n = s[i + 1]
            if n.isdigit():
                m = re.match(r"\d{1,3}", s[i + 1:]).group(0)
                out.append(chr(int(m)))
                i += 1 + len(m)
                continue
            out.append(ESC.get(n, n))
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)


def unesc(s):
    if not s:
        return None
    return re.sub(r"%([0-9A-Fa-f]{2})", lambda m: chr(int(m.group(1), 16)), s)


def nums(s):
    return [int(x) if re.fullmatch(r"-?\d+", x) else (float(x) if x else None) for x in s.split(",")] if s else []


def load(directory):
    """-> {group: {id: {"flag": str, "name": str, "rec": str|None}}}"""
    data = {}
    for path in sorted(glob.glob(os.path.join(directory, "*.lua"))):
        txt = open(path, encoding="utf-8").read()
        for m in REG.finditer(txt):
            group = m.group(1)
            names, recs = lua_unescape(m.group(2)), lua_unescape(m.group(3) or "")
            g = data.setdefault(group, {})
            for line in names.split("\n"):
                if not line:
                    continue
                parts = line.split("\t", 2)
                if len(parts) < 3:
                    continue
                key = int(parts[0]) if parts[0].isdigit() else parts[0]
                g.setdefault(key, {})["flag"] = parts[1]
                g[key]["name"] = parts[2]
            for line in recs.split("\n"):
                if not line or "\t" not in line:
                    continue
                k, r = line.split("\t", 1)
                key = int(k) if k.isdigit() else k
                g.setdefault(key, {})["rec"] = r
    return data


SOURCE = {
    "v": ("vendor", ["npc", "cost", "limited"]), "d": ("drop", ["npc", "chance", "instance"]),
    "o": ("object", ["object", "chance"]), "q": ("quest", ["quest", "choice"]), "g": ("gift", ["npc", "spell"]),
    "c": ("craft", ["spell", "skillLine", "skill"]), "r": ("rep", ["faction", "standing", "npc"]),
    "p": ("pvp", ["rank", "npc"]), "n": ("container", ["item", "chance"]), "w": ("world", ["minLevel", "maxLevel"]),
}


def num(v):
    try:
        return int(v)
    except ValueError:
        return float(v)


def decode_source(f):
    d = SOURCE.get(f[:1])
    if not d:
        return None
    parts = f[1:].split(",")
    src = {"type": d[0]}
    for i, k in enumerate(d[1]):
        v = parts[i] if i < len(parts) else ""
        if v:
            src[k] = (v == "1") if k in ("limited", "choice") else unesc(v) if k == "instance" else num(v)
    src["from"] = parts[len(d[1])] if len(parts) > len(d[1]) else ""
    req = parts[len(d[1]) + 1] if len(parts) > len(d[1]) + 1 else ""
    if src["type"] in ("drop", "object") and req:
        src["requiresQuests"] = nums(unesc(req))
    if src["type"] == "object" and len(parts) > len(d[1]) + 2 and parts[len(d[1]) + 2]:
        src["instance"] = unesc(parts[len(d[1]) + 2])
    return src


ITEM_GROUPS = ("item", "mount", "pet", "recipe", "tabard")


def item(data, iid):
    for g in ITEM_GROUPS:
        e = data.get(g, {}).get(iid)
        if e and "rec" in e:
            t = e["rec"].split(";")
            m = re.match(r"^(\d*)([a-z]?)$", t[0])
            return {"id": iid, "name": e.get("name"), "status": {"r": "retired", "n": "nosource"}.get(m.group(2)) if m else None,
                    "reqLevel": t[1] and int(t[1]) or None, "repFaction": t[3] and int(t[3]) or None,
                    "repStanding": t[4] and int(t[4]) or None,
                    "sources": [s for s in (decode_source(x) for x in t[7:]) if s]}
    return None


def npc(data, nid):
    for g in ("npc", "rare"):
        e = data.get(g, {}).get(nid)
        if e and "rec" in e:
            t = e["rec"].split(";")
            n = len(t)
            tail = {}
            for letter in "wcvt":
                if n >= 8 and t[n - 1][:1] == letter:
                    tail[letter] = unesc(t[n - 1][1:])
                    n -= 1
            if n >= 1 and t[n - 1][:1] == "z":
                n -= 1
            spawns = []
            for grp in t[7:n]:
                g2 = grp.split(",")
                if g2 and g2[0]:
                    spawns.append((int(g2[0]), (len(g2) - 2) // 2))
            flags = t[3] if len(t) > 3 else ""
            return {"id": nid, "name": e.get("name"), "level": t[0] and int(t[0]) or None,
                    "levelMax": t[1] and int(t[1]) or None, "faction": t[2] or None,
                    "rare": "r" in flags, "elite": "e" in flags, "boss": "b" in flags,
                    "instance": unesc(t[4]) if len(t) > 4 else None, "spawns": spawns,
                    "subName": tail.get("t"), "wing": tail.get("w")}
    e = data.get("npc", {}).get(nid) or data.get("rare", {}).get(nid)
    return {"id": nid, "name": e.get("name"), "spawns": []} if e else None


def obj(data, oid):
    for g in ("object", "treasure"):
        e = data.get(g, {}).get(oid)
        if e and "rec" in e:
            t = e["rec"].split(";")
            n = len(t)
            inst = None
            if n >= 3 and t[n - 1][:1] == "w":
                n -= 1
            if n >= 3 and t[n - 1][:1] == "i":
                inst = unesc(t[n - 1][1:])
                n -= 1
            if n >= 3 and t[n - 1] in ("m", "mA", "mH", "mAH"):
                n -= 1
            if n >= 1 and t[n - 1][:1] == "z":
                n -= 1
            spawns = []
            for grp in t[2:n]:
                g2 = grp.split(",")
                if g2 and g2[0]:
                    spawns.append((int(g2[0]), (len(g2) - 2) // 2))
            return {"id": oid, "name": e.get("name"), "instance": inst, "spawns": spawns}
    return None


def quest(data, qid):
    e = data.get("quest", {}).get(qid)
    if not e or "rec" not in e:
        return None
    t = e["rec"].split(";") + [""] * 16
    objs = []
    for f in t[15:]:
        if f[:1] in "kioes" and f[:1] and re.match(r"^.[^,]*,[^,]*,", f):
            m = re.match(r"^(.)([^,]*),([^,]*),(.*)$", f)
            objs.append({"type": m.group(1), "id": m.group(2) and int(m.group(2)) or None,
                         "count": m.group(3) and int(m.group(3)) or None, "text": unesc(m.group(4))})
    return {"id": qid, "title": e.get("name"), "level": t[0] and int(t[0]) or None, "minLevel": t[1] and int(t[1]) or None,
            "faction": t[2] or None, "zone": t[5] and int(t[5]) or None,
            "start": {"npc": nums(t[6]), "object": nums(t[7]), "item": nums(t[8])},
            "end": {"npc": nums(t[9]), "object": nums(t[10])},
            "pre": nums(t[11]), "preAny": nums(t[14]), "objectives": objs}


def instance(data, key):
    e = data.get("instance", {}).get(key)
    if not e or "rec" not in e:
        return None
    t = e["rec"].split(";")
    return {"key": key, "name": e.get("name"), "kind": unesc(t[0]), "map": t[3] and int(t[3]) or None,
            "areaId": t[2] and int(t[2]) or None}
