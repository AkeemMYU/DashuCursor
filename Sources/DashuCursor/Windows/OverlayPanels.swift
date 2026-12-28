import Foundation
import AppKit
import QuartzCore
import DashuCursorCore

// MARK: - Base Transparent Floating Overlay Panel

@MainActor
public class TransparentOverlayPanel: NSPanel {
    public init(contentRect: NSRect, clickThrough: Bool) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.ignoresMouseEvents = clickThrough
        self.hidesOnDeactivate = false
        self.isFloatingPanel = true
        self.becomesKeyOnlyIfNeeded = true
        self.isReleasedWhenClosed = false
        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
        self.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    public func applyScreenshotVisibility(hideFromScreenshots: Bool) {
        self.sharingType = hideFromScreenshots ? .none : .readOnly
    }
}

// MARK: - Dashu Character Canvas View & Panel

@MainActor
public final class DashuCanvasView: NSView {
    private let renderer = DashuRenderer()
    public var snapshot = DashuAnimationSnapshot()
    public var config = DashuRenderConfig()

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public override var isOpaque: Bool { false }

    public override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        renderer.draw(in: ctx, canvasSize: bounds.size, snapshot: snapshot, config: config)
    }
}

@MainActor
public final class DashuOverlayWindowController {
    public let panel: TransparentOverlayPanel
    public let canvasView: DashuCanvasView
    private var panelDimension: CGFloat = 220
    private var lastOrigin: NSPoint = NSPoint(x: -9999, y: -9999)

    public init() {
        let initialRect = NSRect(x: 400, y: 400, width: 220, height: 220)
        self.panel = TransparentOverlayPanel(contentRect: initialRect, clickThrough: true)
        self.canvasView = DashuCanvasView(frame: NSRect(origin: .zero, size: initialRect.size))
        self.canvasView.autoresizingMask = [.width, .height]
        self.panel.contentView = self.canvasView
    }

    public func update(snapshot: DashuAnimationSnapshot, config: DashuRenderConfig) {
        // Compute tight bounding box around Dashu (wide enough for 粘鼠板 / tail / stars)
        let neededDim = max(140, ceil(config.size * 2.25))
        if abs(neededDim - panelDimension) > 8 {
            panelDimension = neededDim
            panel.setContentSize(NSSize(width: neededDim, height: neededDim))
        }

        let origin = NSPoint(
            x: round(snapshot.position.x - panelDimension * 0.5),
            y: round(snapshot.position.y - panelDimension * 0.5)
        )
        if origin != lastOrigin {
            lastOrigin = origin
            panel.setFrameOrigin(origin)
        }

        canvasView.snapshot = snapshot
        canvasView.config = config
        canvasView.setNeedsDisplay(canvasView.bounds)
    }

    public func setVisible(_ visible: Bool, hideFromScreenshots: Bool) {
        panel.applyScreenshotVisibility(hideFromScreenshots: hideFromScreenshots)
        if visible {
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
    }
}

// MARK: - Hotspot Marker Window (Paw Print / Dot at exact cursor tip)

@MainActor
public final class HotspotCanvasView: NSView {
    private let renderer = HotspotRenderer()
    public var style: HotspotMarkerStyle = .paw
    public var color: CGColor = HotspotColorOption.pink.cgColor
    public var markerSize: CGFloat = 12
    public var clickPulse: CGFloat = 0

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isOpaque = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public override var isOpaque: Bool { false }

    public override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        renderer.draw(
            in: ctx,
            canvasSize: bounds.size,
            style: style,
            color: color,
            markerSize: markerSize,
            clickPulse: clickPulse
        )
    }
}

@MainActor
public final class HotspotOverlayWindowController {
    public let panel: TransparentOverlayPanel
    public let canvasView: HotspotCanvasView
    private let dim: CGFloat = 46
    private var lastOrigin: NSPoint = NSPoint(x: -9999, y: -9999)
    private var lastStyle: HotspotMarkerStyle = .none
    private var lastColor: HotspotColorOption = .pink
    private var lastSize: CGFloat = -1
    private var lastPulse: CGFloat = -1

    public init() {
        let rect = NSRect(x: 400, y: 400, width: 46, height: 46)
        self.panel = TransparentOverlayPanel(contentRect: rect, clickThrough: true)
        self.panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
        self.canvasView = HotspotCanvasView(frame: NSRect(origin: .zero, size: rect.size))
        self.panel.contentView = self.canvasView
    }

    public func update(cursorPosition: CGPoint, clickPulse: CGFloat, config: DashuRenderConfig) {
        guard config.isEnabled && config.hotspotStyle != .none else {
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        panel.applyScreenshotVisibility(hideFromScreenshots: config.hideFromScreenshots)
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
        let origin = NSPoint(x: round(cursorPosition.x - dim * 0.5), y: round(cursorPosition.y - dim * 0.5))
        if origin != lastOrigin {
            lastOrigin = origin
            panel.setFrameOrigin(origin)
        }

        let needsRedraw = (lastStyle != config.hotspotStyle)
            || (lastColor != config.hotspotColor)
            || (abs(lastSize - config.hotspotSize) > 0.1)
            || (abs(lastPulse - clickPulse) > 0.005)

        if needsRedraw {
            lastStyle = config.hotspotStyle
            lastColor = config.hotspotColor
            lastSize = config.hotspotSize
            lastPulse = clickPulse
            canvasView.style = config.hotspotStyle
            canvasView.color = config.hotspotColor.cgColor
            canvasView.markerSize = config.hotspotSize
            canvasView.clickPulse = clickPulse
            canvasView.setNeedsDisplay(canvasView.bounds)
        }
    }

    public func hide() {
        panel.orderOut(nil)
    }
}

// MARK: - GPU-Driven Click Ripple Spawner (Zero per-frame CPU overhead)

@MainActor
public final class ClickRippleSpawner {
    private var activePanels: [TransparentOverlayPanel] = []

