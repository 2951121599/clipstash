# 更新日志

本文件记录 Clipstash 的所有重要变更。

## 1.0.0 - 2026-12-19

### 新功能
- 基于原生 Swift / SwiftUI + AppKit 实现的 macOS 菜单栏剪贴板历史工具，零第三方依赖
- 全局快捷键 `⌥Space` / `⌘⇧V` 唤起非激活底部浮窗，支持实时分词搜索与本机 Vision 图片 OCR/二维码搜索
- 自动识别文本、富文本、链接、邮箱、电话、代码、JSON、颜色、图片、文件与文件夹
- 隐私保护：自动跳过 1Password / Bitwarden / KeePassXC / 钥匙串 / Apple 密码等敏感内容，支持忽略名单、敏感词与保留天数配置
- 内置 `pasteless` 命令行工具与 stdio MCP 服务（`pasteless_search`、`pasteless_get`、`pasteless_add`、`pasteless_copy`），方便 Claude Code 等 Agent 直接调用
- 新增 Apple Silicon + Intel 双架构 Universal Binary 编译与 `.dmg` 打包签名脚本（支持 ad-hoc 与 Developer ID 签名/公证）
