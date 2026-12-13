"""Minimal WDC5 (DB2) reader with WoWDBDefs layout matching.

Format reference: https://wowdev.wiki/DB2 (WDC3/WDC4/WDC5 sections), WoWDBDefs (column names by layout hash).
Reads every row of every unencrypted section into dicts keyed by DBD column name.
"""
import struct
import re


def _bits(data, bit_off, nbits):
    byte = bit_off >> 3
    shift = bit_off & 7
    nbytes = (shift + nbits + 7) >> 3
    v = int.from_bytes(data[byte:byte + nbytes], "little")
    return (v >> shift) & ((1 << nbits) - 1)


def parse_dbd(path, layout_hash):
    """Return list of (name, is_noninline_id, is_relation, array_len, is_string, size_bits, signed) for the layout."""
    txt = open(path, encoding="utf-8").read()
    head, _, rest = txt.partition("\n\n")
    types = {}
    for line in head.splitlines()[1:]:
        m = re.match(r"(\w+)(<[^>]*>)?\s+(\w+)\??", line.strip())
        if m:
            types[m.group(3)] = m.group(1)
    want = "%08X" % layout_hash
    for block in rest.split("\n\n"):
        lines = [l for l in block.strip().splitlines() if l.strip()]
        if not any(l.startswith("LAYOUT") and want in l.upper() for l in lines):
            continue
        cols = []
        for l in lines:
            if l.startswith(("LAYOUT", "BUILD", "COMMENT")):
                continue
            m = re.match(r"(\$[^$]*\$)?(\w+)(<(u?)(\d+)>)?(\[(\d+)\])?", l.strip())
            ann = m.group(1) or ""
            name = m.group(2)
            cols.append(dict(name=name, noninline="noninline" in ann, relation="relation" in ann,
                             arr=int(m.group(7)) if m.group(7) else 1,
                             string=types.get(name) in ("string", "locstring"),
                             signed=m.group(4) != "u" if m.group(5) else True,
                             fl=types.get(name) == "float",
                             bits=int(m.group(5)) if m.group(5) else None))
        return cols
    raise ValueError("layout %s not in %s" % (want, path))


