import Foundation
import CoreGraphics

public enum DashuBehaviorState: String, CaseIterable, Sendable {
    case idleSit
    case walk
    case sprint
    case swatLeft
    case swatRight
    case swatBoth
    case dragHold
    case scrollRoll
    case dizzy
    case pancake
    case sippingCoffee
    case nappingOnPad
    case startleWake
    case chasingToy
}

public enum SoundCue: Sendable, Equatable {
    case swat
    case squeak
    case roll
    case dizzy
    case sip
    case nap
    case batToy
}

public struct DashuAnimationSnapshot: Sendable {
    public var position: CGPoint
    public var velocity: CGPoint
    public var cursorPosition: CGPoint
    public var state: DashuBehaviorState
    public var stateTime: Double
    public var totalTime: Double

    /// Smoothly interpolated facing direction: +1 = facing right, -1 = facing left
    public var facing: CGFloat
    /// Target gaze vector in local normalized coords (-1...1)
    public var gazeOffset: CGPoint

    /// Walk / run cycle radians
    public var walkPhase: Double
    /// Tail wag phase radians
    public var tailPhase: Double
    /// Continuous body roll rotation (radians, used in scrollRoll / dizzy)
    public var rollAngle: CGFloat
    /// Subtle velocity lean angle (radians)
    public var leanAngle: CGFloat

    /// Squash & stretch factors
    public var scaleX: CGFloat
    public var scaleY: CGFloat
    /// Menu bar auto-shrink multiplier (0.58 ... 1.0)
    public var menuScale: CGFloat

    /// Secondary spring ear bounce (-1 ... 1)
    public var earBounce: CGFloat
    /// Blink openness: 1.0 = fully open, 0.0 = closed
    public var eyeOpenness: CGFloat
    /// Swat progress 0...1 when swatting
    public var swatProgress: CGFloat
    /// Click side: -1 left, +1 right, 0 both
    public var swatSide: Int
    /// Breath cycle 0...1
    public var breathPhase: Double
    /// Speed normalized 0...1
    public var speedNormalized: CGFloat

    public init(
        position: CGPoint = .zero,
        velocity: CGPoint = .zero,
        cursorPosition: CGPoint = .zero,
        state: DashuBehaviorState = .idleSit,
        stateTime: Double = 0,
        totalTime: Double = 0,
        facing: CGFloat = 1,
        gazeOffset: CGPoint = .zero,
        walkPhase: Double = 0,
        tailPhase: Double = 0,
        rollAngle: CGFloat = 0,
        leanAngle: CGFloat = 0,
        scaleX: CGFloat = 1,
        scaleY: CGFloat = 1,
        menuScale: CGFloat = 1,
        earBounce: CGFloat = 0,
        eyeOpenness: CGFloat = 1,
        swatProgress: CGFloat = 0,
        swatSide: Int = 0,
        breathPhase: Double = 0,
        speedNormalized: CGFloat = 0
    ) {
        self.position = position
        self.velocity = velocity
        self.cursorPosition = cursorPosition
        self.state = state
        self.stateTime = stateTime
        self.totalTime = totalTime
        self.facing = facing
        self.gazeOffset = gazeOffset
        self.walkPhase = walkPhase
        self.tailPhase = tailPhase
        self.rollAngle = rollAngle
        self.leanAngle = leanAngle
        self.scaleX = scaleX
        self.scaleY = scaleY
        self.menuScale = menuScale
        self.earBounce = earBounce
        self.eyeOpenness = eyeOpenness
        self.swatProgress = swatProgress
        self.swatSide = swatSide
        self.breathPhase = breathPhase
        self.speedNormalized = speedNormalized
    }
}

public struct DashuStepOutput: Sendable {
    public var snapshot: DashuAnimationSnapshot
    public var preferredFPS: Float
    public var soundCue: SoundCue?
    public var batToyImpulse: CGVector?

    public init(
        snapshot: DashuAnimationSnapshot,
        preferredFPS: Float,
        soundCue: SoundCue? = nil,
        batToyImpulse: CGVector? = nil
    ) {
        self.snapshot = snapshot
        self.preferredFPS = preferredFPS
        self.soundCue = soundCue
        self.batToyImpulse = batToyImpulse
    }
}

