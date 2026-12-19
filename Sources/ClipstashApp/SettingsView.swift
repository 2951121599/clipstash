import AppKit
import ServiceManagement
import SwiftUI

enum Dialogs {
    static func confirm(title: String, message: String, confirmTitle: String,
                        destructive: Bool, action: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = destructive ? .warning : .informational
        alert.addButton(withTitle: confirmTitle)
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            action()
        }
    }
}

enum LaunchAtLogin {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func set(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Clipstash 登录项设置失败：\(error.localizedDescription)")
        }
    }
}

final class SettingsModel: ObservableObject {
    private let store: ClipStore
    private var isUpdating = false

    @Published var retentionDays: Int { didSet { update { $0.retentionDays = retentionDays } } }
    @Published var maxItems: Int { didSet { update { $0.maxItems = maxItems } } }
    @Published var clearOnQuit: Bool { didSet { update { $0.clearOnQuit = clearOnQuit } } }
    @Published var ocrEnabled: Bool { didSet { update { $0.ocrEnabled = ocrEnabled } } }
    @Published var autoPaste: Bool { didSet { update { $0.autoPaste = autoPaste } } }
    @Published var monitoringPaused: Bool { didSet { update { $0.monitoringPaused = monitoringPaused } } }
    @Published var launchAtLogin: Bool { didSet { LaunchAtLogin.set(launchAtLogin); update { $0.launchAtLogin = launchAtLogin } } }
    @Published var ignoreText: String { didSet { update { $0.ignoreBundleIDs = Self.parse(ignoreText) } } }
    @Published var sensitiveText: String { didSet { update { $0.sensitiveWords = Self.parse(sensitiveText) } } }

    @Published var count: Int = 0
    @Published var imageCount: Int = 0
    @Published var diskUsage: String = "—"
    @Published var accessibilityTrusted: Bool = false

    init(store: ClipStore) {
        self.store = store
        let s = store.settings
        retentionDays = s.retentionDays
        maxItems = s.maxItems
        clearOnQuit = s.clearOnQuit
        ocrEnabled = s.ocrEnabled
        autoPaste = s.autoPaste
        monitoringPaused = s.monitoringPaused
        launchAtLogin = LaunchAtLogin.isEnabled
        ignoreText = s.ignoreBundleIDs.joined(separator: "\n")
        sensitiveText = s.sensitiveWords.joined(separator: "\n")
        refreshStats()
        accessibilityTrusted = Accessibility.isTrusted
    }

    private func update(_ mutate: (inout Settings) -> Void) {
        guard !isUpdating else { return }
        isUpdating = true
        var settings = store.settings
        mutate(&settings)
        store.settings = settings
        isUpdating = false
    }

    private static func parse(_ text: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { continue }
            seen.insert(trimmed)
            result.append(trimmed)
        }
        return result
    }

    func refreshStats() {
        let stats = store.stats()
        count = stats.count
        imageCount = stats.imageCount
        diskUsage = ByteFormat.human(stats.bytes)
    }

    func refreshAccessibility() {
        accessibilityTrusted = Accessibility.isTrusted
    }

    func clearHistory(keepingFavorites: Bool) {
        store.clear(keepFavorites: keepingFavorites)
        store.flush()
        refreshStats()
    }

    func exportMarkdown() {
        let panel = NSSavePanel()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "Clipstash-\(formatter.string(from: Date())).md"
        panel.title = "导出剪贴历史"
        if panel.runModal() == .OK, let url = panel.url {
            let ok = Exporter.write(items: store.items, to: url)
            Toast.show(ok ? "已导出到 \(url.lastPathComponent)" : "导出失败")
        }
    }

    func openDataFolder() {
        NSWorkspace.shared.open(AppPaths.baseDir)
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        TabView {
            GeneralTab(model: model)
                .tabItem { Label("通用", systemImage: "slider.horizontal.3") }
            PrivacyTab(model: model)
                .tabItem { Label("隐私", systemImage: "hand.raised") }
            DataTab(model: model)
                .tabItem { Label("数据", systemImage: "externaldrive") }
        }
        .frame(width: 560, height: 596)
        .onAppear {
            model.refreshStats()
            model.refreshAccessibility()
        }
    }
}

