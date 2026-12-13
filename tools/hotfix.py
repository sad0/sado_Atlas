"""Rows of the live client hotfix cache (Cache/ADB/enUS/DBCache.bin, XFTH) decoded with a DB2 layout.

Each hotfix row is the record serialized field by field at its DBD width (strings inline, null terminated),
without the ID. Widths come from the DB2 header of the same table (32 - size bits), arrays and strings from
the WoWDBDefs layout. Usage: rows(dbcache, db2_path, dbd_path) -> {id: row}. Validate against the DB2.
"""
import struct
import wdc5


def table_info(db2_path, dbd_path):
    d = open(db2_path, "rb").read(4 + 4 + 128 + 36 + 4 + 28)
    o = 4 + 4 + 128
    (rec_count, field_count, rec_size, st_size, table_hash, layout_hash, min_id, max_id, locale) = struct.unpack_from("<9I", d, o)
    full = open(db2_path, "rb").read()
    o2 = o + 36 + 4
    section_count = struct.unpack_from("<7I", full, o2)[6]
    o3 = o2 + 28 + 40 * section_count
    fields = [struct.unpack_from("<hH", full, o3 + 4 * i) for i in range(field_count)]
    cols = wdc5.parse_dbd(dbd_path, layout_hash)
    return table_hash, fields, cols


def raw(dbcache_path, table_hash):
    d = open(dbcache_path, "rb").read()
    out = {}
    o = 0
    while True:
        o = d.find(b"XFTH", o)
        if o < 0 or o + 32 > len(d):
            break
        reg, push, uniq, th, rid, size = struct.unpack_from("<6I", d, o + 4)
        if th == table_hash:
            out[rid] = (d[o + 28], d[o + 32:o + 32 + size])
        o += 4
    return out


def decode(blob, fields, cols):
    inline = [c for c in cols if not c["noninline"] and not c["relation"]]
    rel = [c for c in cols if c["relation"]]
    q = 0
    row = {}
    for c, (size, pos) in zip(inline, fields):
        # width: the DB2 header (32 - size bits); bit-packed tables give 0 there, then the DBD layout (<8> ... <64>)
        nb = ((32 - size) if 32 - size > 0 else (c.get("bits") or 32)) // 8
        vals = []
        for _ in range(c["arr"]):
            if c["string"]:
                e = blob.index(b"\0", q)
                vals.append(blob[q:e].decode("utf-8", "replace")); q = e + 1
            else:
                v = int.from_bytes(blob[q:q + nb], "little"); q += nb
                if c["fl"] and nb == 4:
                    v = struct.unpack("<f", struct.pack("<I", v))[0]
                elif c["signed"] and nb and v >> (nb * 8 - 1):
                    v -= 1 << (nb * 8)
                vals.append(v)
        row[c["name"]] = vals if c["arr"] > 1 else vals[0]
    for c in rel:                      # relation (parent) field: serialized after the record
        if q + 4 <= len(blob):
            row[c["name"]] = struct.unpack_from("<I", blob, q)[0]; q += 4
    row["_left"] = len(blob) - q
    return row


def rows(dbcache_path, db2_path, dbd_path):
    th, fields, cols = table_info(db2_path, dbd_path)
    out = {}
    for rid, (status, blob) in raw(dbcache_path, th).items():
        if status != 1 or not blob:
            out[rid] = None          # deleted / invalid
            continue
        try:
            r = decode(blob, fields, cols)
        except ValueError:
            continue
        r["ID"] = rid
        out[rid] = r
    return out
