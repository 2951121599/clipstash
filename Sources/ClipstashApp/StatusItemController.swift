import AppKit

final class StatusItemController: NSObject, NSMenuDelegate {

    private let statusItem: NSStatusItem
    private let store: ClipStore
    private let menu = NSMenu()

    var onOpenPanel: () -> Void = {}
    var onOpenSettings: () -> Void = {}
    var onQuit: () -> Void = {}

    init(store: ClipStore) {
        self.store = store
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "doc.on.clipboard",
                                   accessibilityDescription: "Clipstash")
            button.image?.isTemplate = true
            button.target = self
            button.action = #selector(handleClick)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "Clipstash · ⌥Space 呼出"
        }

        menu.delegate = self
        buildMenu()
        updateIcon()
    }

    // MARK: 点击

    @objc private func handleClick() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenu()
        } else {
            onOpenPanel()
        }
    }

    private func showMenu() {
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    // MARK: 菜单

    private func buildMenu() {
        menu.removeAllItems()

        let open = NSMenuItem(title: "打开面板", action: #selector(openPanel), keyEquivalent: " ")
        open.keyEquivalentModifierMask = [.option]
        open.target = self
        menu.addItem(open)

        let count = NSMenuItem(title: "共 \(store.items.count) 条记录", action: nil, keyEquivalent: "")
        count.isEnabled = false
        menu.addItem(count)

        menu.addItem(.separator())

        let recent = NSMenuItem(title: "最近记录", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        let items = store.items.prefix(8)
        if items.isEmpty {
            let empty = NSMenuItem(title: "还没有记录", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
        } else {
            for item in items {
                let title = Self.compactTitle(item)
                let menuItem = NSMenuItem(title: title, action: #selector(pasteRecent(_:)), keyEquivalent: "")
                menuItem.target = self
                menuItem.representedObject = item.id.uuidString
                submenu.addItem(menuItem)
            }
        }
        recent.submenu = submenu
        menu.addItem(recent)

        menu.addItem(.separator())

        let pause = NSMenuItem(title: "暂停记录", action: #selector(togglePause), keyEquivalent: "")
        pause.target = self
        pause.state = store.settings.monitoringPaused ? .on : .off
        menu.addItem(pause)

        let settings = NSMenuItem(title: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        menu.addItem(.separator())

        let clear = NSMenuItem(title: "清空历史（保留收藏）", action: #selector(clearHistory), keyEquivalent: "")
        clear.target = self
        menu.addItem(clear)

        let quit = NSMenuItem(title: "退出 Clipstash", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private static func compactTitle(_ item: ClipItem) -> String {
        var title = item.displayTitle.replacingOccurrences(of: "\n", with: " ")
        if title.count > 46 { title = String(title.prefix(46)) + "…" }
        var prefix = ""
        switch item.kind {
        case .image: prefix = "🖼 "
        case .link: prefix = "🔗 "
        case .file, .folder: prefix = "📄 "
        case .color: prefix = "🎨 "
        default: prefix = ""
        }
        return prefix + title
    }

    func menuWillOpen(_ menu: NSMenu) {
        buildMenu()
    }

    func menuDidClose(_ menu: NSMenu) {
        statusItem.menu = nil
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        let name = store.settings.monitoringPaused ? "pause.circle" : "doc.on.clipboard"
        button.image = NSImage(systemSymbolName: name, accessibilityDescription: "Clipstash")
        button.image?.isTemplate = true
    }

    // MARK: 动作

    @objc private func openPanel() {
        onOpenPanel()
    }

    @objc private func openSettings() {
        onOpenSettings()
    }

    @objc private func quit() {
        onQuit()
    }

    @objc private func togglePause() {
        var settings = store.settings
        settings.monitoringPaused.toggle()
        store.settings = settings
        updateIcon()
    }

    @objc private func pasteRecent(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let id = UUID(uuidString: raw),
              let item = store.item(id: id) else { return }
        PasteboardBridge.write(item)
        Toast.show("已复制到剪贴板")
        if Accessibility.isTrusted, store.settings.autoPaste,
           let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                Paster.sendPasteKeystroke()
            }
        }
    }

    @objc private func clearHistory() {
        store.clear(keepFavorites: true)
        store.flush()
        Toast.show("已清空历史，收藏的条目保留")
    }
}
