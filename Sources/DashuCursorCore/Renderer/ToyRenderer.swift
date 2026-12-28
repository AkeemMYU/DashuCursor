import Foundation
import CoreGraphics
import AppKit

/// Renders the interactive desktop toys in matching 大鼠 comic vector art:
/// 1. 马铃鼠片 (Rat Chips snack bag)
/// 2. 鼠界冰美式 (Iced Americano cup)
/// 3. 奶酪球 (Golden Swiss Cheese Ball)
public final class ToyRenderer: @unchecked Sendable {
    public init() {}

    public func draw(
        in ctx: CGContext,
        canvasSize: CGSize,
        kind: DesktopToyKind,
        state: ToyStateSnapshot
    ) {
        guard kind != .none else { return }

        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)

        // Soft ground shadow
        ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.09, blue: 0.14, alpha: 0.18))
        ctx.fillEllipse(in: CGRect(x: center.x - 24, y: center.y - 31, width: 48, height: 10))

        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: state.rotation)
        let sx = 1.0 + state.squish * 0.55
        let sy = 1.0 - state.squish * 0.40
        ctx.scaleBy(x: sx, y: sy)

        switch kind {
        case .ratChips:
            drawRatChipsBag(in: ctx)
        case .icedAmericano:
            drawIcedAmericanoToy(in: ctx)
        case .cheeseBall:
            drawCheeseBall(in: ctx)
        case .none:
            break
        }

        ctx.restoreGState()
    }

    private func drawRatChipsBag(in ctx: CGContext) {
        let ink = CGColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 1.0)
        // Zig-zag crimped chip bag silhouette
        let bagPath = CGMutablePath()
        let left: CGFloat = -22
        let right: CGFloat = 22
        let top: CGFloat = 25
        let bottom: CGFloat = -25
        let teeth = 6
        let stepX = (right - left) / CGFloat(teeth)

        bagPath.move(to: CGPoint(x: left, y: top - 3))
        for i in 0..<teeth {
            let xMid = left + (CGFloat(i) + 0.5) * stepX
            let xEnd = left + CGFloat(i + 1) * stepX
            bagPath.addLine(to: CGPoint(x: xMid, y: top))
            bagPath.addLine(to: CGPoint(x: xEnd, y: top - 3))
        }
        bagPath.addLine(to: CGPoint(x: right, y: bottom + 3))
        for i in stride(from: teeth - 1, through: 0, by: -1) {
            let xMid = left + (CGFloat(i) + 0.5) * stepX
            let xStart = left + CGFloat(i) * stepX
            bagPath.addLine(to: CGPoint(x: xMid, y: bottom))
            bagPath.addLine(to: CGPoint(x: xStart, y: bottom + 3))
        }
        bagPath.closeSubpath()

        // Yellow crispy chip bag
        ctx.addPath(bagPath)
        ctx.setFillColor(CGColor(srgbRed: 0.99, green: 0.86, blue: 0.34, alpha: 1.0))
        ctx.fillPath()

        // Orange curved side accents
        ctx.saveGState()
        ctx.addPath(bagPath)
        ctx.clip()
        ctx.setStrokeColor(CGColor(srgbRed: 0.95, green: 0.62, blue: 0.16, alpha: 0.85))
        ctx.setLineWidth(5)
        ctx.strokeEllipse(in: CGRect(x: -24, y: -20, width: 48, height: 40))
        ctx.restoreGState()

        ctx.addPath(bagPath)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.2)
        ctx.setLineJoin(.round)
        ctx.strokePath()

        // Red oval badge "鼠片"
        let badgeRect = CGRect(x: -16, y: -9, width: 32, height: 18)
        let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.addPath(badgePath)
        ctx.setFillColor(CGColor(srgbRed: 0.78, green: 0.11, blue: 0.16, alpha: 1.0))
        ctx.fillPath()
        ctx.addPath(badgePath)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(1.6)
        ctx.strokePath()

        drawCenteredText("鼠片", at: CGPoint(x: 0, y: 0), size: 10.5, color: .white, in: ctx)
    }

    private func drawIcedAmericanoToy(in ctx: CGContext) {
        let ink = CGColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 1.0)

        // Straw
        ctx.saveGState()
        ctx.move(to: CGPoint(x: 0, y: 16))
        ctx.addLine(to: CGPoint(x: 4, y: 31))
        ctx.setStrokeColor(CGColor(srgbRed: 0.22, green: 0.24, blue: 0.28, alpha: 1.0))
        ctx.setLineWidth(3.2)
        ctx.setLineCap(.round)
        ctx.strokePath()
        ctx.restoreGState()

        // Cup body
        let cup = CGMutablePath()
        cup.move(to: CGPoint(x: -16, y: 16))
        cup.addLine(to: CGPoint(x: 16, y: 16))
        cup.addLine(to: CGPoint(x: 11.5, y: -22))
        cup.addLine(to: CGPoint(x: -11.5, y: -22))
        cup.closeSubpath()

        ctx.addPath(cup)
        ctx.setFillColor(CGColor(srgbRed: 0.25, green: 0.15, blue: 0.10, alpha: 1.0))
        ctx.fillPath()

        // Ice cubes
        ctx.setFillColor(CGColor(srgbRed: 0.85, green: 0.93, blue: 0.98, alpha: 0.65))
        ctx.fill(CGRect(x: -9, y: 6, width: 7, height: 7))
        ctx.fill(CGRect(x: 2, y: 7, width: 6.5, height: 6.5))

        // White sleeve
        ctx.setFillColor(CGColor(srgbRed: 0.99, green: 0.97, blue: 0.92, alpha: 1.0))
        ctx.fill(CGRect(x: -13.5, y: -11, width: 27, height: 14))

        ctx.addPath(cup)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.2)
        ctx.setLineJoin(.round)
        ctx.strokePath()

        // Lid
        let lid = CGPath(roundedRect: CGRect(x: -18, y: 14, width: 36, height: 5.5), cornerWidth: 2.5, cornerHeight: 2.5, transform: nil)
        ctx.addPath(lid)
        ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.97, blue: 0.99, alpha: 1.0))
        ctx.fillPath()
        ctx.addPath(lid)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.0)
        ctx.strokePath()

        drawCenteredText("冰美式", at: CGPoint(x: 0, y: -4), size: 7.5, color: NSColor(calibratedRed: 0.72, green: 0.14, blue: 0.16, alpha: 1.0), in: ctx)
    }

    private func drawCheeseBall(in ctx: CGContext) {
        let ink = CGColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 1.0)
        let r: CGFloat = 23
        let rect = CGRect(x: -r, y: -r, width: r * 2, height: r * 2)

        ctx.setFillColor(CGColor(srgbRed: 0.99, green: 0.82, blue: 0.24, alpha: 1.0))
        ctx.fillEllipse(in: rect)

        // Cute Swiss cheese dimples
        ctx.setFillColor(CGColor(srgbRed: 0.90, green: 0.64, blue: 0.12, alpha: 0.88))
        ctx.fillEllipse(in: CGRect(x: -11, y: 3, width: 10, height: 10))
        ctx.fillEllipse(in: CGRect(x: 4, y: -11, width: 9, height: 9))
        ctx.fillEllipse(in: CGRect(x: -7, y: -12, width: 6, height: 6))
        ctx.fillEllipse(in: CGRect(x: 6, y: 5, width: 6.5, height: 6.5))

        ctx.setStrokeColor(ink)
        ctx.setLineWidth(2.2)
        ctx.strokeEllipse(in: rect)
    }

    private func drawCenteredText(_ text: String, at center: CGPoint, size: CGFloat, color: NSColor, in ctx: CGContext) {
        let font = NSFont.systemFont(ofSize: size, weight: .heavy)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(
            x: center.x - bounds.width * 0.5 - bounds.origin.x,
            y: center.y - bounds.height * 0.5 - bounds.origin.y
        )
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
}
