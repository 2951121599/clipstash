import AppKit
import Foundation

// MARK: - 小工具

let store = ClipStore.shared
let isoFormatter: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    return f
}()

func out(_ text: String) {
    FileHandle.standardOutput.write(Data((text + "\n").utf8))
}

func fail(_ message: String, code: Int32 = 1, json: Bool = false) -> Never {
    if json {
        let payload: [String: Any] = ["ok": false, "error": message]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
           let text = String(data: data, encoding: .utf8) {
            out(text)
        }
    } else {
        FileHandle.standardError.write(Data(("pasteless: " + message + "\n").utf8))
    }
    exit(code)
}

func notifyApp() {
    DistributedNotificationCenter.default().postNotificationName(
        NSNotification.Name(clipstashDistributedStoreChanged),
        object: nil, userInfo: nil, deliverImmediately: true)
}

func parseSince(_ text: String) -> Date? {
    let pattern = "^([0-9]+)([mhdw])$"
    guard let regex = try? NSRegularExpression(pattern: pattern),
          let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
          let numberRange = Range(match.range(at: 1), in: text),
          let unitRange = Range(match.range(at: 2), in: text),
          let value = Int(text[numberRange]) else { return nil }
    let unit = String(text[unitRange])
    let seconds: TimeInterval
    switch unit {
    case "m": seconds = 60
    case "h": seconds = 3600
    case "d": seconds = 86400
    case "w": seconds = 604800
    default: return nil
    }
    return Date().addingTimeInterval(-Double(value) * seconds)
}

func jsonObject(for item: ClipItem) -> [String: Any] {
    var dict: [String: Any] = [
        "id": item.id.uuidString,
        "kind": item.kind.rawValue,
        "kindName": item.kind.displayName,
        "title": item.displayTitle,
        "text": item.plainText,
        "createdAt": isoFormatter.string(from: item.createdAt),
        "favorite": item.isFavorite,
        "copyCount": item.copyCount,
    ]
    if let category = item.category { dict["category"] = category }
    if let remark = item.remark { dict["remark"] = remark }
    if let app = item.sourceApp { dict["sourceApp"] = app }
    if let ocr = item.ocrText { dict["ocr"] = ocr }
    if !item.barcodes.isEmpty { dict["barcodes"] = item.barcodes }
    if let path = item.imageURL?.path { dict["imagePath"] = path }
    if !item.filePaths.isEmpty { dict["filePaths"] = item.filePaths }
    if let hex = item.colorHex { dict["color"] = hex }
    return dict
}

