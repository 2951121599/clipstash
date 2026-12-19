import AppKit
import Combine
import Foundation
import SwiftUI

final class PanelViewModel: ObservableObject {

    let store: ClipStore

    @Published var query: String = "" {
        didSet { if query != oldValue { selection = 0; refresh() } }
    }
    @Published var kindFilter: ClipKind?
    @Published var favoritesOnly: Bool = false
    @Published var categoryFilter: String?
    @Published var items: [ClipItem] = []
    @Published var selection: Int = 0
    @Published var categories: [String] = []
    @Published var availableKinds: [ClipKind] = []
    @Published var totalCount: Int = 0

    weak var panelController: PanelController?
    var previousApp: NSRunningApplication?

    private var observer: NSObjectProtocol?

    init(store: ClipStore = .shared) {
        self.store = store
        observer = NotificationCenter.default.addObserver(
            forName: .clipStoreDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    var selectedItem: ClipItem? {
        guard selection >= 0, selection < items.count else { return nil }
        return items[selection]
    }

    func refresh() {
        let previousID = selectedItem?.id
        items = store.filtered(query: query, kind: kindFilter,
                              favoritesOnly: favoritesOnly,
                              category: categoryFilter,
                              limit: 400)
        categories = store.categories
        totalCount = store.items.count

        var kinds: [ClipKind] = []
        let all = store.items
        for kind in ClipKind.allCases where all.contains(where: { $0.kind == kind }) {
            kinds.append(kind)
        }
        availableKinds = kinds

        if let previousID, let idx = items.firstIndex(where: { $0.id == previousID }) {
            selection = idx
        } else {
            selection = min(selection, max(items.count - 1, 0))
        }
    }

    func resetFilters() {
        kindFilter = nil
        favoritesOnly = false
        categoryFilter = nil
        refresh()
    }

    func moveSelection(_ delta: Int) {
        guard !items.isEmpty else { return }
        selection = min(max(selection + delta, 0), items.count - 1)
    }

    func copyOnly() {
        guard let item = selectedItem else { return }
        PasteboardBridge.write(item)
        panelController?.hide(restoreFocus: false)
    }

    /// isCopyOnly: ⇧Enter 只复制
    func activateSelected(copyOnly: Bool) {
        guard let item = selectedItem else { return }
        PasteboardBridge.write(item)

        if copyOnly || !store.settings.autoPaste {
            panelController?.hide(restoreFocus: false)
            if !copyOnly && !Accessibility.isTrusted {
                Toast.show("已复制到剪贴板，按 ⌘V 粘贴。想要回车直接贴回，请在设置里开启辅助功能。")
                Accessibility.requestIfNeeded()
            }
            return
        }

        guard Accessibility.isTrusted else {
            panelController?.hide(restoreFocus: false)
            Toast.show("已复制到剪贴板。开启辅助功能后，回车可以直接贴回原来的 App。")
            Accessibility.requestIfNeeded()
            return
        }

        let target = previousApp
        panelController?.hide(restoreFocus: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            _ = target?.activate(options: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                Paster.sendPasteKeystroke()
            }
        }
    }

    func deleteSelected() {
        guard let item = selectedItem else { return }
        store.delete(id: item.id)
        refresh()
        selection = min(selection, max(items.count - 1, 0))
    }

    func toggleFavoriteSelected() {
        guard let item = selectedItem else { return }
        store.toggleFavorite(id: item.id)
    }

    func select(index: Int) {
        guard index >= 0, index < items.count else { return }
        selection = index
    }

    func setCategory(_ category: String?, for item: ClipItem) {
        store.setCategory(category, for: item.id)
    }

    func copy(item: ClipItem) {
        PasteboardBridge.write(item)
        Toast.show("已复制到剪贴板")
    }

    func paste(item: ClipItem) {
        PasteboardBridge.write(item)
        let target = previousApp
        panelController?.hide(restoreFocus: false)
        guard Accessibility.isTrusted, store.settings.autoPaste else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            _ = target?.activate(options: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                Paster.sendPasteKeystroke()
            }
        }
    }
}
