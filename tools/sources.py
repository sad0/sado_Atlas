"""Item origins for the sado_Atlas tooltip -> tools/src/sources.json.

    python3 -I tools/sources.py <Polestar_Codex dir>

Facts come from the Polestar_Codex data pack (read here at build time only: the addon never loads Polestar,
the author 2026-12-11), plus tools/src/sources_web.json for what the pack lacks (new raids, a few "nosource" items).
Ranking without the player's position (Polestar ranks by travel + effort, Lookup/Sources.lua): quests, recipes,
vendors first, then objects and drops by chance. An item with a world-drop source shows only "World drop" (the author).
"""
import collections
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import codex  # noqa: E402

ORDER = {"quest": 1, "combine": 1, "summon": 1, "craft": 2, "vendor": 3, "gift": 4, "rep": 5, "object": 6,
         "drop": 7, "container": 8, "pvp": 9}


def main(pack):
    d = codex.load(pack)
    zones = {k: v["name"] for k, v in d.get("zone", {}).items()}
    insts = {k: v["name"] for k, v in d.get("instance", {}).items()}
    insts.update({"hyjal-summit": "Hyjal Summit", "the-barrow-deeps": "The Barrow Deeps"})
    factions = {k: v["name"] for k, v in d.get("faction", {}).items()}
    profs = {k: v["name"] for k, v in d.get("profession", {}).items()}
    web = json.load(open(os.path.join(HERE, "src", "sources_web.json")))
    items = json.load(open(os.path.join(HERE, "src", "items.json")))

    def npc_place(nid):
        n = codex.npc(d, nid) if nid else None
        if not n:
            return None, None
        if n.get("instance"):
            return n["name"], insts.get(n["instance"], n["instance"])
        cnt = collections.Counter()
        for m, k in n["spawns"]:
            cnt[m] += k
        for m, _ in cnt.most_common():
            if m in zones:
                return n["name"], zones[m]
        return n["name"], None

    def npc_side(nid):
        n = codex.npc(d, nid) if nid else None
        return n and n.get("faction") in ("A", "H") and n["faction"] or None

    def obj_place(oid, inst=None):
        o = codex.obj(d, oid)
        if not o:
            return None, None
        if inst or o.get("instance"):
            return o["name"], insts.get(inst or o["instance"])
        cnt = collections.Counter()
        for m, k in o["spawns"]:
            cnt[m] += k
        for m, _ in cnt.most_common():
            if m in zones:
                return o["name"], zones[m]
        return o["name"], None

    def chain(qid):
        """quest ids from the first prerequisite to qid (first of pre, else of preAny)."""
        out, seen, cur = [], set(), qid
        while cur and cur not in seen:
            seen.add(cur)
            q = codex.quest(d, cur)
            if not q:
                break
            out.append({"id": cur, "title": q["title"]})
            pre = [p for p in (q["pre"] or q["preAny"]) if p]
            cur = pre[0] if pre else None
        return list(reversed(out))

    def quest_entry(qid, choice=False, web_src=None):
        q = codex.quest(d, qid)
        if not q:
            return None
        e = {"type": "quest", "id": qid, "title": q["title"], "zone": zones.get(q["zone"])}
        if q["faction"] in ("A", "H"):
            e["side"] = q["faction"]
        if q["start"]["npc"]:
            e["giver"], z = npc_place(q["start"]["npc"][0])
            e["zone"] = e["zone"] or z
        elif q["start"]["item"]:
            e["startItem"] = q["start"]["item"][0]
            e["startItemName"] = (codex.item(d, q["start"]["item"][0]) or {}).get("name")
        elif q["start"]["object"]:
            e["giver"], z = obj_place(q["start"]["object"][0])
            e["zone"] = e["zone"] or z
        c = chain(qid)
        if len(c) > 1:
            e["chain"] = c
        if choice:
            e["choice"] = True
        if web_src:
            e["web"] = True
        return e

    def drop_entry(src):
        name, zone = npc_place(src.get("npc"))
        if src.get("instance"):
            zone = insts.get(src["instance"], zone)
        e = {"type": "drop", "npc": name, "zone": zone}
        if src.get("chance"):
            e["chance"] = src["chance"]
        return e

    out, stats = {}, collections.Counter()
    for it in items:
        iid = it["id"]
        entries, world = [], None
        rec = codex.item(d, iid)
        srcs = list(rec["sources"]) if rec else []
        reps = {s.get("npc"): s for s in srcs if s["type"] == "rep"}
        for s in srcs:
            t = s["type"]
            if t == "world":
                world = {"type": "world", "lo": s.get("minLevel"), "hi": s.get("maxLevel")}
            elif t == "drop":
                entries.append(drop_entry(s))
            elif t == "quest":
                e = quest_entry(s["quest"], s.get("choice"))
                if e:
                    entries.append(e)
            elif t == "vendor":
                name, zone = npc_place(s.get("npc"))
                e = {"type": "vendor", "npc": name, "zone": zone}
                side = npc_side(s.get("npc"))
                if side:
                    e["side"] = side
                if s.get("cost"):
                    e["cost"] = s["cost"]
                if s.get("limited"):
                    e["limited"] = True
                r = reps.get(s.get("npc"))
                f, st = (r["faction"], r.get("standing")) if r and r.get("faction") else (rec["repFaction"], rec["repStanding"])
                if f:
                    e["rep"], e["standing"] = factions.get(f, str(f)), st
                entries.append(e)
            elif t == "rep":
                if s.get("npc") in {x.get("npc") for x in srcs if x["type"] == "vendor"}:
                    continue
                if s.get("faction"):
                    name, zone = npc_place(s.get("npc"))
                    entries.append({"type": "rep", "rep": factions.get(s["faction"], str(s["faction"])),
                                    "standing": s.get("standing"), "npc": name, "zone": zone})
            elif t == "craft":
                entries.append({"type": "craft", "prof": profs.get(s.get("skillLine")), "skill": s.get("skill"),
                                "spell": s.get("spell")})
            elif t == "object":
                name, zone = obj_place(s["object"], s.get("instance"))
                e = {"type": "object", "name": name, "zone": zone}
                if s.get("chance"):
                    e["chance"] = s["chance"]
                entries.append(e)
            elif t == "container":
                e = {"type": "container", "item": s.get("item"), "name": (codex.item(d, s.get("item")) or {}).get("name")}
                if s.get("chance"):
                    e["chance"] = s["chance"]
                entries.append(e)
            elif t == "gift":
                name, zone = npc_place(s.get("npc"))
                entries.append({"type": "gift", "npc": name, "zone": zone})
            elif t == "pvp":
                name, zone = npc_place(s.get("npc"))
                entries.append({"type": "pvp", "rank": s.get("rank"), "npc": name, "zone": zone})
        for w in web.get(str(iid), []):
            t = w["type"]
            if t == "drop":
                e = {"type": "drop", "npc": w["name"], "zone": insts.get(w["instance"]), "web": True}
                if w.get("chance"):
                    e["chance"] = w["chance"]
                entries.append(e)
            elif t == "quest":
                e = quest_entry(w["quest"], web_src=True)
                if e:
                    entries.append(e)
            elif t == "combine":
                parts = []
                for p in w["parts"]:
                    pr = codex.item(d, p)
                    dr = [s for s in pr["sources"] if s["type"] == "drop"] if pr else []
                    pe = {"item": p, "name": pr and pr["name"]}
                    if dr:
                        pe.update({k: v for k, v in drop_entry(dr[0]).items() if k != "type"})
                    parts.append(pe)
                entries.append({"type": "combine", "parts": parts, "web": True})
            elif t == "summon":
                pr = codex.item(d, w["item"])
                e = {"type": "summon", "item": w["item"], "name": pr and pr["name"], "web": True}
                q = [s for s in pr["sources"] if s["type"] == "quest"] if pr else []
                if q:
                    e["quest"] = quest_entry(q[0]["quest"])
                entries.append(e)
        if world:
            out[iid] = {"n": 1, "list": [world]}
            stats["world"] += 1
            continue
        # drop duplicates (same type + name + zone), keep the best chance
        best = {}
        for e in entries:
            k = (e["type"], e.get("id") or e.get("npc") or e.get("name") or e.get("prof"), e.get("zone"), e.get("side"))
            if k not in best or (e.get("chance") or 0) > (best[k].get("chance") or 0):
                best[k] = e
        entries = sorted(best.values(), key=lambda e: (ORDER.get(e["type"], 10), -(e.get("chance") or 0),
                                                      e.get("npc") or e.get("name") or e.get("title") or ""))
        if not entries:
            stats["none"] += 1
            continue
        stats["with"] += 1
        out[iid] = {"n": len(entries), "list": entries}
        if rec and rec.get("status") == "retired":
            out[iid]["retired"] = True
    json.dump(out, open(os.path.join(HERE, "src", "sources.json"), "w"), indent=1, ensure_ascii=False)
    print(dict(stats), "items", len(items))
    return out


if __name__ == "__main__":
    main(sys.argv[1])