func printJSON(_ object: Any) {
    if let data = try? JSONSerialization.data(withJSONObject: object,
                                              options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
       let text = String(data: data, encoding: .utf8) {
        out(text)
    }
}

func shortPreview(_ item: ClipItem, width: Int = 60) -> String {
    var text = item.displayTitle.replacingOccurrences(of: "\n", with: " ")
    if text.count > width { text = String(text.prefix(width)) + "…" }
    return text
}

func humanLine(_ item: ClipItem) -> String {
    let time = TimeFormat.relative(item.createdAt)
    var meta = "[\(item.kind.displayName)] \(time)"
    if let category = item.category { meta += " · #\(category)" }
    if let app = item.sourceApp { meta += " · \(app)" }
    let star = item.isFavorite ? "★ " : ""
    return "\(star)\(shortPreview(item))\n    \(meta) · \(item.id.uuidString.prefix(8))"
}

// MARK: - 参数解析

struct Options {
    var positional: [String] = []
    var values: [String: String] = [:]
    var flags: Set<String> = []

    func string(_ key: String) -> String? { values[key] }
    func int(_ key: String, default def: Int) -> Int { values[key].flatMap(Int.init) ?? def }
    func has(_ key: String) -> Bool { flags.contains(key) }
}

let valueKeys: Set<String> = ["n", "type", "category", "since", "remark", "out", "id", "limit"]

func parseOptions(_ args: [String]) -> Options {
    var options = Options()
    var index = 0
    while index < args.count {
        let arg = args[index]
        if arg.hasPrefix("--") {
            let body = String(arg.dropFirst(2))
            if let equals = body.firstIndex(of: "=") {
                let key = String(body[body.startIndex..<equals])
                options.values[key] = String(body[body.index(after: equals)...])
            } else if valueKeys.contains(body), index + 1 < args.count {
                options.values[body] = args[index + 1]
                index += 1
            } else {
                options.flags.insert(body)
            }
        } else if arg.hasPrefix("-"), arg.count == 2 {
            let key = String(arg.dropFirst())
            if valueKeys.contains(key), index + 1 < args.count {
                options.values[key] = args[index + 1]
                index += 1
            } else {
                options.flags.insert(key)
            }
        } else {
            options.positional.append(arg)
        }
        index += 1
    }
    return options
}

// MARK: - 命令

func commandList(_ options: Options) {
    let limit = options.int("n", default: 20)
    var items = store.filtered(query: "", kind: kindFilter(options), category: options.string("category"),
                               limit: limit)
    if let sinceText = options.string("since"), let since = parseSince(sinceText) {
        items = items.filter { $0.createdAt >= since }
    }
    items = Array(items.prefix(limit))

    if options.has("json") {
        printJSON(items.map(jsonObject))
    } else {
        if items.isEmpty { out("没有记录") ; return }
        for item in items { out(humanLine(item)) }
        out("— 共 \(items.count) 条")
    }
}

func kindFilter(_ options: Options) -> ClipKind? {
    guard let raw = options.string("type")?.lowercased() else { return nil }
    return ClipKind(rawValue: raw) ?? ClipKind.allCases.first { $0.displayName == raw }
}

func commandSearch(_ options: Options) {
    let query = options.positional.joined(separator: " ")
    guard !query.isEmpty else { fail("用法：pasteless search <关键词> [--type image] [--since 7d] [-n 5] [--json]", json: options.has("json")) }
    let limit = options.int("n", default: 10)
    var items = store.filtered(query: query, kind: kindFilter(options),
                               category: options.string("category"), limit: 500)
    if let sinceText = options.string("since"), let since = parseSince(sinceText) {
        items = items.filter { $0.createdAt >= since }
    }
    items = Array(items.prefix(limit))
    if options.has("json") {
        printJSON(items.map(jsonObject))
    } else {
        if items.isEmpty { out("没有找到「\(query)」相关的记录") ; return }
        for item in items { out(humanLine(item)) }
    }
}

func commandAdd(_ options: Options) {
    var text = options.positional.joined(separator: " ")
    if text.isEmpty, isatty(0) == 0 {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        text = String(data: data, encoding: .utf8) ?? ""
    }
    text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { fail("用法：pbpaste | pasteless add --category prompts --remark \"代码审查\"", json: options.has("json")) }

    let category = options.string("category")
    let remark = options.string("remark")
    guard let item = store.addSnippet(text: text, category: category, remark: remark) else {
        fail("保存失败", json: options.has("json"))
    }
    store.flush()
    notifyApp()

    if options.has("json") {
        printJSON(jsonObject(for: item))
    } else {
        out("已保存到 #\(category ?? "未分类")：\(shortPreview(item, width: 40))（\(item.id.uuidString.prefix(8))）")
    }
}

func resolveItem(_ options: Options) -> ClipItem? {
    if let raw = options.string("id"), let uuid = UUID(uuidString: raw) {
        return store.item(id: uuid)
    }
    let query = options.positional.joined(separator: " ")
    let category = options.string("category")
    if query.isEmpty && category == nil { return nil }
    let items = store.filtered(query: query, kind: kindFilter(options), category: category, limit: 50)
    return items.first
}

func commandGet(_ options: Options) {
    guard let item = resolveItem(options) else {
        fail("没找到对应的记录", code: 2, json: options.has("json"))
    }
    if options.has("json") {
        printJSON(jsonObject(for: item))
        return
    }
    switch item.kind {
    case .image:
        if let path = item.imageURL?.path { out(path) }
        if let ocr = item.ocrText { FileHandle.standardError.write(Data((ocr + "\n").utf8)) }
    case .file, .folder:
        out(item.filePaths.joined(separator: "\n"))
    default:
        FileHandle.standardOutput.write(Data(item.plainText.utf8))
        if !item.plainText.hasSuffix("\n") { out("") }
    }
}

func commandCopy(_ options: Options) {
    guard let item = resolveItem(options) else {
        fail("没找到对应的记录", code: 2, json: options.has("json"))
    }
    guard PasteboardBridge.write(item) else { fail("写入剪切板失败", json: options.has("json")) }
    if options.has("json") {
        printJSON(["ok": true, "id": item.id.uuidString])
    } else {
        out("已放入剪贴板：\(shortPreview(item, width: 40))")
    }
}

func commandExport(_ options: Options) {
    var items = store.filtered(query: "", category: options.string("category"), limit: 5000)
    if let sinceText = options.string("since"), let since = parseSince(sinceText) {
        items = items.filter { $0.createdAt >= since }
    }
    if options.has("favorites") {
        items = items.filter { $0.isFavorite }
    }
    let markdown = Exporter.markdown(items: items,
                                     title: options.string("category").map { "Clipstash 导出 · \($0)" } ?? "Clipstash 导出")
    if let path = options.string("out") {
        do {
            try markdown.write(to: URL(fileURLWithPath: path), atomically: true, encoding: .utf8)
            out("已导出 \(items.count) 条到 \(path)")
        } catch {
            fail("写入失败：\(error.localizedDescription)", json: options.has("json"))
        }
    } else {
        FileHandle.standardOutput.write(Data(markdown.utf8))
    }
}

func commandRemove(_ options: Options) {
    if options.has("all") {
        let keepFavorites = !options.has("everything")
        store.clear(keepFavorites: keepFavorites)
        store.flush()
        notifyApp()
        out(keepFavorites ? "已清空历史（保留收藏）" : "已全部清空")
        return
    }
    guard let item = resolveItem(options) else { fail("没找到对应的记录", code: 2) }
    store.delete(id: item.id)
    store.flush()
    notifyApp()
    out("已删除：\(shortPreview(item, width: 40))")
}

// MARK: - MCP

func mcpResponse(id: Any?, result: [String: Any]) -> String {
    var payload: [String: Any] = ["jsonrpc": "2.0", "result": result]
    if let id { payload["id"] = id }
    let data = try? JSONSerialization.data(withJSONObject: payload, options: [.withoutEscapingSlashes])
    return String(data: data ?? Data(), encoding: .utf8) ?? "{}"
}

func mcpError(id: Any?, code: Int, message: String) -> String {
    var payload: [String: Any] = ["jsonrpc": "2.0",
                                  "error": ["code": code, "message": message]]
    if let id { payload["id"] = id }
    let data = try? JSONSerialization.data(withJSONObject: payload, options: [.withoutEscapingSlashes])
    return String(data: data ?? Data(), encoding: .utf8) ?? "{}"
}

let mcpTools: [[String: Any]] = [
    [
        "name": "pasteless_search",
        "description": "搜索本机剪贴板历史，包含图片里 OCR 出的文字。返回条目 id、类型、标题和时间。",
        "inputSchema": [
            "type": "object",
            "properties": [
                "query": ["type": "string", "description": "关键词，可留空表示最近记录"],
                "type": ["type": "string", "description": "可选类型：text/link/image/file/color/code/json 等"],
                "limit": ["type": "number", "description": "返回条数，默认 10"],
            ],
            "required": [],
        ],
    ],
    [
        "name": "pasteless_get",
        "description": "按关键词、分类或条目 id 取出剪贴内容的正文。",
        "inputSchema": [
            "type": "object",
            "properties": [
                "query": ["type": "string", "description": "关键词"],
                "category": ["type": "string", "description": "按分类取"],
                "id": ["type": "string", "description": "条目 id"],
            ],
            "required": [],
        ],
    ],
    [
        "name": "pasteless_add",
        "description": "把一段文本存进剪贴板历史，可指定分类和备注，常用于保存提示词与常用片段。",
        "inputSchema": [
            "type": "object",
            "properties": [
                "text": ["type": "string", "description": "要保存的文本"],
                "category": ["type": "string", "description": "分类名，不存在会自动创建"],
                "remark": ["type": "string", "description": "备注/标题"],
            ],
            "required": ["text"],
        ],
    ],
    [
        "name": "pasteless_copy",
        "description": "把某条剪贴记录放进系统剪贴板。",
        "inputSchema": [
            "type": "object",
            "properties": [
                "query": ["type": "string", "description": "关键词"],
                "id": ["type": "string", "description": "条目 id"],
            ],
            "required": [],
        ],
    ],
]

func mcpCallTool(name: String, arguments: [String: Any]) -> [String: Any] {
    func textResult(_ text: String) -> [String: Any] {
        ["content": [["type": "text", "text": text]], "isError": false]
    }

    switch name {
    case "pasteless_search":
        let query = arguments["query"] as? String ?? ""
        let limit = (arguments["limit"] as? Int) ?? Int(arguments["limit"] as? Double ?? 10)
        var items = store.filtered(query: query,
                                   kind: (arguments["type"] as? String).flatMap { ClipKind(rawValue: $0) },
                                   limit: limit)
        items = Array(items.prefix(limit))
        if items.isEmpty { return textResult("没有匹配的记录") }
        let lines = items.enumerated().map { index, item in
            "\(index + 1). [\(item.kind.displayName)] \(item.displayTitle.replacingOccurrences(of: "\n", with: " "))\n   id: \(item.id.uuidString)\n   时间: \(TimeFormat.absolute(item.createdAt))"
        }
        return textResult(lines.joined(separator: "\n"))

    case "pasteless_get":
        var item: ClipItem?
        if let raw = arguments["id"] as? String, let uuid = UUID(uuidString: raw) {
            item = store.item(id: uuid)
        } else {
            let query = arguments["query"] as? String ?? ""
            let category = arguments["category"] as? String
            item = store.filtered(query: query, category: category, limit: 1).first
        }
        guard let item else { return ["content": [["type": "text", "text": "没找到对应的记录"]], "isError": true] }
        return textResult(item.plainText)

    case "pasteless_add":
        guard let text = arguments["text"] as? String, !text.isEmpty else {
            return ["content": [["type": "text", "text": "text 不能为空"]], "isError": true]
        }
        guard let item = store.addSnippet(text: text,
                                          category: arguments["category"] as? String,
                                          remark: arguments["remark"] as? String) else {
            return ["content": [["type": "text", "text": "保存失败"]], "isError": true]
        }
        store.flush()
        notifyApp()
        return textResult("已保存，id: \(item.id.uuidString)")

    case "pasteless_copy":
        var item: ClipItem?
        if let raw = arguments["id"] as? String, let uuid = UUID(uuidString: raw) {
            item = store.item(id: uuid)
        } else {
            item = store.filtered(query: arguments["query"] as? String ?? "", limit: 1).first
        }
        guard let item, PasteboardBridge.write(item) else {
            return ["content": [["type": "text", "text": "没有可复制的记录"]], "isError": true]
        }
        return textResult("已放入剪贴板")

    default:
        return ["content": [["type": "text", "text": "未知工具 \(name)"]], "isError": true]
    }
}

func runMCPServer() {
    while let line = readLine(strippingNewline: true) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
        let method = object["method"] as? String ?? ""
        let id = object["id"]
        let params = object["params"] as? [String: Any] ?? [:]

        switch method {
        case "initialize":
            out(mcpResponse(id: id, result: [
                "protocolVersion": "2024-11-05",
                "capabilities": ["tools": [:]],
                "serverInfo": ["name": "pasteless", "version": "1.0.0"],
            ]))
        case "notifications/initialized", "notifications/cancelled":
            continue
        case "tools/list":
            out(mcpResponse(id: id, result: ["tools": mcpTools]))
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            out(mcpResponse(id: id, result: mcpCallTool(name: name, arguments: args)))
        case "ping":
            out(mcpResponse(id: id, result: [:]))
        default:
            if id != nil {
                out(mcpError(id: id, code: -32601, message: "未知方法：\(method)"))
            }
        }
    }
}

