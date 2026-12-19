import Foundation

// MARK: - 类型

public enum ClipKind: String, Codable, CaseIterable {
    case text
    case richText
    case link
    case email
    case phone
    case code
    case json
    case color
    case image
    case file
    case folder

    public var displayName: String {
        switch self {
        case .text: return "文本"
        case .richText: return "富文本"
        case .link: return "链接"
        case .email: return "邮箱"
        case .phone: return "电话"
        case .code: return "代码"
        case .json: return "JSON"
        case .color: return "颜色"
        case .image: return "图片"
        case .file: return "文件"
        case .folder: return "文件夹"
        }
    }

    public var symbolName: String {
        switch self {
        case .text: return "text.alignleft"
        case .richText: return "textformat"
        case .link: return "link"
        case .email: return "envelope"
        case .phone: return "phone"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .json: return "curlybraces"
        case .color: return "paintpalette"
        case .image: return "photo"
        case .file: return "doc"
        case .folder: return "folder"
        }
    }
}

// MARK: - 条目

public struct ClipItem: Codable, Identifiable, Equatable {
    public var id: UUID
    public var kind: ClipKind
    public var text: String
    public var rtf: Data?
    public var imageFile: String?
    public var colorHex: String?
    public var filePaths: [String]
    public var createdAt: Date
    public var isFavorite: Bool
    public var category: String?
    public var sourceApp: String?
    public var sourceBundleID: String?
    public var ocrText: String?
    public var barcodes: [String]
    public var copyCount: Int
    public var remark: String?
    /// 内容指纹，用于去重
    public var contentHash: String?

    public init(
        id: UUID = UUID(),
        kind: ClipKind,
        text: String = "",
        rtf: Data? = nil,
        imageFile: String? = nil,
        colorHex: String? = nil,
        filePaths: [String] = [],
        createdAt: Date = Date(),
        isFavorite: Bool = false,
        category: String? = nil,
        sourceApp: String? = nil,
        sourceBundleID: String? = nil,
        ocrText: String? = nil,
        barcodes: [String] = [],
        copyCount: Int = 1,
        remark: String? = nil,
        contentHash: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.rtf = rtf
        self.imageFile = imageFile
        self.colorHex = colorHex
        self.filePaths = filePaths
        self.createdAt = createdAt
        self.isFavorite = isFavorite
        self.category = category
        self.sourceApp = sourceApp
        self.sourceBundleID = sourceBundleID
        self.ocrText = ocrText
        self.barcodes = barcodes
        self.copyCount = copyCount
        self.remark = remark
        self.contentHash = contentHash
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, text, rtf, imageFile, colorHex, filePaths, createdAt
        case isFavorite, category, sourceApp, sourceBundleID, ocrText, barcodes, copyCount, remark, contentHash
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        kind = (try? c.decode(ClipKind.self, forKey: .kind)) ?? .text
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        rtf = try? c.decodeIfPresent(Data.self, forKey: .rtf)
        imageFile = try? c.decodeIfPresent(String.self, forKey: .imageFile)
        colorHex = try? c.decodeIfPresent(String.self, forKey: .colorHex)
        filePaths = (try? c.decode([String].self, forKey: .filePaths)) ?? []
        createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? Date()
        isFavorite = (try? c.decode(Bool.self, forKey: .isFavorite)) ?? false
        category = try? c.decodeIfPresent(String.self, forKey: .category)
        sourceApp = try? c.decodeIfPresent(String.self, forKey: .sourceApp)
        sourceBundleID = try? c.decodeIfPresent(String.self, forKey: .sourceBundleID)
        ocrText = try? c.decodeIfPresent(String.self, forKey: .ocrText)
        barcodes = (try? c.decode([String].self, forKey: .barcodes)) ?? []
        copyCount = (try? c.decode(Int.self, forKey: .copyCount)) ?? 1
        remark = try? c.decodeIfPresent(String.self, forKey: .remark)
        contentHash = try? c.decodeIfPresent(String.self, forKey: .contentHash)
    }

    /// 搜索命中的全部文本
    public var searchBlob: String {
        var parts: [String] = []
        if let remark, !remark.isEmpty { parts.append(remark) }
        parts.append(text)
        if let ocrText, !ocrText.isEmpty { parts.append(ocrText) }
        if !filePaths.isEmpty { parts.append(filePaths.map { ($0 as NSString).lastPathComponent }.joined(separator: " ")) }
        if let category { parts.append(category) }
        if let sourceApp { parts.append(sourceApp) }
        if !barcodes.isEmpty { parts.append(barcodes.joined(separator: " ")) }
        return parts.joined(separator: "\n").lowercased()
    }

    /// 列表主标题
    public var displayTitle: String {
        if let remark, !remark.isEmpty { return remark }
        switch kind {
        case .image:
            if let ocrText, !ocrText.isEmpty {
                return ocrText.split(separator: "\n").first.map(String.init) ?? "图片"
            }
            return "图片"
        case .file, .folder:
            if let first = filePaths.first {
                let name = (first as NSString).lastPathComponent
                let unit = kind == .folder ? "个文件夹" : "个文件"
                return filePaths.count > 1 ? "\(name) 等 \(filePaths.count) \(unit)" : name
            }
            return kind.displayName
        case .color:
            return colorHex?.uppercased() ?? "颜色"
        default:
            let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
                .split(separator: "\n", omittingEmptySubsequences: true)
                .first.map(String.init) ?? ""
            return line.isEmpty ? kind.displayName : line
        }
    }

