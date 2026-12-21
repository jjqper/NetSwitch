# 贡献指南

感谢愿意改进 NetSwitch！提交 Issue 或 Pull Request 前请先阅读以下约定。

## 反馈问题

提交 [Issue](https://github.com/jjqper/NetSwitch/issues) 时请附上：

- macOS 版本（如 macOS 26.1 / 15.2）与 Mac 架构（Apple Silicon / Intel）
- NetSwitch 版本（「关于」面板或 `Info.plist` 中的 `CFBundleShortVersionString`）
- 复现步骤、期望结果与实际结果
- 相关截图（底部提示、当前网卡配置等）

涉及账号、密码、内网地址等敏感信息请先打码。

## 开发环境

- macOS 12 及以上，Xcode 命令行工具（`xcode-select --install`）
- 无需第三方依赖；直接 `./build.sh` 即可构建 `NetSwitch.app`

```bash
./build.sh                 # 本机架构
ARCH=arm64 ./build.sh      # 指定架构
open NetSwitch.app
```

## 修改代码

- 界面与逻辑集中在 `NetSwitchApp.swift`，保持单文件、无第三方依赖
- 编译命令必须包含 `-parse-as-library`（源码同时含顶层全局常量与 `@main`）
- 涉及窗口尺寸、主题切换的改动，请在 macOS 26 上实际运行验证；界面改动建议用 2x 截图核对像素与对齐
- 新增或修改提示文案时：使用通俗中文，不直接暴露系统原始报错（统一走函数化的翻译逻辑，不原样拼接 stderr）
- 修改构建或图标流程时，同步更新 `README.md` 与 `docs/dev-log.md` 中的对应说明

## 提交 Pull Request

1. Fork 本仓库并从 `main` 创建分支（如 `fix/xxx`、`feat/xxx`）
2. 提交前确认 `./build.sh` 构建通过、`open NetSwitch.app` 界面正常
3. 一个 PR 只做一件事，描述中说明改动点、测试方式（系统版本、截图）
4. 不要提交 `NetSwitch.app`、`.DS_Store` 等构建产物（已在 `.gitignore` 中忽略）

## 提交信息

推荐使用简短的前缀说明类型，例如：

- `feat: ...` 新功能
- `fix: ...` 修复
- `docs: ...` 文档
- `chore: ...` 构建 / 杂项

## 许可

提交代码即表示你同意以 [MIT License](LICENSE) 授权你的贡献。