    public init() {}

    public func spawn(at point: CGPoint, color: CGColor, hideFromScreenshots: Bool) {
        let size: CGFloat = 84
        let rect = NSRect(x: point.x - size * 0.5, y: point.y - size * 0.5, width: size, height: size)
        let panel = TransparentOverlayPanel(contentRect: rect, clickThrough: true)
        panel.applyScreenshotVisibility(hideFromScreenshots: hideFromScreenshots)

        let host = NSView(frame: NSRect(origin: .zero, size: rect.size))
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = host

        let ring = CAShapeLayer()
        ring.frame = host.bounds
        let startRect = CGRect(x: size * 0.5 - 6, y: size * 0.5 - 6, width: 12, height: 12)
        let endRect = CGRect(x: 6, y: 6, width: size - 12, height: size - 12)
        ring.path = CGPath(ellipseIn: endRect, transform: nil)
        ring.fillColor = CGColor.clear
        ring.strokeColor = color
        ring.lineWidth = 2.6
        ring.opacity = 0
        host.layer?.addSublayer(ring)

        let pathAnim = CABasicAnimation(keyPath: "path")
        pathAnim.fromValue = CGPath(ellipseIn: startRect, transform: nil)
        pathAnim.toValue = CGPath(ellipseIn: endRect, transform: nil)

        let opacityAnim = CABasicAnimation(keyPath: "opacity")
        opacityAnim.fromValue = 0.85
        opacityAnim.toValue = 0.0

        let lineAnim = CABasicAnimation(keyPath: "lineWidth")
        lineAnim.fromValue = 3.2
        lineAnim.toValue = 0.8

        let group = CAAnimationGroup()
        group.animations = [pathAnim, opacityAnim, lineAnim]
        group.duration = 0.34
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        ring.add(group, forKey: "ripple")

        activePanels.append(panel)
        panel.orderFrontRegardless()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.38) { [weak self, weak panel] in
            guard let panel else { return }
            panel.orderOut(nil)
            self?.activePanels.removeAll { $0 === panel }
        }
    }
}

// MARK: - Interactive Desktop Toy Window

@MainActor
public final class ToyCanvasView: NSView {
    private let renderer = ToyRenderer()
    public var kind: DesktopToyKind = .ratChips
    public var state = ToyStateSnapshot()

    public var onMouseDownGlobal: ((CGPoint) -> Void)?
    public var onMouseDragGlobal: ((CGPoint) -> Void)?
    public var onMouseUpGlobal: ((Bool, CGPoint) -> Void)?

    private var dragStartPoint: CGPoint = .zero
    private var didDragFar = false

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isOpaque = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public override var isOpaque: Bool { false }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        renderer.draw(in: ctx, canvasSize: bounds.size, kind: kind, state: state)
    }

    public override func mouseDown(with event: NSEvent) {
        let pt = NSEvent.mouseLocation
        dragStartPoint = pt
        didDragFar = false
        onMouseDownGlobal?(pt)
    }

    public override func mouseDragged(with event: NSEvent) {
        let pt = NSEvent.mouseLocation
        if hypot(pt.x - dragStartPoint.x, pt.y - dragStartPoint.y) > 5 {
            didDragFar = true
        }
        onMouseDragGlobal?(pt)
    }

    public override func mouseUp(with event: NSEvent) {
        let pt = NSEvent.mouseLocation
        onMouseUpGlobal?(didDragFar, pt)
    }
}

@MainActor
public final class ToyOverlayWindowController {
    public let panel: TransparentOverlayPanel
    public let canvasView: ToyCanvasView
    private let dim: CGFloat = 92
    private var lastOrigin: NSPoint = NSPoint(x: -9999, y: -9999)
    private var lastKind: DesktopToyKind = .none
    private var lastRotation: CGFloat = -999
    private var lastSquish: CGFloat = -999

    public init() {
        let rect = NSRect(x: 320, y: 320, width: 92, height: 92)
        self.panel = TransparentOverlayPanel(contentRect: rect, clickThrough: false)
        self.panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 2)
        self.canvasView = ToyCanvasView(frame: NSRect(origin: .zero, size: rect.size))
        self.panel.contentView = self.canvasView
    }

    public func update(state: ToyStateSnapshot, kind: DesktopToyKind, visible: Bool, hideFromScreenshots: Bool) {
        guard visible && kind != .none else {
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        panel.applyScreenshotVisibility(hideFromScreenshots: hideFromScreenshots)
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
        let origin = NSPoint(x: round(state.position.x - dim * 0.5), y: round(state.position.y - dim * 0.5))
        if origin != lastOrigin {
            lastOrigin = origin
            panel.setFrameOrigin(origin)
        }

        let needsRedraw = (lastKind != kind)
            || (abs(lastRotation - state.rotation) > 0.004)
            || (abs(lastSquish - state.squish) > 0.004)

        if needsRedraw {
            lastKind = kind
            lastRotation = state.rotation
            lastSquish = state.squish
            canvasView.kind = kind
            canvasView.state = state
            canvasView.setNeedsDisplay(canvasView.bounds)
        }
    }

    public func hide() {
        panel.orderOut(nil)
    }
}
