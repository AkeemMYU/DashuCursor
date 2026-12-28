import SwiftUI
import AppKit
import QuartzCore
import DashuCursorCore

/// Interactive live preview of Dashu inside the Settings window.
/// Clicking Dashu triggers a swat & squeak; buttons let the user preview signature moves immediately.
public struct DashuLivePreviewCard: View {
    @ObservedObject var settings: DashuSettingsStore
    let onPreviewSound: () -> Void
    @State private var previewDemoState: DashuBehaviorState = .idleSit
    @State private var demoTriggerCount: Int = 0

    public init(settings: DashuSettingsStore, onPreviewSound: @escaping () -> Void) {
        self.settings = settings
        self.onPreviewSound = onPreviewSound
    }

    public var body: some View {
        let l10n = L10n(settings.language)
        VStack(spacing: 10) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(nsColor: .controlBackgroundColor),
                                Color.pink.opacity(0.07)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )

                DashuPreviewNSViewRepresentable(
                    config: settings.makeRenderConfig(),
                    demoState: previewDemoState,
                    triggerID: demoTriggerCount,
                    onTap: {
                        previewDemoState = .swatRight
                        demoTriggerCount += 1
                        if settings.soundEnabled {
                            onPreviewSound()
                        }
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(spacing: 6) {
                    Circle()
                        .fill(settings.isEnabled ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(settings.isEnabled ? l10n.activeStatus : l10n.pausedStatus)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(10)
            }
            .frame(height: 132)

            // Quick pose preview pills
            HStack(spacing: 6) {
                poseButton(label: settings.language == .zhHans ? "发呆" : "Idle", state: .idleSit)
                poseButton(label: settings.language == .zhHans ? "冰美式" : "Coffee", state: .sippingCoffee)
                poseButton(label: settings.language == .zhHans ? "粘鼠板" : "Nap", state: .nappingOnPad)
                poseButton(label: settings.language == .zhHans ? "翻滚" : "Roll", state: .scrollRoll)
                poseButton(label: settings.language == .zhHans ? "鼠饼" : "Pancake", state: .pancake)
            }
        }
    }

    private func poseButton(label: String, state: DashuBehaviorState) -> some View {
        let selected = previewDemoState == state
        return Button {
            previewDemoState = state
            demoTriggerCount += 1
        } label: {
            Text(label)
                .font(.caption.weight(selected ? .semibold : .regular))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05))
                )
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

private struct DashuPreviewNSViewRepresentable: NSViewRepresentable {
    let config: DashuRenderConfig
    let demoState: DashuBehaviorState
    let triggerID: Int
    let onTap: () -> Void

    func makeNSView(context: Context) -> DashuPreviewCanvasNSView {
        let view = DashuPreviewCanvasNSView()
        view.onTap = onTap
        return view
    }

    func updateNSView(_ nsView: DashuPreviewCanvasNSView, context: Context) {
        nsView.config = config
        nsView.onTap = onTap
        nsView.applyDemoState(demoState, triggerID: triggerID)
    }
}

@MainActor
private final class DashuPreviewCanvasNSView: NSView {
    private let renderer = DashuRenderer()
    private var displayLink: CADisplayLink?
    private var snapshot = DashuAnimationSnapshot(state: .idleSit, facing: 1.0, eyeOpenness: 1.0)
    private var lastTime: CFTimeInterval = 0
    private var lastTriggerID: Int = -1

    var config = DashuRenderConfig()
    var onTap: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            startLink()
        } else {
            stopLink()
        }
    }

    func applyDemoState(_ state: DashuBehaviorState, triggerID: Int) {
        guard triggerID != lastTriggerID else { return }
        lastTriggerID = triggerID
        snapshot.state = state
        snapshot.stateTime = 0
        snapshot.swatProgress = 0
        snapshot.swatSide = 1
        snapshot.scaleX = state == .pancake ? 1.48 : 1.0
        snapshot.scaleY = state == .pancake ? 0.42 : 1.0
    }

    override func mouseDown(with event: NSEvent) {
        onTap?()
    }

    private func startLink() {
        guard displayLink == nil else { return }
        let link = self.displayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTime = CACurrentMediaTime()
    }

    private func stopLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = lastTime > 0 ? min(0.05, max(0.004, now - lastTime)) : (1.0 / 60.0)
        lastTime = now

        snapshot.totalTime += dt
        snapshot.stateTime += dt
        snapshot.tailPhase += dt * 4.0

        switch snapshot.state {
        case .swatRight:
            snapshot.swatProgress = min(1.0, CGFloat(snapshot.stateTime / 0.28))
            if snapshot.stateTime >= 0.32 {
                snapshot.state = .idleSit
                snapshot.stateTime = 0
            }
        case .scrollRoll:
            snapshot.rollAngle += CGFloat(dt) * 8.5
        case .pancake:
            snapshot.scaleX = 1.48
            snapshot.scaleY = 0.42
        default:
            let breath = CGFloat(sin(snapshot.totalTime * 2.8) * 0.025)
            snapshot.scaleX = 1.0 + breath
            snapshot.scaleY = 1.0 - breath
            snapshot.rollAngle = 0
        }

        // Gentle eye tracking toward pointer when hovering inside preview
        if let win = window {
            let locInWindow = win.mouseLocationOutsideOfEventStream
            let local = convert(locInWindow, from: nil)
            let dx = max(-1, min(1, (local.x - bounds.midX) / 80.0))
            let dy = max(-1, min(1, (local.y - bounds.midY) / 60.0))
            snapshot.gazeOffset = CGPoint(x: dx, y: dy)
        }

        setNeedsDisplay(bounds)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        var previewConfig = config
        previewConfig.size = min(max(config.size * 0.92, 62), 92)
        renderer.draw(in: ctx, canvasSize: bounds.size, snapshot: snapshot, config: previewConfig)
    }
}
