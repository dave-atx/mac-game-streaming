"""Write the largest icon image in a Windows executable's resources to OUT, as a PNG when the exe stores one,
otherwise as a one-image .ico (sips reads both).

usage: python3 -I exeicon.py EXE OUT
Prints the format written ("png" or "ico"); exits 1 if the exe has no icon."""
import struct
import sys

RT_ICON, RT_GROUP_ICON = 3, 14


def main(exe, out):
    data = open(exe, "rb").read()
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    nsec, optsz = struct.unpack_from("<H", data, pe + 6)[0], struct.unpack_from("<H", data, pe + 20)[0]
    opt = pe + 24
    pe32plus = struct.unpack_from("<H", data, opt)[0] == 0x20B
    rsrc_rva = struct.unpack_from("<I", data, opt + (112 if pe32plus else 96) + 2 * 8)[0]
    sections = []
    for i in range(nsec):
        vsize, va, rawsize, raw = struct.unpack_from("<IIII", data, opt + optsz + i * 40 + 8)
        sections.append((va, max(vsize, rawsize), raw))

    def offset(rva):
        for va, size, raw in sections:
            if va <= rva < va + size:
                return rva - va + raw
        raise ValueError(f"RVA {rva:#x} is in no section")

    base = offset(rsrc_rva)

    def entries(d):  # (id, offset-with-subdir-flag) of a resource directory
        named, ids = struct.unpack_from("<HH", data, base + d + 12)
        return [struct.unpack_from("<II", data, base + d + 16 + i * 8) for i in range(named + ids)]

    def first_leaf(target):  # descend through name / language levels to the first data entry
        while target & 0x80000000:
            target = entries(target & 0x7FFFFFFF)[0][1]
        rva, size = struct.unpack_from("<II", data, base + target)
        return data[offset(rva):offset(rva) + size]

    types = dict(entries(0))
    if RT_ICON not in types or RT_GROUP_ICON not in types:
        return 1
    icons = {name: first_leaf(t) for name, t in entries(types[RT_ICON] & 0x7FFFFFFF)}
    best = None
    for _, target in entries(types[RT_GROUP_ICON] & 0x7FFFFFFF):
        group = first_leaf(target)
        for i in range(struct.unpack_from("<H", group, 4)[0]):
            w, h, colors, _, planes, bpp, _, icon_id = struct.unpack_from("<BBBBHHIH", group, 6 + i * 14)
            blob = icons.get(icon_id)
            key = (w or 256, bpp)
            if blob and (best is None or key > best[0]):
                best = (key, blob, (w, h, colors, planes, bpp))
    if best is None:
        return 1
    _, blob, (w, h, colors, planes, bpp) = best
    if blob.startswith(b"\x89PNG\r\n\x1a\n"):
        fmt = "png"
    else:  # a bare DIB: give it an .ico header
        fmt = "ico"
        blob = struct.pack("<HHHBBBBHHII", 0, 1, 1, w, h, colors, 0, planes, bpp, len(blob), 22) + blob
    open(out, "wb").write(blob)
    print(fmt)
    return 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:3]))