/// High-performance, frame-rate independent physics and animation state machine for Dashu.
public final class DashuPhysicsEngine: @unchecked Sendable {
    public private(set) var snapshot: DashuAnimationSnapshot

    private var targetFacing: CGFloat = 1.0
    private var earVelocity: CGFloat = 0.0
    private var lastCursorPos: CGPoint
    private var idleTimer: Double = 0
    private var blinkTimer: Double = 2.4
    private var blinkDuration: Double = 0
    private var isMouseButtonDown: Bool = false
    private var activeButtonIndex: Int = 0

    // Scroll roll accumulator
    private var rollAngularVelocity: CGFloat = 0
    private var rollDecayTimer: Double = 0

    // Shake detector (ring-like reversal counter with zero allocations)
    private var lastCursorVelX: CGFloat = 0
    private var reversalCount: Int = 0
    private var reversalWindowTimer: Double = 0
    private var shakeCooldown: Double = 0

    // Toy chase cooldown
    private var toyChaseCooldown: Double = 4.0

    // Forced demo state (e.g., from menu bar "Nap now" / "Sip now")
    private var forcedIdleOverride: DashuBehaviorState?

    public init(initialCursorPosition: CGPoint = CGPoint(x: 500, y: 500)) {
        self.lastCursorPos = initialCursorPosition
        self.snapshot = DashuAnimationSnapshot(
            position: CGPoint(x: initialCursorPosition.x + 36, y: initialCursorPosition.y - 36),
            cursorPosition: initialCursorPosition
        )
    }

    public func triggerClick(button: Int, config: DashuRenderConfig) -> SoundCue? {
        isMouseButtonDown = true
        activeButtonIndex = button
        idleTimer = 0
        forcedIdleOverride = nil

        guard config.enableClickSwat else { return nil }

        let nextState: DashuBehaviorState
        let side: Int
        switch button {
        case 0:
            nextState = .swatLeft
            side = -1
        case 1:
            nextState = .swatRight
            side = 1
        default:
            nextState = .swatBoth
            side = 0
        }

        transition(to: nextState)
        snapshot.swatSide = side
        snapshot.swatProgress = 0
        snapshot.scaleX = 1.18
        snapshot.scaleY = 0.84
        earVelocity += 9.5
        return .swat
    }

    public func triggerMouseUp() {
        isMouseButtonDown = false
        if snapshot.state == .dragHold {
            transition(to: .idleSit)
        }
    }

    public func triggerScroll(deltaY: CGFloat, deltaX: CGFloat, config: DashuRenderConfig) -> SoundCue? {
        guard config.enableScrollRoll, !config.reduceMotion else { return nil }
        let magnitude = abs(deltaY) + abs(deltaX)
        guard magnitude > 0.15 else { return nil }

        idleTimer = 0
        forcedIdleOverride = nil

        let dir: CGFloat = (deltaY != 0 ? (deltaY > 0 ? 1 : -1) : (deltaX > 0 ? 1 : -1))
        let clampedMag = min(magnitude, 24)
        rollAngularVelocity = max(-24, min(24, rollAngularVelocity + dir * (4.5 + clampedMag * 0.45)))
        rollDecayTimer = 0.52

        let shouldPlaySound = (snapshot.state != .scrollRoll)
        if snapshot.state != .scrollRoll {
            transition(to: .scrollRoll)
        }
        return shouldPlaySound ? .roll : nil
    }

    public func forceState(_ state: DashuBehaviorState) {
        forcedIdleOverride = state
        idleTimer = state == .nappingOnPad ? 8.0 : (state == .sippingCoffee ? 3.0 : 0)
        transition(to: state)
        if state == .dizzy {
            rollAngularVelocity = 12
        }
    }

    public func resetPosition(to cursorPosition: CGPoint) {
        lastCursorPos = cursorPosition
        snapshot.cursorPosition = cursorPosition
        snapshot.position = CGPoint(x: cursorPosition.x + 36, y: cursorPosition.y - 36)
        snapshot.velocity = .zero
        idleTimer = 0
        transition(to: .idleSit)
    }

