// Usage: swift scripts/make-icon.swift <icon.svg> <out.icns>
import AppKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("make-icon: \(message)\n".utf8))
    exit(1)
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else { fail("usage: make-icon.swift <icon.svg> <out.icns>") }
guard let source = NSImage(contentsOfFile: arguments[1]) else { fail("cannot read \(arguments[1])") }

let files = FileManager.default
let temporary = files.temporaryDirectory.appendingPathComponent("make-icon-\(UUID().uuidString)")
let iconset = temporary.appendingPathComponent("AppIcon.iconset")
try files.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(pixels: Int, to url: URL) throws {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { fail("cannot draw \(pixels) px") }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    source.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()

    guard let png = bitmap.representation(using: .png, properties: [:]) else { fail("cannot encode \(pixels) px") }
    try png.write(to: url)
}

for points in [16, 32, 128, 256, 512] {
    try render(pixels: points, to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try render(pixels: points * 2, to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["--convert", "icns", "--output", arguments[2], iconset.path]
try iconutil.run()
iconutil.waitUntilExit()

try files.removeItem(at: temporary)
guard iconutil.terminationStatus == 0 else { fail("iconutil failed") }