// MARK: - 帮助

let helpText = """
pasteless — Clipstash 的剪贴板命令行

用法:
  pasteless list [-n 20] [--type 类型] [--json]
  pasteless search <关键词> [--type image] [--since 7d] [-n 5] [--json]
  pasteless add [文本] [--category 分类] [--remark 备注]      （不带文本时从标准输入读）
  pasteless get <关键词> | --category 分类 | --id <id>
  pasteless copy <关键词> | --id <id>
  pasteless export [--category 分类] [--since 7d] [--out 文件.md]
  pasteless remove <关键词> | --id <id> | --all [--everything]
  pasteless panel                  让菜单栏 App 弹出面板
  pasteless settings               打开 App 设置窗口
  pasteless path
  pasteless mcp                    作为 MCP 服务运行（stdio）

示例:
  pbpaste | pasteless add --category prompts --remark "代码审查"
  pasteless get --category prompts "代码审查"
  pasteless search "发票" --type image --since 7d -n 5 --json
  claude mcp add pasteless -- pasteless mcp

类型: \(ClipKind.allCases.map { $0.rawValue }.joined(separator: ", "))
数据目录: \(AppPaths.baseDir.path)
"""

// MARK: - 入口

let arguments = Array(CommandLine.arguments.dropFirst())
guard let command = arguments.first else {
    out(helpText)
    exit(0)
}

let options = parseOptions(Array(arguments.dropFirst()))

switch command {
case "list", "ls":
    commandList(options)
case "search", "s":
    commandSearch(options)
case "add", "save":
    commandAdd(options)
case "get", "cat":
    commandGet(options)
case "copy", "cp":
    commandCopy(options)
case "export":
    commandExport(options)
case "remove", "rm", "delete":
    commandRemove(options)
case "path":
    out(AppPaths.baseDir.path)
case "settings":
    DistributedNotificationCenter.default().postNotificationName(
        NSNotification.Name("app.clipstash.openSettings"),
        object: nil, userInfo: nil, deliverImmediately: true)
    out("已打开设置")
case "panel":
    DistributedNotificationCenter.default().postNotificationName(
        NSNotification.Name("app.clipstash.togglePanel"),
        object: nil, userInfo: nil, deliverImmediately: true)
    out("已唤起面板")
case "mcp":
    runMCPServer()
case "help", "--help", "-h":
    out(helpText)
case "version", "--version":
    out("pasteless 1.0.0")
default:
    fail("未知命令 \(command)，运行 pasteless help 查看用法")
}
