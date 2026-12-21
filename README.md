# NetSwitch

macOS 主旁路由一键切换小工具：在「主路由（DHCP 自动获取）」和「旁路由（固定 IP）」两套网络配置之间点一下切换，基于 SwiftUI + AppKit 编写，单文件约 1400 行，无第三方依赖。

| 浅色 | 深色 |
| --- | --- |
| ![浅色界面](docs/images/screenshot-light.png) | ![深色界面](docs/images/screenshot-dark.png) |

<p align="center"><img src="docs/images/about.png" width="300" alt="关于面板"></p>

## 功能特性

- **一键切换**：两张卡片分别对应主路由 / 旁路由，点「切换」即执行对应的 `networksetup` 命令
  - 主路由（使用 DHCP）：`networksetup -setdhcp <服务>`、`networksetup -setdnsservers <服务> Empty`
  - 旁路由（手动）：`networksetup -setmanual <服务> <IP> <掩码> <网关>`、`networksetup -setdnsservers <服务> <DNS>`
- **实时状态比对**：每 5 秒自动刷新当前网卡的 IP、子网掩码、路由器、DNS，与旁路由卡片逐项比对——一致绿色、不一致红色；「模式」一栏手动为蓝色、DHCP 为橙色；卡片右上角「使用中」徽标与「模式」取值同色（主路由 = 橙、旁路由 = 蓝），以实测配置为准，不靠猜测
- **切换前判重**：当前配置已是目标状态时直接提示「无需切换」，不执行命令、不弹授权框，避免「点了取消却报失败」的误报
- **免密开关**：开启后在 `/etc/sudoers.d/netswitch` 写入仅允许 `networksetup` 及删除规则自身的 NOPASSWD 规则，之后切换不再输密码；关闭会真正删除该规则
- **网卡识别**：自动扫描物理网卡（有线 / Wi‑Fi），「当前网卡」标题用 macOS 26「系统设置 → 网络」风格蓝色圆角方块 + 白色地球图标，下拉列表同风格圆角方块（无线蓝底白色 Wi‑Fi 波纹、有线灰底白色 `<•••>` 以太网符号），使用原生 `NSPopUpButton` 保证通栏长条样式
- **输入联动**：IP 前三位与网关前三位双向联动，末位 1–254 可输入也可用步进箭头调整
- **固定窗口**：600×450（4:3），操作提示在窗口底部留白带内垂直居中显示——成功 / 普通 / 失败提示统一 5 秒后原位淡出（过长单行截断，悬停看全文，可选中复制）；提示出现/消失只做淡入淡出，窗口尺寸不变、界面不跳动
- **通俗提示**：不把系统原始报错（如 `execution error: 用户已取消。 (-128)`）直接展示给用户，统一翻译为「已取消管理员授权，未做任何更改」「免密授权已失效…」「系统授权服务没有响应，请再试一次」等易懂文案
- **主题切换**：标题栏右侧三枚按钮（跟随系统 / 白天 / 黑夜），通过 `NSApp.appearance` 切换并持久化保存
- **关于面板**：菜单「NetSwitch → 关于 NetSwitch」显示图标、名称、`Version 1.0 (1)`、作者与邮箱、MIT 版权信息

## 系统要求

- macOS 12 及以上
- 构建需要 Xcode 命令行工具（提供 `swiftc`）：

```bash
xcode-select --install
```

## 构建与运行

```bash
git clone https://github.com/jjqper/NetSwitch.git
cd NetSwitch
./build.sh          # swiftc 编译 + 组装 NetSwitch.app + ad-hoc 签名（默认按本机架构）
open NetSwitch.app
```

- 可指定目标架构：`ARCH=arm64 ./build.sh`（Apple Silicon）或 `ARCH=x86_64 ./build.sh`（Intel）
- 构建产物 `NetSwitch.app` 已在 `.gitignore` 中忽略，不随仓库分发
- 首次打开若提示「无法验证开发者」：在「系统设置 → 隐私与安全性」中点「仍要打开」，或执行 `xattr -dr com.apple.quarantine NetSwitch.app`

## 使用说明

1. 在「当前网卡」下拉里选择要操作的网络服务（如 `Ethernet`、`Wi‑Fi`）
2. 需要切到主路由：点击「主路由」卡片下的「切换」；需要切到旁路由：先把旁路由卡片的 IP / 子网掩码 / 路由器 / DNS 填好，再点击其「切换」
3. 想免输密码：打开「当前网卡」右侧的「免密」开关（首次需要输入一次管理员密码），之后切换直接生效
4. 手动改过系统网络、插拔 USB 网卡后，可点右侧刷新按钮立即重新扫描网卡并读取配置
5. 右上角可切换外观：跟随系统 / 白天 / 黑夜