def read(path, dbd_path):
    d = open(path, "rb").read()
    assert d[:4] == b"WDC5", d[:4]
    o = 4 + 4 + 128
    (rec_count, field_count, rec_size, st_size, table_hash, layout_hash, min_id, max_id, locale) = struct.unpack_from("<9I", d, o)
    o += 36
    flags, id_index = struct.unpack_from("<HH", d, o); o += 4
    (total_fields, bp_off, lookup_cols, fsi_size, common_size, pallet_size, section_count) = struct.unpack_from("<7I", d, o)
    o += 28
    sections = []
    for _ in range(section_count):
        s = struct.unpack_from("<Q8I", d, o); o += 40
        sections.append(dict(tact=s[0], off=s[1], n=s[2], st=s[3], end=s[4], idl=s[5], rel=s[6], omc=s[7], copy=s[8]))
    fields = []
    for _ in range(field_count):
        size, pos = struct.unpack_from("<hH", d, o); o += 4
        fields.append((size, pos))
    fsi = []
    for _ in range(fsi_size // 24):
        fsi.append(struct.unpack_from("<HHIIIII", d, o)); o += 24
    pallet_base = o
    pallet_offs = []
    po = 0
    for f in fsi:
        pallet_offs.append(po)
        if f[3] in (3, 4):
            po += f[2]
    o += pallet_size
    common = []
    co = o
    for f in fsi:
        m = {}
        if f[3] == 2:
            for k in range(f[2] // 8):
                i, v = struct.unpack_from("<II", d, co + 8 * k)
                m[i] = v
            co += f[2]
        common.append(m)
    o += common_size
    cols = parse_dbd(dbd_path, layout_hash)
    inline = [c for c in cols if not c["noninline"] and not c["relation"]]
    noninline_id = any(c["noninline"] and c["name"] == "ID" for c in cols)
    rel_col = next((c["name"] for c in cols if c["relation"]), None)
    assert len(inline) == len(fsi), (path, len(inline), len(fsi))
    # string blob: records + strings of all sections are contiguous in file order
    rows = []
    st_all = b"".join(d[sec["off"] + sec["n"] * rec_size: sec["off"] + sec["n"] * rec_size + sec["st"]] for sec in sections)
    total_n = sum(sec["n"] for sec in sections)
    gstart = 0
    for sec in sections:
        sec_g0 = gstart
        gstart += sec["n"]
        if sec["n"] == 0:
            continue
        base = sec["off"]
        recs = d[base: base + sec["n"] * rec_size]
        if sec["tact"] and not any(recs[:64]):
            continue  # encrypted section without key: zero filled
        p = base + sec["n"] * rec_size + sec["st"]
        ids = list(struct.unpack_from("<%dI" % (sec["idl"] // 4), d, p)); p += sec["idl"]
        copies = [struct.unpack_from("<II", d, p + 8 * k) for k in range(sec["copy"])]; p += 8 * sec["copy"]
        p += 6 * sec["omc"]
        rel = {}
        if sec["rel"]:
            nrel = struct.unpack_from("<I", d, p)[0]
            for k in range(nrel):
                fid, ri = struct.unpack_from("<II", d, p + 12 + 8 * k)
                rel[ri] = fid
        sec_rows = []
        for r in range(sec["n"]):
            ro = base + r * rec_size
            row = {}
            for fi, (c, f) in enumerate(zip(inline, fsi)):
                boff, bsize, add, stype, v1, v2, v3 = f
                if stype == 0:
                    n = c["arr"]
                    each = bsize // n
                    vals = []
                    for k in range(n):
                        bo = (ro - base) * 8 + boff + k * each
                        v = _bits(recs, bo, each)
                        if c["string"]:
                            so = (sec_g0 + r) * rec_size + (boff + k * each) // 8 + v - total_n * rec_size
                            if v and 0 <= so < len(st_all):
                                e = st_all.index(b"\0", so)
                                v = st_all[so:e].decode("utf-8", "replace")
                            else:
                                v = ""
                        elif c["fl"]:
                            v = struct.unpack("<f", struct.pack("<I", v & 0xffffffff))[0]
                        elif c["signed"] and each in (8, 16, 32, 64) and v >> (each - 1):
                            v -= 1 << each
                        vals.append(v)
                    row[c["name"]] = vals if n > 1 else vals[0]
                elif stype in (1, 5):
                    v = _bits(recs, (ro - base) * 8 + boff, bsize)
                    if stype == 5 and v >> (bsize - 1):
                        v -= 1 << bsize
                    row[c["name"]] = v
                elif stype == 2:
                    row[c["name"]] = ("common", v1)
                elif stype in (3, 4):
                    idx = _bits(recs, (ro - base) * 8 + boff, bsize)
                    pb = pallet_base + pallet_offs[fi]
                    if stype == 3:
                        v = struct.unpack_from("<I", d, pb + idx * 4)[0]
                        if c["fl"]:
                            v = struct.unpack("<f", struct.pack("<I", v))[0]
                        elif c["signed"] and v >> 31:
                            v -= 1 << 32
                        row[c["name"]] = v
                    else:
                        n = v3
                        vs = list(struct.unpack_from("<%dI" % n, d, pb + idx * 4 * n))
                        row[c["name"]] = vs
            rid = ids[r] if ids else row.get(inline[id_index]["name"]) if id_index < len(inline) else None
            row["ID"] = rid if noninline_id or "ID" not in row else row["ID"]
            if rel_col and r in rel:
                row[rel_col] = rel[r]
            sec_rows.append(row)
        # resolve common data
        for row in sec_rows:
            for fi, c in enumerate(inline):
                v = row.get(c["name"])
                if isinstance(v, tuple) and v[0] == "common":
                    row[c["name"]] = common[fi].get(row["ID"], v[1])
        byid = {row["ID"]: row for row in sec_rows}
        for new, old in copies:
            if old in byid:
                nr = dict(byid[old]); nr["ID"] = new; sec_rows.append(nr)
        rows.extend(sec_rows)
    return rows


def read_offsetmap_strings(path):
    """For offset-map tables whose inline fields are all strings (Spell): {id: [str, ...]}."""
    d = open(path, "rb").read()
    o = 136
    rec_count, field_count = struct.unpack_from("<2I", d, o)[:2]
    section_count = struct.unpack_from("<7I", d, o + 40)[6]
    o2 = o + 40 + 28
    out = {}
    for i in range(section_count):
        tact, off, n, st, end, idl, rel, omc, copy = struct.unpack_from("<Q8I", d, o2 + 40 * i)
        if n == 0:
            continue
        p = end
        ids = struct.unpack_from("<%dI" % (idl // 4), d, p); p += idl
        p += 8 * copy
        om = [struct.unpack_from("<IH", d, p + 6 * k) for k in range(omc)]
        for k, (ro, sz) in enumerate(om):
            rec = d[ro:ro + sz]
            if not rec.strip(b"\0"):
                continue
            parts = rec.split(b"\0")[:field_count]
            out[ids[k]] = [x.decode("utf-8", "replace") for x in parts]
    return out


def read_offsetmap(path, dbd_path):
    """Offset-map tables with mixed fields (ItemSparse): walk each record field by field.
    Field widths from the header (32 - size), arrays and strings from the DBD layout. {id: row}."""
    d = open(path, "rb").read()
    o = 4 + 4 + 128
    (rec_count, field_count, rec_size, st_size, table_hash, layout_hash, min_id, max_id, locale) = struct.unpack_from("<9I", d, o)
    o += 36 + 4
    section_count = struct.unpack_from("<7I", d, o)[6]
    o += 28
    secs = [struct.unpack_from("<Q8I", d, o + 40 * i) for i in range(section_count)]
    o += 40 * section_count
    fields = [struct.unpack_from("<hH", d, o + 4 * i) for i in range(field_count)]
    cols = [c for c in parse_dbd(dbd_path, layout_hash) if not c["noninline"] and not c["relation"]]
    assert len(cols) == field_count, (len(cols), field_count)
    out = {}
    for tact, off, n, st, end, idl, rel, omc, copy in secs:
        if n == 0:
            continue
        p = end
        ids = struct.unpack_from("<%dI" % (idl // 4), d, p); p += idl
        copies = [struct.unpack_from("<II", d, p + 8 * k) for k in range(copy)]; p += 8 * copy
        om = [struct.unpack_from("<IH", d, p + 6 * k) for k in range(omc)]
        for k, (ro, sz) in enumerate(om):
            if sz == 0:
                continue
            rec = d[ro:ro + sz]
            if not rec.strip(b"\0"):
                continue
            q = 0
            row = {}
            for c, (size, pos) in zip(cols, fields):
                nb = (32 - size) // 8
                vals = []
                for _ in range(c["arr"]):
                    if c["string"]:
                        e = rec.index(b"\0", q)
                        vals.append(rec[q:e].decode("utf-8", "replace")); q = e + 1
                    else:
                        v = int.from_bytes(rec[q:q + nb], "little"); q += nb
                        if c["fl"] and nb == 4:
                            v = struct.unpack("<f", struct.pack("<I", v))[0]
                        elif c["signed"] and nb and v >> (nb * 8 - 1):
                            v -= 1 << (nb * 8)
                        vals.append(v)
                row[c["name"]] = vals if c["arr"] > 1 else vals[0]
            row["ID"] = ids[k]
            out[ids[k]] = row
        for new, old in copies:
            if old in out:
                r = dict(out[old]); r["ID"] = new; out[new] = r
    return out
