import CryptoKit
import Foundation

public final class ClipStore {

    public static let shared = ClipStore()

    private let lock = NSLock()
    private var _items: [ClipItem] = []
    private var _categories: [String] = []
    private var _settings = Settings()
    private var lastLoadedMTime: Date?

    private let saveQueue = DispatchQueue(label: "app.clipstash.save")
    private var pendingSave: DispatchWorkItem?

    private struct StoreFile: Codable {
        var version: Int
        var items: [ClipItem]
        var categories: [String]
    }

    public init() {
        AppPaths.ensureDirectories()
        loadFromDisk()
    }

    // MARK: - 读取

    public var items: [ClipItem] {
        lock.lock(); defer { lock.unlock() }
        return _items
    }

    public var settings: Settings {
        get { lock.lock(); defer { lock.unlock() }; return _settings }
        set {
            lock.lock(); _settings = newValue; lock.unlock()
            saveSettings()
            scheduleSave()
        }
    }

    public var categories: [String] {
        lock.lock(); defer { lock.unlock() }
        var seen = Set(_categories)
        var result = _categories
        for item in _items {
            if let c = item.category, !c.isEmpty, !seen.contains(c) {
                seen.insert(c)
                result.append(c)
            }
        }
        return result
    }

    public func item(id: UUID) -> ClipItem? {
        lock.lock(); defer { lock.unlock() }
        return _items.first { $0.id == id }
    }

    // MARK: - 载入 / 保存

    private func loadFromDisk() {
        let fm = FileManager.default
        if let attrs = try? fm.attributesOfItem(atPath: AppPaths.storeURL.path),
           let mtime = attrs[.modificationDate] as? Date {
            lastLoadedMTime = mtime
        }
        guard let data = try? Data(contentsOf: AppPaths.storeURL) else { return }
        guard let file = try? JSONDecoder().decode(StoreFile.self, from: data) else { return }
        lock.lock()
        _items = file.items.sorted { $0.createdAt > $1.createdAt }
        _categories = file.categories
        lock.unlock()

        if let data = try? Data(contentsOf: AppPaths.settingsURL),
           let decoded = try? JSONDecoder().decode(Settings.self, from: data) {
            lock.lock(); _settings = decoded; lock.unlock()
        }
    }

    public func scheduleSave() {
        lock.lock(); defer { lock.unlock() }
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.writeToDisk() }
        pendingSave = work
        saveQueue.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    public func flush() {
        lock.lock()
        let work = pendingSave
        pendingSave = nil
        lock.unlock()
        work?.cancel()
        writeToDisk()
    }

    private func writeToDisk() {
        lock.lock()
        let file = StoreFile(version: 1, items: _items, categories: _categories)
        lock.unlock()
        AppPaths.ensureDirectories()
        guard let data = try? JSONEncoder().encode(file) else { return }
        let tmp = AppPaths.storeURL.appendingPathExtension("tmp")
        do {
            try data.write(to: tmp, options: .atomic)
            _ = try FileManager.default.replaceItemAt(AppPaths.storeURL, withItemAt: tmp)
        } catch {
            try? data.write(to: AppPaths.storeURL, options: .atomic)
        }
        if let attrs = try? FileManager.default.attributesOfItem(atPath: AppPaths.storeURL.path),
           let mtime = attrs[.modificationDate] as? Date {
            lastLoadedMTime = mtime
        }
    }

    private func saveSettings() {
        lock.lock(); let s = _settings; lock.unlock()
        guard let data = try? JSONEncoder().encode(s) else { return }
        try? data.write(to: AppPaths.settingsURL, options: .atomic)
    }

