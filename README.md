# Clipstash

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)](https://github.com/2951121599/clipstash/releases)
[![Universal Binary](https://img.shields.io/badge/Arch-Apple%20Silicon%20%2B%20Intel-blue)](https://github.com/2951121599/clipstash/releases)
[![Swift](https://img.shields.io/badge/Swift-5%20%2F%20SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white)](Sources/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

macOS 原生菜单栏剪贴板历史工具。随时按 `⌥Space` 从屏幕底部唤起面板，找回复制过的文字、链接、代码、图片与文件，选中即可直接贴回原应用。**完全离线，零第三方依赖，数据只留在本机。**

> 形态参考 [Pasteless](https://pasteless.app)，采用原生 Swift / SwiftUI + AppKit 独立实现，Universal 双架构可执行体量约 2 MB，内置 `pasteless` 命令行与 MCP 服务。

![Clipstash 界面预览](docs/screenshot.png)

## 功能亮点

| 能力 | 说明 |
| --- | --- |
| 自动记录 | 后台轮询系统剪切板，相同内容合并成一条并置顶（`×N` 标记次数），不在前台也能记 |
| `⌥Space` / `⌘⇧V` | 全局快捷键，面板从屏幕底部弹出，不激活本 App、不打断正在打字的窗口 |
| 即时搜索 | 直接打字即搜索，空格分词、全部命中；图片里 OCR 出的文字同样可搜 |
| 类型识别 | 文本 / 富文本 / 链接 / 邮箱 / 电话 / 代码 / JSON / 颜色 / 图片 / 文件 / 文件夹 |
| 快速贴回 | `↵` 写回剪切板并向原 App 发 `⌘V`；`⇧↵` 只复制不粘贴 |
| 筛选与快选 | 按类型、收藏、自建分类过滤；`⌘1-9` 快速选第 N 条 |
| 收藏 / 管理 | `⌘D` 收藏，`⌘⌫` 删除，右键可归类到自定义分类 |
| 本机图片 OCR | 调用 macOS Vision 本地识别中英文、二维码与条码（不联网） |
| 隐私保护 | 自动跳过 1Password / Bitwarden / KeePassXC / 钥匙串 / Apple 密码等；支持忽略名单、敏感词、保留天数、退出清空 |
| 命令行 & MCP | 内置 `pasteless` 支持 `add/get/search/copy/export/list/remove` 与 `--json` 输出，并内置 stdio MCP 服务供 Claude Code 等 Agent 调用 |

## 下载与安装（DMG）

要求：**macOS 14.0+**（支持 Apple Silicon 与 Intel Universal Binary）。

1. 前往 [Releases](https://github.com/2951121599/clipstash/releases) 下载最新版 `Clipstash-1.0.0-universal.dmg`。
2. 双击打开 DMG，将 **Clipstash.app** 拖入 **Applications** 文件夹。
3. **首次打开说明（重要）**：由于当前版本使用开源 **ad-hoc 签名**（未经过 Apple Developer ID 公证），macOS Gatekeeper 首次启动时可能会提示「无法验证开发者」或「已损坏」。在终端执行一次以下命令移除隔离属性后即可正常打开：
   ```bash
   xattr -cr /Applications/Clipstash.app
   open /Applications/Clipstash.app
   ```
4. **开启直接粘贴**：如需回车直接贴回原应用，请在 **系统设置 › 隐私与安全性 › 辅助功能** 中勾选 Clipstash（不授权也可使用：单击复制后手动 `⌘V`）。
5. **可选 — 安装命令行工具**：
   ```bash
   mkdir -p ~/.local/bin
   ln -sf /Applications/Clipstash.app/Contents/Resources/pasteless ~/.local/bin/pasteless
   ```

## 从源码构建与打包 DMG

要求：macOS 14+ 与 Command Line Tools（`xcode-select --install`）。

```bash
git clone https://github.com/2951121599/clipstash.git
cd clipstash

# 编译 Universal Binary（arm64 + x86_64）并 ad-hoc 签名
./Scripts/build.sh
open build/Clipstash.app

# 安装到 /Applications 并链接 CLI 到 ~/.local/bin/pasteless
./Scripts/build.sh --install

# 打包可分发的 .dmg 与 .sha256 校验文件（输出到 dist/）
./Scripts/package_dmg.sh
```

如持有 Apple Developer ID 证书，可通过环境变量直接完成 Hardened Runtime 签名与公证：

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="your-notary-profile" \
./Scripts/package_dmg.sh
```

> 使用 ad-hoc 签名重新编译时，签名会变化，系统可能要求重新勾选辅助功能权限。

## 快捷键与用法

- `⌥Space` 或 `⌘⇧V`：唤起 / 收起面板
- 直接打字：搜索；`↑` `↓` 选择
- `↵`：贴回原 App；`⇧↵`：只复制；`⌘⌫`：删除；`⌘D`：收藏；`⌘1-9`：选第 N 条；`Esc`：先清空搜索，再按一次关闭
- 顶部胶囊：按类型 / 收藏 / 分类筛选；右侧显示总条数或结果数
- 单击一条：复制到剪切板（面板不关，方便连续取用）；双击：复制并贴回
- 右键：收藏、归类、复制、粘贴、删除
- 菜单栏图标：左键开面板，右键出菜单（最近 8 条可直接贴、暂停记录、设置、清空、退出）

## 命令行与 MCP 集成

`pasteless` 与 App 共用同一份本地数据；写入后会广播通知，面板立刻刷新。

```bash
# 把刚复制的提示词存进 prompts 分类（不存在会自动创建），并加备注
pbpaste | pasteless add --category prompts --remark "代码审查"

# 按分类 + 名字取回正文，直接喂给 Agent
pasteless get --category prompts "代码审查"

# 搜最近 7 天的截图，图里 OCR 识别出的字也算
pasteless search "发票" --type image --since 7d -n 5 --json

# 放进剪切板
pasteless copy "代码审查"

# 导出 Markdown
pasteless export --category prompts --out prompts.md

# 唤起面板 / 打开设置
pasteless panel
pasteless settings
```

接入 MCP（Claude Code、Codex 等）：

```bash
claude mcp add pasteless -- pasteless mcp
```

提供 4 个 MCP 工具：`pasteless_search`、`pasteless_get`、`pasteless_add`、`pasteless_copy`。

## 数据与隐私

- 存储位置：`~/Library/Application Support/Clipstash/`（`store.json` + `images/`）
- 不联网、无遥测、不上传；OCR 完全依赖本机 macOS Vision 框架
- 默认保留 30 天、最多 2000 条，收藏条目不受清理限制
- 设置界面可自定义忽略 App 名单、敏感词、保留策略，支持一键清空或退出时清空

## 项目结构

```text
Sources/ClipstashCore/     与 UI 无关的核心层（App 与 CLI 共用）
  Models.swift             条目模型、类型枚举、设置、通知名
  Store.swift              持久化、去重（SHA256 指纹）、保留策略、检索
  Classifier.swift         类型识别规则、颜色互转
  Pasteboard.swift         剪切板读写 + 敏感内容跳过标记
  OCR.swift                Vision 文字识别与条码识别
  Export.swift             Markdown 导出
  Formatters.swift         相对时间、体积格式化
  Paths.swift              数据目录
Sources/ClipstashApp/      菜单栏应用
  main.swift / AppDelegate 生命周期、快捷键、通知联动
  PanelController.swift    非激活浮窗、定位、自适应高度、键盘拦截
  PanelView.swift          面板 UI（搜索栏 / 筛选胶囊 / 列表 / 底部提示）
  PanelViewModel.swift     搜索结果、选中态、粘贴流程
  ClipboardWatcher.swift   0.35s 轮询、来源 App 判定、OCR 派发
  HotKey.swift             Carbon 全局热键
  Paster.swift             辅助功能检测、CGEvent 发 ⌘V
  StatusItemController     菜单栏图标与菜单
  SettingsView/Window      设置界面
  Toast.swift              底部轻提示
Sources/cli/main.swift     pasteless 命令行与 MCP 服务（stdio JSON-RPC）
Scripts/build.sh           Universal 编译、打包、图标生成、代码签名与校验
Scripts/package_dmg.sh     DMG 镜像制作、卷标图标、签名/公证与端到端挂载验收
Scripts/make_icon.swift    用 CoreGraphics 程序化绘制 App 图标
```

## 与 Pasteless 的差异

- 完全免费开源（MIT），无授权码、无试用期、不做付费校验
- 未内置「交给 AI」的一键回填界面（可直接通过 `pasteless get` 或 MCP 工具实现）
- 分类可通过右键选择已有分类，或在命令行 `--category` 创建
- 快捷键固定为 `⌥Space` 与 `⌘⇧V`，暂未做自定义快捷键录制
- 富文本保留 RTF 原文，不做富文本样式渲染预览

## License

[MIT](LICENSE) © 2026 Taylor
