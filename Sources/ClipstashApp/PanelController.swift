import AppKit
import Combine
import QuartzCore
import SwiftUI

final class ClipPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class PanelController {

    private let store: ClipStore
    let viewModel: PanelViewModel
    private(set) var panel: ClipPanel
    private var localMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private var cancellables: Set<AnyCancellable> = []
    private(set) var isVisible = false

    init(store: ClipStore) {
        self.store = store
        self.viewModel = PanelViewModel(store: store)

        let size = NSSize(width: Theme.panelWidth, height: Theme.panelHeight)
        let panel = ClipPanel(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered,
                              defer: false)
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let hosting = NSHostingView(rootView: PanelView(vm: viewModel))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        self.panel = panel

        viewModel.panelController = self

        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            guard let self, self.isVisible else { return }
            // 点到别的 App 上时收起面板
            // 输入法候选窗、系统面板也会让窗口失焦，只有真正切到别的 App 时才收起
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard self.isVisible else { return }
                if !self.panel.isKeyWindow && NSApp.keyWindow == nil && !NSApp.isActive {
                    self.hide()
                }
            }
        }

        viewModel.$items
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.adjustHeightIfNeeded() }
            .store(in: &cancellables)

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.isVisible else { return event }
            if event.modifierFlags.contains(.command) {
                if event.keyCode == 51 || event.keyCode == 117 {
                    self.viewModel.deleteSelected()
                    return nil
                }
                if let chars = event.charactersIgnoringModifiers, chars == "d" {
                    self.viewModel.toggleFavoriteSelected()
                    return nil
                }
                if let chars = event.charactersIgnoringModifiers,
                   let number = Int(chars), (1...9).contains(number) {
                    self.viewModel.select(index: number - 1)
                    return nil
                }
            }
            return event
        }
    }

    deinit {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
    }

    func toggle() {
        if isVisible { hide() } else { show() }
    }

    func show() {
        guard !isVisible else { return }

        let front = NSWorkspace.shared.frontmostApplication
        if front?.bundleIdentifier != Bundle.main.bundleIdentifier {
            viewModel.previousApp = front
        }

        viewModel.query = ""
        viewModel.resetFilters()
        viewModel.refresh()
        viewModel.selection = 0

        let size = NSSize(width: Theme.panelWidth, height: desiredHeight())
        let screen = targetScreen()
        let visible = screen.visibleFrame
        let originX = visible.midX - size.width / 2
        let originY = visible.minY + 60
        let endFrame = NSRect(x: originX.rounded(), y: originY.rounded(), width: size.width, height: size.height)
        var startFrame = endFrame
        startFrame.origin.y -= 14

        panel.setFrame(startFrame, display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        isVisible = true
        panel.invalidateShadow()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(endFrame, display: true)
            panel.animator().alphaValue = 1
        }

        DispatchQueue.main.async {
            if let field = FocusBus.shared.field {
                self.panel.makeFirstResponder(field)
            }
        }
    }

    func hide(restoreFocus: Bool = true) {
        guard isVisible else {
            panel.orderOut(nil)
            return
        }
        isVisible = false
        var frame = panel.frame
        frame.origin.y -= 10

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 0
            panel.animator().setFrame(frame, display: true)
        }, completionHandler: {
            self.panel.orderOut(nil)
            self.panel.alphaValue = 1
            if restoreFocus { self.panel.invalidateShadow() }
        })
    }

    private func desiredHeight() -> CGFloat {
        let rows = CGFloat(viewModel.items.count) * 70 + 12
        var height = 54 + 42 + rows + 34
        if viewModel.store.settings.monitoringPaused { height += 27 }
        return min(Theme.panelHeight, max(320, height))
    }

    private func adjustHeightIfNeeded() {
        guard isVisible else { return }
        let target = desiredHeight()
        guard abs(panel.frame.height - target) > 1 else { return }
        var frame = panel.frame
        let top = frame.maxY
        frame.size.height = target
        frame.origin.y = top - target
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
        }
    }

    private func targetScreen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first!
    }
}
