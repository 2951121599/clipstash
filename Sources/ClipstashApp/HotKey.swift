import AppKit
import Carbon.HIToolbox
import Foundation

/// 全局快捷键（Carbon HotKey，后台 App 也能收）
final class GlobalHotKey {

    private static var registry: [UInt32: GlobalHotKey] = [:]
    private static var nextID: UInt32 = 1
    private static var handlerInstalled = false
    private static let signature: OSType = 0x43535453 // 'CSTS'

    private var ref: EventHotKeyRef?
    private let id: UInt32
    private let action: () -> Void

    static func register(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) -> GlobalHotKey? {
        installHandlerIfNeeded()
        let id = nextID
        nextID += 1

        let hotKeyID = EventHotKeyID(signature: signature, id: id)
        var hotKeyRef: EventHotKeyRef?
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID,
                                         GetApplicationEventTarget(), 0, &hotKeyRef)
        guard status == noErr, let hotKeyRef else { return nil }

        let hotKey = GlobalHotKey(id: id, ref: hotKeyRef, action: action)
        registry[id] = hotKey
        return hotKey
    }

    private init(id: UInt32, ref: EventHotKeyRef, action: @escaping () -> Void) {
        self.id = id
        self.ref = ref
        self.action = action
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        GlobalHotKey.registry.removeValue(forKey: id)
    }

    private static func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))

        InstallEventHandler(GetApplicationEventTarget(), { (_, event, _) -> OSStatus in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let err = withUnsafeMutablePointer(to: &hotKeyID) { pointer in
                GetEventParameter(event,
                                  EventParamName(kEventParamDirectObject),
                                  EventParamType(typeEventHotKeyID),
                                  nil,
                                  MemoryLayout<EventHotKeyID>.size,
                                  nil,
                                  pointer)
            }
            guard err == noErr else { return OSStatus(eventNotHandledErr) }
            if let hotKey = GlobalHotKey.registry[hotKeyID.id] {
                DispatchQueue.main.async { hotKey.action() }
                return noErr
            }
            return OSStatus(eventNotHandledErr)
        }, 1, &eventType, nil, nil)
    }
}

/// 快捷键常量
enum HotKeys {
    static let optionSpaceCode = UInt32(kVK_Space)
    static let optionSpaceModifiers = UInt32(optionKey)

    static let pasteAlternateCode = UInt32(kVK_ANSI_V)
    static let pasteAlternateModifiers = UInt32(cmdKey | shiftKey)
}
