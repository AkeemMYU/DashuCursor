import XCTest
import CoreGraphics
import AppKit
import ImageIO
import UniformTypeIdentifiers
@testable import DashuCursorCore

final class DashuCursorCoreTests: XCTestCase {

    func testWalkSprintAndAdaptiveFPS() {
        let engine = DashuPhysicsEngine(initialCursorPosition: CGPoint(x: 200, y: 200))
        let config = DashuRenderConfig()

        // Fast sprint movement across screen
        var lastOut = engine.step(
            dt: 1.0 / 120.0,
            cursorPosition: CGPoint(x: 260, y: 200),
            pressedButtons: 0,
            isOverMenuBar: false,
            toyPosition: nil,
            config: config
        )
        for i in 1...25 {
            lastOut = engine.step(
                dt: 1.0 / 120.0,
                cursorPosition: CGPoint(x: 260 + CGFloat(i * 18), y: 200),
                pressedButtons: 0,
                isOverMenuBar: false,
                toyPosition: nil,
                config: config
            )
        }
        XCTAssertTrue(lastOut.snapshot.state == .walk || lastOut.snapshot.state == .sprint)
        XCTAssertEqual(lastOut.preferredFPS, 120, "Active motion should request 120Hz ProMotion")
    }

    func testIdleProgressionSippingAndStickyPadNap() {
        let engine = DashuPhysicsEngine(initialCursorPosition: CGPoint(x: 300, y: 300))
        let config = DashuRenderConfig(enableIdleActions: true)
        let stationary = CGPoint(x: 300, y: 300)

        // Advance 3.0s stationary -> should enter sippingCoffee ("鼠界冰美式")
        var out = DashuStepOutput(snapshot: engine.snapshot, preferredFPS: 120)
        for _ in 0..<180 {
            out = engine.step(dt: 1.0 / 60.0, cursorPosition: stationary, pressedButtons: 0, isOverMenuBar: false, toyPosition: nil, config: config)
        }
        XCTAssertEqual(out.snapshot.state, .sippingCoffee)
        XCTAssertEqual(out.preferredFPS, 30, "Sipping idle should throttle down to 30Hz for battery efficiency")

        // Advance another 4.5s -> should enter nappingOnPad ("粘鼠板安稳入睡")
        for _ in 0..<270 {
            out = engine.step(dt: 1.0 / 60.0, cursorPosition: stationary, pressedButtons: 0, isOverMenuBar: false, toyPosition: nil, config: config)
        }
        XCTAssertEqual(out.snapshot.state, .nappingOnPad)
        XCTAssertEqual(out.snapshot.eyeOpenness, 0.0, accuracy: 0.01)
        XCTAssertEqual(out.preferredFPS, 30)

        // Sudden cursor movement wakes Dashu up immediately
        out = engine.step(dt: 1.0 / 120.0, cursorPosition: CGPoint(x: 340, y: 320), pressedButtons: 0, isOverMenuBar: false, toyPosition: nil, config: config)
        XCTAssertEqual(out.snapshot.state, .startleWake)
        XCTAssertEqual(out.preferredFPS, 120)
    }

    func testClickSwatScrollRollAndShakeDizzyToPancake() {
        let engine = DashuPhysicsEngine(initialCursorPosition: CGPoint(x: 400, y: 400))
        let config = DashuRenderConfig()

        // Left click -> swatLeft
        let swatCue = engine.triggerClick(button: 0, config: config)
        XCTAssertEqual(swatCue, .swat)
        XCTAssertEqual(engine.snapshot.state, .swatLeft)
        engine.triggerMouseUp()

        // Scroll -> scrollRoll
        let rollCue = engine.triggerScroll(deltaY: 12, deltaX: 0, config: config)
        XCTAssertEqual(rollCue, .roll)
        XCTAssertEqual(engine.snapshot.state, .scrollRoll)

        // Rapid horizontal shake -> dizzy -> pancake ("鼠饼")
        var pos = CGPoint(x: 400, y: 400)
        var reachedDizzy = false
        for i in 0..<24 {
            let dir: CGFloat = (i % 2 == 0) ? 1 : -1
            pos.x += dir * 60
            let out = engine.step(dt: 1.0 / 60.0, cursorPosition: pos, pressedButtons: 0, isOverMenuBar: false, toyPosition: nil, config: config)
            if out.snapshot.state == .dizzy {
                reachedDizzy = true
                break
            }
        }
        XCTAssertTrue(reachedDizzy, "Rapid horizontal shaking should make Dashu dizzy")

        // Let dizzy play out -> transitions to pancake ("鼠饼")
        var out = DashuStepOutput(snapshot: engine.snapshot, preferredFPS: 120)
        for _ in 0..<90 {
            out = engine.step(dt: 1.0 / 60.0, cursorPosition: pos, pressedButtons: 0, isOverMenuBar: false, toyPosition: nil, config: config)
            if out.snapshot.state == .pancake { break }
        }
        XCTAssertEqual(out.snapshot.state, .pancake)
    }

