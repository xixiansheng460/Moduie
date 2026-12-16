#!/usr/bin/env python3
"""把 GridMenu/assets 下的角色 PNG 打成 YSYGridMenu 内嵌资源包。

用法: python3 pack_assets.py <素材目录> <输出文件>
"""
import os
import struct
import sys


def png_size(data):
    if len(data) >= 24 and data[:8] == b"\x89PNG\r\n\x1a\n":
        return struct.unpack(">II", data[16:24])
    return (0, 0)


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        return 1
    src_dir, out_path = sys.argv[1], sys.argv[2]
    files = sorted(f for f in os.listdir(src_dir) if f.lower().endswith(".png"))
    if not files:
        print("no png in", src_dir)
        return 1

    entries = []
    data_parts = []
    cursor = 12  # magic(8) + count(4)
    for name in files:
        with open(os.path.join(src_dir, name), "rb") as fh:
            blob = fh.read()
        w, h = png_size(blob)
        nb = name.encode("utf-8")
        entries.append((nb, blob, w, h))
        cursor += 4 + len(nb) + 16

    header = bytearray(b"YSYGRID1")
    header += struct.pack("<I", len(entries))
    for nb, blob, w, h in entries:
        header += struct.pack("<I", len(nb)) + nb
        header += struct.pack("<IIII", cursor, len(blob), w, h)
        data_parts.append(blob)
        cursor += len(blob)

    with open(out_path, "wb") as out:
        out.write(header)
        for part in data_parts:
            out.write(part)

    print("packed %d assets -> %s (%d bytes)" % (len(entries), out_path, cursor))
    for (nb, blob, w, h) in entries:
        print("  %-16s %4dx%-4d %7d bytes" % (nb.decode("utf-8"), w, h, len(blob)))
    return 0


if __name__ == "__main__":
    sys.exit(main())