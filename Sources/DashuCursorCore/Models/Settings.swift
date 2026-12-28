import Foundation
import CoreGraphics
import AppKit

public enum DashuPreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case classic = "classic"
    case overworked = "overworked"
    case tipsy = "tipsy"
    case midnight = "midnight"

    public var id: String { rawValue }

    public var bodyColorHex: UInt32 {
        switch self {
        case .classic: return 0xA8ABB2
        case .overworked: return 0x999CA5
        case .tipsy: return 0xB3B5BC
        case .midnight: return 0x7A7E8A
        }
    }

    public var bellyColorHex: UInt32 {
        switch self {
        case .classic: return 0xC6C8CE
        case .overworked: return 0xB5B7BF
        case .tipsy: return 0xD2D3D8
        case .midnight: return 0x989CA8
        }
    }

    public var earInnerHex: UInt32 {
        switch self {
        case .classic: return 0xF29CA6
        case .overworked: return 0xDF96A0
        case .tipsy: return 0xFF9EB0
        case .midnight: return 0xD48A9A
        }
    }

    public var defaultEyeBagIntensity: Double {
        switch self {
        case .classic: return 0.55
        case .overworked: return 1.0
        case .tipsy: return 0.30
        case .midnight: return 0.85
        }
    }

    public var hasBlush: Bool {
        self == .tipsy
    }
}

public enum HotspotMarkerStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case none = "none"
    case paw = "paw"
    case dot = "dot"

    public var id: String { rawValue }
}

public enum HotspotColorOption: String, CaseIterable, Codable, Sendable, Identifiable {
    case pink = "pink"
    case coral = "coral"
    case iceBlue = "iceBlue"
    case mint = "mint"
    case amber = "amber"
    case slate = "slate"

    public var id: String { rawValue }

    public var cgColor: CGColor {
        switch self {
        case .pink: return CGColor(srgbRed: 0.96, green: 0.54, blue: 0.62, alpha: 1.0)
        case .coral: return CGColor(srgbRed: 0.95, green: 0.38, blue: 0.34, alpha: 1.0)
        case .iceBlue: return CGColor(srgbRed: 0.33, green: 0.68, blue: 0.98, alpha: 1.0)
        case .mint: return CGColor(srgbRed: 0.25, green: 0.80, blue: 0.64, alpha: 1.0)
        case .amber: return CGColor(srgbRed: 0.96, green: 0.72, blue: 0.24, alpha: 1.0)
        case .slate: return CGColor(srgbRed: 0.35, green: 0.38, blue: 0.44, alpha: 1.0)
        }
    }
}

public enum DesktopToyKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case none = "none"
    case ratChips = "ratChips"
    case icedAmericano = "icedAmericano"
    case cheeseBall = "cheeseBall"

    public var id: String { rawValue }
}

public enum AppLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case zhHans = "zh-Hans"
    case en = "en"

    public var id: String { rawValue }
}

/// Zero-allocation value snapshot consumed by the 120Hz render & physics loop.
public struct DashuRenderConfig: Equatable, Sendable {
    public var isEnabled: Bool
    public var preset: DashuPreset
    public var size: CGFloat // 48 ... 160 pt
    public var eyeBagIntensity: Double // 0.0 ... 1.0 ("班味浓度")
    public var enableShading: Bool
    public var enableOutline: Bool
    public var hideFromScreenshots: Bool
    public var shrinkOverMenuBar: Bool
    public var reduceMotion: Bool

    public var hotspotStyle: HotspotMarkerStyle
    public var hotspotColor: HotspotColorOption
    public var hotspotSize: CGFloat // 6 ... 22 pt
    public var hideSystemCursor: Bool

    public var enableClickSwat: Bool
    public var enableClickRipple: Bool
    public var enableDragHold: Bool
    public var enableScrollRoll: Bool
    public var enableShakeDizzy: Bool
    public var enableIdleActions: Bool

    public var toyKind: DesktopToyKind
    public var soundEnabled: Bool
    public var soundVolume: Float

    public var customSpritePath: String?

    public init(
        isEnabled: Bool = true,
        preset: DashuPreset = .classic,
        size: CGFloat = 86,
        eyeBagIntensity: Double = 0.65,
        enableShading: Bool = true,
        enableOutline: Bool = true,
        hideFromScreenshots: Bool = true,
        shrinkOverMenuBar: Bool = true,
        reduceMotion: Bool = false,
        hotspotStyle: HotspotMarkerStyle = .paw,
        hotspotColor: HotspotColorOption = .pink,
        hotspotSize: CGFloat = 12,
        hideSystemCursor: Bool = false,
        enableClickSwat: Bool = true,
        enableClickRipple: Bool = true,
        enableDragHold: Bool = true,
        enableScrollRoll: Bool = true,
        enableShakeDizzy: Bool = true,
        enableIdleActions: Bool = true,
        toyKind: DesktopToyKind = .ratChips,
        soundEnabled: Bool = false,
        soundVolume: Float = 0.45,
        customSpritePath: String? = nil
    ) {
        self.isEnabled = isEnabled
        self.preset = preset
        self.size = size
        self.eyeBagIntensity = eyeBagIntensity
        self.enableShading = enableShading
        self.enableOutline = enableOutline
        self.hideFromScreenshots = hideFromScreenshots
        self.shrinkOverMenuBar = shrinkOverMenuBar
        self.reduceMotion = reduceMotion
        self.hotspotStyle = hotspotStyle
        self.hotspotColor = hotspotColor
        self.hotspotSize = hotspotSize
        self.hideSystemCursor = hideSystemCursor
        self.enableClickSwat = enableClickSwat
        self.enableClickRipple = enableClickRipple
        self.enableDragHold = enableDragHold
        self.enableScrollRoll = enableScrollRoll
        self.enableShakeDizzy = enableShakeDizzy
        self.enableIdleActions = enableIdleActions
        self.toyKind = toyKind
        self.soundEnabled = soundEnabled
        self.soundVolume = soundVolume
        self.customSpritePath = customSpritePath
    }
}

