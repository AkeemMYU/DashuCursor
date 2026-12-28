import Foundation
import AppKit
import QuartzCore
import DashuCursorCore

@MainActor
public final class LivePerformanceStats: ObservableObject {
    @Published public var currentFPS: Double = 120.0
    @Published public var targetFPS: Float = 120.0
    @Published public var currentState: DashuBehaviorState = .idleSit
    @Published public var frameRenderMs: Double = 0.2
}

/// Coordinates the 120Hz ProMotion CADisplayLink, global input events, physics engine,
/// overlay windows, desktop toys, click ripples, and sound synthesizer.
@MainActor
public final class DashuRuntimeCoordinator: NSObject {
    public let settingsStore: DashuSettingsStore
    public let perfStats = LivePerformanceStats()

    private let physics: DashuPhysicsEngine
    private let toyPhysics: ToyPhysicsEngine
    private let soundEngine = DashuSoundEngine()
    private let cursorController = SystemCursorController()

    private let dashuWindow = DashuOverlayWindowController()
    private let hotspotWindow = HotspotOverlayWindowController()
    private let toyWindow = ToyOverlayWindowController()
    private let rippleSpawner = ClickRippleSpawner()

    private var displayLink: CADisplayLink?
    private var lastFrameTimestamp: CFTimeInterval = 0
    private var currentTargetFPS: Float = 120

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var screenChangeObserver: NSObjectProtocol?

    private var clickPulse: CGFloat = 0
    private var cachedConfig: DashuRenderConfig
    private var cachedScreenFrames: [CGRect] = []

    // Lightweight FPS smoothing accumulator
    private var statsSampleTimer: Double = 0
    private var statsFrameCount: Int = 0
    private var statsRenderTimeSum: Double = 0

    public var onEnabledChanged: ((Bool) -> Void)?

    public init(settingsStore: DashuSettingsStore) {
        self.settingsStore = settingsStore
        self.cachedConfig = settingsStore.makeRenderConfig()
        let startCursor = NSEvent.mouseLocation
        self.physics = DashuPhysicsEngine(initialCursorPosition: startCursor)
        self.toyPhysics = ToyPhysicsEngine(
            initialPosition: CGPoint(x: max(120, startCursor.x - 110), y: max(120, startCursor.y - 40))
        )
        super.init()

        refreshScreenFrames()
        wireToyCallbacks()
        settingsStore.onConfigChanged = { [weak self] newConfig in
            self?.applyConfig(newConfig)
        }
    }