    /// 其他进程（命令行）写入后调用；返回是否有变化
    @discardableResult
    public func reloadIfChangedExternally() -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: AppPaths.storeURL.path),
              let mtime = attrs[.modificationDate] as? Date else { return false }
        if let last = lastLoadedMTime, mtime <= last { return false }
        guard let data = try? Data(contentsOf: AppPaths.storeURL),
              let file = try? JSONDecoder().decode(StoreFile.self, from: data) else { return false }
        lock.lock()
        _items = file.items.sorted { $0.createdAt > $1.createdAt }
        _categories = file.categories
        lastLoadedMTime = mtime
        lock.unlock()
        notifyChange()
        return true
    }

    // MARK: - 写入

    @discardableResult
    public func ingest(_ content: ClipContent,
                       sourceApp: String?,
                       sourceBundleID: String?) -> ClipItem? {
        var imageData: Data?
        var hashInput = Data()

        if content.kind == .image, let data = content.imageData {
            guard data.count <= 30 * 1024 * 1024 else { return nil }
            hashInput = data
            imageData = data
        } else if content.kind == .file || content.kind == .folder {
            hashInput = Data(content.filePaths.joined(separator: "|").utf8)
        } else {
            hashInput = Data(normalized(content.text).utf8)
        }

        var hasher = SHA256()
        hasher.update(data: hashInput)
        let hash = Data(hasher.finalize()).base64EncodedString()

        lock.lock()
        if let idx = _items.firstIndex(where: { $0.kind == content.kind && $0.contentHash == hash }) {
            var existing = _items[idx]
            existing.createdAt = Date()
            existing.copyCount += 1
            if existing.sourceApp == nil { existing.sourceApp = sourceApp }
            if existing.sourceBundleID == nil { existing.sourceBundleID = sourceBundleID }
            _items.remove(at: idx)
            _items.insert(existing, at: 0)
            lock.unlock()
            scheduleSave()
            notifyChange()
            return existing
        }
        lock.unlock()

        var imageFileName: String?
        if let imageData {
            AppPaths.ensureDirectories()
            let name = UUID().uuidString + ".png"
            guard FileManager.default.createFile(atPath: AppPaths.imageURL(named: name).path, contents: imageData) else {
                return nil
            }
            imageFileName = name
        }

        let item = ClipItem(kind: content.kind,
                            text: content.text,
                            rtf: content.rtf,
                            imageFile: imageFileName,
                            colorHex: content.colorHex,
                            filePaths: content.filePaths,
                            createdAt: Date(),
                            sourceApp: sourceApp,
                            sourceBundleID: sourceBundleID,
                            contentHash: hash)
        lock.lock()
        _items.insert(item, at: 0)
        pruneLocked()
        lock.unlock()
        scheduleSave()
        notifyChange()
        return item
    }

    /// 命令行 / AI 写入的片段
    @discardableResult
    public func addSnippet(text: String, category: String?, remark: String?) -> ClipItem? {
        guard let content = Classifier.classify(text: text, rtf: nil, colorHex: nil,
                                                imageData: nil, filePaths: []) else { return nil }
        guard var item = ingest(content, sourceApp: "命令行", sourceBundleID: "app.clipstash.cli") else { return nil }
        lock.lock()
        if let idx = _items.firstIndex(where: { $0.id == item.id }) {
            _items[idx].category = category
            _items[idx].remark = remark
            if let remark, !remark.isEmpty { _items[idx].isFavorite = true }
            item = _items[idx]
        }
        if let category, !category.isEmpty, !_categories.contains(category) {
            _categories.append(category)
        }
        lock.unlock()
        scheduleSave()
        notifyChange()
        return item
    }

    public func toggleFavorite(id: UUID) {
        lock.lock()
        if let idx = _items.firstIndex(where: { $0.id == id }) {
            _items[idx].isFavorite.toggle()
        }
        lock.unlock()
        scheduleSave()
        notifyChange()
    }

    public func setCategory(_ category: String?, for id: UUID) {
        lock.lock()
        if let idx = _items.firstIndex(where: { $0.id == id }) {
            _items[idx].category = (category?.isEmpty ?? true) ? nil : category
            if let c = category, !c.isEmpty, !_categories.contains(c) { _categories.append(c) }
        }
        lock.unlock()
        scheduleSave()
        notifyChange()
    }

    public func setOCR(id: UUID, text: String, barcodes: [String]) {
        guard !text.isEmpty || !barcodes.isEmpty else { return }
        lock.lock()
        if let idx = _items.firstIndex(where: { $0.id == id }) {
            if _items[idx].ocrText == nil { _items[idx].ocrText = text }
            if _items[idx].barcodes.isEmpty { _items[idx].barcodes = barcodes }
        }
        lock.unlock()
        scheduleSave()
        notifyChange()
    }

    public func delete(id: UUID) {
        lock.lock()
        var removed: ClipItem?
        if let idx = _items.firstIndex(where: { $0.id == id }) {
            removed = _items.remove(at: idx)
        }
        lock.unlock()
        if let name = removed?.imageFile {
            try? FileManager.default.removeItem(at: AppPaths.imageURL(named: name))
        }
        scheduleSave()
        notifyChange()
    }

    public func clear(keepFavorites: Bool = true) {
        lock.lock()
        let doomed = keepFavorites ? _items.filter { !$0.isFavorite } : _items
        _items.removeAll { !keepFavorites || !$0.isFavorite }
        lock.unlock()
        for item in doomed {
            if let name = item.imageFile {
                try? FileManager.default.removeItem(at: AppPaths.imageURL(named: name))
            }
        }
        scheduleSave()
        notifyChange()
    }

    public func addCategory(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lock.lock()
        if !_categories.contains(trimmed) { _categories.append(trimmed) }
        lock.unlock()
        scheduleSave()
        notifyChange()
    }

    // MARK: - 清理

    private func pruneLocked() {
        let days = _settings.retentionDays
        if days > 0, let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) {
            _items.removeAll { !$0.isFavorite && $0.createdAt < cutoff }
        }
        let limit = max(50, _settings.maxItems)
        if _items.count > limit {
            var overflow = _items.count - limit
            var idx = _items.count - 1
            while overflow > 0 && idx >= 0 {
                if !_items[idx].isFavorite {
                    _items.remove(at: idx)
                    overflow -= 1
                }
                idx -= 1
            }
            if _items.count > limit {
                _items.removeLast(_items.count - limit)
            }
        }
    }

    public func pruneNow() {
        lock.lock()
        let before = _items.count
        pruneLocked()
        let after = _items.count
        lock.unlock()
        if before != after {
            scheduleSave()
            notifyChange()
        }
    }

    // MARK: - 查询

    public func filtered(query: String,
                         kind: ClipKind? = nil,
                         favoritesOnly: Bool = false,
                         category: String? = nil,
                         limit: Int = 500) -> [ClipItem] {
        let tokens = query.lowercased()
            .split(whereSeparator: { $0 == " " || $0 == "\u{3000}" })
            .map(String.init)
        lock.lock()
        let snapshot = _items
        lock.unlock()

        var result = snapshot.filter { item in
            if favoritesOnly && !item.isFavorite { return false }
            if let kind, item.kind != kind { return false }
            if let category, item.category != category { return false }
            if tokens.isEmpty { return true }
            let blob = item.searchBlob
            return tokens.allSatisfy { blob.contains($0) }
        }
        if result.count > limit { result = Array(result.prefix(limit)) }
        return result
    }

    public func stats() -> (count: Int, imageCount: Int, bytes: UInt64) {
        let snapshot = items
        var bytes: UInt64 = 0
        if let enumerator = FileManager.default.enumerator(at: AppPaths.baseDir,
                                                         includingPropertiesForKeys: [.fileSizeKey]) {
            for case let url as URL in enumerator {
                if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    bytes += UInt64(size)
                }
            }
        }
        return (snapshot.count, snapshot.filter { $0.imageFile != nil }.count, bytes)
    }

    // MARK: - 辅助

    private func normalized(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\u{3000}" })
            .joined(separator: " ")
    }

    private func notifyChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .clipStoreDidChange, object: nil)
        }
    }
}

// MARK: - 去重 key

extension ClipItem {
    var dedupeKey: String {
        if let contentHash { return kind.rawValue + ":" + contentHash }
        let base: String
        if !filePaths.isEmpty {
            base = filePaths.joined(separator: "|")
        } else {
            base = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var hasher = SHA256()
        hasher.update(data: Data(base.utf8))
        return kind.rawValue + ":" + Data(hasher.finalize()).base64EncodedString()
    }
}
