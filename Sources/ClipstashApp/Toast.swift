import AppKit
import SwiftUI

/// 轻量浮动提示（不抢焦点，2 秒后自动消失）
enum Toast {
    private static var panel: NSPanel?
    private static var dismissWork: DispatchWorkItem?

    static func show(_ message: String, duration: TimeInterval = 2.8) {
        DispatchQueue.main.async {
            dismissWork?.cancel()
            panel?.orderOut(nil)

            let view = NSHostingView(rootView: ToastBody(text: message))
            let size = view.fittingSize
            let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                                styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.level = .floating
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            panel.contentView = view
            panel.alphaValue = 0

            if let screen = NSScreen.main {
                let frame = screen.visibleFrame
                panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2,
                                             y: frame.minY + 24))
            }
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                panel.animator().alphaValue = 1
            }
            Toast.panel = panel

            let work = DispatchWorkItem {
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.3
                    panel.animator().alphaValue = 0
                }, completionHandler: {
                    panel.orderOut(nil)
                    if Toast.panel === panel { Toast.panel = nil }
                })
            }
            dismissWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        }
    }
}

private struct ToastBody: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 520)
            .background(
                Capsule().fill(.regularMaterial)
            )
            .overlay(
                Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
            )
            .padding(6)
    }
}
