import Foundation
import CoreGraphics

/// Renders the exact click-point hotspot marker (mini rat paw print or clean dot).
public final class HotspotRenderer: @unchecked Sendable {
    public init() {}

    public func draw(
        in ctx: CGContext,
        canvasSize: CGSize,
        style: HotspotMarkerStyle,
        color: CGColor,
        markerSize: CGFloat,
        clickPulse: CGFloat
    ) {
        guard style != .none else { return }

        let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
        let pulseScale: CGFloat = 1.0 + clickPulse * 0.35

        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: pulseScale, y: pulseScale)

        let outline = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.92)
        let darkBorder = CGColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 0.72)

        switch style {
        case .dot:
            let r = markerSize * 0.44
            let rect = CGRect(x: -r, y: -r, width: r * 2, height: r * 2)
            ctx.setFillColor(color)
            ctx.fillEllipse(in: rect)
            ctx.setStrokeColor(outline)
            ctx.setLineWidth(1.8)
            ctx.strokeEllipse(in: rect)
            ctx.setStrokeColor(darkBorder)
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: rect.insetBy(dx: -1.1, dy: -1.1))

        case .paw:
            let u = markerSize / 14.0
            // Cute mini rat paw: 1 central pad + 3 tiny toe beans
            let mainPad = CGRect(x: -3.6 * u, y: -4.2 * u, width: 7.2 * u, height: 6.2 * u)
            let toes: [CGRect] = [
                CGRect(x: -5.4 * u, y: 1.8 * u, width: 3.1 * u, height: 3.6 * u),
                CGRect(x: -1.6 * u, y: 3.0 * u, width: 3.2 * u, height: 3.8 * u),
                CGRect(x: 2.3 * u, y: 1.8 * u, width: 3.1 * u, height: 3.6 * u)
            ]

            // Crisp white halo so paw is visible on dark AND light backgrounds
            ctx.setStrokeColor(outline)
            ctx.setLineWidth(2.4)
            ctx.strokeEllipse(in: mainPad)
            for toe in toes { ctx.strokeEllipse(in: toe) }

            ctx.setFillColor(color)
            ctx.fillEllipse(in: mainPad)
            for toe in toes { ctx.fillEllipse(in: toe) }

            ctx.setStrokeColor(darkBorder)
            ctx.setLineWidth(0.8)
            ctx.strokeEllipse(in: mainPad)
            for toe in toes { ctx.strokeEllipse(in: toe) }

        case .none:
            break
        }

        ctx.restoreGState()
    }
}
