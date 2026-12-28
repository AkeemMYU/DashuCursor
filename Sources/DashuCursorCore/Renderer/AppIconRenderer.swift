import Foundation
import CoreGraphics
import AppKit

public enum DashuIconFactory {
    /// Crisp macOS menu bar template icon shaped like official Dashu's wide dumpling head + round ears.
    public static func makeMenuBarIcon(paused: Bool = false) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)

            let color = NSColor.labelColor.withAlphaComponent(paused ? 0.45 : 1.0).cgColor
            ctx.setFillColor(color)

            // Two round ears seamlessly merged with wide dumpling head
            ctx.fillEllipse(in: CGRect(x: 1.6, y: 10.8, width: 5.8, height: 5.8))
            ctx.fillEllipse(in: CGRect(x: 10.6, y: 10.8, width: 5.8, height: 5.8))
            ctx.fillEllipse(in: CGRect(x: 1.4, y: 1.8, width: 15.2, height: 11.4))

            // Punch out iconic wide eyes & tiny buck tooth
            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: CGRect(x: 4.4, y: 6.4, width: 3.6, height: 4.0))
            ctx.fillEllipse(in: CGRect(x: 10.0, y: 6.4, width: 3.6, height: 4.0))
            ctx.fill(CGRect(x: 8.1, y: 3.3, width: 1.8, height: 1.6))

            // Put solid half-moon pupils back inside the eyes (unless paused -> sleeping)
            ctx.setBlendMode(.normal)
            if !paused {
                ctx.setFillColor(color)
                ctx.fillEllipse(in: CGRect(x: 5.6, y: 6.8, width: 2.2, height: 3.0))
                ctx.fillEllipse(in: CGRect(x: 11.2, y: 6.8, width: 2.2, height: 3.0))
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Generates a crisp high-res PNG app icon (1024x1024) of official Dashu holding 老鼠药 on a clean studio squircle!
    public static func renderAppIcon(pixelSize: Int = 1024) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pixelSize,
            height: pixelSize,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let s = CGFloat(pixelSize)
        let inset = s * 0.08
        let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
        let corner = s * 0.21
        let cardPath = CGPath(roundedRect: cardRect, cornerWidth: corner, cornerHeight: corner, transform: nil)

        // Bright warm comic yellow-cream backdrop (echoing official 美叽和大鼠 poster palette!)
        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()
        let colors = [
            CGColor(srgbRed: 1.00, green: 0.96, blue: 0.78, alpha: 1.0),
            CGColor(srgbRed: 0.99, green: 0.92, blue: 0.62, alpha: 1.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])
        }
        ctx.restoreGState()

        ctx.addPath(cardPath)
        ctx.setStrokeColor(CGColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 0.16))
        ctx.setLineWidth(s * 0.012)
        ctx.strokePath()

        let renderer = DashuRenderer()
        let cfg = DashuRenderConfig(preset: .classic, size: s * 0.68, eyeBagIntensity: 0.0, enableShading: false, enableOutline: true)
        let snap = DashuAnimationSnapshot(
            state: .sippingCoffee,
            facing: 1.0,
            gazeOffset: CGPoint(x: 0.2, y: 0.05),
            eyeOpenness: 1.0
        )
        ctx.saveGState()
        ctx.translateBy(x: s * 0.07, y: 0)
        renderer.draw(in: ctx, canvasSize: CGSize(width: s, height: s), snapshot: snap, config: cfg)
        ctx.restoreGState()

        return ctx.makeImage()
    }
}
