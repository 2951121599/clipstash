import AppKit
import Foundation

/// 轮询系统剪切板，把新内容收进仓库
final class ClipboardWatcher {

    private let store: ClipStore
    private var timer: Timer?
    private var lastChangeCount: Int
    private var ocrInFlight = 0

    init(store: ClipStore) {
        self.store = store
        self.lastChangeCount = NSPasteboard.general.changeCount
    }

    func start() {
        stop()
        let timer = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount

        guard !store.settings.monitoringPaused else { return }
        guard let content = PasteboardBridge.read(pasteboard) else { return }

        if content.text.utf8.count > 1_500_000 { return }
        if isSensitive(content.text) { return }

        let front = NSWorkspace.shared.frontmostApplication
        let bundleID = front?.bundleIdentifier

        if let bundleID {
            if bundleID == Bundle.main.bundleIdentifier { return }
            if store.settings.ignoreBundleIDs.contains(bundleID) { return }
        }

        guard let item = store.ingest(content,
                                      sourceApp: front?.localizedName,
                                      sourceBundleID: bundleID) else { return }

        if item.kind == .image, item.ocrText == nil,
           let data = content.imageData, store.settings.ocrEnabled, ocrInFlight < 2 {
            ocrInFlight += 1
            OCR.recognize(imageData: data) { [weak self] text, codes in
                self?.ocrInFlight = max(0, (self?.ocrInFlight ?? 1) - 1)
                self?.store.setOCR(id: item.id, text: text, barcodes: codes)
            }
        }
    }

    private func isSensitive(_ text: String) -> Bool {
        let words = store.settings.sensitiveWords
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !words.isEmpty, !text.isEmpty else { return false }
        let lower = text.lowercased()
        return words.contains { lower.contains($0.lowercased()) }
    }
}
