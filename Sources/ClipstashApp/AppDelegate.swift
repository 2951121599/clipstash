import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {

    private let store = ClipStore.shared
    private var watcher: ClipboardWatcher!
    private var panelController: PanelController!
    private var statusItemController: StatusItemController!
    private var hotKeys: [GlobalHotKey] = []
    private var settingsWindow: SettingsWindowController?
    private var distributedObserver: NSObjectProtocol?
    private var reloadTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        AppPaths.ensureDirectories()
        store.pruneNow()

        watcher = ClipboardWatcher(store: store)
        watcher.start()

        panelController = PanelController(store: store)

        statusItemController = StatusItemController(store: store)
        statusItemController.onOpenPanel = { [weak self] in self?.togglePanel() }
        statusItemController.onOpenSettings = { [weak self] in self?.openSettings() }
        statusItemController.onQuit = { NSApp.terminate(nil) }

        if let hotKey = GlobalHotKey.register(keyCode: HotKeys.optionSpaceCode,
                                             modifiers: HotKeys.optionSpaceModifiers,
                                             action: { [weak self] in self?.togglePanel() }) {
            hotKeys.append(hotKey)
        } else {
            NSLog("Clipstash: ⌥Space 注册失败，可能被别的 App 占用")
        }

        if let hotKey = GlobalHotKey.register(keyCode: HotKeys.pasteAlternateCode,
                                             modifiers: HotKeys.pasteAlternateModifiers,
                                             action: { [weak self] in self?.togglePanel() }) {
            hotKeys.append(hotKey)
        }

        // 命令行写入数据后立刻刷新面板
        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(clipstashDistributedStoreChanged),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.store.reloadIfChangedExternally()
        }

        // 命令行 / 脚本可以唤起面板
        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("app.clipstash.togglePanel"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.togglePanel()
        }

        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("app.clipstash.openSettings"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.openSettings()
        }

        // 兜底轮询外部改动
        let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.store.reloadIfChangedExternally()
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        reloadTimer = timer

        if !UserDefaults.standard.bool(forKey: "clipstash.didOnboard") {
            UserDefaults.standard.set(true, forKey: "clipstash.didOnboard")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                Toast.show("Clipstash 已在菜单栏运行。按 ⌥Space 呼出剪贴历史，复制过的内容都会留在这里。", duration: 5.5)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        watcher?.stop()
        reloadTimer?.invalidate()
        if store.settings.clearOnQuit {
            store.clear(keepFavorites: false)
        }
        store.flush()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        togglePanel()
        return true
    }

    private func togglePanel() {
        panelController.toggle()
    }

    private func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController(store: store)
            settingsWindow?.onClose = { [weak self] in
                self?.panelController.hide(restoreFocus: false)
            }
        }
        settingsWindow?.show()
    }
}
