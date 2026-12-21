#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""macnet — macOS 网卡固定 IP 快捷设置工具。

仅使用 Python 3 标准库，底层调用系统自带 networksetup。
"""

from __future__ import annotations

import argparse
import ipaddress
import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path

VERSION = "1.0.0"
NETWORKSETUP = "/usr/sbin/networksetup"
SUDO = "/usr/bin/sudo"
CONFIG_FILE = Path(os.environ.get("MACNET_CONFIG", str(Path.home() / ".macnet.json")))

join_cmd = getattr(shlex, "join", lambda parts: " ".join(shlex.quote(p) for p in parts))


class MacnetError(Exception):
    """面向用户的可预期错误。"""


# ---------------------------------------------------------------- 终端输出
_COLOR = sys.stdout.isatty() and "NO_COLOR" not in os.environ


def _paint(text: str, code: str) -> str:
    return f"\033[{code}m{text}\033[0m" if _COLOR else text


def bold(t):
    return _paint(t, "1")


def green(t):
    return _paint(t, "32")


def red(t):
    return _paint(t, "31")


def yellow(t):
    return _paint(t, "33")


def cyan(t):
    return _paint(t, "36")


def dim(t):
    return _paint(t, "2")


def error(msg: str) -> None:
    print(f"{red('[错误]')} {msg}", file=sys.stderr)
    sys.exit(1)


# ---------------------------------------------------------------- 基础工具
def run(argv, *, sudo=False, check=True):
    cmd = ([SUDO] if sudo else []) + argv
    try:
        proc = subprocess.run(cmd, text=True, capture_output=not sudo)
    except FileNotFoundError:
        raise MacnetError(f"找不到可执行文件：{cmd[0]}")
    if check and proc.returncode != 0:
        detail = (proc.stderr or proc.stdout or "").strip()
        suffix = f"：{detail}" if detail else ""
        raise MacnetError(f"命令执行失败 {join_cmd(cmd)}{suffix}")
    return proc


def ensure_macos() -> None:
    if sys.platform != "darwin":
        raise MacnetError("本工具仅支持 macOS（依赖系统 networksetup 命令）")
    if not Path(NETWORKSETUP).exists():
        raise MacnetError(f"找不到 {NETWORKSETUP}")


def get_services():
    """返回 [(服务名, 是否启用), ...]。"""
    lines = run([NETWORKSETUP, "-listallnetworkservices"]).stdout.splitlines()
    result = []
    for line in lines:
        item = line.strip()
        if not item or item.lower().startswith("an asterisk"):
            continue
        disabled = item.startswith("*")
        result.append((item[1:].strip() if disabled else item, not disabled))
    return result


def resolve_service(query: str, services):
    """把用户输入（可部分匹配）解析为唯一的系统服务名。"""
    if not query:
        raise MacnetError("请指定网络服务名称，可先运行 macnet list 查看")
    enabled = [name for name, ok in services if ok]
    if not enabled:
        raise MacnetError("当前没有已启用的网络服务")

    if query in enabled:
        return query
    if query in [name for name, _ in services]:
        raise MacnetError(f"网络服务 '{query}' 当前已禁用，请先在系统设置中启用")

    lower = query.lower()
    exact = [n for n in enabled if n.lower() == lower]
    if len(exact) == 1:
        return exact[0]

    substring = [n for n in enabled if lower in n.lower()]
    if len(substring) == 1:
        return substring[0]
    if len(substring) > 1:
        raise MacnetError(
            f"'{query}' 匹配到多个服务：{', '.join(substring)}。请使用更完整的名称"
        )

    tokens = re.findall(r"\w+", lower)
    token_hits = [n for n in enabled if all(t in n.lower() for t in tokens)]
    if len(token_hits) == 1:
        return token_hits[0]
    if len(token_hits) > 1:
        raise MacnetError(
            f"'{query}' 匹配到多个服务：{', '.join(token_hits)}。请使用更完整的名称"
        )

    raise MacnetError(
        f"找不到网络服务 '{query}'。当前可用：{', '.join(enabled)}"
    )


def valid_ipv4(value: str, label: str) -> str:
    try:
        return str(ipaddress.IPv4Address(value))
    except ValueError:
        raise MacnetError(f"{label} 不是合法的 IPv4 地址：{value}")


def valid_mask(value: str) -> str:
    try:
        return str(ipaddress.IPv4Network(f"0.0.0.0/{value}", strict=False).netmask)
    except ValueError:
        raise MacnetError(f"子网掩码不合法：{value}（可用 255.255.255.0 或 24）")


# ---------------------------------------------------------------- 执行动作
def show_plan(title, service, rows, commands, dry_run):
    print(f"{bold(title)}  {green(service)}")
    for key, value in rows:
        print(f"  {key:<6} {value}")
    print(f"  {dim('等效命令：')}")
    for command in commands:
        print(f"    $ {dim(join_cmd(command))}")
    if dry_run:
        print(f"  {yellow('[dry-run] 仅预览，未修改任何系统配置')}")
    print()


def execute(commands, dry_run):
    if dry_run:
        return
    for command in commands:
        run(command, sudo=True)


def apply_static(service, ip, mask, gateway, dns, dry_run=False):
    ip = valid_ipv4(ip, "IP 地址")
    mask = valid_mask(mask)
    gateway = valid_ipv4(gateway, "网关")
    dns = [valid_ipv4(d, "DNS") for d in dns] or [gateway]

    commands = [
        [NETWORKSETUP, "-setmanual", service, ip, mask, gateway],
        [NETWORKSETUP, "-setdnsservers", service] + dns,
    ]
    show_plan(
        "固定 IP",
        service,
        [("IP", ip), ("掩码", mask), ("网关", gateway), ("DNS", ", ".join(dns))],
        commands,
        dry_run,
    )
    execute(commands, dry_run)
    if not dry_run:
        print(f"{green('[完成]')} {service} 已设为固定 IP {ip}")


def apply_dhcp(service, dns=None, dry_run=False):
    commands = [[NETWORKSETUP, "-setdhcp", service]]
    if dns:
        dns = [valid_ipv4(d, "DNS") for d in dns]
        commands.append([NETWORKSETUP, "-setdnsservers", service] + dns)
        dns_desc = ", ".join(dns)
    else:
        commands.append([NETWORKSETUP, "-setdnsservers", service, "Empty"])
        dns_desc = "自动获取 (Empty)"

    show_plan(
        "DHCP",
        service,
        [("模式", "DHCP 自动获取"), ("DNS", dns_desc)],
        commands,
        dry_run,
    )
    execute(commands, dry_run)
    if not dry_run:
        print(f"{green('[完成]')} {service} 已切换为 DHCP，DNS：{dns_desc}")


# ---------------------------------------------------------------- 预设配置
EXAMPLE_CONFIG = {
    "profiles": {
        "office": {
            "service": "Ethernet",
            "mode": "static",
            "ip": "192.168.2.53",
            "mask": "255.255.255.0",
            "gateway": "192.168.2.2",
            "dns": ["192.168.2.2"],
        },
        "home": {"service": "Ethernet", "mode": "dhcp"},
    }
}


def load_config():
    if not CONFIG_FILE.exists():
        return {"profiles": {}}
    try:
        data = json.loads(CONFIG_FILE.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        raise MacnetError(f"配置文件格式错误 {CONFIG_FILE}：{exc}")
    if not isinstance(data, dict) or not isinstance(data.get("profiles", {}), dict):
        raise MacnetError(f"配置文件结构错误：{CONFIG_FILE}")
    data.setdefault("profiles", {})
    return data


def save_config(data):
    CONFIG_FILE.parent.mkdir(parents=True, exist_ok=True)
    CONFIG_FILE.write_text(
        json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


# ---------------------------------------------------------------- 各子命令
def cmd_list(args):
    services = get_services()
    if not services:
        print("未找到任何网络服务")
        return
    print(bold("网络服务列表："))
    for name, enabled in services:
        mark = green(">") if enabled else yellow("-")
        suffix = "" if enabled else yellow("  (已禁用)")
        print(f"  {mark} {name}{suffix}")
    count = sum(1 for _, ok in services if ok)
    print(f"\n共 {len(services)} 项，其中 {count} 项已启用。")
    print(f"提示：设置时可只写部分名称，如 {cyan('eth')} 会自动匹配 Ethernet。")


def cmd_show(args):
    services = get_services()
    service = resolve_service(args.service, services)
    info = run([NETWORKSETUP, "-getinfo", service]).stdout.rstrip()
    dns = run([NETWORKSETUP, "-getdnsservers", service]).stdout.rstrip()
    print(bold(f"{service} 当前配置："))
    print(info)
    print(f"DNS servers: {dns}")


def cmd_static(args):
    services = get_services()
    service = resolve_service(args.service, services)

    if args.values:
        if len(args.values) < 3:
            raise MacnetError("简写方式至少需要三个参数：IP、子网掩码、网关（其后为可选 DNS）")
        ip, mask, gateway = args.values[:3]
        dns = list(args.values[3:])
    else:
        ip, mask, gateway = args.ip, args.mask, args.gateway
        dns = list(args.dns or [])
        if not (ip and mask and gateway):
            raise MacnetError("需要 --ip、--mask、--gateway（或用简写：IP 掩码 网关 DNS...）")

    ip = args.ip or ip
    mask = args.mask or mask
    gateway = args.gateway or gateway
    apply_static(service, ip, mask, gateway, dns, args.dry_run)


def cmd_dhcp(args):
    services = get_services()
    service = resolve_service(args.service, services)
    apply_dhcp(service, args.dns, args.dry_run)


def cmd_profile_list(args):
    data = load_config()
    profiles = data["profiles"]
    if not profiles:
        print(f"还没有预设配置。运行 {cyan('macnet profile init')} 生成示例。")
        print(f"配置文件：{CONFIG_FILE}")
        return
    print(bold(f"预设配置（{CONFIG_FILE}）："))
    for name, entry in profiles.items():
        mode = entry.get("mode", "static")
        if mode == "dhcp":
            detail = f"DHCP  service={entry.get('service', '?')}"
        else:
            detail = (
                f"{entry.get('ip', '?')}  mask={entry.get('mask', '?')}  "
                f"gateway={entry.get('gateway', '?')}  "
                f"dns={','.join(entry.get('dns', [])) or '-'}  "
                f"service={entry.get('service', '?')}"
            )
        print(f"  {green(name)}  {detail}")


def cmd_profile_save(args):
    if not args.service:
        raise MacnetError("保存预设需要 --service 指定网络服务")
    services = get_services()
    service = resolve_service(args.service, services)

    data = load_config()
    if args.name in data["profiles"] and not args.force:
        raise MacnetError(f"预设 '{args.name}' 已存在，如需覆盖请加 --force")

    if args.mode == "dhcp":
        entry = {"service": service, "mode": "dhcp"}
        if args.dns:
            entry["dns"] = [valid_ipv4(d, "DNS") for d in args.dns]
    else:
        if not (args.ip and args.mask and args.gateway):
            raise MacnetError("静态预设需要 --ip、--mask、--gateway")
        entry = {
            "service": service,
            "mode": "static",
            "ip": valid_ipv4(args.ip, "IP 地址"),
            "mask": valid_mask(args.mask),
            "gateway": valid_ipv4(args.gateway, "网关"),
            "dns": [valid_ipv4(d, "DNS") for d in (args.dns or [])],
        }

    data["profiles"][args.name] = entry
    save_config(data)
    print(f"{green('[完成]')} 已保存预设 '{args.name}' → {CONFIG_FILE}")


def cmd_profile_use(args):
    data = load_config()
    profiles = data["profiles"]
    if not profiles:
        raise MacnetError("还没有预设配置，请先运行 macnet profile save 或 profile init")

    name = args.name
    if name not in profiles:
        hits = [k for k in profiles if name.lower() in k.lower()]
        if len(hits) == 1:
            name = hits[0]
        else:
            raise MacnetError(
                f"找不到预设 '{name}'。已有预设：{', '.join(profiles)}"
            )

    entry = profiles[name]
    services = get_services()
    service = resolve_service(entry.get("service", ""), services)
    mode = entry.get("mode", "static")
    dns = entry.get("dns") or []

    if mode == "dhcp":
        apply_dhcp(service, dns, args.dry_run)
    elif mode == "static":
        if not all(entry.get(k) for k in ("ip", "mask", "gateway")):
            raise MacnetError(f"预设 '{name}' 缺少 ip / mask / gateway 字段")
        apply_static(service, entry["ip"], entry["mask"], entry["gateway"], dns, args.dry_run)
    else:
        raise MacnetError(f"预设 '{name}' 的 mode 未知：{mode}")


def cmd_profile_remove(args):
    data = load_config()
    if args.name not in data["profiles"]:
        raise MacnetError(f"找不到预设 '{args.name}'")
    del data["profiles"][args.name]
    save_config(data)
    print(f"{green('[完成]')} 已删除预设 '{args.name}'")


def cmd_profile_init(args):
    if CONFIG_FILE.exists() and not args.force:
        raise MacnetError(f"配置文件已存在：{CONFIG_FILE}，如需覆盖请加 --force")
    save_config(EXAMPLE_CONFIG)
    print(f"{green('[完成]')} 已生成示例配置：{CONFIG_FILE}")
    print("请按实际网卡与网段修改后再使用。")


# ---------------------------------------------------------------- 参数解析
EPILOG = """示例：
  macnet list
  macnet show eth
  macnet static Ethernet 192.168.2.53 255.255.255.0 192.168.2.2 192.168.2.2
  macnet static eth --ip 192.168.2.53 --mask 24 --gateway 192.168.2.2 --dns 192.168.2.2
  macnet static eth --ip 192.168.2.53 --mask 24 --gateway 192.168.2.2 --dry-run
  macnet dhcp Ethernet
  macnet profile save office --service eth --ip 192.168.2.53 --mask 24 --gateway 192.168.2.2 --dns 192.168.2.2
  macnet profile save home --service eth --mode dhcp
  macnet profile use office
  macnet profile list

