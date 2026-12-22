# Changelog

本项目遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/) 风格，版本号遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

## [1.0.1] - 2026-12-22

### Changed

- 「模式」一栏的「使用 DHCP」「手动」统一为橙色（原为 DHCP 橙、手动蓝）
- 两张卡片的「使用中」徽标统一为绿色（原为主路由橙、旁路由蓝），语义与信息区一致：橙色只表示获取方式，绿色只表示使用中 / 配置一致
- 更新 README 三张界面截图（浅色 / 深色 / 关于）为当前配色、图标与界面状态

### Fixed

- 修复 macOS 12 / 14 下 Dock、访达中的小尺寸图标（16 / 32px）花屏：`pack_icns.py` 改用系统 `iconutil` 打包，小图写入旧式 `ic04 / ic05` 块，不再手工写 `icp4 / icp5` PNG 块

## [1.0.0] - 2026-12-21

首个公开版本，包含完整的界面、切换逻辑与 macOS 26 适配。

### Added

- 主路由（DHCP）/ 旁路由（固定 IP）双卡片一键切换，基于 `networksetup`
- 旁路由参数（IP 前三位、末位 1–254、子网掩码、路由器、DNS 服务器）可编辑并持久化；IP 与网关前三位双向联动，末位支持步进
- 每 5 秒自动刷新当前网卡 IP / 子网掩码 / 路由器 / DNS / 模式，与旁路由配置逐项比对：一致绿色、不一致红色；卡片「使用中」徽标与「模式」取值同色
- 切换前判重：已是目标状态时直接提示「无需切换」，不执行命令、不弹授权
- 免密开关：写入 `/etc/sudoers.d/netswitch` 规则（仅允许 `networksetup` 及删除自身），关闭时真正删除规则
- 网卡下拉列表：原生 `NSPopUpButton` 通栏样式，自绘 macOS 26「系统设置 → 网络」风格彩色圆角方块图标（无线蓝底 Wi‑Fi 波纹、有线灰底以太网符号）
- 「当前网卡」标题使用同款蓝色圆角方块 + 白色地球（经纬网）图标
- 标题栏主题切换：跟随系统 / 白天 / 黑夜，经 `NSApp.appearance` 生效并保存
- 固定 600×450（4:3）窗口；底部留白带垂直居中显示操作提示，所有提示 5 秒后原位淡出，不改变窗口尺寸
- 提示文案通俗化：系统原始错误经 `friendlyFailure` 翻译（如取消授权、免密失效、授权服务无响应、权限不足等）
- 标准「关于」面板：图标、名称、`Version 1.0 (1)`、版权行 `Copyright © 2026 jjqper@gmail.com. MIT License.`
- 应用图标生成脚本（CoreGraphics 矢量绘制）与 `pack_icns.py` 直接打包 `.icns`
- 构建脚本 `build.sh`：按本机架构编译（`ARCH=arm64|x86_64` 可指定），`-Xlinker -dead_strip` + `strip -x` 裁剪符号，ad-hoc 签名

### Changed

- 构建产物精简至约 1.1 MB（二进制约 340 KB + 图标约 730 KB）
- README、更新日志、安全策略、贡献指南与开发日志文档齐备

### Notes

- 最低支持 macOS 12；针对 macOS 26 的窗口初始尺寸、`Picker` 胶囊化、`preferredColorScheme` 切主题异常等问题做了兼容处理
- 安全相关说明见 [SECURITY.md](SECURITY.md)

[1.0.1]: https://github.com/jjqper/NetSwitch/releases/tag/v1.0.1
[1.0.0]: https://github.com/jjqper/NetSwitch/releases/tag/v1.0.0
