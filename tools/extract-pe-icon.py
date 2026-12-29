#!/usr/bin/env python3
"""Extract the biggest embedded icon from a Windows PE (.exe/.dll) into a .ico/.png file.

Usage: extract-pe-icon.py <file.exe> <output.{ico,png}>

Pure stdlib. Works on HoYoPlay's HYP.exe / launcher.exe and most other PE files.
"""
import struct
import sys


def u16(b, o):
    return struct.unpack_from("<H", b, o)[0]


def u32(b, o):
    return struct.unpack_from("<I", b, o)[0]


SECTIONS = []


def rva_to_off(rva):
    for va, vsize, raw_ptr in SECTIONS:
        if va <= rva < va + max(vsize, 1):
            return raw_ptr + (rva - va)
    return rva  # header / already a file offset


def resource_section(pe):
    if pe[:2] != b"MZ":
        raise ValueError("not a PE file")
    pe_off = u32(pe, 0x3C)
    if pe[pe_off:pe_off + 4] != b"PE\0\0":
        raise ValueError("bad PE signature")
    coff = pe_off + 4
    nsec = u16(pe, coff + 2)
    opt_size = u16(pe, coff + 16)
    opt = coff + 20
    magic = u16(pe, opt)
    dir_off = opt + (112 if magic == 0x20B else 96)
    res_rva, res_size = struct.unpack_from("<II", pe, dir_off + 2 * 8)
    if not res_rva:
        raise ValueError("no resource directory")
    sec_off = opt + opt_size
    for i in range(nsec):
        s = sec_off + i * 40
        SECTIONS.append((u32(pe, s + 12), u32(pe, s + 8), u32(pe, s + 20)))
    if not SECTIONS:
        raise ValueError("no sections")
    return rva_to_off(res_rva)


def entries(pe, off):
    named = u16(pe, off + 12)
    ids = u16(pe, off + 14)
    out = []
    for i in range(named + ids):
        e = off + 16 + i * 8
        name = u32(pe, e)
        target = u32(pe, e + 4)
        out.append((name & 0x7FFFFFFF, target))
    return out


def collect_icons(pe):
    base = resource_section(pe)
    icons = {}
    for type_id, target in entries(pe, base):
        if type_id != 3:  # RT_ICON
            continue
        sub = base + (target & 0x7FFFFFFF)
        for _name, t2 in entries(pe, sub):
            lang = base + (t2 & 0x7FFFFFFF)
            for _l, t3 in entries(pe, lang):
                data_entry = base + t3
                rva, size = struct.unpack_from("<II", pe, data_entry)
                off = rva_to_off(rva)
                icons[size] = pe[off:off + size]
    return icons


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, dst = sys.argv[1], sys.argv[2]
    with open(src, "rb") as f:
        pe = f.read()
    icons = collect_icons(pe)
    if not icons:
        sys.exit("no RT_ICON resources found")
    # prefer the largest PNG-compressed icon
    pngs = [(s, d) for s, d in icons.items() if d[:8] == b"\x89PNG\r\n\x1a\n"]
    if pngs:
        data = max(pngs)[1]
        if dst.lower().endswith(".png"):
            open(dst, "wb").write(data)
        else:
            # rebuild a single-image .ico around the PNG blob
            w, h = struct.unpack_from(">II", data, 16)
            w = 0 if w >= 256 else w
            h = 0 if h >= 256 else h
            hdr = struct.pack("<HHH", 0, 1, 1)
            ent = struct.pack("<BBBBHHII", w, h, 0, 0, 1, 32, len(data), 22)
            open(dst, "wb").write(hdr + ent + data)
    else:
        size, dib = max(icons.items())
        bpp = u16(dib, 14)
        width = u32(dib, 4)
        height = u32(dib, 8) // 2
        hdr = struct.pack("<HHH", 0, 1, 1)
        ent = struct.pack(
            "<BBBBHHII",
            0 if width >= 256 else width,
            0 if height >= 256 else height,
            0, 0, 1, bpp, len(dib), 22,
        )
        open(dst, "wb").write(hdr + ent + dib)


if __name__ == "__main__":
    main()