// MARK: - 通用

private struct GeneralTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section("唤出") {
                LabeledContent("全局快捷键") {
                    Text("⌥Space　或　⌘⇧V")
                        .foregroundStyle(.secondary)
                }
                Toggle("回车直接贴回原来的 App", isOn: $model.autoPaste)
                LabeledContent("辅助功能权限") {
                    HStack(spacing: 8) {
                        Text(model.accessibilityTrusted ? "已开启" : "未开启")
                            .foregroundStyle(model.accessibilityTrusted ? Color.green : Color.orange)
                        if !model.accessibilityTrusted {
                            Button("去开启") {
                                Accessibility.requestIfNeeded()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                    model.refreshAccessibility()
                                }
                            }
                            Button("系统设置") {
                                Accessibility.openSystemSettings()
                            }
                        }
                    }
                }
                Text("不开启也能用：面板里单击一条只复制，再自己按 ⌘V。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("记录") {
                Toggle("暂停记录剪贴板", isOn: $model.monitoringPaused)
                Toggle("识别图片里的文字（本机 OCR，可搜索）", isOn: $model.ocrEnabled)
                Toggle("开机时自动启动", isOn: $model.launchAtLogin)
            }

            Section("保留") {
                Stepper(value: $model.retentionDays, in: 0...365) {
                    Text(model.retentionDays == 0 ? "永久保留" : "保留 \(model.retentionDays) 天")
                }
                Stepper(value: $model.maxItems, in: 100...10000, step: 100) {
                    Text("最多 \(model.maxItems) 条")
                }
                Text("收藏的条目不受这两个限制影响。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - 隐私

private struct PrivacyTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section("忽略的应用") {
                Text("每行一个 Bundle ID。默认已跳过 1Password、Bitwarden、KeePassXC、钥匙串访问等密码类 App。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $model.ignoreText)
                    .font(.system(size: 11.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 108)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.12)))
            }

            Section("敏感词") {
                Text("包含这些词的复制内容不会被记录，每行一个。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $model.sensitiveText)
                    .font(.system(size: 11.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 76)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.12)))
            }

            Section("其他") {
                Toggle("退出时清空全部历史", isOn: $model.clearOnQuit)
                Text("剪贴历史只存在这台 Mac 上，不上传。Clipstash 不联网，图片文字识别用 macOS 自带的 Vision 在本机完成。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - 数据

private struct DataTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section("概况") {
                HStack(spacing: 26) {
                    statBlock("\(model.count)", "条记录")
                    statBlock("\(model.imageCount)", "张图片")
                    statBlock(model.diskUsage, "占用空间")
                    Spacer()
                }
                .padding(.vertical, 4)
                Button("刷新") { model.refreshStats() }
            }

            Section("存放位置") {
                Text(AppPaths.baseDir.path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                HStack {
                    Button("在访达中打开") { model.openDataFolder() }
                    Button("导出为 Markdown…") { model.exportMarkdown() }
                }
            }

            Section("清理") {
                Button("清空历史（保留收藏）") {
                    Dialogs.confirm(title: "确定清空历史吗？",
                                    message: "未被收藏的记录会删除，无法恢复。",
                                    confirmTitle: "清空，保留收藏",
                                    destructive: true) {
                        model.clearHistory(keepingFavorites: true)
                    }
                }
                Button("全部删除（含收藏）") {
                    Dialogs.confirm(title: "确定全部删除吗？",
                                    message: "包括收藏在内的所有记录都会被删除，无法恢复。",
                                    confirmTitle: "全部删除",
                                    destructive: true) {
                        model.clearHistory(keepingFavorites: false)
                    }
                }
                .foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
    }

    private func statBlock(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
