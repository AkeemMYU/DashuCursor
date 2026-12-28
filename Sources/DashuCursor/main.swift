import AppKit
import ImageIO
import UniformTypeIdentifiers
import DashuCursorCore

// Optional asset utility flag used by scripts/build_app.sh to bake the macOS .icns app icon.
if let idx = CommandLine.arguments.firstIndex(of: "--export-icon"), idx + 1 < CommandLine.arguments.count {
    let outPath = CommandLine.arguments[idx + 1]
    guard let image = DashuIconFactory.renderAppIcon(pixelSize: 1024) else {
        fputs("Failed to render app icon\n", stderr)
        exit(1)
    }
    let url = URL(fileURLWithPath: outPath)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fputs("Failed to create PNG destination\n", stderr)
        exit(1)
    }
    CGImageDestinationAddImage(dest, image, nil)
    if CGImageDestinationFinalize(dest) {
        exit(0)
    } else {
        fputs("Failed to write icon PNG\n", stderr)
        exit(1)
    }
}

// Explicit AppKit run-loop entry point for DashuCursor.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