@MainActor
public final class DashuSettingsStore: ObservableObject {
    private let defaults: UserDefaults
    private let storageKey = "com.dashucursor.settings.v1"

    private struct Persisted: Codable {
        var isEnabled: Bool
        var preset: DashuPreset
        var size: Double
        var eyeBagIntensity: Double
        var enableShading: Bool
        var enableOutline: Bool
        var hideFromScreenshots: Bool
        var shrinkOverMenuBar: Bool
        var reduceMotion: Bool
        var hotspotStyle: HotspotMarkerStyle
        var hotspotColor: HotspotColorOption
        var hotspotSize: Double
        var hideSystemCursor: Bool
        var enableClickSwat: Bool
        var enableClickRipple: Bool
        var enableDragHold: Bool
        var enableScrollRoll: Bool
        var enableShakeDizzy: Bool
        var enableIdleActions: Bool
        var toyKind: DesktopToyKind
        var soundEnabled: Bool
        var soundVolume: Float
        var language: AppLanguage
        var customSpritePath: String?
    }

    @Published public var isEnabled: Bool { didSet { persistAndNotify() } }
    @Published public var preset: DashuPreset { didSet { persistAndNotify() } }
    @Published public var size: Double { didSet { persistAndNotify() } }
    @Published public var eyeBagIntensity: Double { didSet { persistAndNotify() } }
    @Published public var enableShading: Bool { didSet { persistAndNotify() } }
    @Published public var enableOutline: Bool { didSet { persistAndNotify() } }
    @Published public var hideFromScreenshots: Bool { didSet { persistAndNotify() } }
    @Published public var shrinkOverMenuBar: Bool { didSet { persistAndNotify() } }
    @Published public var reduceMotion: Bool { didSet { persistAndNotify() } }

    @Published public var hotspotStyle: HotspotMarkerStyle { didSet { persistAndNotify() } }
    @Published public var hotspotColor: HotspotColorOption { didSet { persistAndNotify() } }
    @Published public var hotspotSize: Double { didSet { persistAndNotify() } }
    @Published public var hideSystemCursor: Bool { didSet { persistAndNotify() } }

    @Published public var enableClickSwat: Bool { didSet { persistAndNotify() } }
    @Published public var enableClickRipple: Bool { didSet { persistAndNotify() } }
    @Published public var enableDragHold: Bool { didSet { persistAndNotify() } }
    @Published public var enableScrollRoll: Bool { didSet { persistAndNotify() } }
    @Published public var enableShakeDizzy: Bool { didSet { persistAndNotify() } }
    @Published public var enableIdleActions: Bool { didSet { persistAndNotify() } }

    @Published public var toyKind: DesktopToyKind { didSet { persistAndNotify() } }
    @Published public var soundEnabled: Bool { didSet { persistAndNotify() } }
    @Published public var soundVolume: Float { didSet { persistAndNotify() } }
    @Published public var language: AppLanguage { didSet { persistAndNotify() } }
    @Published public var customSpritePath: String? { didSet { persistAndNotify() } }

    public var onConfigChanged: ((DashuRenderConfig) -> Void)?

