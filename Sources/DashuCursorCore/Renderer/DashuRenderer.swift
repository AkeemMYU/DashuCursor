import Foundation
import CoreGraphics
import AppKit

/// High-DPI procedural CoreGraphics vector renderer for 大鼠 (Dashu),
/// faithfully styled after the official 2D comic character from「美叽和大鼠」:
/// seamless wide dumpling head + round ears, bold flat comic black outlines,
/// thick-outlined coral-pink inner ears, crisp flat black-and-white crescent eyes,
/// pink nose with curved `<` snout bridge, cheek whisker dots, open maroon laughing
/// mouth with white buck tooth, expressive curved arms, little flared feet,
/// and the signature bright-orange「老鼠药」drink + red「粘鼠板」sleeping pad.
public final class DashuRenderer: @unchecked Sendable {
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

        // Custom sprite mode if user selected their own image
        if let customPath = config.customSpritePath, !customPath.isEmpty,
           let cgImg = loadCustomSprite(path: customPath) {
            drawCustomSprite(in: ctx, image: cgImg, center: center, unit: unit, snapshot: snapshot)
            ctx.restoreGState()
            return
        }

        // Subtle ground contact shadow
        drawGroundShadow(in: ctx, center: center, unit: unit, snapshot: snapshot)

        // Red "粘鼠板" sleeping pad beneath Dashu when napping
        if snapshot.state == .nappingOnPad {
            drawStickyPad(in: ctx, center: center, unit: unit, config: config)
        }

        ctx.translateBy(x: center.x, y: center.y)

        // Expressive vertical hop / bounce
        var verticalOffset: CGFloat = 0
        switch snapshot.state {
        case .walk, .chasingToy:
            verticalOffset = abs(CGFloat(sin(snapshot.walkPhase))) * 5.0 * unit
        case .sprint:
            verticalOffset = abs(CGFloat(sin(snapshot.walkPhase))) * 8.0 * unit
        case .startleWake:
            let p = min(1.0, CGFloat(snapshot.stateTime / 0.22))
            verticalOffset = sin(p * .pi) * 16.0 * unit
        case .pancake:
            verticalOffset = -15.0 * unit
        case .nappingOnPad:
            verticalOffset = -2.0 * unit
        case .swatLeft, .swatRight, .swatBoth:
            verticalOffset = sin(snapshot.swatProgress * .pi) * 4.5 * unit
        default:
            break
        }
        ctx.translateBy(x: 0, y: verticalOffset)

        if snapshot.state == .scrollRoll {
            ctx.rotate(by: snapshot.rollAngle)
        } else {
            ctx.rotate(by: snapshot.leanAngle)
        }

        let facingScaleX: CGFloat
        if abs(snapshot.facing) < 0.18 {
            facingScaleX = snapshot.facing >= 0 ? 0.18 : -0.18
        } else {
            facingScaleX = snapshot.facing
        }
        ctx.scaleBy(x: snapshot.scaleX * facingScaleX, y: snapshot.scaleY)

        let palette = makePalette(config: config)
        let inkWidth: CGFloat = config.enableOutline ? max(1.8, 3.2 * unit) : 0

        if snapshot.state == .scrollRoll {
            drawRolledBallDashu(in: ctx, unit: unit, palette: palette, inkWidth: inkWidth)
        } else {
            drawOfficialDashu(in: ctx, unit: unit, snapshot: snapshot, palette: palette, inkWidth: inkWidth, config: config)
        }

        ctx.restoreGState()

