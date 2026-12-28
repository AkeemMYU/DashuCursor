import Foundation
import CoreGraphics

public struct ToyStateSnapshot: Sendable {
    public var position: CGPoint
    public var velocity: CGPoint
    public var rotation: CGFloat
    public var angularVelocity: CGFloat
    public var isDragging: Bool
    public var squish: CGFloat

    public init(
        position: CGPoint = CGPoint(x: 420, y: 360),
        velocity: CGPoint = .zero,
        rotation: CGFloat = 0,
        angularVelocity: CGFloat = 0,
        isDragging: Bool = false,
        squish: CGFloat = 0
    ) {
        self.position = position
        self.velocity = velocity
        self.rotation = rotation
        self.angularVelocity = angularVelocity
        self.isDragging = isDragging
        self.squish = squish
    }
}

/// 2D physics for the interactive desktop toy (Rat Chips / Iced Coffee / Cheese Ball)
/// supporting multi-screen bounds, bouncing, dragging, and flick-throwing.
public final class ToyPhysicsEngine: @unchecked Sendable {
    public private(set) var state: ToyStateSnapshot
    public let radius: CGFloat = 28

    private var dragSamples: [(CGPoint, Double)] = []
    private var clock: Double = 0

    public init(initialPosition: CGPoint = CGPoint(x: 420, y: 360)) {
        self.state = ToyStateSnapshot(position: initialPosition)
    }

    public func recall(near point: CGPoint) {
        state.position = CGPoint(x: point.x - 95, y: point.y - 45)
        state.velocity = CGPoint(x: -40, y: 120)
        state.angularVelocity = 3.0
        state.isDragging = false
        state.squish = 0.25
    }

    public func applyImpulse(_ impulse: CGVector) {
        guard !state.isDragging else { return }
        state.velocity.x += impulse.dx
        state.velocity.y += impulse.dy
        state.angularVelocity += (impulse.dx / 90.0)
        state.squish = 0.32
    }

    public func batFrom(clickPoint: CGPoint) {
        let dx = state.position.x - clickPoint.x
        let dy = state.position.y - clickPoint.y
        let dist = max(hypot(dx, dy), 1)
        let nx = dist < 4 ? CGFloat.random(in: -1...1) : dx / dist
        let ny = dist < 4 ? 0.8 : dy / dist
        applyImpulse(CGVector(dx: nx * 520, dy: ny * 460 + 180))
    }

    public func beginDrag(at point: CGPoint) {
        state.isDragging = true
        state.velocity = .zero
        state.angularVelocity = 0
        state.position = point
        dragSamples.removeAll(keepingCapacity: true)
        dragSamples.append((point, clock))
    }

    public func updateDrag(to point: CGPoint) {
        guard state.isDragging else { return }
        state.position = point
        dragSamples.append((point, clock))
        if dragSamples.count > 6 {
            dragSamples.removeFirst()
        }
    }

    public func endDrag() {
        guard state.isDragging else { return }
        state.isDragging = false
        if let first = dragSamples.first, let last = dragSamples.last {
            let elapsed = max(last.1 - first.1, 0.016)
            let vx = max(-1800, min(1800, (last.0.x - first.0.x) / CGFloat(elapsed)))
            let vy = max(-1800, min(1800, (last.0.y - first.0.y) / CGFloat(elapsed)))
            state.velocity = CGPoint(x: vx, y: vy)
            state.angularVelocity = vx / 80.0
        }
        dragSamples.removeAll(keepingCapacity: true)
    }

    @discardableResult
    public func step(dt rawDt: Double, screenBounds: [CGRect], reduceMotion: Bool) -> ToyStateSnapshot {
        let dt = min(max(rawDt, 1.0 / 240.0), 1.0 / 20.0)
        let fdt = CGFloat(dt)
        clock += dt

        state.squish *= pow(0.002, fdt)

        guard !state.isDragging else { return state }

        // Soft friction so the toy glides smoothly and comes to rest naturally
        let linearDamping: CGFloat = reduceMotion ? 0.08 : 0.28
        state.velocity.x *= pow(linearDamping, fdt)
        state.velocity.y *= pow(linearDamping, fdt)
        state.angularVelocity *= pow(0.24, fdt)

        if hypot(state.velocity.x, state.velocity.y) < 4 {
            state.velocity = .zero
        }
        if abs(state.angularVelocity) < 0.05 {
            state.angularVelocity = 0
        }

        var nextPos = CGPoint(
            x: state.position.x + state.velocity.x * fdt,
            y: state.position.y + state.velocity.y * fdt
        )
        state.rotation += state.angularVelocity * fdt

        // Bounce cleanly against the union / containing display bounds
        let activeFrame = containingOrNearestScreen(for: state.position, in: screenBounds)
        if let frame = activeFrame {
            let minX = frame.minX + radius
            let maxX = frame.maxX - radius
            let minY = frame.minY + radius
            let maxY = frame.maxY - radius

            // Allow rolling into an adjacent display if another screen covers nextPos
            let nextCovered = screenBounds.contains { $0.insetBy(dx: radius * 0.5, dy: radius * 0.5).contains(nextPos) }
            if !nextCovered {
                if nextPos.x < minX {
                    nextPos.x = minX
                    state.velocity.x = abs(state.velocity.x) * 0.72
                    state.angularVelocity = -state.angularVelocity * 0.65
                    state.squish = 0.28
                } else if nextPos.x > maxX {
                    nextPos.x = maxX
                    state.velocity.x = -abs(state.velocity.x) * 0.72
                    state.angularVelocity = -state.angularVelocity * 0.65
                    state.squish = 0.28
                }

                if nextPos.y < minY {
                    nextPos.y = minY
                    state.velocity.y = abs(state.velocity.y) * 0.72
                    state.squish = 0.28
                } else if nextPos.y > maxY {
                    nextPos.y = maxY
                    state.velocity.y = -abs(state.velocity.y) * 0.72
                    state.squish = 0.28
                }
            }
        }

        state.position = nextPos
        return state
    }

    public var isMoving: Bool {
        state.isDragging || hypot(state.velocity.x, state.velocity.y) > 4 || state.squish > 0.02
    }

    private func containingOrNearestScreen(for point: CGPoint, in screens: [CGRect]) -> CGRect? {
        if let direct = screens.first(where: { $0.contains(point) }) {
            return direct
        }
        return screens.min { a, b in
            let da = hypot(a.midX - point.x, a.midY - point.y)
            let db = hypot(b.midX - point.x, b.midY - point.y)
            return da < db
        }
    }
}