    func testToyPhysicsBoundsAndMultiDisplay() {
        let toy = ToyPhysicsEngine(initialPosition: CGPoint(x: 100, y: 100))
        let screens = [
            CGRect(x: 0, y: 0, width: 1440, height: 900),
            CGRect(x: 1440, y: 0, width: 1440, height: 900)
        ]

        // Throw left into screen edge -> should bounce back with positive vx
        toy.applyImpulse(CGVector(dx: -1600, dy: 0))
        for _ in 0..<30 {
            toy.step(dt: 1.0 / 120.0, screenBounds: screens, reduceMotion: false)
        }
        XCTAssertGreaterThanOrEqual(toy.state.position.x, toy.radius - 0.1)
        XCTAssertGreaterThan(toy.state.velocity.x, 0)
    }

    func testRendererPerformanceAndExportVisualShowcase() throws {
        let renderer = DashuRenderer()
        let toyRenderer = ToyRenderer()
        let hotspotRenderer = HotspotRenderer()

        // 1. Measure Retina (2x) per-frame draw time on a 200x200pt (400x400px) surface
        let px = 400
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let perfCtx = CGContext(
            data: nil,
            width: px,
            height: px,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            XCTFail("Could not create CGContext")
            return
        }
        perfCtx.scaleBy(x: 2.0, y: 2.0)

        let cfg = DashuRenderConfig(preset: .classic, size: 88, eyeBagIntensity: 0.7)
        let snap = DashuAnimationSnapshot(state: .walk, facing: 1.0, walkPhase: 1.2, tailPhase: 0.8, eyeOpenness: 1.0)

        let frames = 120
        let t0 = CFAbsoluteTimeGetCurrent()
        for _ in 0..<frames {
            perfCtx.clear(CGRect(x: 0, y: 0, width: 200, height: 200))
            renderer.draw(in: perfCtx, canvasSize: CGSize(width: 200, height: 200), snapshot: snap, config: cfg)
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
        let avgMs = elapsedMs / Double(frames)
        print(String(format: "[DashuCursor Perf] 120 Retina frames rendered in %.2f ms (avg %.3f ms/frame, budget 8.33 ms @ 120Hz)", elapsedMs, avgMs))
        XCTAssertLessThan(avgMs, 4.0, "Per-frame render must comfortably fit within 120Hz 8.33ms budget")

        // 2. Render visual showcase sheet of all key states + toys to /tmp/dashu_showcase.png for visual QA
        let cols = 4
        let rows = 3
        let cellW = 260
        let cellH = 260
        let totalW = cols * cellW
        let totalH = rows * cellH

        guard let sheetCtx = CGContext(
            data: nil,
            width: totalW,
            height: totalH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }

        sheetCtx.setFillColor(CGColor(srgbRed: 0.96, green: 0.96, blue: 0.97, alpha: 1.0))
        sheetCtx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

        let cases: [(String, DashuAnimationSnapshot, DashuRenderConfig)] = [
            ("Classic Idle", DashuAnimationSnapshot(state: .idleSit, facing: 1, gazeOffset: CGPoint(x: 0.4, y: 0.2)), DashuRenderConfig(preset: .classic, size: 112, eyeBagIntensity: 0.0)),
            ("Walk Laugh", DashuAnimationSnapshot(state: .walk, facing: 1, gazeOffset: CGPoint(x: 0.4, y: 0.1), walkPhase: 1.0), DashuRenderConfig(preset: .classic, size: 112, eyeBagIntensity: 0.0)),
            ("Click Swat", DashuAnimationSnapshot(state: .swatRight, facing: 1, swatProgress: 0.5, swatSide: 1), DashuRenderConfig(preset: .classic, size: 112, eyeBagIntensity: 0.0)),
            ("Official 老鼠药", DashuAnimationSnapshot(state: .sippingCoffee, totalTime: 1.2, facing: 1), DashuRenderConfig(preset: .classic, size: 108, eyeBagIntensity: 0.0)),
            ("Nap 粘鼠板", DashuAnimationSnapshot(state: .nappingOnPad, totalTime: 1.5, facing: 1, eyeOpenness: 0), DashuRenderConfig(preset: .classic, size: 110, eyeBagIntensity: 0.0)),
            ("Scroll Roll", DashuAnimationSnapshot(state: .scrollRoll, facing: 1, rollAngle: 0.5), DashuRenderConfig(preset: .classic, size: 112, eyeBagIntensity: 0.0)),
            ("Shake Dizzy", DashuAnimationSnapshot(state: .dizzy, totalTime: 0.8, facing: 1, leanAngle: 0.12), DashuRenderConfig(preset: .classic, size: 112, eyeBagIntensity: 0.0)),
            ("Pancake 鼠饼", DashuAnimationSnapshot(state: .pancake, facing: 1, scaleX: 1.48, scaleY: 0.42), DashuRenderConfig(preset: .classic, size: 112, eyeBagIntensity: 0.0)),
            ("Overworked", DashuAnimationSnapshot(state: .sprint, facing: 1, walkPhase: 1.1), DashuRenderConfig(preset: .overworked, size: 112, eyeBagIntensity: 0.85))
        ]

        for (index, item) in cases.enumerated() {
            let col = index % cols
            let row = (rows - 1) - (index / cols)
            let ox = CGFloat(col * cellW)
            let oy = CGFloat(row * cellH)

            sheetCtx.saveGState()
            sheetCtx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            let card = CGRect(x: ox + 10, y: oy + 10, width: CGFloat(cellW - 20), height: CGFloat(cellH - 20))
            sheetCtx.addPath(CGPath(roundedRect: card, cornerWidth: 18, cornerHeight: 18, transform: nil))
            sheetCtx.fillPath()

            sheetCtx.translateBy(x: ox, y: oy)
            renderer.draw(in: sheetCtx, canvasSize: CGSize(width: cellW, height: cellH), snapshot: item.1, config: item.2)
            sheetCtx.restoreGState()
        }

        // Bottom right 3 cells: Toys & Hotspot Paw
        let toyKinds: [DesktopToyKind] = [.ratChips, .icedAmericano, .cheeseBall]
        for (i, kind) in toyKinds.enumerated() {
            let idx = 9 + i
            let col = idx % cols
            let row = (rows - 1) - (idx / cols)
            let ox = CGFloat(col * cellW)
            let oy = CGFloat(row * cellH)
            sheetCtx.saveGState()
            sheetCtx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            let card = CGRect(x: ox + 10, y: oy + 10, width: CGFloat(cellW - 20), height: CGFloat(cellH - 20))
            sheetCtx.addPath(CGPath(roundedRect: card, cornerWidth: 18, cornerHeight: 18, transform: nil))
            sheetCtx.fillPath()

            sheetCtx.translateBy(x: ox, y: oy)
            sheetCtx.translateBy(x: CGFloat(cellW) * 0.5, y: CGFloat(cellH) * 0.5)
            sheetCtx.scaleBy(x: 2.0, y: 2.0)
            sheetCtx.translateBy(x: -CGFloat(cellW) * 0.25, y: -CGFloat(cellH) * 0.25)
            toyRenderer.draw(in: sheetCtx, canvasSize: CGSize(width: cellW / 2, height: cellH / 2), kind: kind, state: ToyStateSnapshot())
            if i == 2 {
                hotspotRenderer.draw(in: sheetCtx, canvasSize: CGSize(width: 60, height: 60), style: .paw, color: HotspotColorOption.pink.cgColor, markerSize: 18, clickPulse: 0)
            }
            sheetCtx.restoreGState()
        }

        if let cgImage = sheetCtx.makeImage(),
           let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "/tmp/dashu_showcase.png") as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, cgImage, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
