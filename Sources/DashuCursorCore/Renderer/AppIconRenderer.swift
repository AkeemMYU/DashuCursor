import Foundation
import CoreGraphics
import AppKit

public enum DashuIconFactory {
    /// Crisp macOS menu bar template icon shaped like Dashu's cute round-eared head + big eyes.
    public static func makeMenuBarIcon(paused: Bool = false) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)

            let color = NSColor.labelColor.withAlphaComponent(paused ? 0.45 : 1.0).cgColor
            ctx.setFillColor(color)
            ctx.setStrokeColor(color)

            // Two round ears
            ctx.fillEllipse(in: CGRect(x: 1.5, y: 10.5, width: 6.2, height: 6.2))
            ctx.fillEllipse(in: CGRect(x: 10.3, y: 10.5, width: 6.2, height: 6.2))

            // Rounded head silhouette
            let head = CGRect(x: 2.2, y: 1.8, width: 13.6, height: 12.2)
            ctx.fillEllipse(in: head)

            // Punch out iconic wide eyes & tiny buck tooth with clear blend mode
            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: CGRect(x: 4.5, y: 6.5, width: 3.4, height: 3.8))
            ctx.fillEllipse(in: CGRect(x: 10.1, y: 6.5, width: 3.4, height: 3.8))
            // Tiny buck tooth notch
            ctx.fill(CGRect(x: 8.1, y: 3.5, width: 1.8, height: 1.6))

            // Put tiny dark pupils back inside the cleared eyes (unless paused -> sleeping)
            ctx.setBlendMode(.normal)
            if !paused {
                ctx.setFillColor(color)
                ctx.fillEllipse(in: CGRect(x: 5.0, y: 7.3, width: 1.9, height: 2.1))
                ctx.fillEllipse(in: CGRect(x: 10.6, y: 7.3, width: 1.9, height: 2.1))
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Generates a crisp high-res PNG app icon (e.g. 1024x1024) of Dashu on a soft warm macOS squircle card.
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

        // Warm soft studio gradient backdrop
        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()
        let colors = [
            CGColor(srgbRed: 0.99, green: 0.96, blue: 0.91, alpha: 1.0),
            CGColor(srgbRed: 0.93, green: 0.89, blue: 0.96, alpha: 1.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: s),
                end: CGPoint(x: s, y: 0),
                options: []
            )
        }
        ctx.restoreGState()

        // Subtle crisp border
        ctx.addPath(cardPath)
        ctx.setStrokeColor(CGColor(srgbRed: 0.15, green: 0.15, blue: 0.18, alpha: 0.14))
        ctx.setLineWidth(s * 0.012)
        ctx.strokePath()

        // Draw crisp Dashu right in the center!
        let renderer = DashuRenderer()
        let cfg = DashuRenderConfig(preset: .classic, size: s * 0.72, eyeBagIntensity: 0.65, enableShading: true, enableOutline: true)
        let snap = DashuAnimationSnapshot(
            state: .idleSit,
            facing: 1.0,
            gazeOffset: CGPoint(x: 0.2, y: 0.1),
            eyeOpenness: 1.0
        )
        renderer.draw(in: ctx, canvasSize: CGSize(width: s, height: s), snapshot: snap, config: cfg)

        return ctx.makeImage()
    }
}