    /// 列表副标题
    public var displaySubtitle: String {
        switch kind {
        case .image:
            if let ocrText, !ocrText.isEmpty {
                let lines = ocrText.components(separatedBy: "\n")
                let rest = lines.count > 1
                    ? lines.dropFirst().joined(separator: "  ").trimmingCharacters(in: .whitespaces)
                    : ""
                if !rest.isEmpty {
                    return rest.count > 200 ? String(rest.prefix(200)) + "…" : rest
                }
            }
            return "截图或复制的图片"
        case .file, .folder:
            return filePaths.map { ($0 as NSString).lastPathComponent }.joined(separator: "  ")
        case .color:
            return "颜色值，点一下即可复制"
        case .link:
            return "网页链接"
        case .email:
            return "邮箱地址"
        case .phone:
            return "电话号码"
        default:
            let lines = text.components(separatedBy: "\n")
            if lines.count > 1 {
                let rest = lines.dropFirst()
                    .joined(separator: "  ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !rest.isEmpty {
                    return rest.count > 200 ? String(rest.prefix(200)) + "…" : rest
                }
            }
            let count = text.count
            return count > 0 ? "\(count) 个字符" : kind.displayName
        }
    }

    /// 图片文件位置
    public var imageURL: URL? {
        imageFile.map { AppPaths.imageURL(named: $0) }
    }

    /// 单行内容预览（用于粘贴 / 命令行输出）
    public var plainText: String {
        if !text.isEmpty { return text }
        if let ocrText { return ocrText }
        return filePaths.joined(separator: "\n")
    }
}

// MARK: - 配置

public struct Settings: Codable {
    public var retentionDays: Int
    public var maxItems: Int
    public var ignoreBundleIDs: [String]
    public var sensitiveWords: [String]
    public var clearOnQuit: Bool
    public var ocrEnabled: Bool
    public var monitoringPaused: Bool
    public var launchAtLogin: Bool
    public var autoPaste: Bool

    public static let defaultIgnoreBundleIDs = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop",
        "org.keepassxc.keepassxc",
        "com.apple.keychainaccess",
        "com.apple.SecurityAgent",
        "com.apple.Passwords",
        "com.apple.Safari.PasswordManager",
    ]

    public init(
        retentionDays: Int = 30,
        maxItems: Int = 2000,
        ignoreBundleIDs: [String] = Settings.defaultIgnoreBundleIDs,
        sensitiveWords: [String] = [],
        clearOnQuit: Bool = false,
        ocrEnabled: Bool = true,
        monitoringPaused: Bool = false,
        launchAtLogin: Bool = false,
        autoPaste: Bool = true
    ) {
        self.retentionDays = retentionDays
        self.maxItems = maxItems
        self.ignoreBundleIDs = ignoreBundleIDs
        self.sensitiveWords = sensitiveWords
        self.clearOnQuit = clearOnQuit
        self.ocrEnabled = ocrEnabled
        self.monitoringPaused = monitoringPaused
        self.launchAtLogin = launchAtLogin
        self.autoPaste = autoPaste
    }

    private enum CodingKeys: String, CodingKey {
        case retentionDays, maxItems, ignoreBundleIDs, sensitiveWords
        case clearOnQuit, ocrEnabled, monitoringPaused, launchAtLogin, autoPaste
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        retentionDays = (try? c.decode(Int.self, forKey: .retentionDays)) ?? d.retentionDays
        maxItems = (try? c.decode(Int.self, forKey: .maxItems)) ?? d.maxItems
        ignoreBundleIDs = (try? c.decode([String].self, forKey: .ignoreBundleIDs)) ?? d.ignoreBundleIDs
        sensitiveWords = (try? c.decode([String].self, forKey: .sensitiveWords)) ?? d.sensitiveWords
        clearOnQuit = (try? c.decode(Bool.self, forKey: .clearOnQuit)) ?? d.clearOnQuit
        ocrEnabled = (try? c.decode(Bool.self, forKey: .ocrEnabled)) ?? d.ocrEnabled
        monitoringPaused = (try? c.decode(Bool.self, forKey: .monitoringPaused)) ?? d.monitoringPaused
        launchAtLogin = (try? c.decode(Bool.self, forKey: .launchAtLogin)) ?? d.launchAtLogin
        autoPaste = (try? c.decode(Bool.self, forKey: .autoPaste)) ?? d.autoPaste
    }
}

// MARK: - 通知

public extension Notification.Name {
    static let clipStoreDidChange = Notification.Name("app.clipstash.storeDidChange")
    static let clipStoreExternallyChanged = Notification.Name("app.clipstash.storeExternallyChanged")
    static let clipstashTogglePanel = Notification.Name("app.clipstash.togglePanel")
    static let clipstashOpenSettings = Notification.Name("app.clipstash.openSettings")
}

/// 其他进程（命令行）写入后广播的通知名
public let clipstashDistributedStoreChanged = "app.clipstash.distributedStoreChanged"
