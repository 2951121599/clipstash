import Foundation

public enum AppPaths {
    public static var baseDir: URL {
        if let override = ProcessInfo.processInfo.environment["CLIPSTASH_HOME"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport.appendingPathComponent("Clipstash", isDirectory: true)
    }

    public static var storeURL: URL { baseDir.appendingPathComponent("store.json") }
    public static var settingsURL: URL { baseDir.appendingPathComponent("settings.json") }
    public static var imagesDir: URL { baseDir.appendingPathComponent("images", isDirectory: true) }

    public static func ensureDirectories() {
        let fm = FileManager.default
        for dir in [baseDir, imagesDir] {
            if !fm.fileExists(atPath: dir.path) {
                try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
        }
    }

    public static func imageURL(named name: String) -> URL {
        imagesDir.appendingPathComponent(name)
    }
}
