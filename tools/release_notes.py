#!/usr/bin/env python3
"""根据 tag 从 CHANGELOG.md 提取当前版本的更新内容，生成 GitHub Release 说明。

用法：python3 tools/release_notes.py v1.0.1 > NOTES.md
"""
import re
import sys


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: release_notes.py <tag>", file=sys.stderr)
        return 2
    tag = sys.argv[1]
    ver = tag[1:] if tag.startswith("v") else tag

    with open("CHANGELOG.md", encoding="utf-8") as f:
        text = f.read()

    m = re.search(rf"^## \[{re.escape(ver)}\].*?(?=^## \[|\Z)", text, re.M | re.S)
    body = m.group(0).strip() if m else f"## [{ver}]"
    lines = body.splitlines()
    if lines and lines[0].startswith("## "):
        lines = lines[1:]
    changes = "\n".join(lines).strip() or "- 维护性更新"

    parts = [
        f"NetSwitch {tag}（Intel x86_64 构建，与本机验证版本一致）。"
        "完整说明见 [CHANGELOG.md](https://github.com/jjqper/NetSwitch/blob/main/CHANGELOG.md)。",
        "",
        "## 更新内容",
        "",
        changes,
        "",
        "## 安装",
        "",
        "下载下方 zip 解压，将 `NetSwitch.app` 拖入「应用程序」。本包为 ad-hoc 签名，首次打开若提示「无法验证开发者」，请在「系统设置 → 隐私与安全性」点「仍要打开」，或执行：",
        "",
        "```bash",
        "xattr -dr com.apple.quarantine /Applications/NetSwitch.app",
        "```",
    ]
    sys.stdout.write("\n".join(parts) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
