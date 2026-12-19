import SwiftUI

enum Theme {
    static let panelWidth: CGFloat = 760
    static let panelHeight: CGFloat = 520
    static let corner: CGFloat = 18

    /// 主色：暖橘，作为选中态与强调
    static let accent = Color(red: 0.96, green: 0.55, blue: 0.20)

    static func tint(for kind: ClipKind) -> Color {
        switch kind {
        case .text: return Color(red: 0.46, green: 0.53, blue: 0.65)
        case .richText: return Color(red: 0.62, green: 0.45, blue: 0.88)
        case .link: return Color(red: 0.29, green: 0.55, blue: 0.95)
        case .email: return Color(red: 0.45, green: 0.48, blue: 0.95)
        case .phone: return Color(red: 0.28, green: 0.68, blue: 0.45)
        case .code: return Color(red: 0.20, green: 0.65, blue: 0.62)
        case .json: return Color(red: 0.22, green: 0.60, blue: 0.80)
        case .color: return Color(red: 0.94, green: 0.60, blue: 0.22)
        case .image: return Color(red: 0.90, green: 0.42, blue: 0.60)
        case .file: return Color(red: 0.60, green: 0.48, blue: 0.36)
        case .folder: return Color(red: 0.72, green: 0.55, blue: 0.28)
        }
    }
}

/// NSVisualEffectView 包装，用于面板磨砂背景
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .active
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blending
    }
}

/// 供面板控制器聚焦搜索框
final class FocusBus {
    static let shared = FocusBus()
    weak var field: NSTextField?
}

/// 搜索输入框（用 NSTextField 而不是 SwiftUI TextField，才能在没有激活 App 的情况下稳定收键盘）
struct ClipSearchField: NSViewRepresentable {
    @Binding var text: String
    var onSubmit: (Bool) -> Void
    var onMove: (Int) -> Void
    var onCancel: () -> Void

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 15.5)
        field.placeholderString = "搜索剪贴历史，图片里的文字也能搜到"
        field.cell?.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.textColor = .labelColor
        field.delegate = context.coordinator
        FocusBus.shared.field = field
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ClipSearchField

        init(_ parent: ClipSearchField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            let value = field.stringValue
            if parent.text != value {
                parent.text = value
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveUp(_:)):
                parent.onMove(-1)
                return true
            case #selector(NSResponder.moveDown(_:)):
                parent.onMove(1)
                return true
            case #selector(NSResponder.insertNewline(_:)):
                let shift = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
                parent.onSubmit(shift)
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
                return true
            default:
                return false
            }
        }
    }
}
