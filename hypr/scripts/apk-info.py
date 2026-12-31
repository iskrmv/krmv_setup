#!/usr/bin/env python3
# apk-info.py FILE.apk [ICON_OUT]  - reads the name, the package and the icon of an Android app (used by android.sh).
# Prints one JSON line: {"pkg": "org.example", "name": "Example", "abis": ["arm64-v8a"], "icon": true}
# Needs nothing but Python: the two binary formats inside an apk (AndroidManifest.xml and resources.arsc) are read here.
import json
import re
import struct
import sys
import zipfile

LIMIT = 64 * 1024 * 1024                       # never unpack more than this from one entry of a file somebody sent


def u16(b, o):
    return struct.unpack_from("<H", b, o)[0]


def u32(b, o):
    return struct.unpack_from("<I", b, o)[0]


def string_pool(b, o):
    count, flags, start = u32(b, o + 8), u32(b, o + 16), o + u32(b, o + 20)
    out = []
    for i in range(count):
        p = start + u32(b, o + u16(b, o + 2) + 4 * i)
        if flags & 0x100:                      # UTF-8: two lengths of 1 or 2 bytes each
            p += 2 if b[p] & 0x80 else 1
            n = b[p]
            p += 1
            if n & 0x80:
                n = ((n & 0x7F) << 8) | b[p]
                p += 1
            out.append(b[p:p + n].decode("utf-8", "replace"))
        else:
            n = u16(b, p)
            p += 2
            if n & 0x8000:
                n = ((n & 0x7FFF) << 16) | u16(b, p)
                p += 2
            out.append(b[p:p + 2 * n].decode("utf-16-le", "replace"))
    return out


def xml_tags(b):
    """The start tags of a binary xml: (tag, {attribute: (type, value)}). Attributes also under their resource id."""
    strings, ids, o = [], [], u16(b, 2)
    while o + 8 <= len(b):
        kind, size = u16(b, o), u32(b, o + 4)
        if size < 8:
            return
        if kind == 0x0001:
            strings = string_pool(b, o)
        elif kind == 0x0180:
            ids = [u32(b, o + 8 + 4 * i) for i in range((size - 8) // 4)]
        elif kind == 0x0102:
            e = o + u16(b, o + 2)
            attrs = {}
            for i in range(u16(b, e + 12)):
                a = e + u16(b, e + 8) + i * u16(b, e + 10)
                name, typ, data = u32(b, a + 4), b[a + 15], u32(b, a + 16)
                value = strings[data] if typ == 3 and data < len(strings) else data
                attrs[strings[name]] = (typ, value)
                if name < len(ids):
                    attrs[ids[name]] = (typ, value)
            yield strings[u32(b, e + 4)], attrs
        o += size


class Resources:
    def __init__(self, b):
        self.b, self.strings, self.types = b, [], {}
        o = u16(b, 2)
        while o + 8 <= len(b):
            kind, size = u16(b, o), u32(b, o + 4)
            if size < 8:
                break
            if kind == 0x0001:
                self.strings = string_pool(b, o)
            elif kind == 0x0200:
                pkg, p = u32(b, o + 8), o + u16(b, o + 2)
                while p + 8 <= o + size:
                    k, s = u16(b, p), u32(b, p + 4)
                    if s < 8:
                        break
                    if k == 0x0201:
                        self.types.setdefault((pkg, b[p + 8]), []).append(p)
                    p += s
            o += size

    def values(self, rid):
        """All values of a resource: (language, density, type, data)"""
        b, entry = self.b, rid & 0xFFFF
        for p in self.types.get((rid >> 24, (rid >> 16) & 0xFF), []):
            head, flags, count, start = u16(b, p + 2), b[p + 9], u32(b, p + 12), p + u32(b, p + 16)
            lang, density = b[p + 28:p + 30], u16(b, p + 34)
            off = None
            if flags & 1:                      # sparse: pairs of index and offset
                for i in range(count):
                    if u16(b, p + head + 4 * i) == entry:
                        off = u16(b, p + head + 4 * i + 2) * 4
            elif entry < count:
                if flags & 2:
                    off = u16(b, p + head + 2 * entry)
                    off = None if off == 0xFFFF else off * 4
                else:
                    off = u32(b, p + head + 4 * entry)
                    off = None if off == 0xFFFFFFFF else off
            if off is None:
                continue
            e = start + off
            eflags = u16(b, e + 2)
            if eflags & 8:                     # compact entry
                yield lang, density, eflags >> 8, u32(b, e + 4)
            elif not eflags & 1:
                v = e + u16(b, e)
                yield lang, density, b[v + 3], u32(b, v + 4)

    def text(self, rid, depth=0):
        found = sorted(self.values(rid), key=lambda v: (v[0] != b"\0\0", v[0] != b"en"))
        for _, _, typ, data in found:
            if typ == 3 and data < len(self.strings):
                return self.strings[data]
            if typ == 1 and depth < 5:
                return self.text(data, depth + 1)
        return ""

    def files(self, rid, depth=0):
        """The files of a drawable, the sharpest first."""
        out = []
        for _, density, typ, data in self.values(rid):
            if typ == 3 and data < len(self.strings):
                out.append((0 if density >= 0xFFFE else density, self.strings[data]))
            elif typ == 1 and depth < 5:
                out += [(density, f) for f in self.files(data, depth + 1)]
        return [f for _, f in sorted(out, reverse=True)] if depth == 0 else [f for _, f in out]


def main():
    z = zipfile.ZipFile(sys.argv[1])
    names = set(z.namelist())

    def read(name):
        return b"" if name not in names or z.getinfo(name).file_size > LIMIT else z.read(name)

    pkg, name, icon = "", "", None
    res = None
    try:
        res = Resources(read("resources.arsc"))
    except (struct.error, IndexError):
        pass
    for tag, a in xml_tags(read("AndroidManifest.xml")):
        if tag == "manifest":
            pkg = str(a.get("package", (3, ""))[1])
        elif tag == "application":
            typ, v = a.get(0x01010001, a.get("label", (0, "")))
            name = v if typ == 3 else (res.text(v) if typ == 1 and res else "")
            typ, v = a.get(0x01010002, a.get("icon", (0, 0)))
            icon = v if typ == 1 else None
            break
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+", pkg):
        raise ValueError("no package name")

    picture = b""
    if len(sys.argv) > 2 and icon and res:
        files = res.files(icon)
        raster = [f for f in files if f.lower().endswith((".png", ".webp"))]
        if not raster:                         # an icon in layers: the front layer alone is still recognisable
            for f in files:
                for tag, a in xml_tags(read(f)):
                    ref = a.get(0x01010199, a.get("drawable", (0, 0)))
                    if tag == "foreground" and ref[0] == 1:
                        raster = [g for g in res.files(ref[1]) if g.lower().endswith((".png", ".webp"))]
                if raster:
                    break
        picture = next((p for p in map(read, raster) if p), b"")
        if picture:
            with open(sys.argv[2], "wb") as f:
                f.write(picture)

    abis = sorted({n.split("/")[1] for n in names if n.startswith("lib/") and n.count("/") == 2})
    name = str(name).replace("\u00ad", "")      # an invisible hyphen
    name = " ".join(re.sub(r"[\x00-\x1f\x7f]", " ", name).split())[:60]
    print(json.dumps({"pkg": pkg, "name": name or pkg, "abis": abis, "icon": bool(picture)}))


try:
    main()
except Exception as e:                         # not an apk, or a broken one
    print(e, file=sys.stderr)
    sys.exit(1)
