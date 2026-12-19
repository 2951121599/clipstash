// 生成 App 图标（橙色渐变 + 白色剪贴板），输出 iconset 目录
import AppKit

let arguments = CommandLine.arguments
guard arguments.count > 1 else {
    FileHandle.standardError.write(Data("用法: swift make_icon.swift <输出目录>\n".utf8))
    exit(1)
}

let outDir = URL(fileURLWithPath: arguments[1], isDirectory: true)
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func render(size: Int) -> Data? {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: size, pixelsHigh: size,
                                     bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high

    let s = CGFloat(size)
    let rect = NSRect(x: 0, y: 0, width: s, height: s)

    // 背景：圆角矩形 + 斜向渐变
    let inset = s * 0.035
    let bg = rect.insetBy(dx: inset, dy: inset)
    let radius = s * 0.225
    let path = NSBezierPath(roundedRect: bg, xRadius: radius, yRadius: radius)
    path.addClip()

    let top = NSColor(srgbRed: 1.00, green: 0.72, blue: 0.30, alpha: 1)
    let bottom = NSColor(srgbRed: 0.94, green: 0.42, blue: 0.13, alpha: 1)
    NSGradient(starting: top, ending: bottom)?.draw(in: bg, angle: -78)

    // 顶部柔和高光（线性渐变，避免出现横向接缝）
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.22),
                        NSColor.white.withAlphaComponent(0.0)])?
        .draw(in: bg, angle: -90)

    NSGraphicsContext.restoreGraphicsState()

    // 前景剪贴板
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx

    let bodyRect = NSRect(x: s * 0.285, y: s * 0.185, width: s * 0.43, height: s * 0.565)
    let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: s * 0.075, yRadius: s * 0.075)
    NSColor.white.withAlphaComponent(0.16).setFill()
    bodyPath.fill()
    NSColor.white.withAlphaComponent(0.96).setStroke()
    bodyPath.lineWidth = max(1, s * 0.032)
    bodyPath.stroke()

    // 顶部夹子
    let clipRect = NSRect(x: s * 0.405, y: s * 0.695, width: s * 0.19, height: s * 0.095)
    let clipPath = NSBezierPath(roundedRect: clipRect, xRadius: s * 0.032, yRadius: s * 0.032)
    NSColor.white.withAlphaComponent(0.97).setFill()
    clipPath.fill()

    // 三条内容线
    if size >= 32 {
        let lineWidth = max(1, s * 0.036)
        let ys = [s * 0.585, s * 0.475, s * 0.365]
        let ends = [s * 0.665, s * 0.640, s * 0.575]
        for (y, endX) in zip(ys, ends) {
            let line = NSBezierPath()
            line.move(to: NSPoint(x: s * 0.355, y: y))
            line.line(to: NSPoint(x: endX, y: y))
            line.lineWidth = lineWidth
            line.lineCapStyle = .round
            NSColor.white.withAlphaComponent(0.92).setStroke()
            line.stroke()
        }
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let mappings: [(Int, String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png"),
]

for (size, name) in mappings {
    guard let data = render(size: size) else { continue }
    try? data.write(to: outDir.appendingPathComponent(name))
}

print("图标已生成：\(outDir.path)")