    private var isBootstrapping = true

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(Persisted.self, from: data) {
            self.isEnabled = decoded.isEnabled
            self.preset = decoded.preset
            self.size = decoded.size
            self.eyeBagIntensity = decoded.eyeBagIntensity
            self.enableShading = decoded.enableShading
            self.enableOutline = decoded.enableOutline
            self.hideFromScreenshots = decoded.hideFromScreenshots
            self.shrinkOverMenuBar = decoded.shrinkOverMenuBar
            self.reduceMotion = decoded.reduceMotion
            self.hotspotStyle = decoded.hotspotStyle
            self.hotspotColor = decoded.hotspotColor
            self.hotspotSize = decoded.hotspotSize
            // Never boot with hidden system cursor to keep recovery safe
            self.hideSystemCursor = false
            self.enableClickSwat = decoded.enableClickSwat
            self.enableClickRipple = decoded.enableClickRipple
            self.enableDragHold = decoded.enableDragHold
            self.enableScrollRoll = decoded.enableScrollRoll
            self.enableShakeDizzy = decoded.enableShakeDizzy
            self.enableIdleActions = decoded.enableIdleActions
            self.toyKind = decoded.toyKind
            self.soundEnabled = decoded.soundEnabled
            self.soundVolume = decoded.soundVolume
            self.language = decoded.language
            self.customSpritePath = decoded.customSpritePath
        } else {
            let def = DashuRenderConfig()
            self.isEnabled = def.isEnabled
            self.preset = def.preset
            self.size = Double(def.size)
            self.eyeBagIntensity = def.eyeBagIntensity
            self.enableShading = def.enableShading
            self.enableOutline = def.enableOutline
            self.hideFromScreenshots = def.hideFromScreenshots
            self.shrinkOverMenuBar = def.shrinkOverMenuBar
            self.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            self.hotspotStyle = def.hotspotStyle
            self.hotspotColor = def.hotspotColor
            self.hotspotSize = Double(def.hotspotSize)
            self.hideSystemCursor = false
            self.enableClickSwat = def.enableClickSwat
            self.enableClickRipple = def.enableClickRipple
            self.enableDragHold = def.enableDragHold
            self.enableScrollRoll = def.enableScrollRoll
            self.enableShakeDizzy = def.enableShakeDizzy
            self.enableIdleActions = def.enableIdleActions
            self.toyKind = def.toyKind
            self.soundEnabled = def.soundEnabled
            self.soundVolume = def.soundVolume
            self.language = .zhHans
            self.customSpritePath = nil
        }

        self.isBootstrapping = false
    }

    public func makeRenderConfig() -> DashuRenderConfig {
        DashuRenderConfig(
            isEnabled: isEnabled,
            preset: preset,
            size: CGFloat(size),
            eyeBagIntensity: eyeBagIntensity,
            enableShading: enableShading,
            enableOutline: enableOutline,
            hideFromScreenshots: hideFromScreenshots,
            shrinkOverMenuBar: shrinkOverMenuBar,
            reduceMotion: reduceMotion,
            hotspotStyle: hotspotStyle,
            hotspotColor: hotspotColor,
            hotspotSize: CGFloat(hotspotSize),
            hideSystemCursor: hideSystemCursor,
            enableClickSwat: enableClickSwat,
            enableClickRipple: enableClickRipple,
            enableDragHold: enableDragHold,
            enableScrollRoll: enableScrollRoll,
            enableShakeDizzy: enableShakeDizzy,
            enableIdleActions: enableIdleActions,
            toyKind: toyKind,
            soundEnabled: soundEnabled,
            soundVolume: soundVolume,
            customSpritePath: customSpritePath
        )
    }

    public func applyPreset(_ newPreset: DashuPreset) {
        preset = newPreset
        eyeBagIntensity = newPreset.defaultEyeBagIntensity
    }

    public func resetDefaults() {
        let def = DashuRenderConfig()
        isEnabled = def.isEnabled
        preset = def.preset
        size = Double(def.size)
        eyeBagIntensity = def.eyeBagIntensity
        enableShading = def.enableShading
        enableOutline = def.enableOutline
        hideFromScreenshots = def.hideFromScreenshots
        shrinkOverMenuBar = def.shrinkOverMenuBar
        reduceMotion = false
        hotspotStyle = def.hotspotStyle
        hotspotColor = def.hotspotColor
        hotspotSize = Double(def.hotspotSize)
        hideSystemCursor = false
        enableClickSwat = def.enableClickSwat
        enableClickRipple = def.enableClickRipple
        enableDragHold = def.enableDragHold
        enableScrollRoll = def.enableScrollRoll
        enableShakeDizzy = def.enableShakeDizzy
        enableIdleActions = def.enableIdleActions
        toyKind = def.toyKind
        soundEnabled = def.soundEnabled
        soundVolume = def.soundVolume
        customSpritePath = nil
    }

    private func persistAndNotify() {
        guard !isBootstrapping else { return }
        let payload = Persisted(
            isEnabled: isEnabled,
            preset: preset,
            size: size,
            eyeBagIntensity: eyeBagIntensity,
            enableShading: enableShading,
            enableOutline: enableOutline,
            hideFromScreenshots: hideFromScreenshots,
            shrinkOverMenuBar: shrinkOverMenuBar,
            reduceMotion: reduceMotion,
            hotspotStyle: hotspotStyle,
            hotspotColor: hotspotColor,
            hotspotSize: hotspotSize,
            hideSystemCursor: false,
            enableClickSwat: enableClickSwat,
            enableClickRipple: enableClickRipple,
            enableDragHold: enableDragHold,
            enableScrollRoll: enableScrollRoll,
            enableShakeDizzy: enableShakeDizzy,
            enableIdleActions: enableIdleActions,
            toyKind: toyKind,
            soundEnabled: soundEnabled,
            soundVolume: soundVolume,
            language: language,
            customSpritePath: customSpritePath
        )
        if let data = try? JSONEncoder().encode(payload) {
            defaults.set(data, forKey: storageKey)
        }
        onConfigChanged?(makeRenderConfig())
    }
}
