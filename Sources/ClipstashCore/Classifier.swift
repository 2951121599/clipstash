import AppKit
import Foundation

// MARK: - 一次复制读出来的内容

public struct ClipContent {
    public var kind: ClipKind
    public var text: String
    public var rtf: Data?
    public var colorHex: String?
    public var imageData: Data?
    public var filePaths: [String]

    public init(kind: ClipKind, text: String = "", rtf: Data? = nil, colorHex: String? = nil,
                imageData: Data? = nil, filePaths: [String] = []) {
        self.kind = kind
        self.text = text
        self.rtf = rtf
        self.colorHex = colorHex
        self.imageData = imageData
        self.filePaths = filePaths
    }
}

// MARK: - 分类器

public enum Classifier {

    /// 把剪切板/命令行给的内容归类
    public static func classify(text rawText: String?,
                                rtf: Data?,
                                colorHex: String?,
                                imageData: Data?,
                                filePaths: [String]) -> ClipContent? {
        let fm = FileManager.default

        if !filePaths.isEmpty {
            let allDirs = filePaths.allSatisfy { path in
                var isDir: ObjCBool = false
                return fm.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
            }
            let names = filePaths.map { ($0 as NSString).lastPathComponent }
            return ClipContent(kind: allDirs ? .folder : .file,
                               text: names.joined(separator: "\n"),
                               filePaths: filePaths)
        }

        if let imageData, !imageData.isEmpty {
            return ClipContent(kind: .image, text: "", imageData: imageData)
        }

        if let colorHex, !colorHex.isEmpty {
            return ClipContent(kind: .color, text: colorHex, colorHex: colorHex)
        }

        guard let raw = rawText else {
            if let rtf, !rtf.isEmpty {
                let plain = NSAttributedString(rtf: rtf, documentAttributes: nil)?.string ?? ""
                return ClipContent(kind: .richText, text: plain, rtf: rtf)
            }
            return nil
        }

        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        if isJSON(trimmed) {
            return ClipContent(kind: .json, text: raw)
        }
        if isLink(trimmed) {
            return ClipContent(kind: .link, text: trimmed)
        }
        if isEmail(trimmed) {
            return ClipContent(kind: .email, text: trimmed)
        }
        if isPhone(trimmed) {
            return ClipContent(kind: .phone, text: trimmed)
        }
        if let rtf, isStyledRTF(rtf) {
            return ClipContent(kind: .richText, text: raw, rtf: rtf)
        }
        if isCode(trimmed) {
            return ClipContent(kind: .code, text: raw)
        }
        return ClipContent(kind: .text, text: raw)
    }

    // MARK: 判断

    static func isJSON(_ s: String) -> Bool {
        guard s.count > 1, s.hasPrefix("{") || s.hasPrefix("[") else { return false }
        guard let data = s.data(using: .utf8), data.count < 400_000 else { return false }
        return (try? JSONSerialization.jsonObject(with: data, options: [])) != nil
    }

    static func isLink(_ s: String) -> Bool {
        guard !s.contains("\n"), s.count < 2000 else { return false }
        let lower = s.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") ||
            lower.hasPrefix("ftp://") || lower.hasPrefix("file://") {
            return URL(string: s) != nil
        }
        if lower.hasPrefix("www.") {
            return true
        }
        return false
    }

    static func isEmail(_ s: String) -> Bool {
        guard !s.contains("\n"), s.count < 200 else { return false }
        let pattern = "^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$"
        return s.range(of: pattern, options: .regularExpression) != nil
    }

    static func isPhone(_ s: String) -> Bool {
        guard !s.contains("\n"), s.count <= 24 else { return false }
        let allowed = CharacterSet(charactersIn: "0123456789+-() .")
        guard s.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        let digits = s.filter { $0.isNumber }
        guard digits.count >= 7, digits.count <= 15 else { return false }
        if s.hasPrefix("+") || s.hasPrefix("1") || s.hasPrefix("0") {
            // 至少要有分隔符或足够长，避免把 1234567890123 之外的纯数字当电话
            return digits.count >= 9 || s.contains(" ") || s.contains("-")
        }
        return false
    }

    static func isStyledRTF(_ data: Data) -> Bool {
        guard data.count < 400_000 else { return false }
        guard let head = String(data: data.prefix(4000), encoding: .ascii) else { return false }
        let markers = ["\\b ", "\\i ", "\\cf", "\\fs", "\\ul", "\\strike", "\\highlight"]
        return markers.contains { head.contains($0) }
    }

    static func isCode(_ s: String) -> Bool {
        let strong = [
            "func ", "def ", "class ", "function ", "=>", "});", "};", "#!/",
            "#include", "console.log", "</", "<?", "import ", "SELECT ", "INSERT ",
            "return ", "const ", "let ", "var ", "public ", "private ", "struct ",
            "npm ", "yarn ", "docker ", "git ", "curl ", "sudo ", "brew ",
            "if (", "for (", "while (", "async ", "await ",
        ]
        let symbols = CharacterSet(charactersIn: "{}[]()<>;=+/\\|&$#@_`~^%")
        let hasNewline = s.contains("\n")
        let symbolCount = s.unicodeScalars.filter { symbols.contains($0) }.count
        let ratio = Double(symbolCount) / Double(max(s.count, 1))

        if !hasNewline && s.count < 12 { return false }

        // 单行命令行：git / npm / docker ...
        let commandPrefixes = ["git ", "npm ", "pnpm ", "yarn ", "docker ", "kubectl ",
                               "curl ", "wget ", "ssh ", "scp ", "brew ", "sudo ",
                               "pip ", "python ", "python3 ", "node ", "cargo ", "go ",
                               "make ", "systemctl ", "ffmpeg ", "pbpaste ", "chmod ",
                               "mkdir ", "cd ", "ls ", "rm ", "cp ", "mv "]
        if !hasNewline, commandPrefixes.contains(where: { s.hasPrefix($0) }) { return true }

        let strongHit = strong.contains { s.contains($0) }
        if strongHit && (hasNewline || ratio > 0.06) { return true }
        if hasNewline && ratio > 0.12 { return true }
        // 单行命令行
        if !hasNewline, s.hasPrefix("$ "), s.count > 3 { return true }
        return false
    }
}

// MARK: - 颜色

public extension NSColor {
    /// sRGB 十六进制表示
    func hexRGB() -> String? {
        guard let rgb = usingColorSpace(.sRGB) else { return nil }
        let r = Int((rgb.redComponent * 255).rounded())
        let g = Int((rgb.greenComponent * 255).rounded())
        let b = Int((rgb.blueComponent * 255).rounded())
        if rgb.alphaComponent < 0.999 {
            let a = Int((rgb.alphaComponent * 255).rounded())
            return String(format: "#%02X%02X%02X%02X", r, g, b, a)
        }
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    static func fromHex(_ hex: String) -> NSColor? {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6 || s.count == 8, let value = UInt64(s, radix: 16) else { return nil }
        if s.count == 6 {
            return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                           green: CGFloat((value >> 8) & 0xFF) / 255,
                           blue: CGFloat(value & 0xFF) / 255,
                           alpha: 1)
        }
        return NSColor(srgbRed: CGFloat((value >> 24) & 0xFF) / 255,
                       green: CGFloat((value >> 16) & 0xFF) / 255,
                       blue: CGFloat((value >> 8) & 0xFF) / 255,
                       alpha: CGFloat(value & 0xFF) / 255)
    }
}