默认旁路由参数：IP `192.168.2.48`、掩码 `255.255.255.0`、网关与 DNS `192.168.2.2`，均可在界面修改。

## 安全与权限

- 免密切换仅涉及两条命令：`networksetup` 与删除 `/etc/sudoers.d/netswitch` 本身；规则文件由 App 生成，内容可用 `sudo cat /etc/sudoers.d/netswitch` 查看
- 免密不可用或被关闭时，会回退到系统管理员授权弹窗（`osascript ... with administrator privileges`）
- 修改网络配置需要管理员权限，请确认当前网络环境后再操作；若不确定命令内容，可先关闭免密，观察授权弹窗中展示的命令

## 数据与系统文件

| 位置 | 说明 |
| --- | --- |
| `~/Library/Application Support/NetSwitch/state.json` | 保存旁路由 IP 前缀 / 末位 / 掩码 / 网关 / DNS、上次生效模式、首选网卡、免密切换开关、外观主题 |
| `/etc/sudoers.d/netswitch` | 免密规则文件（仅在开启免密开关时存在） |

卸载 / 清理：

```bash
# 关闭免密（若 App 已删除，可手动删除规则，需要管理员密码）
sudo rm -f /etc/sudoers.d/netswitch

# 删除保存的状态
rm -rf ~/Library/Application\ Support/NetSwitch
```

## 项目结构

```
NetSwitch/
├── NetSwitchApp.swift          主源码（SwiftUI + AppKit，全部逻辑与界面）
├── build.sh                    一键构建：编译 + 组装 .app + ad-hoc 签名
├── Resources/
│   ├── Info.plist              应用信息（版本 1.0 (1)、作者、版权、最低系统 12.0）
│   └── AppIcon.icns            应用图标（由 tools/icon/render_icon.swift 生成）
├── tools/icon/
│   ├── render_icon.swift       图标矢量生成器（CoreGraphics → iconset）
│   └── LICENSE-lucide.txt      图标箭头图形所采用的 Lucide ISC 许可
├── legacy/
│   └── macnet.py               早期命令行版本（保留备查，不被 App 调用）
├── docs/
│   ├── dev-log.md              迭代记录与问题排查日志（含 macOS 26 兼容踩坑）
│   └── images/                 README 截图
├── .gitignore
├── LICENSE                     MIT License
└── README.md
```

## 图标

Dock / 关于面板图标为蓝底白色双向箭头（Lucide `arrow-left-right`，ISC 许可）+ 左右两个白色网络节点圆点（上箭头指向左节点、下箭头指向右节点），表示主路由与旁路由之间的双向切换。

重新生成图标：

```bash
swiftc -O tools/icon/render_icon.swift -o /tmp/render_icon
/tmp/render_icon /tmp/NetSwitch.iconset
iconutil -c icns /tmp/NetSwitch.iconset -o Resources/AppIcon.icns
./build.sh
killall Dock    # 刷新 Dock 缓存的旧图标
```

「当前网卡」标题与下拉列表里的图标不是图片资源，而是 `ServicePicker` 在运行时用 CoreGraphics 自绘的彩色圆角方块（`drawTile` 绘底：20×20，方块 18×18、圆角 4.6，上浅下深渐变 + 顶部柔光）。标题用 `networkTileIcon()`（蓝底白色地球，系统 `network` 符号），下拉用 `tileIcon(wireless:)`（蓝底白色 `wifi` 波纹 / 灰底白色 `<•••>`）。

## 开发提示

- 编译必须带 `-parse-as-library`（源码同时含顶层全局常量与 `@main`）
- 窗口高度由 `fitWindowToContent(animated:)` 在 macOS 13+ 显式校准为 600×450（macOS 26 的 `WindowGroup` 默认给 900×450，会破坏布局）
- 主题切换用 `applyAppTheme()` 直接设置 `NSApp.appearance`，不要改用 SwiftUI `.preferredColorScheme`（macOS 26 从深色切回跟随系统会出现文字消失/配色错乱）
- 界面改动可用 `screencapture -x -o -l <windowID> out.png` 截图核对
- 更多历史决策与排查过程见 [`docs/dev-log.md`](docs/dev-log.md)

## 开源协议

本项目基于 [MIT License](LICENSE) 开源，Copyright © 2026 jjqper。

- Dock 图标中的双向箭头图形来自 [Lucide](https://lucide.dev)（ISC License，见 [`tools/icon/LICENSE-lucide.txt`](tools/icon/LICENSE-lucide.txt)）
- 界面图标使用系统 SF Symbols；应用图标由本仓库脚本生成，不包含其他第三方素材

## 作者

- jjqper
- 电子邮箱：jjqper@gmail.com
- 问题反馈：欢迎提交 [GitHub Issues](https://github.com/jjqper/NetSwitch/issues)
