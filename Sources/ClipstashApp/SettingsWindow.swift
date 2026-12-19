import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController, NSWindowDelegate {

    var onClose: (() -> Void)?

    init(store: ClipStore) {
        let model = SettingsModel(store: store)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 596),
                              styleMask: [.titled, .closable, .miniaturizable],
                              backing: .buffered,
                              defer: false)
        window.title = "Clipstash 设置"
        window.center()
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.contentView = NSHostingView(rootView: SettingsView(model: model))
        window.setContentSize(NSSize(width: 560, height: 596))
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.center()
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}
