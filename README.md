# NetSwitch

macOS 主旁路由一键切换小工具：在「主路由（DHCP 自动获取）」与「旁路由（固定 IP）」两套网络配置之间点一下切换。

![platform](https://img.shields.io/badge/platform-macOS%2012%2B-111111?logo=apple&logoColor=white)
![swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)
![license](https://img.shields.io/badge/license-MIT-blue)
![size](https://img.shields.io/badge/app-~1.6%20MB-2ea44f)

基于 SwiftUI + AppKit 的单文件实现（`NetSwitchApp.swift`，约 1500 行），无任何第三方依赖；构建产物 `NetSwitch.app` 约 1.6 MB（二进制约 350 KB + 图标约 1.3 MB，图标经系统 `iconutil` 打包以确保旧版 macOS 小图标正常），最低支持 macOS 12。

<p align="center">
  <img src="docs/images/screenshot-light.png" width="49%" alt="浅色界面">
  <img src="docs/images/screenshot-dark.png" width="49%" alt="深色界面">
</p>

<p align="center"><img src="docs/images/about.png" width="300" alt="关于面板"></p>

## 功能特性

- **一键切换**：两张卡片分别对应主路由 / 旁路由，点「切换」即执行对应的 `networksetup` 命令
  - 主路由（使用 DHCP）：`networksetup -setdhcp <服务>`、`networksetup -setdnsservers <服务> Empty`
  - 旁路由（手动）：`networksetup -setmanual <服务> <IP> <掩码> <网关>`、`networksetup -setdnsservers <服务> <DNS>`
- **实时状态比对**：每 5 秒自动刷新当前网卡的 IP、子网掩码、路由器、DNS，与旁路由卡片逐项比对——一致绿色、不一致红色；「模式」一栏（使用 DHCP / 手动）统一为橙色，表示当前获取方式；卡片右上角「使用中」徽标统一为绿色，表示当前生效的卡片，以实测配置为准，不靠猜测
- **切换前判重**：当前配置已是目标状态时直接提示「无需切换」，不执行命令、不弹授权框，避免「点了取消却报失败」的误报
- **免密开关**：开启后在 `/etc/sudoers.d/netswitch` 写入仅允许 `networksetup` 及删除规则自身的 NOPASSWD 规则，之后切换不再输密码；关闭会真正删除该规则
- **网卡识别**：自动扫描物理网卡（有线 / Wi‑Fi），「当前网卡」标题使用 macOS 26（Tahoe）「系统设置 → 网络」风格蓝色圆角方块 + 白色地球图标；下拉列表同样使用自绘彩色圆角方块（无线蓝底白色 Wi‑Fi 波纹、有线灰底白色 `<•••>` 以太网符号），并采用原生 `NSPopUpButton` 保证通栏长条样式
- **输入联动**：IP 前三位与网关前三位双向联动，末位 1–254 可输入也可用步进箭头调整
- **固定窗口**：600×450（4:3），操作提示固定在窗口底部留白带内垂直居中显示——成功 / 普通 / 失败提示统一 5 秒后原位淡出，出现与消失只做淡入淡出不改变窗口尺寸，界面不会「跳一下」；过长文案单行截断，悬停看全文，可选中复制
- **通俗提示**：不直接展示系统原始报错（如 `0:156: execution error: 用户已取消。 (-128)`），统一翻译成「已取消管理员授权，未做任何更改」「免密授权已失效…」「系统授权服务没有响应，请再试一次」等易懂文案
- **主题切换**：标题栏右侧三枚按钮（跟随系统 / 白天 / 黑夜），通过 `NSApp.appearance` 切换并持久化保存
- **关于面板**：菜单「NetSwitch → 关于 NetSwitch」显示 App 图标、名称、`Version 1.0.1 (2)` 与版权行 `Copyright © 2026 jjqper@gmail.com. MIT License.`

## 系统要求

- macOS 12 及以上（已在 macOS 26 上适配验证）
- 从源码构建需要 Xcode 命令行工具（提供 `swiftc`）：

```bash
xcode-select --install
```

## 安装

### 方式一：下载成品（推荐）

从 GitHub Releases 下载安装包（解压后把 `NetSwitch.app` 拖入「应用程序」即可）。

> 当前为 ad-hoc 签名，首次打开若提示「无法验证开发者」：在「系统设置 → 隐私与安全性」中点「仍要打开」，或执行 `xattr -dr com.apple.quarantine /Applications/NetSwitch.app`。

### 方式二：从源码构建

```bash
git clone https://github.com/jjqper/NetSwitch.git
cd NetSwitch
./build.sh          # 按本机架构编译 + 组装 NetSwitch.app + 裁剪符号 + ad-hoc 签名（Apple Silicon 为 arm64，Intel 为 x86_64）
open NetSwitch.app
```

- 指定目标架构：`ARCH=arm64 ./build.sh`（Apple Silicon）或 `ARCH=x86_64 ./build.sh`（Intel）
- 构建产物 `NetSwitch.app` 已在 `.gitignore` 中忽略，不随仓库分发

## 使用说明

1. 在「当前网卡」下拉里选择要操作的网络服务（如 `Ethernet`、`Wi‑Fi`）
2. 需要切到主路由：点击「主路由」卡片下的「切换」；需要切到旁路由：先把旁路由卡片的 IP / 子网掩码 / 路由器 / DNS 填好，再点击其「切换」
3. 想免输密码：打开「当前网卡」右侧的「免密」开关（首次需要输入一次管理员密码），之后切换直接生效
4. 手动改过系统网络或插拔 USB 网卡后，点右侧刷新按钮可立即重新扫描网卡并读取配置
5. 右上角三枚按钮可切换外观：跟随系统 / 白天 / 黑夜

默认旁路由参数：IP `192.168.2.48`、子网掩码 `255.255.255.0`、路由器与 DNS `192.168.2.2`，均可在界面修改。

## 安全与权限

- 修改网络配置需要管理员权限：免密不可用或被关闭时，会回退到系统管理员授权弹窗（`osascript ... with administrator privileges`）
- 开启免密后，规则写入 `/etc/sudoers.d/netswitch`，仅允许免密执行 `networksetup` 以及删除该规则文件自身，可用 `sudo cat /etc/sudoers.d/netswitch` 查看
- 关闭免密或卸载前请先关闭开关；若 App 已删除，可手动清理规则文件
- 本工具不会联网、不收集任何数据，所有配置仅保存在本机状态文件

## 数据与系统文件

| 位置 | 说明 |
| --- | --- |
| `~/Library/Application Support/NetSwitch/state.json` | 保存旁路由 IP 前缀 / 末位 / 掩码 / 网关 / DNS、上次生效模式、首选网卡、免密切换开关、外观主题 |
| `/etc/sudoers.d/netswitch` | 免密规则文件（仅开启免密开关时存在） |

卸载 / 清理：

```bash
# 关闭免密（若 App 已删除，可手动删除规则，需要管理员密码）
sudo rm -f /etc/sudoers.d/netswitch

# 删除保存的状态
rm -rf ~/Library/Application\ Support/NetSwitch
```

## 常见问题

**Q：点了「切换」没反应 / 弹出管理员密码框后取消？**
授权取消不会改动任何网络设置，底部会提示「已取消管理员授权，未做任何更改」，5 秒后自动消失。

**Q：为什么有时不需要输密码？**
已开启「免密」且规则生效时，切换直接通过 `sudo -n networksetup` 执行；如系统更新后规则失效，会提示「免密授权已失效，请重新开启免密，或再试一次并输入管理员密码」。

**Q：切换后界面数据多久刷新？**
每 5 秒自动刷新一次；也可点右侧刷新按钮立即重扫网卡并读取配置。

**Q：支持哪些系统？**
macOS 12 及以上；已针对 macOS 26 的窗口尺寸、`Picker` 样式、`preferredColorScheme` 等问题做了适配（详见 [`docs/dev-log.md`](docs/dev-log.md)）。

## 项目结构

```
NetSwitch/
├── NetSwitchApp.swift          主源码（SwiftUI + AppKit，全部逻辑与界面）
├── build.sh                    一键构建：编译 + 裁剪符号 + 组装 .app + ad-hoc 签名
├── Resources/
│   ├── Info.plist              应用信息（版本、版权、最低系统 12.0）
│   └── AppIcon.icns            应用图标（由 tools/icon 生成）
├── tools/icon/
│   ├── render_icon.swift       图标矢量生成器（CoreGraphics → iconset）
│   ├── pack_icns.py            把 iconset 里的 PNG 直接打包为 .icns（避免 iconutil 重新编码增大体积）
│   └── LICENSE-lucide.txt      图标箭头图形所采用的 Lucide ISC 许可
├── legacy/
│   └── macnet.py               早期命令行版本（保留备查，不被 App 调用）
├── docs/
│   ├── dev-log.md              迭代记录与问题排查日志（含 macOS 26 兼容踩坑）
│   └── images/                 README 截图
├── CHANGELOG.md                版本更新日志
├── SECURITY.md                 安全策略与漏洞反馈方式
├── CONTRIBUTING.md             贡献指南
├── .gitignore
├── LICENSE                     MIT License
└── README.md
```

## 图标

Dock / 关于面板图标为蓝底白色双向箭头（Lucide `arrow-left-right`，ISC 许可）+ 左右两个白色网络节点圆点（上箭头指向左节点、下箭头指向右节点），表示主路由与旁路由之间的双向切换。

重新生成图标（`pack_icns.py` 委托系统 `iconutil` 打包，16/32 小图写入旧式 `ic04/ic05` 块，保证 macOS 12/14/26 都能正确解码；手工把 PNG 塞进 `icp4/icp5` 会让旧版系统小图标花屏）：

```bash
swiftc -O tools/icon/render_icon.swift -o /tmp/render_icon
/tmp/render_icon /tmp/NetSwitch.iconset
python3 tools/icon/pack_icns.py /tmp/NetSwitch.iconset Resources/AppIcon.icns
./build.sh
killall Dock    # 刷新 Dock 缓存的旧图标（若仍显示旧图，先 rm -rf ~/Library/Caches/com.apple.iconservices.store 再重启 Dock/Finder）
```

「当前网卡」标题与下拉列表里的图标不是图片资源，而是 `ServicePicker` 在运行时用 CoreGraphics 自绘的彩色圆角方块（`drawTile` 绘底：20×20，方块 18×18、圆角 4.6，上浅下深渐变 + 顶部柔光）。标题用 `networkTileIcon()`（蓝底白色地球，系统 `network` 符号），下拉用 `tileIcon(wireless:)`（蓝底白色 `wifi` 波纹 / 灰底白色 `<•••>`）。

## 开发提示

- 编译必须带 `-parse-as-library`（源码同时含顶层全局常量与 `@main`），并加 `-Xlinker -dead_strip`；编译后用 `strip -x` 去掉本地符号，二进制可从约 740 KB 降到约 340 KB
- 窗口尺寸由 `fitWindowToContent(animated:)` 在 macOS 13+ 按内容高度显式校准为 600×450（macOS 26 的 `WindowGroup` 默认给 900×450，会破坏布局）
- 主题切换用 `applyAppTheme()` 直接设置 `NSApp.appearance`，不要改用 SwiftUI `.preferredColorScheme`（macOS 26 从深色切回跟随系统会出现文字消失 / 配色错乱）
- 图标由 `tools/icon/pack_icns.py` 调用系统 `iconutil` 打包；不要为省体积把 16/32 图标手工写成 `icp4/icp5` PNG 块，macOS 12/14 会把小图标解成花屏
- 界面改动可用 `screencapture -x -o -l <windowID> out.png` 截图核对
- 更多历史决策与排查过程见 [`docs/dev-log.md`](docs/dev-log.md)

## 更新日志

见 [`CHANGELOG.md`](CHANGELOG.md)。

## 贡献

欢迎提交 Issue 或 Pull Request，提交前请先阅读 [`CONTRIBUTING.md`](CONTRIBUTING.md)。安全问题请按 [`SECURITY.md`](SECURITY.md) 私下反馈。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源，Copyright © 2026 jjqper。

- Dock / 关于面板图标中的双向箭头图形来自 [Lucide](https://lucide.dev)（ISC License，见 [`tools/icon/LICENSE-lucide.txt`](tools/icon/LICENSE-lucide.txt)）
- 界面符号使用系统 SF Symbols；应用图标由本仓库脚本生成，不包含其他第三方素材

## 作者

- jjqper
- email: <jjqper@gmail.com>
- 问题反馈：欢迎提交 [GitHub Issues](https://github.com/jjqper/NetSwitch/issues)