    public func step(
        dt rawDt: Double,
        cursorPosition: CGPoint,
        pressedButtons: UInt,
        isOverMenuBar: Bool,
        toyPosition: CGPoint?,
        config: DashuRenderConfig
    ) -> DashuStepOutput {
        let dt = min(max(rawDt, 1.0 / 240.0), 1.0 / 20.0)
        let fdt = CGFloat(dt)
        snapshot.totalTime += dt
        snapshot.stateTime += dt
        snapshot.breathPhase = snapshot.totalTime

        var cue: SoundCue? = nil
        var toyImpulse: CGVector? = nil

        // Sync mouse button state from NSEvent.pressedMouseButtons fallback
        let currentlyPressed = pressedButtons != 0
        if currentlyPressed && !isMouseButtonDown {
            let btn: Int = (pressedButtons & 1) != 0 ? 0 : ((pressedButtons & 2) != 0 ? 1 : 2)
            cue = triggerClick(button: btn, config: config)
        } else if !currentlyPressed && isMouseButtonDown {
            triggerMouseUp()
        }

        // Cursor delta & speed
        let cursorDX = cursorPosition.x - lastCursorPos.x
        let cursorDY = cursorPosition.y - lastCursorPos.y
        let cursorDist = hypot(cursorDX, cursorDY)
        let cursorSpeed = cursorDist / max(fdt, 0.001)
        let cursorVelX = cursorDX / max(fdt, 0.001)
        lastCursorPos = cursorPosition
        snapshot.cursorPosition = cursorPosition

        // Shake detection (rapid horizontal reversals)
        if shakeCooldown > 0 { shakeCooldown -= dt }
        if config.enableShakeDizzy && !config.reduceMotion && shakeCooldown <= 0 {
            if abs(cursorVelX) > 780 {
                if (lastCursorVelX > 300 && cursorVelX < -300) || (lastCursorVelX < -300 && cursorVelX > 300) {
                    reversalCount += 1
                    reversalWindowTimer = 0.42
                }
                lastCursorVelX = cursorVelX
            }
            if reversalWindowTimer > 0 {
                reversalWindowTimer -= dt
                if reversalWindowTimer <= 0 {
                    reversalCount = 0
                }
            }
            if reversalCount >= 4 && snapshot.state != .dizzy && snapshot.state != .pancake {
                reversalCount = 0
                shakeCooldown = 3.2
                forcedIdleOverride = nil
                transition(to: .dizzy)
                earVelocity += 14
                cue = .dizzy
            }
        }

        // Wake up from idle/nap on significant cursor move
        if cursorDist > 4.5 {
            idleTimer = 0
            forcedIdleOverride = nil
            if snapshot.state == .nappingOnPad || snapshot.state == .sippingCoffee {
                transition(to: .startleWake)
                snapshot.scaleX = 0.82
                snapshot.scaleY = 1.24
                earVelocity += 11
                cue = cue ?? .squeak
            }
        } else if !currentlyPressed && snapshot.state != .dizzy && snapshot.state != .pancake && snapshot.state != .scrollRoll {
            idleTimer += dt
        }

        // Determine desired target position for Dashu
        let followOffset: CGPoint
        if config.hideSystemCursor {
            followOffset = CGPoint(x: config.size * 0.24, y: -config.size * 0.26)
        } else {
            followOffset = CGPoint(x: config.size * 0.44, y: -config.size * 0.44)
        }

        var targetPos = CGPoint(
            x: cursorPosition.x + followOffset.x,
            y: cursorPosition.y + followOffset.y
        )

        // Toy chasing logic when idle
        if toyChaseCooldown > 0 { toyChaseCooldown -= dt }
        if config.toyKind != .none,
           let toyPos = toyPosition,
           forcedIdleOverride == nil,
           snapshot.state == .idleSit || snapshot.state == .chasingToy {
            let distToToy = hypot(toyPos.x - snapshot.position.x, toyPos.y - snapshot.position.y)
            if snapshot.state == .idleSit && idleTimer > 2.6 && toyChaseCooldown <= 0 && distToToy < 260 && distToToy > 24 {
                transition(to: .chasingToy)
            }
            if snapshot.state == .chasingToy {
                targetPos = toyPos
                if distToToy < config.size * 0.48 {
                    let pushX = (toyPos.x - snapshot.position.x)
                    let pushY = (toyPos.y - snapshot.position.y)
                    let norm = max(hypot(pushX, pushY), 1)
                    toyImpulse = CGVector(dx: (pushX / norm) * 420, dy: (pushY / norm) * 320 + 180)
                    toyChaseCooldown = 5.5
                    transition(to: .swatRight)
                    snapshot.swatSide = 1
                    snapshot.swatProgress = 0
                    cue = .batToy
                } else if snapshot.stateTime > 3.2 || distToToy > 360 {
                    toyChaseCooldown = 5.0
                    transition(to: .idleSit)
                }
            }
        }

        // State machine transitions & state-specific motion
        updateStateMachine(
            dt: dt,
            cursorSpeed: cursorSpeed,
            currentlyPressed: currentlyPressed,
            config: config,
            cue: &cue
        )

        // Position spring integration (paused during napping/pancake/dizzy to stay grounded)
        let stiffness: CGFloat
        let damping: CGFloat
        switch snapshot.state {
        case .nappingOnPad, .sippingCoffee:
            stiffness = 14
            damping = 8
        case .pancake:
            stiffness = 12
            damping = 9
        case .dizzy:
            stiffness = 38
            damping = 10
        case .dragHold:
            stiffness = 220
            damping = 24
        case .chasingToy:
            stiffness = 95
            damping = 15
        default:
            stiffness = config.reduceMotion ? 160 : 145
            damping = config.reduceMotion ? 24 : 18.5
        }

        if snapshot.state != .nappingOnPad && snapshot.state != .pancake {
            let dx = targetPos.x - snapshot.position.x
            let dy = targetPos.y - snapshot.position.y
            let ax = dx * stiffness - snapshot.velocity.x * damping
            let ay = dy * stiffness - snapshot.velocity.y * damping
            snapshot.velocity.x += ax * fdt
            snapshot.velocity.y += ay * fdt
            snapshot.position.x += snapshot.velocity.x * fdt
            snapshot.position.y += snapshot.velocity.y * fdt
        } else {
            snapshot.velocity.x *= pow(0.05, fdt)
            snapshot.velocity.y *= pow(0.05, fdt)
        }

        let speed = hypot(snapshot.velocity.x, snapshot.velocity.y)
        snapshot.speedNormalized = min(speed / 900.0, 1.0)

        // Smooth facing interpolation
        if abs(snapshot.velocity.x) > 22 && snapshot.state != .nappingOnPad && snapshot.state != .pancake {
            targetFacing = snapshot.velocity.x > 0 ? 1.0 : -1.0
        } else if snapshot.state == .swatLeft || snapshot.state == .swatRight {
            let toCursorX = cursorPosition.x - snapshot.position.x
            if abs(toCursorX) > 4 {
                targetFacing = toCursorX >= 0 ? 1.0 : -1.0
            }
        }
        snapshot.facing += (targetFacing - snapshot.facing) * min(1.0, fdt * 14.0)

        // Walk & tail phases
        if snapshot.state == .walk || snapshot.state == .sprint || snapshot.state == .dragHold || snapshot.state == .chasingToy {
            let cadence = 8.0 + Double(snapshot.speedNormalized) * 18.0
            snapshot.walkPhase += dt * cadence
        }
        let tailFreq = snapshot.state == .nappingOnPad ? 1.6 : (3.5 + Double(snapshot.speedNormalized) * 9.0)
        snapshot.tailPhase += dt * tailFreq

        // Roll angle
        if snapshot.state == .scrollRoll {
            snapshot.rollAngle += rollAngularVelocity * fdt
            rollAngularVelocity *= pow(0.18, fdt)
        } else {
            // Smoothly return rollAngle to 0 (shortest angular path)
            let normalized = atan2(sin(snapshot.rollAngle), cos(snapshot.rollAngle))
            snapshot.rollAngle = normalized * pow(0.001, fdt)
        }

        // Velocity lean
        let desiredLean: CGFloat
        switch snapshot.state {
        case .walk, .sprint, .chasingToy:
            desiredLean = max(-0.22, min(0.22, -snapshot.velocity.x / 2400.0))
        case .dizzy:
            desiredLean = CGFloat(sin(snapshot.stateTime * 16.0) * 0.24)
        case .dragHold:
            desiredLean = -snapshot.facing * 0.14
        default:
            desiredLean = 0
        }
        snapshot.leanAngle += (desiredLean - snapshot.leanAngle) * min(1.0, fdt * 14.0)

        // Squash & stretch recovery
        var desiredScaleX: CGFloat = 1.0
        var desiredScaleY: CGFloat = 1.0
        switch snapshot.state {
        case .pancake:
            desiredScaleX = 1.48
            desiredScaleY = 0.42
        case .sprint:
            let bounce = CGFloat(sin(snapshot.walkPhase * 2.0) * 0.07)
            desiredScaleX = 1.08 + bounce
            desiredScaleY = 0.93 - bounce
        case .walk, .chasingToy:
            let bounce = CGFloat(sin(snapshot.walkPhase * 2.0) * 0.045)
            desiredScaleX = 1.0 + bounce
            desiredScaleY = 1.0 - bounce
        case .scrollRoll:
            desiredScaleX = 0.94
            desiredScaleY = 0.94
        case .nappingOnPad:
            let breath = CGFloat(sin(snapshot.totalTime * 2.2) * 0.03)
            desiredScaleX = 1.05 + breath
            desiredScaleY = 0.94 - breath
        default:
            let breath = CGFloat(sin(snapshot.totalTime * 3.0) * 0.015)
            desiredScaleX = 1.0 + breath
            desiredScaleY = 1.0 - breath
        }
        snapshot.scaleX += (desiredScaleX - snapshot.scaleX) * min(1.0, fdt * 16.0)
        snapshot.scaleY += (desiredScaleY - snapshot.scaleY) * min(1.0, fdt * 16.0)

        // Menu bar auto-shrink
        let targetMenuScale: CGFloat = (config.shrinkOverMenuBar && isOverMenuBar) ? 0.60 : 1.0
        snapshot.menuScale += (targetMenuScale - snapshot.menuScale) * min(1.0, fdt * 12.0)

        // Secondary spring for bouncy ears
        let earTarget = max(-0.5, min(0.5, -snapshot.velocity.y / 1400.0))
        let earAccel = (earTarget - snapshot.earBounce) * 140.0 - earVelocity * 11.0
        earVelocity += earAccel * fdt
        snapshot.earBounce += earVelocity * fdt

        // Gaze tracking toward mouse hotspot
        let gazeDX = cursorPosition.x - snapshot.position.x
        let gazeDY = cursorPosition.y - snapshot.position.y
        let gazeDist = max(hypot(gazeDX, gazeDY), 1.0)
        let gazeMag = min(gazeDist / 120.0, 1.0)
        let desiredGaze = CGPoint(x: (gazeDX / gazeDist) * gazeMag, y: (gazeDY / gazeDist) * gazeMag)
        snapshot.gazeOffset.x += (desiredGaze.x - snapshot.gazeOffset.x) * min(1.0, fdt * 16.0)
        snapshot.gazeOffset.y += (desiredGaze.y - snapshot.gazeOffset.y) * min(1.0, fdt * 16.0)

        // Natural blinking
        updateBlink(dt: dt)

        // Adaptive ProMotion frame rate
        let preferredFPS: Float
        switch snapshot.state {
        case .nappingOnPad, .sippingCoffee:
            preferredFPS = 30
        case .idleSit where speed < 6 && abs(snapshot.scaleX - desiredScaleX) < 0.01:
            preferredFPS = 30
        default:
            preferredFPS = 120
        }

        return DashuStepOutput(
            snapshot: snapshot,
            preferredFPS: preferredFPS,
            soundCue: cue,
            batToyImpulse: toyImpulse
        )
    }

