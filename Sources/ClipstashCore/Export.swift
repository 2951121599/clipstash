import Foundation

public enum Exporter {

    /// 把条目导出成 Markdown
    public static func markdown(items: [ClipItem], title: String = "Clipstash 导出") -> String {
        var out = "# \(title)\n\n"
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        out += "导出时间：\(formatter.string(from: Date()))　共 \(items.count) 条\n\n"

        for item in items {
            out += "---\n\n"
            var meta = "[\(item.kind.displayName)] \(formatter.string(from: item.createdAt))"
            if let app = item.sourceApp, !app.isEmpty { meta += " · 来自 \(app)" }
            if let category = item.category, !category.isEmpty { meta += " · 分类 \(category)" }
            out += "### \(item.displayTitle)\n\n"
            out += "*\(meta)*\n\n"

            switch item.kind {
            case .image:
                if let path = item.imageURL?.path {
                    out += "![\(item.displayTitle)](\(path))\n\n"
                }
                if let ocr = item.ocrText, !ocr.isEmpty {
                    out += "> 识别文字：\(ocr.replacingOccurrences(of: "\n", with: " "))\n\n"
                }
            case .color:
                out += "`\(item.colorHex ?? "")`\n\n"
            case .file, .folder:
                for path in item.filePaths {
                    out += "- `\(path)`\n"
                }
                out += "\n"
            case .code, .json:
                out += "```\n\(item.text)\n```\n\n"
            default:
                out += "\(item.text)\n\n"
            }
        }
        return out
    }

    @discardableResult
    public static func write(items: [ClipItem], to url: URL, title: String = "Clipstash 导出") -> Bool {
        let text = markdown(items: items, title: title)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            return true
        } catch {
            return false
        }
    }
}
