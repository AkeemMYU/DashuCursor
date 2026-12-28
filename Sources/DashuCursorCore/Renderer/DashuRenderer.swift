import Foundation
import CoreGraphics
import AppKit

/// High-DPI procedural CoreGraphics vector renderer for 大鼠 (Dashu).
/// Draws cleanly at any Retina scale in <0.3ms on Apple Silicon with zero bitmap blur.
public final class DashuRenderer: @unchecked Sendable {
    private let colorSpace = CGColorSpaceCreateDeviceRGB()

    // Cached custom sprite image if user selects one
    private var cachedCustomPath: String?
    private var cachedCustomImage: CGImage?

    public init() {}

    public func draw(
        in ctx: CGContext,
        canvasSize: CGSize,
        snapshot: DashuAnimationSnapshot,
        config: DashuRenderConfig
    ) {
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.interpolationQuality = .high

        let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
        let effectiveSize = config.size * snapshot.menuScale
        let unit = effectiveSize / 100.0

        // Custom sprite mode if configured
        if let customPath = config.customSpritePath, !customPath.isEmpty,
           let cgImg = loadCustomSprite(path: customPath) {
            drawCustomSprite(in: ctx, image: cgImg, center: center, unit: unit, snapshot: snapshot)
            ctx.restoreGState()
            return
        }

        // Ground shadow (soft subtle contact shadow)
        drawGroundShadow(in: ctx, center: center, unit: unit, snapshot: snapshot)

        // Sticky Rat Trap ("粘鼠板") bed beneath Dashu when napping!
        if snapshot.state == .nappingOnPad {
            drawStickyPad(in: ctx, center: center, unit: unit, snapshot: snapshot, config: config)
        }

        // Apply world-space character transform (position bob, roll, lean, squash/stretch)
        ctx.translateBy(x: center.x, y: center.y)

        // Vertical hop/bounce offset during walk/sprint/wake
        var verticalOffset: CGFloat = 0
        switch snapshot.state {
        case .walk, .chasingToy:
            verticalOffset = abs(CGFloat(sin(snapshot.walkPhase))) * 4.5 * unit
        case .sprint:
            verticalOffset = abs(CGFloat(sin(snapshot.walkPhase))) * 7.5 * unit
        case .startleWake:
            let p = min(1.0, CGFloat(snapshot.stateTime / 0.22))
            verticalOffset = sin(p * .pi) * 16.0 * unit
        case .pancake:
            verticalOffset = -14.0 * unit
        case .nappingOnPad:
            verticalOffset = -4.0 * unit
        case .swatLeft, .swatRight, .swatBoth:
            verticalOffset = sin(snapshot.swatProgress * .pi) * 4.0 * unit
        default:
            break
        }
        ctx.translateBy(x: 0, y: verticalOffset)

        if snapshot.state == .scrollRoll {
            ctx.rotate(by: snapshot.rollAngle)
        } else {
            ctx.rotate(by: snapshot.leanAngle)
        }

        // Horizontal facing (keep magnitude >= 0.15 so mid-turn doesn't vanish)
        let facingScaleX: CGFloat
        if abs(snapshot.facing) < 0.18 {
            facingScaleX = snapshot.facing >= 0 ? 0.18 : -0.18
        } else {
            facingScaleX = snapshot.facing
        }
        ctx.scaleBy(x: snapshot.scaleX * facingScaleX, y: snapshot.scaleY)

        // Colors from preset
        let palette = makePalette(config: config)
        let lineWidth: CGFloat = config.enableOutline ? max(1.4, 2.35 * unit) : 0

        if snapshot.state == .scrollRoll {
            drawRolledBallDashu(in: ctx, unit: unit, snapshot: snapshot, palette: palette, lineWidth: lineWidth, config: config)
        } else {
            drawStandardDashu(in: ctx, unit: unit, snapshot: snapshot, palette: palette, lineWidth: lineWidth, config: config)
        }

        ctx.restoreGState()

        // Screen-aligned overlays (never flipped horizontally!)
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y + verticalOffset)
        drawScreenSpaceOverlays(in: ctx, unit: unit, snapshot: snapshot, config: config)
        ctx.restoreGState()
    }

    // MARK: - Palette

    private struct Palette {
        let body: CGColor
        let bodyShadow: CGColor
        let bodyHighlight: CGColor
        let belly: CGColor
        let earInner: CGColor
        let nosePink: CGColor
        let tailColor: CGColor
        let ink: CGColor
        let eyeBag: CGColor
        let blush: CGColor
    }

    private func makePalette(config: DashuRenderConfig) -> Palette {
        let body = colorFromHex(config.preset.bodyColorHex)
        let belly = colorFromHex(config.preset.bellyColorHex)
        let earInner = colorFromHex(config.preset.earInnerHex)
        let bodyShadow = darken(body, factor: 0.84)
        let bodyHighlight = lighten(body, factor: 1.14)
        let ink = CGColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 1.0)
        let bagAlpha = CGFloat(max(0.0, min(1.0, config.eyeBagIntensity))) * 0.66
        let eyeBag = CGColor(srgbRed: 0.20, green: 0.17, blue: 0.27, alpha: bagAlpha)
        let blush = CGColor(srgbRed: 0.98, green: 0.56, blue: 0.64, alpha: config.preset.hasBlush ? 0.55 : 0.0)
        let tail = CGColor(srgbRed: 0.86, green: 0.68, blue: 0.72, alpha: 1.0)
        return Palette(
            body: body,
            bodyShadow: bodyShadow,
            bodyHighlight: bodyHighlight,
            belly: belly,
            earInner: earInner,
            nosePink: CGColor(srgbRed: 0.96, green: 0.61, blue: 0.68, alpha: 1.0),
            tailColor: tail,
            ink: ink,
            eyeBag: eyeBag,
            blush: blush
        )
    }

    // MARK: - Main Dashu Character

    private func drawStandardDashu(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        lineWidth: CGFloat,
        config: DashuRenderConfig
    ) {
        // 1. Expressive swishing tail (behind body)
        drawTail(in: ctx, unit: unit, snapshot: snapshot, palette: palette, lineWidth: lineWidth)

        // 2. Back feet / hind paws (behind body)
        drawHindFeet(in: ctx, unit: unit, snapshot: snapshot, palette: palette, lineWidth: lineWidth)

        // 3. Big round iconic ears (with bouncy secondary motion)
        drawEars(in: ctx, unit: unit, snapshot: snapshot, palette: palette, lineWidth: lineWidth, config: config)

        // 4. Chubby pear/dome body
        drawBody(in: ctx, unit: unit, snapshot: snapshot, palette: palette, lineWidth: lineWidth, config: config)

        // 5. Iconic face (smoky eye-bags, big wide crescent eyes, pink nose, whiskers, buck-tooth smile)
        drawFace(in: ctx, unit: unit, snapshot: snapshot, palette: palette, lineWidth: lineWidth, config: config)

        // 6. Front paws + props (Swatting / Dragging / Holding 鼠界冰美式)
        drawFrontPawsAndProps(in: ctx, unit: unit, snapshot: snapshot, palette: palette, lineWidth: lineWidth, config: config)
    }

    private func drawGroundShadow(
        in ctx: CGContext,
        center: CGPoint,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot
    ) {
        let shadowWidth: CGFloat = (snapshot.state == .pancake ? 96 : (snapshot.state == .nappingOnPad ? 104 : 68)) * unit
        let shadowHeight: CGFloat = 14 * unit
        let shadowRect = CGRect(
            x: center.x - shadowWidth * 0.5,
            y: center.y - 38 * unit - shadowHeight * 0.5,
            width: shadowWidth,
            height: shadowHeight
        )
        ctx.saveGState()
        ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.09, blue: 0.14, alpha: 0.17))
        ctx.fillEllipse(in: shadowRect)
        ctx.restoreGState()
    }

    private func drawTail(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        lineWidth: CGFloat
    ) {
        let wag1 = CGFloat(sin(snapshot.tailPhase)) * 8.0 * unit
        let wag2 = CGFloat(cos(snapshot.tailPhase * 1.15)) * 11.0 * unit
        let stretch = snapshot.speedNormalized * 10.0 * unit

        let start = CGPoint(x: -28 * unit, y: -18 * unit)
        let cp1 = CGPoint(x: (-46 - stretch * 0.5) * unit, y: (-22 * unit) + wag1 * 0.6)
        let cp2 = CGPoint(x: (-58 - stretch) * unit, y: (-6 * unit) + wag2)
        let end = CGPoint(x: (-66 - stretch) * unit, y: (6 * unit) + wag1)

        let path = CGMutablePath()
        path.move(to: start)
        path.addCurve(to: end, control1: cp1, control2: cp2)

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        if lineWidth > 0 {
            ctx.addPath(path)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(5.8 * unit + lineWidth * 1.2)
            ctx.strokePath()
        }

        ctx.addPath(path)
        ctx.setStrokeColor(palette.tailColor)
        ctx.setLineWidth(4.8 * unit)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawHindFeet(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        lineWidth: CGFloat
    ) {
        guard snapshot.state != .nappingOnPad else { return }

        let isMoving = snapshot.state == .walk || snapshot.state == .sprint || snapshot.state == .dragHold || snapshot.state == .chasingToy
        let strideAmp: CGFloat = snapshot.state == .sprint ? 10.0 : (isMoving ? 7.0 : 0.0)
        let leftStride = CGFloat(sin(snapshot.walkPhase)) * strideAmp * unit
        let rightStride = CGFloat(sin(snapshot.walkPhase + .pi)) * strideAmp * unit
        let leftLift = max(0, CGFloat(cos(snapshot.walkPhase))) * (strideAmp * 0.55) * unit
        let rightLift = max(0, CGFloat(cos(snapshot.walkPhase + .pi))) * (strideAmp * 0.55) * unit

        let feet: [(CGPoint, CGSize)] = [
            (CGPoint(x: -17 * unit + leftStride, y: -32 * unit + leftLift), CGSize(width: 17 * unit, height: 11 * unit)),
            (CGPoint(x: 15 * unit + rightStride, y: -32 * unit + rightLift), CGSize(width: 17 * unit, height: 11 * unit))
        ]

        for (pos, sz) in feet {
            let rect = CGRect(x: pos.x - sz.width * 0.5, y: pos.y - sz.height * 0.5, width: sz.width, height: sz.height)
            ctx.saveGState()
            ctx.setFillColor(palette.bodyShadow)
            ctx.fillEllipse(in: rect)
            if lineWidth > 0 {
                ctx.setStrokeColor(palette.ink)
                ctx.setLineWidth(lineWidth)
                ctx.strokeEllipse(in: rect)
            }
            ctx.restoreGState()
        }
    }

    private func drawEars(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        lineWidth: CGFloat,
        config: DashuRenderConfig
    ) {
        let bounceY = snapshot.earBounce * 5.0 * unit
        let earSpecs: [(x: CGFloat, y: CGFloat, tilt: CGFloat)] = [
            (-20 * unit, 30 * unit + bounceY, 0.24 + snapshot.earBounce * 0.14),
            (20 * unit, 30 * unit + bounceY, -0.24 - snapshot.earBounce * 0.14)
        ]

        for ear in earSpecs {
            ctx.saveGState()
            ctx.translateBy(x: ear.x, y: ear.y)
            ctx.rotate(by: ear.tilt)

            let outerRect = CGRect(x: -14.5 * unit, y: -13.5 * unit, width: 29 * unit, height: 27 * unit)
            ctx.setFillColor(palette.body)
            ctx.fillEllipse(in: outerRect)

            if config.enableShading {
                ctx.saveGState()
                ctx.addEllipse(in: outerRect)
                ctx.clip()
                let highlightRect = CGRect(x: -12 * unit, y: -4 * unit, width: 24 * unit, height: 18 * unit)
                ctx.setFillColor(palette.bodyHighlight)
                ctx.fillEllipse(in: highlightRect)
                ctx.restoreGState()
            }

            if lineWidth > 0 {
                ctx.setStrokeColor(palette.ink)
                ctx.setLineWidth(lineWidth)
                ctx.strokeEllipse(in: outerRect)
            }

            // Iconic cute round pink inner ear
            let innerRect = CGRect(x: -7.5 * unit, y: -7.0 * unit, width: 15 * unit, height: 14 * unit)
            ctx.setFillColor(palette.earInner)
            ctx.fillEllipse(in: innerRect)

            if lineWidth > 0 {
                ctx.setStrokeColor(CGColor(srgbRed: 0.78, green: 0.42, blue: 0.48, alpha: 0.45))
                ctx.setLineWidth(max(0.8, 1.0 * unit))
                ctx.strokeEllipse(in: innerRect)
            }

            ctx.restoreGState()
        }
    }

    private func drawBody(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        lineWidth: CGFloat,
        config: DashuRenderConfig
    ) {
        // Chubby rounded dome/pear silhouette matching 大鼠's adorable plump shape
        let bodyPath = CGMutablePath()
        let topY: CGFloat = 31 * unit
        let bottomY: CGFloat = -31 * unit
        let topW: CGFloat = 29 * unit
        let botW: CGFloat = 37 * unit

        bodyPath.move(to: CGPoint(x: 0, y: topY))
        bodyPath.addCurve(
            to: CGPoint(x: botW, y: -8 * unit),
            control1: CGPoint(x: topW * 0.92, y: topY),
            control2: CGPoint(x: botW, y: 14 * unit)
        )
        bodyPath.addCurve(
            to: CGPoint(x: 0, y: bottomY),
            control1: CGPoint(x: botW, y: -26 * unit),
            control2: CGPoint(x: 22 * unit, y: bottomY)
        )
        bodyPath.addCurve(
            to: CGPoint(x: -botW, y: -8 * unit),
            control1: CGPoint(x: -22 * unit, y: bottomY),
            control2: CGPoint(x: -botW, y: -26 * unit)
        )
        bodyPath.addCurve(
            to: CGPoint(x: 0, y: topY),
            control1: CGPoint(x: -botW, y: 14 * unit),
            control2: CGPoint(x: -topW * 0.92, y: topY)
        )
        bodyPath.closeSubpath()

        ctx.saveGState()
        ctx.addPath(bodyPath)
        ctx.setFillColor(palette.body)
        ctx.fillPath()

        if config.enableShading {
            ctx.saveGState()
            ctx.addPath(bodyPath)
            ctx.clip()

            // Soft bottom rim shadow for plush depth
            let shadowOval = CGRect(x: -44 * unit, y: -44 * unit, width: 88 * unit, height: 34 * unit)
            ctx.setFillColor(palette.bodyShadow)
            ctx.fillEllipse(in: shadowOval)

            // Soft lighter belly/cheek patch
            let bellyOval = CGRect(x: -20 * unit, y: -27 * unit, width: 42 * unit, height: 24 * unit)
            ctx.setFillColor(palette.belly)
            ctx.fillEllipse(in: bellyOval)

            // Subtle top plush sheen
            let crownSheen = CGRect(x: -18 * unit, y: 16 * unit, width: 34 * unit, height: 14 * unit)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14))
            ctx.fillEllipse(in: crownSheen)

            ctx.restoreGState()
        }

        if lineWidth > 0 {
            ctx.addPath(bodyPath)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(lineWidth)
            ctx.setLineJoin(.round)
            ctx.strokePath()
        }

        ctx.restoreGState()
    }

    private func drawFace(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        lineWidth: CGFloat,
        config: DashuRenderConfig
    ) {
        // Slight head shift in direction of gaze (projected into flipped local X)
        let localGazeX = snapshot.gazeOffset.x * (snapshot.facing >= 0 ? 1 : -1)
        let localGazeY = snapshot.gazeOffset.y
        let faceCenterX: CGFloat = 3.0 * unit + localGazeX * 2.5 * unit
        let faceCenterY: CGFloat = 3.5 * unit + localGazeY * 1.6 * unit

        let leftEyeCenter = CGPoint(x: faceCenterX - 11.5 * unit, y: faceCenterY + 5.0 * unit)
        let rightEyeCenter = CGPoint(x: faceCenterX + 10.5 * unit, y: faceCenterY + 5.0 * unit)

        // 1. Iconic Smoky Eye-Bags ("班味黑眼圈")
        if config.eyeBagIntensity > 0.02 {
            let intensity = CGFloat(config.eyeBagIntensity)
            let bagScale = 0.78 + intensity * 0.36
            for eyeCenter in [leftEyeCenter, rightEyeCenter] {
                ctx.saveGState()
                // Focused smoky under-eye crescent halo (classic tired rat eye-bags!)
                let outerBag = CGRect(
                    x: eyeCenter.x - 8.2 * unit * bagScale,
                    y: eyeCenter.y - 9.4 * unit * bagScale,
                    width: 16.4 * unit * bagScale,
                    height: 14.8 * unit * bagScale
                )
                ctx.setFillColor(palette.eyeBag)
                ctx.fillEllipse(in: outerBag)

                // Deeper under-eye tired crease for high 班味
                if config.eyeBagIntensity > 0.45 {
                    let creasePath = CGMutablePath()
                    creasePath.addArc(
                        center: CGPoint(x: eyeCenter.x, y: eyeCenter.y - 1.2 * unit),
                        radius: 8.2 * unit,
                        startAngle: .pi * 1.15,
                        endAngle: .pi * 1.85,
                        clockwise: false
                    )
                    ctx.addPath(creasePath)
                    ctx.setStrokeColor(CGColor(srgbRed: 0.16, green: 0.13, blue: 0.22, alpha: intensity * 0.56))
                    ctx.setLineWidth(max(1.0, 1.5 * unit))
                    ctx.setLineCap(.round)
                    ctx.strokePath()
                }
                ctx.restoreGState()
            }
        }

        // Optional Tipsy Blush
        if config.preset.hasBlush {
            ctx.saveGState()
            ctx.setFillColor(palette.blush)
            ctx.fillEllipse(in: CGRect(x: leftEyeCenter.x - 10 * unit, y: faceCenterY - 9 * unit, width: 11 * unit, height: 6.5 * unit))
            ctx.fillEllipse(in: CGRect(x: rightEyeCenter.x - 1 * unit, y: faceCenterY - 9 * unit, width: 11 * unit, height: 6.5 * unit))
            ctx.restoreGState()
        }

        // 2. Eyes (Expression-dependent!)
        let eyeW: CGFloat = 11.2 * unit
        let eyeH: CGFloat = 12.6 * unit

        if snapshot.state == .dizzy {
            // Spinning comic spiral eyes (@_@)
            for (idx, eyeCenter) in [leftEyeCenter, rightEyeCenter].enumerated() {
                drawSpiralEye(
                    in: ctx,
                    center: eyeCenter,
                    radius: 6.0 * unit,
                    phase: CGFloat(snapshot.totalTime * 11.0) * (idx == 0 ? 1 : -1),
                    ink: palette.ink,
                    lineWidth: max(1.3, 1.8 * unit)
                )
            }
        } else if snapshot.state == .nappingOnPad || snapshot.eyeOpenness < 0.25 {
            // Iconic peaceful closed curved eyes (︶ ︶) like the 粘鼠板 plushie!
            for eyeCenter in [leftEyeCenter, rightEyeCenter] {
                let path = CGMutablePath()
                path.move(to: CGPoint(x: eyeCenter.x - 6.2 * unit, y: eyeCenter.y + 0.5 * unit))
                path.addQuadCurve(
                    to: CGPoint(x: eyeCenter.x + 6.2 * unit, y: eyeCenter.y + 0.5 * unit),
                    control: CGPoint(x: eyeCenter.x, y: eyeCenter.y - 6.0 * unit)
                )
                ctx.saveGState()
                ctx.addPath(path)
                ctx.setStrokeColor(palette.ink)
                ctx.setLineWidth(max(1.6, 2.2 * unit))
                ctx.setLineCap(.round)
                ctx.strokePath()
                ctx.restoreGState()
            }
        } else {
            // Signature 大鼠 Big Wide Oval Eyes with white crescent on the right/outer side!
            let clampedOpen = max(0.25, snapshot.eyeOpenness)
            for eyeCenter in [leftEyeCenter, rightEyeCenter] {
                let h = eyeH * clampedOpen
                let eyeRect = CGRect(x: eyeCenter.x - eyeW * 0.5, y: eyeCenter.y - h * 0.5, width: eyeW, height: h)

                ctx.saveGState()
                // White base sclera
                ctx.setFillColor(CGColor(srgbRed: 0.99, green: 0.99, blue: 1.0, alpha: 1.0))
                ctx.fillEllipse(in: eyeRect)

                // Clip inside eye for the huge signature dark pupil shifted slightly left, leaving white crescent on right
                ctx.saveGState()
                ctx.addEllipse(in: eyeRect)
                ctx.clip()

                let pupilShiftX = (-1.6 + localGazeX * 1.4) * unit
                let pupilShiftY = (localGazeY * 1.1) * unit
                let pupilW = eyeW * 0.84
                let pupilH = h * 0.88
                let pupilRect = CGRect(
                    x: eyeCenter.x - pupilW * 0.5 + pupilShiftX,
                    y: eyeCenter.y - pupilH * 0.5 + pupilShiftY,
                    width: pupilW,
                    height: pupilH
                )
                ctx.setFillColor(palette.ink)
                ctx.fillEllipse(in: pupilRect)

                // Tiny bright innocent catchlight dot
                let glintRect = CGRect(
                    x: eyeCenter.x - 1.2 * unit + pupilShiftX * 0.5,
                    y: eyeCenter.y + 1.8 * unit + pupilShiftY * 0.5,
                    width: 2.3 * unit,
                    height: 2.3 * unit
                )
                ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.92))
                ctx.fillEllipse(in: glintRect)

                // Overworked slightly droopy upper eyelid when eyeBagIntensity is high
                if config.eyeBagIntensity > 0.72 && snapshot.state != .sprint && snapshot.state != .startleWake {
                    let droopH = CGFloat(config.eyeBagIntensity - 0.72) * 10.0 * unit
                    ctx.setFillColor(palette.body)
                    ctx.fill(CGRect(x: eyeRect.minX - 2, y: eyeRect.maxY - droopH, width: eyeRect.width + 4, height: droopH + 2))
                }

                ctx.restoreGState()

                // Crisp ink eye outline
                ctx.setStrokeColor(palette.ink)
                ctx.setLineWidth(max(1.3, 1.85 * unit))
                ctx.strokeEllipse(in: eyeRect)
                ctx.restoreGState()
            }
        }

        // 3. Cute Tiny Arched Eyebrows
        let browYOffset: CGFloat = (snapshot.state == .startleWake || snapshot.state == .sprint) ? 11.5 * unit : 9.8 * unit
        for (idx, eyeCenter) in [leftEyeCenter, rightEyeCenter].enumerated() {
            let slant: CGFloat = (config.eyeBagIntensity > 0.75 && snapshot.state != .nappingOnPad) ? (idx == 0 ? -1.4 : 1.4) * unit : 0
            let browPath = CGMutablePath()
            browPath.move(to: CGPoint(x: eyeCenter.x - 3.6 * unit, y: eyeCenter.y + browYOffset - slant))
            browPath.addQuadCurve(
                to: CGPoint(x: eyeCenter.x + 3.6 * unit, y: eyeCenter.y + browYOffset + slant),
                control: CGPoint(x: eyeCenter.x, y: eyeCenter.y + browYOffset + 2.3 * unit)
            )
            ctx.saveGState()
            ctx.addPath(browPath)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.2, 1.65 * unit))
            ctx.setLineCap(.round)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 4. Tiny Round Pink Nose right between/below the eyes (signature 大鼠 placement!)
        let noseCenter = CGPoint(x: faceCenterX - 0.5 * unit, y: faceCenterY - 0.8 * unit)
        let noseRect = CGRect(x: noseCenter.x - 3.4 * unit, y: noseCenter.y - 2.9 * unit, width: 6.8 * unit, height: 5.8 * unit)
        ctx.saveGState()
        ctx.setFillColor(palette.nosePink)
        ctx.fillEllipse(in: noseRect)
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(max(1.1, 1.6 * unit))
        ctx.strokeEllipse(in: noseRect)

        // Tiny signature nose bridge tick
        ctx.move(to: CGPoint(x: noseCenter.x + 3.3 * unit, y: noseCenter.y))
        ctx.addLine(to: CGPoint(x: noseCenter.x + 5.6 * unit, y: noseCenter.y + 0.5 * unit))
        ctx.setLineCap(.round)
        ctx.strokePath()
        ctx.restoreGState()

        // 5. Cheek Whiskers (double short ticks `=` on each cheek, cleanly clear of eye-bags)
        ctx.saveGState()
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(max(1.1, 1.55 * unit))
        ctx.setLineCap(.round)
        let whiskerY = faceCenterY - 2.6 * unit
        // Left cheek
        ctx.move(to: CGPoint(x: faceCenterX - 27.5 * unit, y: whiskerY + 1.6 * unit))
        ctx.addLine(to: CGPoint(x: faceCenterX - 23.2 * unit, y: whiskerY + 2.3 * unit))
        ctx.move(to: CGPoint(x: faceCenterX - 27.8 * unit, y: whiskerY - 1.7 * unit))
        ctx.addLine(to: CGPoint(x: faceCenterX - 23.5 * unit, y: whiskerY - 1.0 * unit))
        // Right cheek
        ctx.move(to: CGPoint(x: faceCenterX + 22.4 * unit, y: whiskerY + 2.3 * unit))
        ctx.addLine(to: CGPoint(x: faceCenterX + 26.7 * unit, y: whiskerY + 1.6 * unit))
        ctx.move(to: CGPoint(x: faceCenterX + 22.7 * unit, y: whiskerY - 1.0 * unit))
        ctx.addLine(to: CGPoint(x: faceCenterX + 27.0 * unit, y: whiskerY - 1.7 * unit))
        ctx.strokePath()
        ctx.restoreGState()

        // 6. Signature Mouth + Adorable White Buck Tooth (门牙)!
        let mouthCenter = CGPoint(x: faceCenterX - 0.2 * unit, y: faceCenterY - 11.5 * unit)
        ctx.saveGState()
        if snapshot.state == .startleWake || snapshot.state == .sprint {
            // Surprised cute 'O' mouth with tiny buck tooth
            let oRect = CGRect(x: mouthCenter.x - 4.2 * unit, y: mouthCenter.y - 4.0 * unit, width: 8.4 * unit, height: 8.0 * unit)
            ctx.setFillColor(CGColor(srgbRed: 0.78, green: 0.34, blue: 0.42, alpha: 1.0))
            ctx.fillEllipse(in: oRect)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.2, 1.8 * unit))
            ctx.strokeEllipse(in: oRect)
        } else if snapshot.state == .sippingCoffee {
            // Small focused sipping 'o' mouth
            let oRect = CGRect(x: mouthCenter.x - 2.6 * unit, y: mouthCenter.y - 2.4 * unit, width: 5.2 * unit, height: 4.8 * unit)
            ctx.setFillColor(palette.ink)
            ctx.fillEllipse(in: oRect)
        } else if snapshot.state == .pancake || snapshot.state == .dizzy {
            // Wavy dazed squiggle mouth
            let wave = CGMutablePath()
            wave.move(to: CGPoint(x: mouthCenter.x - 8 * unit, y: mouthCenter.y))
            wave.addCurve(
                to: CGPoint(x: mouthCenter.x + 8 * unit, y: mouthCenter.y),
                control1: CGPoint(x: mouthCenter.x - 3 * unit, y: mouthCenter.y + 4.5 * unit),
                control2: CGPoint(x: mouthCenter.x + 3 * unit, y: mouthCenter.y - 4.5 * unit)
            )
            ctx.addPath(wave)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.3, 1.8 * unit))
            ctx.setLineCap(.round)
            ctx.strokePath()
        } else {
            // Iconic curved smile with cute little white rectangular buck tooth peeking out!
            let toothRect = CGRect(
                x: mouthCenter.x - 3.6 * unit,
                y: mouthCenter.y - 6.6 * unit,
                width: 7.2 * unit,
                height: 5.6 * unit
            )
            let toothPath = CGPath(roundedRect: toothRect, cornerWidth: 1.6 * unit, cornerHeight: 1.6 * unit, transform: nil)
            ctx.addPath(toothPath)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            ctx.fillPath()
            ctx.addPath(toothPath)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.1, 1.65 * unit))
            ctx.strokePath()

            // Subtle middle tooth divider line
            ctx.move(to: CGPoint(x: mouthCenter.x, y: toothRect.minY + 0.5 * unit))
            ctx.addLine(to: CGPoint(x: mouthCenter.x, y: toothRect.maxY - 0.5 * unit))
            ctx.setLineWidth(max(0.9, 1.1 * unit))
            ctx.strokePath()

            // Curved smile line over the tooth
            let smile = CGMutablePath()
            smile.move(to: CGPoint(x: mouthCenter.x - 9.5 * unit, y: mouthCenter.y + 2.0 * unit))
            smile.addQuadCurve(
                to: CGPoint(x: mouthCenter.x + 9.5 * unit, y: mouthCenter.y + 2.0 * unit),
                control: CGPoint(x: mouthCenter.x, y: mouthCenter.y - 5.2 * unit)
            )
            ctx.addPath(smile)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.4, 2.05 * unit))
            ctx.setLineCap(.round)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private func drawFrontPawsAndProps(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        lineWidth: CGFloat,
        config: DashuRenderConfig
    ) {
        if snapshot.state == .sippingCoffee {
            // Draw Dashu's signature "鼠界冰美式 / 老鼠药" iced coffee cup right in front!
            drawIcedCoffeeProp(in: ctx, unit: unit, snapshot: snapshot, palette: palette, lineWidth: lineWidth)
            // Two little paws hugging the outer sides of the cup clearly
            drawPaw(in: ctx, center: CGPoint(x: -13 * unit, y: -20 * unit), size: CGSize(width: 11.5 * unit, height: 9.5 * unit), angle: 0.35, palette: palette, lineWidth: lineWidth, showPad: false)
            drawPaw(in: ctx, center: CGPoint(x: 19 * unit, y: -20 * unit), size: CGSize(width: 11.5 * unit, height: 9.5 * unit), angle: -0.35, palette: palette, lineWidth: lineWidth, showPad: false)
            return
        }

        if snapshot.state == .nappingOnPad {
            // Paws tucked peacefully forward on the sticky trap
            drawPaw(in: ctx, center: CGPoint(x: -22 * unit, y: -20 * unit), size: CGSize(width: 13 * unit, height: 9.5 * unit), angle: 0.25, palette: palette, lineWidth: lineWidth, showPad: false)
            drawPaw(in: ctx, center: CGPoint(x: 22 * unit, y: -20 * unit), size: CGSize(width: 13 * unit, height: 9.5 * unit), angle: -0.25, palette: palette, lineWidth: lineWidth, showPad: false)
            return
        }

        if snapshot.state == .swatLeft || snapshot.state == .swatRight || snapshot.state == .swatBoth {
            let reach = sin(snapshot.swatProgress * .pi)
            let leftReach = (snapshot.swatSide <= 0) ? reach : 0
            let rightReach = (snapshot.swatSide >= 0) ? reach : 0

            drawPaw(
                in: ctx,
                center: CGPoint(x: (-22 - leftReach * 8) * unit, y: (-16 + leftReach * 16) * unit),
                size: CGSize(width: 14 * unit, height: 11 * unit),
                angle: 0.4 + leftReach * 0.65,
                palette: palette,
                lineWidth: lineWidth,
                showPad: leftReach > 0.2
            )
            drawPaw(
                in: ctx,
                center: CGPoint(x: (22 + rightReach * 14) * unit, y: (-16 + rightReach * 18) * unit),
                size: CGSize(width: 14 * unit, height: 11 * unit),
                angle: -0.4 - rightReach * 0.75,
                palette: palette,
                lineWidth: lineWidth,
                showPad: rightReach > 0.2
            )
            return
        }

        if snapshot.state == .dragHold {
            // Both front paws outstretched gripping forward!
            let jitter = CGFloat(sin(snapshot.totalTime * 26.0)) * 1.6 * unit
            drawPaw(
                in: ctx,
                center: CGPoint(x: 24 * unit, y: -6 * unit + jitter),
                size: CGSize(width: 14 * unit, height: 10 * unit),
                angle: -0.2,
                palette: palette,
                lineWidth: lineWidth,
                showPad: true
            )
            drawPaw(
                in: ctx,
                center: CGPoint(x: 29 * unit, y: -15 * unit - jitter),
                size: CGSize(width: 14 * unit, height: 10 * unit),
                angle: -0.1,
                palette: palette,
                lineWidth: lineWidth,
                showPad: true
            )
            return
        }

        // Standard idle / walking paws
        let isMoving = snapshot.state == .walk || snapshot.state == .sprint || snapshot.state == .chasingToy
        let swing = isMoving ? CGFloat(sin(snapshot.walkPhase)) * 6.5 * unit : 0

        drawPaw(
            in: ctx,
            center: CGPoint(x: -22 * unit - swing * 0.6, y: -20 * unit + abs(swing) * 0.35),
            size: CGSize(width: 13.5 * unit, height: 10 * unit),
            angle: 0.25,
            palette: palette,
            lineWidth: lineWidth,
            showPad: false
        )
        drawPaw(
            in: ctx,
            center: CGPoint(x: 22 * unit + swing * 0.6, y: -20 * unit + abs(swing) * 0.35),
            size: CGSize(width: 13.5 * unit, height: 10 * unit),
            angle: -0.25,
            palette: palette,
            lineWidth: lineWidth,
            showPad: false
        )
    }

    private func drawPaw(
        in ctx: CGContext,
        center: CGPoint,
        size: CGSize,
        angle: CGFloat,
        palette: Palette,
        lineWidth: CGFloat,
        showPad: Bool
    ) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: angle)
        let rect = CGRect(x: -size.width * 0.5, y: -size.height * 0.5, width: size.width, height: size.height)
        ctx.setFillColor(palette.body)
        ctx.fillEllipse(in: rect)
        if lineWidth > 0 {
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(lineWidth)
            ctx.strokeEllipse(in: rect)
        }
        if showPad {
            let padRect = CGRect(x: -size.width * 0.24, y: -size.height * 0.22, width: size.width * 0.48, height: size.height * 0.44)
            ctx.setFillColor(palette.nosePink)
            ctx.fillEllipse(in: padRect)
        }
        ctx.restoreGState()
    }

    // MARK: - Rolled Ball Dashu (Scroll Roll)

    private func drawRolledBallDashu(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        lineWidth: CGFloat,
        config: DashuRenderConfig
    ) {
        // Wrapped tail arc around the rolling ball
        ctx.saveGState()
        let tailArc = CGMutablePath()
        tailArc.addArc(center: .zero, radius: 33 * unit, startAngle: 0.4, endAngle: 2.3, clockwise: false)
        ctx.addPath(tailArc)
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(6.0 * unit)
        ctx.setLineCap(.round)
        ctx.strokePath()
        ctx.addPath(tailArc)
        ctx.setStrokeColor(palette.tailColor)
        ctx.setLineWidth(3.8 * unit)
        ctx.strokePath()
        ctx.restoreGState()

        // Tucked little ears
        for sign: CGFloat in [-1, 1] {
            let r = CGRect(x: sign * 18 * unit - 10 * unit, y: 18 * unit, width: 20 * unit, height: 18 * unit)
            ctx.setFillColor(palette.body)
            ctx.fillEllipse(in: r)
            if lineWidth > 0 {
                ctx.setStrokeColor(palette.ink)
                ctx.setLineWidth(lineWidth)
                ctx.strokeEllipse(in: r)
            }
            ctx.setFillColor(palette.earInner)
            ctx.fillEllipse(in: r.insetBy(dx: 5 * unit, dy: 4.5 * unit))
        }

        // Chubby curled gray ball
        let ballRect = CGRect(x: -31 * unit, y: -31 * unit, width: 62 * unit, height: 62 * unit)
        ctx.setFillColor(palette.body)
        ctx.fillEllipse(in: ballRect)
        if config.enableShading {
            ctx.saveGState()
            ctx.addEllipse(in: ballRect)
            ctx.clip()
            ctx.setFillColor(palette.bodyHighlight)
            ctx.fillEllipse(in: CGRect(x: -22 * unit, y: 4 * unit, width: 44 * unit, height: 24 * unit))
            ctx.restoreGState()
        }
        if lineWidth > 0 {
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(lineWidth)
            ctx.strokeEllipse(in: ballRect)
        }

        // Cute squished eyes (> <) while rolling!
        ctx.saveGState()
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(max(1.5, 2.0 * unit))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        // Left '>'
        ctx.move(to: CGPoint(x: -14 * unit, y: 7 * unit))
        ctx.addLine(to: CGPoint(x: -7 * unit, y: 3 * unit))
        ctx.addLine(to: CGPoint(x: -14 * unit, y: -1 * unit))
        // Right '<'
        ctx.move(to: CGPoint(x: 14 * unit, y: 7 * unit))
        ctx.addLine(to: CGPoint(x: 7 * unit, y: 3 * unit))
        ctx.addLine(to: CGPoint(x: 14 * unit, y: -1 * unit))
        ctx.strokePath()

        // Pink nose dot
        ctx.setFillColor(palette.nosePink)
        ctx.fillEllipse(in: CGRect(x: -3 * unit, y: -6 * unit, width: 6 * unit, height: 5 * unit))
        ctx.restoreGState()
    }

    // MARK: - Signature Dashu Props

    /// Iconic RED "粘鼠板" (Sticky Rat Trap) sleeping pad!
    private func drawStickyPad(
        in ctx: CGContext,
        center: CGPoint,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        config: DashuRenderConfig
    ) {
        let padW: CGFloat = 108 * unit
        let padH: CGFloat = 62 * unit
        let padRect = CGRect(x: center.x - padW * 0.5, y: center.y - 51 * unit, width: padW, height: padH)
        let ink = CGColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 1.0)
        let lineW = config.enableOutline ? max(1.4, 2.1 * unit) : 0

        ctx.saveGState()
        // Red cardboard trap base
        let outerPath = CGPath(roundedRect: padRect, cornerWidth: 11 * unit, cornerHeight: 11 * unit, transform: nil)
        ctx.addPath(outerPath)
        ctx.setFillColor(CGColor(srgbRed: 0.84, green: 0.13, blue: 0.16, alpha: 1.0))
        ctx.fillPath()
        if lineW > 0 {
            ctx.addPath(outerPath)
            ctx.setStrokeColor(ink)
            ctx.setLineWidth(lineW)
            ctx.strokePath()
        }

        // Cream/yellow sticky glue zone inside (leaving clean room on bottom red border for "粘鼠板")
        let glueRect = CGRect(
            x: padRect.minX + 9 * unit,
            y: padRect.minY + 14 * unit,
            width: padRect.width - 18 * unit,
            height: padRect.height - 22 * unit
        )
        let gluePath = CGPath(roundedRect: glueRect, cornerWidth: 7 * unit, cornerHeight: 7 * unit, transform: nil)
        ctx.addPath(gluePath)
        ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.89, blue: 0.65, alpha: 1.0))
        ctx.fillPath()
        ctx.addPath(gluePath)
        ctx.setStrokeColor(CGColor(srgbRed: 0.86, green: 0.68, blue: 0.34, alpha: 0.7))
        ctx.setLineWidth(max(1.0, 1.3 * unit))
        ctx.strokePath()

        // Crisp "粘鼠板" label cleanly centered on the bottom red border
        drawLabel("粘鼠板", at: CGPoint(x: center.x, y: padRect.minY + 6.8 * unit), fontSize: 9.0 * unit, color: .white, in: ctx)

        ctx.restoreGState()
    }

    /// Iconic "鼠界冰美式 / 老鼠药" Iced Coffee Cup!
    private func drawIcedCoffeeProp(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        lineWidth: CGFloat
    ) {
        let sipBob = CGFloat(sin(snapshot.totalTime * 5.0)) * 1.5 * unit
        let cupX: CGFloat = 3 * unit
        let cupY: CGFloat = -24 * unit + sipBob

        ctx.saveGState()
        // Straw curving up to Dashu's mouth
        let straw = CGMutablePath()
        straw.move(to: CGPoint(x: cupX + 1 * unit, y: cupY + 12 * unit))
        straw.addLine(to: CGPoint(x: cupX + 1 * unit, y: cupY + 21 * unit))
        straw.addLine(to: CGPoint(x: cupX - 3.5 * unit, y: cupY + 23.5 * unit))
        ctx.addPath(straw)
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(max(1.6, 2.3 * unit))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()

        // Cup trapezoid body
        let cupPath = CGMutablePath()
        cupPath.move(to: CGPoint(x: cupX - 9 * unit, y: cupY + 12 * unit))
        cupPath.addLine(to: CGPoint(x: cupX + 9 * unit, y: cupY + 12 * unit))
        cupPath.addLine(to: CGPoint(x: cupX + 6.5 * unit, y: cupY - 11 * unit))
        cupPath.addLine(to: CGPoint(x: cupX - 6.5 * unit, y: cupY - 11 * unit))
        cupPath.closeSubpath()

        ctx.addPath(cupPath)
        ctx.setFillColor(CGColor(srgbRed: 0.24, green: 0.14, blue: 0.09, alpha: 0.96))
        ctx.fillPath()

        // Tiny ice cubes floating at the top of the iced americano
        ctx.setFillColor(CGColor(srgbRed: 0.85, green: 0.92, blue: 0.96, alpha: 0.65))
        ctx.fill(CGRect(x: cupX - 5.5 * unit, y: cupY + 5.5 * unit, width: 4.5 * unit, height: 4.5 * unit))
        ctx.fill(CGRect(x: cupX + 1.0 * unit, y: cupY + 6.2 * unit, width: 4.2 * unit, height: 4.2 * unit))

        // White sleeve band on the cup
        let sleeveRect = CGRect(x: cupX - 7.6 * unit, y: cupY - 5.0 * unit, width: 15.2 * unit, height: 8.5 * unit)
        ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.96, blue: 0.90, alpha: 1.0))
        ctx.fill(sleeveRect)

        if lineWidth > 0 {
            ctx.addPath(cupPath)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.2, lineWidth * 0.82))
            ctx.setLineJoin(.round)
            ctx.strokePath()
        }

        // Lid rim
        let lidRect = CGRect(x: cupX - 10.5 * unit, y: cupY + 10.5 * unit, width: 21 * unit, height: 3.4 * unit)
        let lidPath = CGPath(roundedRect: lidRect, cornerWidth: 1.6 * unit, cornerHeight: 1.6 * unit, transform: nil)
        ctx.addPath(lidPath)
        ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.97, blue: 0.99, alpha: 0.95))
        ctx.fillPath()
        if lineWidth > 0 {
            ctx.addPath(lidPath)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.1, lineWidth * 0.72))
            ctx.strokePath()
        }

        // Tiny red label "鼠药" on the sleeve (classic 美叽和大鼠 meme!)
        drawLabel("鼠药", at: CGPoint(x: cupX, y: cupY - 1.0 * unit), fontSize: 6.2 * unit, color: NSColor(calibratedRed: 0.78, green: 0.14, blue: 0.16, alpha: 1.0), in: ctx)

        ctx.restoreGState()
    }

    // MARK: - Screen-Aligned Overlays (Zzz, Dizzy Stars, Speed Sweat)

    private func drawScreenSpaceOverlays(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        config: DashuRenderConfig
    ) {
        if snapshot.state == .nappingOnPad {
            // Gently floating Zzz bubbles
            let t = snapshot.totalTime
            for i in 0..<3 {
                let cycle = (t * 0.55 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                let alpha = CGFloat(sin(cycle * .pi))
                let x = (24 + CGFloat(cycle) * 18 + CGFloat(sin(cycle * 6)) * 3) * unit
                let y = (24 + CGFloat(cycle) * 28) * unit
                let size = (9.0 + CGFloat(cycle) * 5.0) * unit
                let color = NSColor(calibratedRed: 0.30, green: 0.35, blue: 0.52, alpha: alpha)
                drawLabel("Z", at: CGPoint(x: x, y: y), fontSize: size, color: color, in: ctx)
            }
        } else if snapshot.state == .dizzy {
            // Orbiting golden comic stars
            let t = snapshot.totalTime * 5.5
            for i in 0..<3 {
                let angle = t + Double(i) * (2.0 * .pi / 3.0)
                let sx = CGFloat(cos(angle)) * 28 * unit
                let sy = 40 * unit + CGFloat(sin(angle)) * 8 * unit
                drawComicStar(in: ctx, center: CGPoint(x: sx, y: sy), radius: 5.5 * unit)
            }
        } else if snapshot.state == .pancake {
            // Tiny blue comic sweat drop + "鼠饼" comedic vibe
            let dropCenter = CGPoint(x: 34 * unit, y: 12 * unit)
            drawSweatDrop(in: ctx, at: dropCenter, unit: unit)
        } else if snapshot.state == .sprint {
            // Dynamic tiny sweat drop while frantically sprinting
            let dropCenter = CGPoint(x: -snapshot.facing * 26 * unit, y: 24 * unit)
            drawSweatDrop(in: ctx, at: dropCenter, unit: unit)
        }
    }

    // MARK: - Helper Primitives

    private func drawSpiralEye(
        in ctx: CGContext,
        center: CGPoint,
        radius: CGFloat,
        phase: CGFloat,
        ink: CGColor,
        lineWidth: CGFloat
    ) {
        ctx.saveGState()
        // White backdrop circle
        let bg = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96))
        ctx.fillEllipse(in: bg)

        let path = CGMutablePath()
        let turns: CGFloat = 2.1
        let steps = 28
        for i in 0...steps {
            let frac = CGFloat(i) / CGFloat(steps)
            let theta = frac * turns * 2.0 * .pi + phase
            let r = frac * radius * 0.92
            let pt = CGPoint(x: center.x + cos(theta) * r, y: center.y + sin(theta) * r)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        ctx.addPath(path)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawComicStar(in ctx: CGContext, center: CGPoint, radius: CGFloat) {
        let path = CGMutablePath()
        let points = 4
        for i in 0..<(points * 2) {
            let r = (i % 2 == 0) ? radius : radius * 0.42
            let angle = CGFloat(i) * (.pi / CGFloat(points)) - .pi * 0.5
            let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.84, blue: 0.24, alpha: 1.0))
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(CGColor(srgbRed: 0.25, green: 0.18, blue: 0.05, alpha: 0.9))
        ctx.setLineWidth(max(1.0, radius * 0.22))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawSweatDrop(in ctx: CGContext, at center: CGPoint, unit: CGFloat) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x, y: center.y + 7 * unit))
        path.addCurve(
            to: CGPoint(x: center.x, y: center.y - 5 * unit),
            control1: CGPoint(x: center.x + 6 * unit, y: center.y - 1 * unit),
            control2: CGPoint(x: center.x + 4.5 * unit, y: center.y - 5 * unit)
        )
        path.addCurve(
            to: CGPoint(x: center.x, y: center.y + 7 * unit),
            control1: CGPoint(x: center.x - 4.5 * unit, y: center.y - 5 * unit),
            control2: CGPoint(x: center.x - 6 * unit, y: center.y - 1 * unit)
        )
        path.closeSubpath()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(CGColor(srgbRed: 0.56, green: 0.84, blue: 0.99, alpha: 0.95))
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(CGColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 0.85))
        ctx.setLineWidth(max(1.0, 1.3 * unit))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawLabel(
        _ text: String,
        at center: CGPoint,
        fontSize: CGFloat,
        color: NSColor,
        in ctx: CGContext
    ) {
        let font = NSFont.systemFont(ofSize: max(5, fontSize), weight: .heavy)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attrStr)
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

    // MARK: - Custom Sprite Fallback

    private func loadCustomSprite(path: String) -> CGImage? {
        if cachedCustomPath == path, let img = cachedCustomImage {
            return img
        }
        guard let nsImage = NSImage(contentsOfFile: path),
              let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        cachedCustomPath = path
        cachedCustomImage = cg
        return cg
    }

    private func drawCustomSprite(
        in ctx: CGContext,
        image: CGImage,
        center: CGPoint,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot
    ) {
        let dim = 88 * unit
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: snapshot.state == .scrollRoll ? snapshot.rollAngle : snapshot.leanAngle)
        ctx.scaleBy(x: snapshot.scaleX * (snapshot.facing >= 0 ? 1 : -1), y: snapshot.scaleY)
        let rect = CGRect(x: -dim * 0.5, y: -dim * 0.5, width: dim, height: dim)
        ctx.draw(image, in: rect)
        ctx.restoreGState()
    }

    // MARK: - Color Utilities

    private func colorFromHex(_ hex: UInt32) -> CGColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return CGColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }

    private func darken(_ c: CGColor, factor: CGFloat) -> CGColor {
        guard let comps = c.components, comps.count >= 3 else { return c }
        return CGColor(srgbRed: comps[0] * factor, green: comps[1] * factor, blue: comps[2] * factor, alpha: c.alpha)
    }

    private func lighten(_ c: CGColor, factor: CGFloat) -> CGColor {
        guard let comps = c.components, comps.count >= 3 else { return c }
        return CGColor(
            srgbRed: min(1.0, comps[0] * factor),
            green: min(1.0, comps[1] * factor),
            blue: min(1.0, comps[2] * factor),
            alpha: c.alpha
        )
    }
}