说明：
  修改类命令会调用 sudo，可能需要输入本机密码。
  未指定 --dns 时，固定 IP 模式默认把网关同时设为 DNS。
"""


def build_parser():
    parser = argparse.ArgumentParser(
        prog="macnet",
        description="macOS 网卡固定 IP / DHCP 快捷设置工具",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=EPILOG,
    )
    parser.add_argument("--version", action="version", version=f"%(prog)s {VERSION}")
    sub = parser.add_subparsers(dest="command")

    sub.add_parser("list", help="列出所有网络服务").set_defaults(func=cmd_list)

    p_show = sub.add_parser("show", help="查看指定网卡的当前配置")
    p_show.add_argument("service", help="服务名，可部分匹配")
    p_show.set_defaults(func=cmd_show)

    p_static = sub.add_parser("static", help="设置固定 IP + 网关 + DNS")
    p_static.add_argument("service", help="服务名，可部分匹配")
    p_static.add_argument(
        "values", nargs="*", help="简写：IP 掩码 网关 [DNS...]"
    )
    p_static.add_argument("--ip", help="IPv4 地址")
    p_static.add_argument("--mask", "--netmask", help="子网掩码，如 255.255.255.0 或 24")
    p_static.add_argument("--gateway", "--router", help="网关地址")
    p_static.add_argument("--dns", nargs="+", help="DNS 服务器，可多个；缺省用网关")
    p_static.add_argument("--dry-run", action="store_true", help="只打印命令，不实际修改")
    p_static.set_defaults(func=cmd_static)

    p_dhcp = sub.add_parser("dhcp", help="切换为 DHCP + 自动 DNS")
    p_dhcp.add_argument("service", help="服务名，可部分匹配")
    p_dhcp.add_argument("--dns", nargs="+", help="可选：DHCP 下仍指定自定义 DNS")
    p_dhcp.add_argument("--dry-run", action="store_true", help="只打印命令，不实际修改")
    p_dhcp.set_defaults(func=cmd_dhcp)

    p_prof = sub.add_parser("profile", help="管理预设配置")
    p_prof_sub = p_prof.add_subparsers(dest="profile_command")

    p_prof_sub.add_parser("list", help="列出预设").set_defaults(func=cmd_profile_list)

    p_save = p_prof_sub.add_parser("save", help="保存一个预设")
    p_save.add_argument("name", help="预设名称，如 office")
    p_save.add_argument("--service", help="网络服务名（可部分匹配）")
    p_save.add_argument("--mode", choices=["static", "dhcp"], default="static")
    p_save.add_argument("--ip")
    p_save.add_argument("--mask", "--netmask", dest="mask")
    p_save.add_argument("--gateway", "--router", dest="gateway")
    p_save.add_argument("--dns", nargs="+")
    p_save.add_argument("--force", action="store_true", help="覆盖同名预设")
    p_save.set_defaults(func=cmd_profile_save)

    p_use = p_prof_sub.add_parser("use", help="应用一个预设")
    p_use.add_argument("name", help="预设名称，可部分匹配")
    p_use.add_argument("--dry-run", action="store_true")
    p_use.set_defaults(func=cmd_profile_use)

    p_rm = p_prof_sub.add_parser("remove", help="删除一个预设")
    p_rm.add_argument("name")
    p_rm.set_defaults(func=cmd_profile_remove)

    p_init = p_prof_sub.add_parser("init", help="生成示例配置")
    p_init.add_argument("--force", action="store_true")
    p_init.set_defaults(func=cmd_profile_init)

    return parser


def main():
    parser = build_parser()
    args = parser.parse_args()
    if not args.command:
        parser.print_help()
        return
    if args.command == "profile" and not getattr(args, "profile_command", None):
        parser.parse_args(["profile", "--help"])

    try:
        ensure_macos()
        args.func(args)
    except MacnetError as exc:
        error(str(exc))
    except KeyboardInterrupt:
        print("\n已取消", file=sys.stderr)
        sys.exit(130)


if __name__ == "__main__":
    main()