    private func updateStateMachine(
        dt: Double,
        cursorSpeed: CGFloat,
        currentlyPressed: Bool,
        config: DashuRenderConfig,
        cue: inout SoundCue?
    ) {
        let bodySpeed = hypot(snapshot.velocity.x, snapshot.velocity.y)

        switch snapshot.state {
        case .swatLeft, .swatRight, .swatBoth:
            snapshot.swatProgress = min(1.0, CGFloat(snapshot.stateTime / 0.24))
            if snapshot.stateTime >= 0.24 {
                if currentlyPressed && config.enableDragHold && cursorSpeed > 30 {
                    transition(to: .dragHold)
                } else if bodySpeed > 65 {
                    transition(to: bodySpeed > 520 ? .sprint : .walk)
                } else {
                    transition(to: .idleSit)
                }
            }

        case .startleWake:
            if snapshot.stateTime >= 0.22 {
                transition(to: bodySpeed > 60 ? .walk : .idleSit)
            }

        case .scrollRoll:
            rollDecayTimer -= dt
            if rollDecayTimer <= 0 && abs(rollAngularVelocity) < 1.5 {
                transition(to: bodySpeed > 65 ? .walk : .idleSit)
            }

        case .dizzy:
            if snapshot.stateTime >= 1.15 {
                transition(to: .pancake)
                snapshot.scaleX = 1.55
                snapshot.scaleY = 0.35
                cue = cue ?? .squeak
            }

        case .pancake:
            if snapshot.stateTime >= 1.85 {
                transition(to: .startleWake)
                snapshot.scaleX = 0.80
                snapshot.scaleY = 1.25
            }

        case .dragHold:
            if !currentlyPressed {
                transition(to: bodySpeed > 65 ? .walk : .idleSit)
            }

        case .chasingToy:
            if cursorSpeed > 180 {
                transition(to: .walk)
            }

        case .sippingCoffee:
            if forcedIdleOverride == .sippingCoffee {
                break
            }
            if config.enableIdleActions && idleTimer >= 6.4 {
                transition(to: .nappingOnPad)
                cue = cue ?? .nap
            } else if bodySpeed > 85 {
                transition(to: .walk)
            }

        case .nappingOnPad:
            break

        case .idleSit, .walk, .sprint:
            if currentlyPressed && config.enableDragHold && cursorSpeed > 45 {
                transition(to: .dragHold)
            } else if bodySpeed > 540 {
                if snapshot.state != .sprint { transition(to: .sprint) }
            } else if bodySpeed > 45 {
                if snapshot.state != .walk { transition(to: .walk) }
            } else {
                if snapshot.state != .idleSit { transition(to: .idleSit) }
                if config.enableIdleActions && forcedIdleOverride == nil {
                    if idleTimer >= 2.2 && idleTimer < 6.4 {
                        transition(to: .sippingCoffee)
                        cue = cue ?? .sip
                    } else if idleTimer >= 6.4 {
                        transition(to: .nappingOnPad)
                        cue = cue ?? .nap
                    }
                }
            }
        }
    }

    private func updateBlink(dt: Double) {
        if snapshot.state == .nappingOnPad {
            snapshot.eyeOpenness = 0.0
            return
        }
        if snapshot.state == .dizzy || snapshot.state == .pancake {
            snapshot.eyeOpenness = 1.0
            return
        }
        blinkTimer -= dt
        if blinkTimer <= 0 {
            blinkDuration += dt
            let totalBlink = 0.14
            if blinkDuration < totalBlink * 0.5 {
                snapshot.eyeOpenness = CGFloat(max(0, 1.0 - (blinkDuration / (totalBlink * 0.5))))
            } else if blinkDuration < totalBlink {
                snapshot.eyeOpenness = CGFloat(min(1, (blinkDuration - totalBlink * 0.5) / (totalBlink * 0.5)))
            } else {
                snapshot.eyeOpenness = 1.0
                blinkDuration = 0
                blinkTimer = Double.random(in: 2.2...5.2)
            }
        } else {
            snapshot.eyeOpenness = 1.0
        }
    }

    private func transition(to next: DashuBehaviorState) {
        snapshot.state = next
        snapshot.stateTime = 0
    }
}