    public func start() {
        applyConfig(settingsStore.makeRenderConfig())
        installEventMonitors()
        startDisplayLink()

        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshScreenFrames()
            }
        }
    }

    public func stop() {
        displayLink?.invalidate()
        displayLink = nil

        if let m = globalMouseMonitor {
            NSEvent.removeMonitor(m)
            globalMouseMonitor = nil
        }
        if let m = localMouseMonitor {
            NSEvent.removeMonitor(m)
            localMouseMonitor = nil
        }
        if let obs = screenChangeObserver {
            NotificationCenter.default.removeObserver(obs)
            screenChangeObserver = nil
        }

        cursorController.restore()
        dashuWindow.setVisible(false, hideFromScreenshots: true)
        hotspotWindow.hide()
        toyWindow.hide()
    }

    public func toggleEnabled() {
        settingsStore.isEnabled.toggle()
        if settingsStore.isEnabled {
            physics.resetPosition(to: NSEvent.mouseLocation)
        }
        onEnabledChanged?(settingsStore.isEnabled)
    }

    public func recallToy() {
        if settingsStore.toyKind == .none {
            settingsStore.toyKind = .ratChips
        }
        toyPhysics.recall(near: NSEvent.mouseLocation)
        if cachedConfig.soundEnabled {
            soundEngine.play(.batToy, volume: cachedConfig.soundVolume)
        }
    }

    public func forceDashuState(_ state: DashuBehaviorState) {
        if !settingsStore.isEnabled {
            settingsStore.isEnabled = true
        }
        physics.forceState(state)
    }

    public func previewSound() {
        soundEngine.play(.squeak, volume: max(0.35, settingsStore.soundVolume), force: true)
    }

    // MARK: - Configuration Sync

    private func applyConfig(_ newConfig: DashuRenderConfig) {
        cachedConfig = newConfig
        dashuWindow.setVisible(newConfig.isEnabled, hideFromScreenshots: newConfig.hideFromScreenshots)
        if !newConfig.isEnabled {
            hotspotWindow.hide()
            toyWindow.hide()
            cursorController.restore()
        } else {
            cursorController.setSystemCursorHidden(newConfig.hideSystemCursor)
        }
        onEnabledChanged?(newConfig.isEnabled)
    }

    // MARK: - 120Hz ProMotion CADisplayLink

    private func startDisplayLink() {
        displayLink?.invalidate()
        let link = dashuWindow.canvasView.displayLink(target: self, selector: #selector(handleDisplayLink(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.displayLink = link
        self.lastFrameTimestamp = CACurrentMediaTime()
    }

    @objc private func handleDisplayLink(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = lastFrameTimestamp > 0 ? max(1.0 / 240.0, min(1.0 / 15.0, now - lastFrameTimestamp)) : (1.0 / 120.0)
        lastFrameTimestamp = now

        guard cachedConfig.isEnabled else {
            updateAdaptiveFrameRate(15)
            return
        }

        let frameStart = CACurrentMediaTime()

        let cursorPos = NSEvent.mouseLocation
        let pressed = UInt(bitPattern: NSEvent.pressedMouseButtons)
        let overMenuBar = isPointOverMenuBar(cursorPos)

        // Step interactive toy physics
        var toyPosForDashu: CGPoint? = nil
        if cachedConfig.toyKind != .none {
            let toySnap = toyPhysics.step(dt: dt, screenBounds: cachedScreenFrames, reduceMotion: cachedConfig.reduceMotion)
            toyPosForDashu = toySnap.position
            toyWindow.update(
                state: toySnap,
                kind: cachedConfig.toyKind,
                visible: true,
                hideFromScreenshots: cachedConfig.hideFromScreenshots
            )
        } else {
            toyWindow.hide()
        }

        // Step Dashu physics & state machine
        let stepOut = physics.step(
            dt: dt,
            cursorPosition: cursorPos,
            pressedButtons: pressed,
            isOverMenuBar: overMenuBar,
            toyPosition: toyPosForDashu,
            config: cachedConfig
        )

        if let impulse = stepOut.batToyImpulse {
            toyPhysics.applyImpulse(impulse)
        }

        if let cue = stepOut.soundCue, cachedConfig.soundEnabled {
            soundEngine.play(cue, volume: cachedConfig.soundVolume)
        }

        // Decay hotspot click pulse
        if clickPulse > 0.001 {
            clickPulse = max(0, clickPulse - CGFloat(dt) * 4.5)
        }

        // Update compact overlay windows
        dashuWindow.update(snapshot: stepOut.snapshot, config: cachedConfig)
        hotspotWindow.update(cursorPosition: cursorPos, clickPulse: clickPulse, config: cachedConfig)

        // Adaptive ProMotion refresh rate (120Hz when moving/interacting, 30Hz when idle/napping!)
        let desiredFPS: Float = toyPhysics.isMoving ? 120 : stepOut.preferredFPS
        updateAdaptiveFrameRate(desiredFPS)

        // Update lightweight HUD telemetry every 0.35s
        let renderElapsedMs = (CACurrentMediaTime() - frameStart) * 1000.0
        statsSampleTimer += dt
        statsFrameCount += 1
        statsRenderTimeSum += renderElapsedMs

        if statsSampleTimer >= 0.35 {
            let measuredFPS = Double(statsFrameCount) / statsSampleTimer
            let avgRenderMs = statsRenderTimeSum / Double(max(1, statsFrameCount))
            perfStats.currentFPS = measuredFPS
            perfStats.targetFPS = currentTargetFPS
            perfStats.currentState = stepOut.snapshot.state
            perfStats.frameRenderMs = avgRenderMs

            statsSampleTimer = 0
            statsFrameCount = 0
            statsRenderTimeSum = 0
        }
    }

    private func updateAdaptiveFrameRate(_ target: Float) {
        guard abs(target - currentTargetFPS) > 1.0, let link = displayLink else { return }
        currentTargetFPS = target
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: min(15, target),
            maximum: 120,
            preferred: target
        )
    }

    // MARK: - Event Monitors (Clicks & Scroll Wheel)

    private func installEventMonitors() {
        let mask: NSEvent.EventTypeMask = [
            .leftMouseDown, .leftMouseUp,
            .rightMouseDown, .rightMouseUp,
            .otherMouseDown, .otherMouseUp,
            .scrollWheel
        ]

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleMouseEvent(event)
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleMouseEvent(event)
            }
            return event
        }
    }

    private func handleMouseEvent(_ event: NSEvent) {
        guard cachedConfig.isEnabled else { return }

        switch event.type {
        case .leftMouseDown:
            handleClick(button: 0)
        case .rightMouseDown:
            handleClick(button: 1)
        case .otherMouseDown:
            handleClick(button: 2)
        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            physics.triggerMouseUp()
        case .scrollWheel:
            if let cue = physics.triggerScroll(
                deltaY: event.scrollingDeltaY,
                deltaX: event.scrollingDeltaX,
                config: cachedConfig
            ), cachedConfig.soundEnabled {
                soundEngine.play(cue, volume: cachedConfig.soundVolume)
            }
        default:
            break
        }
    }

    private func handleClick(button: Int) {
        clickPulse = 1.0
        if let cue = physics.triggerClick(button: button, config: cachedConfig), cachedConfig.soundEnabled {
            soundEngine.play(cue, volume: cachedConfig.soundVolume)
        }
        if cachedConfig.enableClickRipple && !cachedConfig.reduceMotion {
            rippleSpawner.spawn(
                at: NSEvent.mouseLocation,
                color: cachedConfig.hotspotColor.cgColor,
                hideFromScreenshots: cachedConfig.hideFromScreenshots
            )
        }
    }

    // MARK: - Toy Interaction Wiring

    private func wireToyCallbacks() {
        toyWindow.canvasView.onMouseDownGlobal = { [weak self] pt in
            self?.toyPhysics.beginDrag(at: pt)
        }
        toyWindow.canvasView.onMouseDragGlobal = { [weak self] pt in
            self?.toyPhysics.updateDrag(to: pt)
        }
        toyWindow.canvasView.onMouseUpGlobal = { [weak self] dragged, pt in
            guard let self else { return }
            self.toyPhysics.endDrag()
            if !dragged {
                self.toyPhysics.batFrom(clickPoint: pt)
                if self.cachedConfig.soundEnabled {
                    self.soundEngine.play(.batToy, volume: self.cachedConfig.soundVolume)
                }
            }
        }
    }

    // MARK: - Display Helpers

    private func refreshScreenFrames() {
        cachedScreenFrames = NSScreen.screens.map { $0.frame }
    }

    private func isPointOverMenuBar(_ point: CGPoint) -> Bool {
        for screen in NSScreen.screens {
            if screen.frame.contains(point) {
                let menuBarBottom = screen.visibleFrame.maxY
                if point.y >= menuBarBottom - 4 {
                    return true
                }
            }
        }
        return false
    }
}