        // Screen-aligned comic overlays (Zzz, dizzy stars, teardrops — never flipped!)
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y + verticalOffset)
        drawScreenSpaceOverlays(in: ctx, unit: unit, snapshot: snapshot)
        ctx.restoreGState()
    }

    // MARK: - Official Color Palette

    private struct Palette {
        let body: CGColor
        let bodyShadow: CGColor
        let earPink: CGColor
        let nosePink: CGColor
        let mouthDark: CGColor
        let tonguePink: CGColor
        let ink: CGColor
        let eyeBag: CGColor
        let blush: CGColor
        let poisonOrange: CGColor
        let tearCyan: CGColor
    }

    private func makePalette(config: DashuRenderConfig) -> Palette {
        let body = colorFromHex(config.preset.bodyColorHex)
        let bodyShadow = darken(body, factor: 0.88)
        let pink = colorFromHex(config.preset.earInnerHex)
        let ink = CGColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1.0)
        let bagAlpha = CGFloat(max(0.0, min(1.0, config.eyeBagIntensity))) * 0.54
        return Palette(
            body: body,
            bodyShadow: bodyShadow,
            earPink: pink,
            nosePink: CGColor(srgbRed: 0.97, green: 0.55, blue: 0.60, alpha: 1.0),
            mouthDark: CGColor(srgbRed: 0.55, green: 0.12, blue: 0.16, alpha: 1.0),
            tonguePink: CGColor(srgbRed: 0.95, green: 0.55, blue: 0.60, alpha: 1.0),
            ink: ink,
            eyeBag: CGColor(srgbRed: 0.22, green: 0.19, blue: 0.28, alpha: bagAlpha),
            blush: CGColor(srgbRed: 0.99, green: 0.54, blue: 0.62, alpha: config.preset.hasBlush ? 0.52 : 0.0),
            poisonOrange: CGColor(srgbRed: 0.96, green: 0.55, blue: 0.15, alpha: 1.0),
            tearCyan: CGColor(srgbRed: 0.53, green: 0.89, blue: 0.99, alpha: 1.0)
        )
    }

    // MARK: - Official Full-Body Seamless Silhouette

    private func drawOfficialDashu(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        inkWidth: CGFloat,
        config: DashuRenderConfig
    ) {
        let earBounceY = snapshot.earBounce * 4.5 * unit
        let leftEarRect = CGRect(x: -33.5 * unit, y: 17.5 * unit + earBounceY, width: 27.5 * unit, height: 26.5 * unit)
        let rightEarRect = CGRect(x: 9.0 * unit, y: 18.5 * unit + earBounceY, width: 27.5 * unit, height: 26.5 * unit)

        // Signature wide squashed-dumpling head (wider than tall, plump cheeks!)
        let headPath = makeDumplingHeadPath(unit: unit)

        // Cute seamless narrower rounded lower torso (visible below head like official standing Dashu)
        let torsoRect = CGRect(x: -22.5 * unit, y: -32.0 * unit, width: 45.0 * unit, height: 34.0 * unit)
        let torsoPath = CGPath(roundedRect: torsoRect, cornerWidth: 16 * unit, cornerHeight: 16 * unit, transform: nil)

        // Cute tiny outward-flared L-feet (like official cle4/cle9 full-body Dashu!)
        let (leftFootPath, rightFootPath) = makeFlaredFeetPaths(unit: unit, snapshot: snapshot)

        // --- PASS 1: Bold Unified Black Silhouette Outline (Seamless — ZERO seam lines across ears/neck!) ---
        if inkWidth > 0 {
            ctx.saveGState()
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(inkWidth * 2.0)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)

            if snapshot.state != .nappingOnPad {
                ctx.addPath(leftFootPath)
                ctx.strokePath()
                ctx.addPath(rightFootPath)
                ctx.strokePath()
                ctx.addPath(torsoPath)
                ctx.strokePath()
            }

            ctx.addEllipse(in: leftEarRect)
            ctx.strokePath()
            ctx.addEllipse(in: rightEarRect)
            ctx.strokePath()

            ctx.addPath(headPath)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // --- PASS 2: Clean Flat Light-Grey Fill over all merged body parts ---
        ctx.saveGState()
        ctx.setFillColor(palette.body)
        if snapshot.state != .nappingOnPad {
            ctx.addPath(leftFootPath)
            ctx.fillPath()
            ctx.addPath(rightFootPath)
            ctx.fillPath()
            ctx.addPath(torsoPath)
            ctx.fillPath()
        }
        ctx.fillEllipse(in: leftEarRect)
        ctx.fillEllipse(in: rightEarRect)
        ctx.addPath(headPath)
        ctx.fillPath()

        // Optional soft shading (OFF by default to stay 100% faithful to official flat 2D comic look)
        if config.enableShading {
            ctx.saveGState()
            ctx.addPath(headPath)
            ctx.clip()
            ctx.setFillColor(palette.bodyShadow)
            ctx.fillEllipse(in: CGRect(x: -42 * unit, y: -30 * unit, width: 84 * unit, height: 22 * unit))
            ctx.restoreGState()
        }
        ctx.restoreGState()

        // --- PASS 3: Official Thick-Outlined Coral-Pink Inner Ears ---
        for earRect in [leftEarRect, rightEarRect] {
            let innerRect = earRect.insetBy(dx: 6.8 * unit, dy: 6.8 * unit)
            ctx.saveGState()
            ctx.setFillColor(palette.earPink)
            ctx.fillEllipse(in: innerRect)
            if inkWidth > 0 {
                ctx.setStrokeColor(palette.ink)
                ctx.setLineWidth(max(1.5, inkWidth * 0.85))
                ctx.strokeEllipse(in: innerRect)
            }
            ctx.restoreGState()
        }

        // --- PASS 4: Expressive Curved Noodle Arms + Official「老鼠药」Prop ---
        drawArmsAndProps(in: ctx, unit: unit, snapshot: snapshot, palette: palette, inkWidth: inkWidth)

        // --- PASS 5: Unmistakable Official Face ---
        drawOfficialFace(in: ctx, unit: unit, snapshot: snapshot, palette: palette, inkWidth: inkWidth, config: config)
    }

    private func makeDumplingHeadPath(unit: CGFloat) -> CGPath {
        // Wide, plump steamed-bun / dumpling cheek profile matching avatar.jpg & cle3.png!
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: 31 * unit))
        p.addCurve(
            to: CGPoint(x: 37.5 * unit, y: 4 * unit),
            control1: CGPoint(x: 22 * unit, y: 31 * unit),
            control2: CGPoint(x: 37.5 * unit, y: 19 * unit)
        )
        p.addCurve(
            to: CGPoint(x: 0, y: -20 * unit),
            control1: CGPoint(x: 37.5 * unit, y: -12 * unit),
            control2: CGPoint(x: 22 * unit, y: -20 * unit)
        )
        p.addCurve(
            to: CGPoint(x: -37.5 * unit, y: 4 * unit),
            control1: CGPoint(x: -22 * unit, y: -20 * unit),
            control2: CGPoint(x: -37.5 * unit, y: -12 * unit)
        )
        p.addCurve(
            to: CGPoint(x: 0, y: 31 * unit),
            control1: CGPoint(x: -37.5 * unit, y: 19 * unit),
            control2: CGPoint(x: -22 * unit, y: 31 * unit)
        )
        p.closeSubpath()
        return p
    }

    private func makeFlaredFeetPaths(unit: CGFloat, snapshot: DashuAnimationSnapshot) -> (CGPath, CGPath) {
        let isMoving = snapshot.state == .walk || snapshot.state == .sprint || snapshot.state == .dragHold || snapshot.state == .chasingToy
        let strideAmp: CGFloat = snapshot.state == .sprint ? 9.5 : (isMoving ? 6.5 : 0)
        let leftDX = CGFloat(sin(snapshot.walkPhase)) * strideAmp * unit
        let rightDX = CGFloat(sin(snapshot.walkPhase + .pi)) * strideAmp * unit
        let leftLift = max(0, CGFloat(cos(snapshot.walkPhase))) * (strideAmp * 0.55) * unit
        let rightLift = max(0, CGFloat(cos(snapshot.walkPhase + .pi))) * (strideAmp * 0.55) * unit

        let leftRect = CGRect(x: -22 * unit + leftDX, y: -38.5 * unit + leftLift, width: 14.5 * unit, height: 10.5 * unit)
        let rightRect = CGRect(x: 8.5 * unit + rightDX, y: -38.5 * unit + rightLift, width: 14.5 * unit, height: 10.5 * unit)
        return (
            CGPath(roundedRect: leftRect, cornerWidth: 5 * unit, cornerHeight: 5 * unit, transform: nil),
            CGPath(roundedRect: rightRect, cornerWidth: 5 * unit, cornerHeight: 5 * unit, transform: nil)
        )
    }

    // MARK: - Expressive Official Curved Arms & Bright-Orange「老鼠药」

    private func drawArmsAndProps(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        inkWidth: CGFloat
    ) {
        if snapshot.state == .sippingCoffee {
            // Left arm extends cleanly from torso to hold the iconic bright-orange "老鼠药" carton (avatar.jpg!)
            drawCurvedArm(
                in: ctx,
                start: CGPoint(x: -18 * unit, y: -19 * unit),
                control: CGPoint(x: -26 * unit, y: -20 * unit),
                end: CGPoint(x: -31 * unit, y: -14 * unit),
                thickness: 6.8 * unit,
                palette: palette,
                inkWidth: inkWidth
            )
            // Right arm raised happily beside cheek (exact avatar.jpg pose!)
            drawCurvedArm(
                in: ctx,
                start: CGPoint(x: 18 * unit, y: -19 * unit),
                control: CGPoint(x: 29 * unit, y: -13 * unit),
                end: CGPoint(x: 21 * unit, y: -5 * unit),
                thickness: 6.8 * unit,
                palette: palette,
                inkWidth: inkWidth
            )
            // Official bright-orange "老鼠药" drink carton with white bent straw!
            drawOfficialRatPoisonBox(in: ctx, unit: unit, snapshot: snapshot, palette: palette, inkWidth: inkWidth)
            return
        }

        if snapshot.state == .nappingOnPad {
            // Cute tucked arms resting peacefully on the sticky pad
            drawCurvedArm(
                in: ctx,
                start: CGPoint(x: -24 * unit, y: -12 * unit),
                control: CGPoint(x: -31 * unit, y: -16 * unit),
                end: CGPoint(x: -20 * unit, y: -20 * unit),
                thickness: 8.0 * unit,
                palette: palette,
                inkWidth: inkWidth
            )
            drawCurvedArm(
                in: ctx,
                start: CGPoint(x: 24 * unit, y: -12 * unit),
                control: CGPoint(x: 31 * unit, y: -16 * unit),
                end: CGPoint(x: 20 * unit, y: -20 * unit),
                thickness: 8.0 * unit,
                palette: palette,
                inkWidth: inkWidth
            )
            return
        }

        if snapshot.state == .swatLeft || snapshot.state == .swatRight || snapshot.state == .swatBoth {
            let reach = sin(snapshot.swatProgress * .pi)
            let leftReach = (snapshot.swatSide <= 0) ? reach : 0
            let rightReach = (snapshot.swatSide >= 0) ? reach : 0

            drawCurvedArm(
                in: ctx,
                start: CGPoint(x: -20 * unit, y: -14 * unit),
                control: CGPoint(x: (-29 - leftReach * 8) * unit, y: (-10 + leftReach * 14) * unit),
                end: CGPoint(x: (-24 - leftReach * 12) * unit, y: (-4 + leftReach * 22) * unit),
                thickness: 8.5 * unit,
                palette: palette,
                inkWidth: inkWidth
            )
            drawCurvedArm(
                in: ctx,
                start: CGPoint(x: 20 * unit, y: -14 * unit),
                control: CGPoint(x: (31 + rightReach * 10) * unit, y: (-10 + rightReach * 16) * unit),
                end: CGPoint(x: (28 + rightReach * 16) * unit, y: (-2 + rightReach * 24) * unit),
                thickness: 8.5 * unit,
                palette: palette,
                inkWidth: inkWidth
            )
            return
        }

        if snapshot.state == .dragHold {
            let jitter = CGFloat(sin(snapshot.totalTime * 26.0)) * 2.0 * unit
            drawCurvedArm(
                in: ctx,
                start: CGPoint(x: 16 * unit, y: -10 * unit),
                control: CGPoint(x: 28 * unit, y: -6 * unit + jitter),
                end: CGPoint(x: 36 * unit, y: -3 * unit + jitter),
                thickness: 8.5 * unit,
                palette: palette,
                inkWidth: inkWidth
            )
            drawCurvedArm(
                in: ctx,
                start: CGPoint(x: 14 * unit, y: -20 * unit),
                control: CGPoint(x: 27 * unit, y: -18 * unit - jitter),
                end: CGPoint(x: 35 * unit, y: -14 * unit - jitter),
                thickness: 8.5 * unit,
                palette: palette,
                inkWidth: inkWidth
            )
            return
        }

        // Standard idle / walking / sprinting lively noodle arms!
        let isMoving = snapshot.state == .walk || snapshot.state == .sprint || snapshot.state == .chasingToy
        let swing = isMoving ? CGFloat(sin(snapshot.walkPhase)) * 9.0 * unit : 0

        drawCurvedArm(
            in: ctx,
            start: CGPoint(x: -18 * unit, y: -19 * unit),
            control: CGPoint(x: -27 * unit, y: -21 * unit - swing * 0.4),
            end: CGPoint(x: -24 * unit - swing * 0.4, y: -27 * unit + swing * 0.5),
            thickness: 6.8 * unit,
            palette: palette,
            inkWidth: inkWidth
        )
        drawCurvedArm(
            in: ctx,
            start: CGPoint(x: 18 * unit, y: -19 * unit),
            control: CGPoint(x: 28 * unit, y: -17 * unit + swing * 0.4),
            end: CGPoint(x: 24 * unit + swing * 0.4, y: -11 * unit + swing * 0.6),
            thickness: 6.8 * unit,
            palette: palette,
            inkWidth: inkWidth
        )
    }

    private func drawCurvedArm(
        in ctx: CGContext,
        start: CGPoint,
        control: CGPoint,
        end: CGPoint,
        thickness: CGFloat,
        palette: Palette,
        inkWidth: CGFloat
    ) {
        let armPath = CGMutablePath()
        armPath.move(to: start)
        armPath.addQuadCurve(to: end, control: control)

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        if inkWidth > 0 {
            ctx.addPath(armPath)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(thickness + inkWidth * 1.85)
            ctx.strokePath()
        }

        ctx.addPath(armPath)
        ctx.setStrokeColor(palette.body)
        ctx.setLineWidth(thickness)
        ctx.strokePath()

        // Cute tiny shoulder blend circle so arm flows seamlessly out of torso
        let shoulderR = thickness * 0.55
        ctx.setFillColor(palette.body)
        ctx.fillEllipse(in: CGRect(x: start.x - shoulderR, y: start.y - shoulderR, width: shoulderR * 2, height: shoulderR * 2))
        ctx.restoreGState()
    }

    // MARK: - Unmistakable Official Face

    private func drawOfficialFace(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        inkWidth: CGFloat,
        config: DashuRenderConfig
    ) {
        let localGazeX = snapshot.gazeOffset.x * (snapshot.facing >= 0 ? 1 : -1)
        let localGazeY = snapshot.gazeOffset.y
        let fx: CGFloat = 2.0 * unit + localGazeX * 2.5 * unit
        let fy: CGFloat = 8.5 * unit + localGazeY * 1.5 * unit

        let leftEye = CGPoint(x: fx - 9.5 * unit, y: fy + 4.0 * unit)
        let rightEye = CGPoint(x: fx + 10.0 * unit, y: fy + 4.8 * unit)

        // Optional Tired Eye-Bags (0% by default for authentic official clean look!)
        if config.eyeBagIntensity > 0.02 {
            let intensity = CGFloat(config.eyeBagIntensity)
            for eye in [leftEye, rightEye] {
                ctx.saveGState()
                let bagRect = CGRect(
                    x: eye.x - 8.2 * unit,
                    y: eye.y - 9.2 * unit,
                    width: 16.4 * unit,
                    height: 12.0 * unit
                )
                ctx.setFillColor(palette.eyeBag)
                ctx.fillEllipse(in: bagRect)

                let bagLine = CGMutablePath()
                bagLine.addArc(center: CGPoint(x: eye.x, y: eye.y - 1.5 * unit), radius: 7.5 * unit, startAngle: .pi * 1.15, endAngle: .pi * 1.85, clockwise: false)
                ctx.addPath(bagLine)
                ctx.setStrokeColor(CGColor(srgbRed: 0.12, green: 0.10, blue: 0.18, alpha: intensity * 0.65))
                ctx.setLineWidth(max(1.1, 1.6 * unit))
                ctx.setLineCap(.round)
                ctx.strokePath()
                ctx.restoreGState()
            }
        }

        // Optional Tipsy Blush
        if config.preset.hasBlush {
            ctx.saveGState()
            ctx.setFillColor(palette.blush)
            ctx.fillEllipse(in: CGRect(x: leftEye.x - 12 * unit, y: fy - 10 * unit, width: 12 * unit, height: 7 * unit))
            ctx.fillEllipse(in: CGRect(x: rightEye.x + 1 * unit, y: fy - 10 * unit, width: 12 * unit, height: 7 * unit))
            ctx.restoreGState()
        }

        // 1. EYES — Authentic Flat Stark Black-and-White Official Eyes!
        let eyeW: CGFloat = 11.4 * unit
        let eyeH: CGFloat = 13.0 * unit
        let eyeOutlineW = max(1.6, 2.5 * unit)

        if snapshot.state == .dizzy {
            for (idx, eye) in [leftEye, rightEye].enumerated() {
                drawSpiralEye(
                    in: ctx,
                    center: eye,
                    radius: 6.2 * unit,
                    phase: CGFloat(snapshot.totalTime * 11.0) * (idx == 0 ? 1 : -1),
                    ink: palette.ink,
                    lineWidth: max(1.5, 2.0 * unit)
                )
            }
        } else if snapshot.state == .nappingOnPad || snapshot.eyeOpenness < 0.25 {
            // Peaceful official curved closed eyes (︶ ︶)
            for eye in [leftEye, rightEye] {
                let p = CGMutablePath()
                p.move(to: CGPoint(x: eye.x - 6.5 * unit, y: eye.y + 0.5 * unit))
                p.addQuadCurve(
                    to: CGPoint(x: eye.x + 6.5 * unit, y: eye.y + 0.5 * unit),
                    control: CGPoint(x: eye.x, y: eye.y - 6.2 * unit)
                )
                ctx.saveGState()
                ctx.addPath(p)
                ctx.setStrokeColor(palette.ink)
                ctx.setLineWidth(max(1.8, 2.7 * unit))
                ctx.setLineCap(.round)
                ctx.strokePath()
                ctx.restoreGState()
            }
        } else if snapshot.state == .startleWake || snapshot.state == .sprint {
            // Official shocked wide-eyed look (like cle4.png: bold white ring + centered black pupil!)
            for eye in [leftEye, rightEye] {
                let r = CGRect(x: eye.x - 6.8 * unit, y: eye.y - 7.0 * unit, width: 13.6 * unit, height: 14.0 * unit)
                ctx.saveGState()
                ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
                ctx.fillEllipse(in: r)
                ctx.setStrokeColor(palette.ink)
                ctx.setLineWidth(eyeOutlineW)
                ctx.strokeEllipse(in: r)
                ctx.setFillColor(palette.ink)
                ctx.fillEllipse(in: r.insetBy(dx: 2.7 * unit, dy: 2.7 * unit))
                ctx.restoreGState()
            }
        } else {
            // SIGNATURE OFFICIAL EYES (avatar.jpg / cle3.png / cle5.png):
            // Clean pure-white oval with solid flat jet-black pupil covering ~65%,
            // leaving a crisp stark white crescent on one side — NO anime sparkle dot!
            let clampedOpen = max(0.25, snapshot.eyeOpenness)
            for eye in [leftEye, rightEye] {
                let h = eyeH * clampedOpen
                let rect = CGRect(x: eye.x - eyeW * 0.5, y: eye.y - h * 0.5, width: eyeW, height: h)

                ctx.saveGState()
                ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
                ctx.fillEllipse(in: rect)

                ctx.saveGState()
                ctx.addEllipse(in: rect)
                ctx.clip()

                // Shift solid black half-moon toward the cursor gaze (defaults right like avatar.jpg!)
                let dirX: CGFloat = (localGazeX >= -0.15) ? 1.0 : -1.0
                let shiftX = (dirX * 2.4 + localGazeX * 1.1) * unit
                let shiftY = (localGazeY * 1.2) * unit
                let pupilRect = CGRect(
                    x: eye.x - eyeW * 0.48 + shiftX,
                    y: eye.y - h * 0.52 + shiftY,
                    width: eyeW * 0.96,
                    height: h * 1.04
                )
                ctx.setFillColor(palette.ink)
                ctx.fillEllipse(in: pupilRect)
                ctx.restoreGState()

                ctx.setStrokeColor(palette.ink)
                ctx.setLineWidth(eyeOutlineW)
                ctx.strokeEllipse(in: rect)
                ctx.restoreGState()
            }
        }

        // 2. Tiny Bold Curved Eyebrows (︵ ︵) right above eyes (exact official detail!)
        let browLift: CGFloat = (snapshot.state == .startleWake || snapshot.state == .sprint) ? 11.8 * unit : 10.2 * unit
        for eye in [leftEye, rightEye] {
            let bp = CGMutablePath()
            bp.move(to: CGPoint(x: eye.x - 3.6 * unit, y: eye.y + browLift))
            bp.addQuadCurve(
                to: CGPoint(x: eye.x + 3.6 * unit, y: eye.y + browLift),
                control: CGPoint(x: eye.x, y: eye.y + browLift + 2.8 * unit)
            )
            ctx.saveGState()
            ctx.addPath(bp)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.5, 2.3 * unit))
            ctx.setLineCap(.round)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 3. SIGNATURE OFFICIAL PINK NOSE + CURVED `<` SNOUT BRIDGE (avatar.jpg & cle3.png!)
        let noseCenter = CGPoint(x: fx - 1.0 * unit, y: fy - 3.2 * unit)
        ctx.saveGState()
        // Curved snout-bridge stroke right next to / wrapping the inner side of the nose
        let snout = CGMutablePath()
        snout.move(to: CGPoint(x: noseCenter.x + 6.8 * unit, y: noseCenter.y + 1.8 * unit))
        snout.addQuadCurve(
            to: CGPoint(x: noseCenter.x + 0.5 * unit, y: noseCenter.y - 1.8 * unit),
            control: CGPoint(x: noseCenter.x + 2.8 * unit, y: noseCenter.y + 1.4 * unit)
        )
        snout.addQuadCurve(
            to: CGPoint(x: noseCenter.x + 4.8 * unit, y: noseCenter.y - 4.8 * unit),
            control: CGPoint(x: noseCenter.x + 1.8 * unit, y: noseCenter.y - 4.2 * unit)
        )
        ctx.addPath(snout)
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(max(1.5, 2.3 * unit))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()

        let noseRect = CGRect(x: noseCenter.x - 3.8 * unit, y: noseCenter.y - 3.1 * unit, width: 7.6 * unit, height: 6.2 * unit)
        ctx.setFillColor(palette.nosePink)
        ctx.fillEllipse(in: noseRect)
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(max(1.5, 2.3 * unit))
        ctx.strokeEllipse(in: noseRect)
        ctx.restoreGState()

        // 4. SIGNATURE CHEEK WHISKER DOTS (`:`) on both outer cheeks!
        ctx.saveGState()
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(max(1.6, 2.35 * unit))
        ctx.setLineCap(.round)
        let wy = fy - 1.5 * unit
        // Left cheek double short tick/dots
        ctx.move(to: CGPoint(x: fx - 24.5 * unit, y: wy + 2.2 * unit))
        ctx.addLine(to: CGPoint(x: fx - 22.8 * unit, y: wy + 1.8 * unit))
        ctx.move(to: CGPoint(x: fx - 25.0 * unit, y: wy - 1.6 * unit))
        ctx.addLine(to: CGPoint(x: fx - 23.2 * unit, y: wy - 2.0 * unit))
        // Right cheek double short tick/dots
        ctx.move(to: CGPoint(x: fx + 22.5 * unit, y: wy + 2.2 * unit))
        ctx.addLine(to: CGPoint(x: fx + 24.2 * unit, y: wy + 1.8 * unit))
        ctx.move(to: CGPoint(x: fx + 22.8 * unit, y: wy - 1.6 * unit))
        ctx.addLine(to: CGPoint(x: fx + 24.6 * unit, y: wy - 2.0 * unit))
        ctx.strokePath()
        ctx.restoreGState()

        // 5. OFFICIAL EXPRESSIVE MOUTH + WHITE BUCK TOOTH!
        let mouthCenter = CGPoint(x: fx + 0.5 * unit, y: fy - 13.5 * unit)
        ctx.saveGState()
        if snapshot.state == .dizzy || snapshot.state == .pancake {
            // Dazed squiggle mouth
            let wave = CGMutablePath()
            wave.move(to: CGPoint(x: mouthCenter.x - 8 * unit, y: mouthCenter.y))
            wave.addCurve(
                to: CGPoint(x: mouthCenter.x + 8 * unit, y: mouthCenter.y),
                control1: CGPoint(x: mouthCenter.x - 3 * unit, y: mouthCenter.y + 4.5 * unit),
                control2: CGPoint(x: mouthCenter.x + 3 * unit, y: mouthCenter.y - 4.5 * unit)
            )
            ctx.addPath(wave)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.6, 2.4 * unit))
            ctx.setLineCap(.round)
            ctx.strokePath()
        } else if snapshot.state == .idleSit || snapshot.state == .nappingOnPad {
            // Classic calm cle3.png smile with iconic cute white square buck tooth below!
            let toothRect = CGRect(x: mouthCenter.x - 3.6 * unit, y: mouthCenter.y - 6.0 * unit, width: 7.2 * unit, height: 5.5 * unit)
            let toothPath = CGPath(roundedRect: toothRect, cornerWidth: 1.5 * unit, cornerHeight: 1.5 * unit, transform: nil)
            ctx.addPath(toothPath)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            ctx.fillPath()
            ctx.addPath(toothPath)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.5, 2.2 * unit))
            ctx.strokePath()

            let smile = CGMutablePath()
            smile.move(to: CGPoint(x: mouthCenter.x - 8.8 * unit, y: mouthCenter.y + 2.2 * unit))
            smile.addQuadCurve(
                to: CGPoint(x: mouthCenter.x + 8.8 * unit, y: mouthCenter.y + 2.2 * unit),
                control: CGPoint(x: mouthCenter.x, y: mouthCenter.y - 4.2 * unit)
            )
            ctx.addPath(smile)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.7, 2.6 * unit))
            ctx.setLineCap(.round)
            ctx.strokePath()
        } else {
            // Official happy/excited OPEN MAROON LAUGHING MOUTH (avatar.jpg / cle5.png / cle9.png!)
            // with crisp white buck tooth at top & coral-pink tongue at bottom!
            let mPath = CGMutablePath()
            mPath.move(to: CGPoint(x: mouthCenter.x - 8.5 * unit, y: mouthCenter.y + 3.5 * unit))
            mPath.addQuadCurve(
                to: CGPoint(x: mouthCenter.x + 9.2 * unit, y: mouthCenter.y + 4.8 * unit),
                control: CGPoint(x: mouthCenter.x + 0.5 * unit, y: mouthCenter.y + 0.5 * unit)
            )
            mPath.addCurve(
                to: CGPoint(x: mouthCenter.x - 8.5 * unit, y: mouthCenter.y + 3.5 * unit),
                control1: CGPoint(x: mouthCenter.x + 8.0 * unit, y: mouthCenter.y - 10.5 * unit),
                control2: CGPoint(x: mouthCenter.x - 6.5 * unit, y: mouthCenter.y - 10.5 * unit)
            )
            mPath.closeSubpath()

            ctx.addPath(mPath)
            ctx.setFillColor(palette.mouthDark)
            ctx.fillPath()

            // Clip inside mouth for white buck tooth + pink tongue
            ctx.saveGState()
            ctx.addPath(mPath)
            ctx.clip()

            // Cute pink tongue at bottom of mouth
            let tongueRect = CGRect(x: mouthCenter.x - 5.2 * unit, y: mouthCenter.y - 9.2 * unit, width: 10.4 * unit, height: 6.4 * unit)
            ctx.setFillColor(palette.tonguePink)
            ctx.fillEllipse(in: tongueRect)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.2, 1.8 * unit))
            ctx.strokeEllipse(in: tongueRect)

            // Crisp white square buck tooth hanging from upper lip
            let toothRect = CGRect(x: mouthCenter.x - 3.3 * unit, y: mouthCenter.y - 2.0 * unit, width: 6.6 * unit, height: 5.4 * unit)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(toothRect)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.2, 1.8 * unit))
            ctx.stroke(toothRect)
            ctx.restoreGState()

            // Bold comic outline around open mouth
            ctx.addPath(mPath)
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(max(1.6, 2.4 * unit))
            ctx.setLineJoin(.round)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    // MARK: - Official Bright-Orange「老鼠药」Carton / Cup (avatar.jpg & cle5.png!)

    private func drawOfficialRatPoisonBox(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot,
        palette: Palette,
        inkWidth: CGFloat
    ) {
        let bob = CGFloat(sin(snapshot.totalTime * 4.5)) * 1.6 * unit
        let bx: CGFloat = -40 * unit
        let by: CGFloat = -17 * unit + bob
        let outline = max(1.6, inkWidth * 0.85)

        ctx.saveGState()
        ctx.translateBy(x: bx, y: by)
        ctx.rotate(by: 0.08)

        // White bent straw popping out of the top
        let straw = CGMutablePath()
        straw.move(to: CGPoint(x: -2 * unit, y: 17 * unit))
        straw.addLine(to: CGPoint(x: -3 * unit, y: 27 * unit))
        straw.addLine(to: CGPoint(x: 7 * unit, y: 30 * unit))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(straw)
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(6.2 * unit)
        ctx.strokePath()
        ctx.addPath(straw)
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        ctx.setLineWidth(3.0 * unit)
        ctx.strokePath()

        // Bright orange rectangular drink box
        let boxRect = CGRect(x: -13.0 * unit, y: -18 * unit, width: 26 * unit, height: 36 * unit)
        let boxPath = CGPath(roundedRect: boxRect, cornerWidth: 3.8 * unit, cornerHeight: 3.8 * unit, transform: nil)
        ctx.addPath(boxPath)
        ctx.setFillColor(palette.poisonOrange)
        ctx.fillPath()
        ctx.addPath(boxPath)
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(outline)
        ctx.strokePath()

        // Vertical bold black Chinese text "老 / 鼠 / 药" (exact avatar.jpg!)
        let chars = ["老", "鼠", "药"]
        for (i, ch) in chars.enumerated() {
            let cy = (10.5 - CGFloat(i) * 10.5) * unit
            drawLabel(ch, at: CGPoint(x: 0, y: cy), fontSize: 9.8 * unit, color: NSColor(calibratedWhite: 0.07, alpha: 1.0), in: ctx)
        }

        ctx.restoreGState()
    }

    // MARK: - Rolled Ball Dashu (Scroll Roll)

    private func drawRolledBallDashu(
        in ctx: CGContext,
        unit: CGFloat,
        palette: Palette,
        inkWidth: CGFloat
    ) {
        let leftEar = CGRect(x: -26 * unit, y: 15 * unit, width: 20 * unit, height: 19 * unit)
        let rightEar = CGRect(x: 6 * unit, y: 15 * unit, width: 20 * unit, height: 19 * unit)
        let ballRect = CGRect(x: -31 * unit, y: -30 * unit, width: 62 * unit, height: 60 * unit)

        // Two-pass seamless outline + fill
        if inkWidth > 0 {
            ctx.saveGState()
            ctx.setStrokeColor(palette.ink)
            ctx.setLineWidth(inkWidth * 2.0)
            ctx.strokeEllipse(in: leftEar)
            ctx.strokeEllipse(in: rightEar)
            ctx.strokeEllipse(in: ballRect)
            ctx.restoreGState()
        }

        ctx.setFillColor(palette.body)
        ctx.fillEllipse(in: leftEar)
        ctx.fillEllipse(in: rightEar)
        ctx.fillEllipse(in: ballRect)

        // Thick-outlined pink inner ears
        for ear in [leftEar, rightEar] {
            let inner = ear.insetBy(dx: 5.0 * unit, dy: 5.0 * unit)
            ctx.setFillColor(palette.earPink)
            ctx.fillEllipse(in: inner)
            if inkWidth > 0 {
                ctx.setStrokeColor(palette.ink)
                ctx.setLineWidth(max(1.4, inkWidth * 0.78))
                ctx.strokeEllipse(in: inner)
            }
        }

        // Cute squished eyes (> <) + pink nose while rolling!
        ctx.saveGState()
        ctx.setStrokeColor(palette.ink)
        ctx.setLineWidth(max(1.8, 2.5 * unit))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.move(to: CGPoint(x: -14 * unit, y: 7 * unit))
        ctx.addLine(to: CGPoint(x: -7 * unit, y: 3 * unit))
        ctx.addLine(to: CGPoint(x: -14 * unit, y: -1 * unit))
        ctx.move(to: CGPoint(x: 14 * unit, y: 7 * unit))
        ctx.addLine(to: CGPoint(x: 7 * unit, y: 3 * unit))
        ctx.addLine(to: CGPoint(x: 14 * unit, y: -1 * unit))
        ctx.strokePath()

        let nose = CGRect(x: -3.5 * unit, y: -7 * unit, width: 7 * unit, height: 5.8 * unit)
        ctx.setFillColor(palette.nosePink)
        ctx.fillEllipse(in: nose)
        ctx.setLineWidth(max(1.4, 2.0 * unit))
        ctx.strokeEllipse(in: nose)
        ctx.restoreGState()
    }

    // MARK: - Red「粘鼠板」Sleeping Pad

    private func drawStickyPad(
        in ctx: CGContext,
        center: CGPoint,
        unit: CGFloat,
        config: DashuRenderConfig
    ) {
        let padW: CGFloat = 112 * unit
        let padH: CGFloat = 66 * unit
        let padRect = CGRect(x: center.x - padW * 0.5, y: center.y - 44 * unit, width: padW, height: padH)
        let ink = CGColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1.0)
        let lineW = config.enableOutline ? max(1.8, 2.8 * unit) : 0

        ctx.saveGState()
        let outerPath = CGPath(roundedRect: padRect, cornerWidth: 11 * unit, cornerHeight: 11 * unit, transform: nil)
        ctx.addPath(outerPath)
        ctx.setFillColor(CGColor(srgbRed: 0.85, green: 0.13, blue: 0.16, alpha: 1.0))
        ctx.fillPath()
        if lineW > 0 {
            ctx.addPath(outerPath)
            ctx.setStrokeColor(ink)
            ctx.setLineWidth(lineW)
            ctx.strokePath()
        }

        let glueRect = CGRect(
            x: padRect.minX + 9 * unit,
            y: padRect.minY + 15 * unit,
            width: padRect.width - 18 * unit,
            height: padRect.height - 23 * unit
        )
        let gluePath = CGPath(roundedRect: glueRect, cornerWidth: 7 * unit, cornerHeight: 7 * unit, transform: nil)
        ctx.addPath(gluePath)
        ctx.setFillColor(CGColor(srgbRed: 0.99, green: 0.90, blue: 0.65, alpha: 1.0))
        ctx.fillPath()
        ctx.addPath(gluePath)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(max(1.2, 1.8 * unit))
        ctx.strokePath()

        drawLabel("粘鼠板", at: CGPoint(x: center.x, y: padRect.minY + 7.2 * unit), fontSize: 9.2 * unit, color: .white, in: ctx)
        ctx.restoreGState()
    }

    // MARK: - Ground Shadow & Screen-Space Overlays

    private func drawGroundShadow(
        in ctx: CGContext,
        center: CGPoint,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot
    ) {
        let shadowW: CGFloat = (snapshot.state == .pancake ? 104 : (snapshot.state == .nappingOnPad ? 110 : 62)) * unit
        let shadowH: CGFloat = 12 * unit
        let rect = CGRect(x: center.x - shadowW * 0.5, y: center.y - 43 * unit, width: shadowW, height: shadowH)
        ctx.saveGState()
        ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.07, blue: 0.11, alpha: 0.15))
        ctx.fillEllipse(in: rect)
        ctx.restoreGState()
    }

    private func drawScreenSpaceOverlays(
        in ctx: CGContext,
        unit: CGFloat,
        snapshot: DashuAnimationSnapshot
    ) {
        if snapshot.state == .nappingOnPad {
            let t = snapshot.totalTime
            for i in 0..<3 {
                let cycle = (t * 0.55 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                let alpha = CGFloat(sin(cycle * .pi))
                let x = (28 + CGFloat(cycle) * 18 + CGFloat(sin(cycle * 6)) * 3) * unit
                let y = (26 + CGFloat(cycle) * 26) * unit
                let size = (9.5 + CGFloat(cycle) * 5.0) * unit
                drawLabel("Z", at: CGPoint(x: x, y: y), fontSize: size, color: NSColor(calibratedRed: 0.22, green: 0.28, blue: 0.45, alpha: alpha), in: ctx)
            }
        } else if snapshot.state == .dizzy {
            let t = snapshot.totalTime * 5.5
            for i in 0..<3 {
                let angle = t + Double(i) * (2.0 * .pi / 3.0)
                let sx = CGFloat(cos(angle)) * 30 * unit
                let sy = 44 * unit + CGFloat(sin(angle)) * 8 * unit
                drawComicStar(in: ctx, center: CGPoint(x: sx, y: sy), radius: 5.8 * unit)
            }
        } else if snapshot.state == .pancake {
            drawSweatDrop(in: ctx, at: CGPoint(x: 38 * unit, y: 12 * unit), unit: unit)
        } else if snapshot.state == .sprint || snapshot.state == .startleWake {
            // Official cyan teardrop (cle4.png style!)
            drawSweatDrop(in: ctx, at: CGPoint(x: -snapshot.facing * 26 * unit, y: 26 * unit), unit: unit)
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
        let bg = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        ctx.fillEllipse(in: bg)

        let path = CGMutablePath()
        let steps = 28
        for i in 0...steps {
            let frac = CGFloat(i) / CGFloat(steps)
            let theta = frac * 2.1 * 2.0 * .pi + phase
            let r = frac * radius * 0.90
            let pt = CGPoint(x: center.x + cos(theta) * r, y: center.y + sin(theta) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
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
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.85, blue: 0.22, alpha: 1.0))
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(CGColor(srgbRed: 0.08, green: 0.08, blue: 0.10, alpha: 1.0))
        ctx.setLineWidth(max(1.2, radius * 0.26))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawSweatDrop(in ctx: CGContext, at center: CGPoint, unit: CGFloat) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x, y: center.y + 7.5 * unit))
        path.addCurve(
            to: CGPoint(x: center.x, y: center.y - 5.5 * unit),
            control1: CGPoint(x: center.x + 6.5 * unit, y: center.y - 1 * unit),
            control2: CGPoint(x: center.x + 4.8 * unit, y: center.y - 5.5 * unit)
        )
        path.addCurve(
            to: CGPoint(x: center.x, y: center.y + 7.5 * unit),
            control1: CGPoint(x: center.x - 4.8 * unit, y: center.y - 5.5 * unit),
            control2: CGPoint(x: center.x - 6.5 * unit, y: center.y - 1 * unit)
        )
        path.closeSubpath()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(CGColor(srgbRed: 0.53, green: 0.89, blue: 0.99, alpha: 1.0))
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(CGColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1.0))
        ctx.setLineWidth(max(1.3, 1.8 * unit))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawLabel(_ text: String, at center: CGPoint, fontSize: CGFloat, color: NSColor, in ctx: CGContext) {
        let font = NSFont.systemFont(ofSize: max(5, fontSize), weight: .black)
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

    // MARK: - Custom Sprite Fallback

    private func loadCustomSprite(path: String) -> CGImage? {
        if cachedCustomPath == path, let img = cachedCustomImage { return img }
        guard let nsImage = NSImage(contentsOfFile: path),
              let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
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
        ctx.draw(image, in: CGRect(x: -dim * 0.5, y: -dim * 0.5, width: dim, height: dim))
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
}
