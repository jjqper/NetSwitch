#!/usr/bin/env python3
"""把 iconset 目录里的 PNG 直接打包成 .icns（不经过 iconutil 重编码，保留原始 PNG 压缩）"""
import os
import struct
import sys

TYPES = {
    "icon_16x16.png": b"icp4",
    "icon_16x16@2x.png": b"ic11",
    "icon_32x32.png": b"icp5",
    "icon_32x32@2x.png": b"ic12",
    "icon_128x128.png": b"ic07",
    "icon_128x128@2x.png": b"ic13",
    "icon_256x256.png": b"ic08",
    "icon_256x256@2x.png": b"ic14",
    "icon_512x512.png": b"ic09",
    "icon_512x512@2x.png": b"ic10",
}

def main(iconset_dir, out_path):
    chunks = []
    for name, kind in TYPES.items():
        path = os.path.join(iconset_dir, name)
        if not os.path.isfile(path):
            continue
        data = open(path, "rb").read()
        chunks.append(kind + struct.pack(">I", 8 + len(data)) + data)
    body = b"".join(chunks)
    with open(out_path, "wb") as f:
        f.write(b"icns" + struct.pack(">I", 8 + len(body)) + body)

if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: pack_icns.py <in.iconset> <out.icns>")
    main(sys.argv[1], sys.argv[2])
