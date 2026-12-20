"""Write a copy of an ARM64X kernel32.dll whose on-disk export table gives x64 addresses for LoadLibraryA / W.

EA's Activation64.dll reads kernel32.dll from system32, adds LoadLibraryW's export address to kernel32's base, and
starts a thread there in the game. The file holds the native ARM64 export table; the x64 one only exists once Wine
applies the DLL's ARM64X fixups in an x64 process. So the thread would start on arm64 code and crash the game.

Usage: python3 -I kernel32-exports.py FROM TO
"""
import struct
import sys

NAMES = ("LoadLibraryA", "LoadLibraryW")
data = bytearray(open(sys.argv[1], "rb").read())


def u16(b, o):
    return struct.unpack_from("<H", b, o)[0]


def u32(b, o):
    return struct.unpack_from("<I", b, o)[0]


pe = u32(data, 0x3C)
opt = pe + 24
first = opt + u16(data, pe + 20)
sections = [struct.unpack_from("<8sIIII", data, first + 40 * i) for i in range(u16(data, pe + 6))]


def offset(rva):
    for _, _, va, raw_size, raw in sections:
        if va <= rva < va + raw_size:
            return raw + rva - va
    sys.exit(f"no file data at RVA {rva:#x}")


def exports(image):
    """{name: (RVA of its entry in the address table, RVA it exports)} for NAMES, from a mapped image."""
    table = struct.unpack_from("<IIHHIIIIIII", image, u32(image, opt + 112))
    found = {}
    for i in range(table[7]):
        name = u32(image, table[9] + 4 * i)
        name = bytes(image[name : image.index(b"\0", name)]).decode()
        if name in NAMES:
            entry = table[8] + 4 * u16(image, table[10] + 2 * i)
            found[name] = (entry, u32(image, entry))
    return found


# Map the file as the loader would.
image = bytearray(u32(data, opt + 56))
headers = u32(data, opt + 60)
image[:headers] = data[:headers]
for _, size, va, raw_size, raw in sections:
    n = min(raw_size, size or raw_size)
    image[va : va + n] = data[raw : raw + n]
native = exports(image)

# Apply the ARM64X fixups (dynamic relocation symbol 6), which turn the native view into the x64 one.
load_config = u32(image, opt + 112 + 8 * 10)
section = u16(image, load_config + 228)
if not section:
    sys.exit("not an ARM64X DLL (no dynamic relocations)")
p = sections[section - 1][2] + u32(image, load_config + 224)
end = p + 8 + u32(image, p + 4)
p += 8
while p < end:
    symbol, size = struct.unpack_from("<QI", image, p)
    p += 12
    stop = p + size
    while symbol == 6 and p < stop:
        page, block = struct.unpack_from("<II", image, p)
        r = p + 8
        while r < p + block:
            fixup = u16(image, r)
            r += 2
            if not fixup:
                continue
            at, kind, arg = page + (fixup & 0xFFF), (fixup >> 12) & 3, fixup >> 14
            if kind == 0:  # zero
                image[at : at + (1 << arg)] = bytes(1 << arg)
            elif kind == 1:  # value
                image[at : at + (1 << arg)] = image[r : r + (1 << arg)]
                r += 1 << arg
            elif kind == 2:  # delta
                delta = u16(image, r) * (8 if arg & 2 else 4) * (-1 if arg & 1 else 1)
                r += 2
                struct.pack_into("<I", image, at, (u32(image, at) + delta) & 0xFFFFFFFF)
        p += block
    p = stop
x64 = exports(image)

if set(native) != set(NAMES) or set(x64) != set(NAMES):
    sys.exit("LoadLibraryA / W aren't exported")
for name in NAMES:
    struct.pack_into("<I", data, offset(native[name][0]), x64[name][1])
    print(f"     {name}: {native[name][1]:#x} -> {x64[name][1]:#x}")
open(sys.argv[2], "wb").write(data)
