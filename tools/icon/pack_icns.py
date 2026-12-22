#!/usr/bin/env python3
"""把 iconset 目录打包成 .icns（委托系统 iconutil，保证各尺寸在旧版 macOS 上也能正确解码）

注意：不要手工把 16x16 / 32x32 的 PNG 塞进 icp4 / icp5 块——macOS 26 能读，
但 macOS 12 / 14 会把这些块按旧式像素数据解析，导致 Dock / 访达里的小图标花屏。
iconutil 会把 16 / 32 写进旧式 ic04 / ic05 块、其余尺寸写 PNG，并附带 info 元数据，
是各版本 macOS 都兼容的标准形态。
"""
import subprocess
import sys


def main(iconset_dir, out_path):
    result = subprocess.run(
        ["/usr/bin/iconutil", "-c", "icns", iconset_dir, "-o", out_path],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        sys.stderr.write(result.stderr or "iconutil 打包失败\n")
        sys.exit(result.returncode)
    print(f"wrote {out_path} ({len(open(out_path, 'rb').read())} bytes)")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: pack_icns.py <in.iconset> <out.icns>")
    main(sys.argv[1], sys.argv[2])
