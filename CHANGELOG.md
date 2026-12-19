# Changelog

All notable changes to Clipstash will be documented in this file.

## 1.0.0 - 2026-12-19

### Features
- Native macOS menu bar clipboard history manager built with Swift, SwiftUI, and AppKit (zero third-party dependencies)
- Non-activating bottom floating panel summoned via `⌥Space` or `⌘⇧V` with instant full-text and Vision OCR search
- Automatic content classification for text, rich text, URLs, emails, phone numbers, code, JSON, colors, images, files, and folders
- Privacy protection with automatic password manager filtering (1Password, Bitwarden, KeePassXC, Keychain, Apple Passwords), custom ignore lists, keyword filters, and retention policies
- Embedded `pasteless` CLI and stdio MCP server (`pasteless_search`, `pasteless_get`, `pasteless_add`, `pasteless_copy`) for AI agents
- Universal Binary (`arm64` + `x86_64`) build pipeline and `.dmg` packaging script with optional Developer ID signing and notarization
