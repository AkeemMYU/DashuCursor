import Foundation

public struct L10n: Sendable {
    public let lang: AppLanguage

    public init(_ lang: AppLanguage) {
        self.lang = lang
    }

    private func t(_ zh: String, _ en: String) -> String {
        lang == .zhHans ? zh : en
    }

    public var appTitle: String { t("大鼠指针", "Dashu Cursor") }
    public var appSubtitle: String { t("美叽和大鼠 · 非商业自用二创", "Dashu Companion · Fan Art") }

    public var tabAppearance: String { t("外观", "Style") }
    public var tabBehaviors: String { t("动作", "Moves") }
    public var tabToysSound: String { t("玩具与音效", "Toys & Sound") }
    public var tabSystem: String { t("系统", "System") }

    public var activeStatus: String { t("大鼠值班中", "Active") }
    public var pausedStatus: String { t("大鼠摸鱼暂停", "Paused") }
    public var clickToInteract: String { t("点我一下试试", "Click Dashu to test") }

    public var stylePreset: String { t("大鼠皮肤", "Dashu Skin") }
    public func presetName(_ p: DashuPreset) -> String {
        switch p {
        case .classic: return t("经典原版大鼠", "Classic Dashu")
        case .overworked: return t("熬夜班味版", "Overworked")
        case .tipsy: return t("下班微醺", "Off-Work Tipsy")
        case .midnight: return t("下水道夜行", "Midnight Sewer")
        }
    }

    public var sizeLabel: String { t("大鼠大小", "Dashu Size") }
    public var eyeBagLabel: String { t("熬夜黑眼圈（可选）", "Tired Eye-Bags (Optional)") }
    public var shadingToggle: String { t("柔和光影（关闭为原版扁平画风）", "Soft Shading (Off = Official Flat)") }
    public var outlineToggle: String { t("原版漫画粗黑描边", "Bold Comic Outline") }
    public var hideInScreenshots: String { t("截屏与录屏中隐藏", "Hide from Screenshots") }
    public var shrinkOverMenu: String { t("经过菜单栏自动缩小", "Shrink Over Menu Bar") }

    public var customSpriteTitle: String { t("自定义贴图（可选）", "Custom Image (Optional)") }
    public var chooseImage: String { t("选择 PNG/GIF...", "Choose Image...") }
    public var clearCustomImage: String { t("恢复矢量大鼠", "Restore Vector Dashu") }

    public var hotspotSection: String { t("指针与落点标记", "Pointer & Hotspot") }
    public var hotspotStyleLabel: String { t("落点标记", "Hotspot Marker") }
    public func hotspotName(_ h: HotspotMarkerStyle) -> String {
        switch h {
        case .none: return t("无标记", "None")
        case .paw: return t("小鼠爪印", "Rat Paw")
        case .dot: return t("极简圆点", "Dot")
        }
    }
    public var hotspotSizeLabel: String { t("标记大小", "Marker Size") }
    public var hideSystemCursorLabel: String { t("隐藏系统箭头（实验性，⌃⌥⌘R 一键恢复）", "Hide System Arrow (Experimental, ⌃⌥⌘R restores)") }

    public var movesSection: String { t("互动动画", "Interactive Moves") }
    public var clickSwat: String { t("点击拍打（左右键挥爪）", "Click Swat") }
    public var clickRipple: String { t("点击波纹特效", "Click Ripple") }
    public var dragHold: String { t("拖拽时抱紧跟跑", "Hold On While Dragging") }
    public var scrollRoll: String { t("滚动滚轮团成球翻滚", "Curl & Roll on Scroll") }
    public var shakeDizzy: String { t("疯狂晃动晕眩变「鼠饼」", "Shake Dizzy & Pancake") }
    public var idleActions: String { t("挂机喝「老鼠药」& 睡「粘鼠板」", "Idle Rat-Poison Drink & Sticky-Pad Nap") }
    public var reduceMotion: String { t("减弱动态效果", "Reduce Motion") }

    public var toySection: String { t("桌面互动玩具", "Desktop Toy") }
    public func toyName(_ toy: DesktopToyKind) -> String {
        switch toy {
        case .none: return t("关闭玩具", "None")
        case .icedAmericano: return t("老鼠药", "Rat Poison")
        case .ratChips: return t("马铃鼠片", "Rat Chips")
        case .cheeseBall: return t("奶酪球", "Cheese Ball")
        }
    }
    public var recallToy: String { t("召回玩具到身边", "Recall Toy") }
    public var toyHint: String { t("点击玩具可拍飞，长按拖拽可跨屏抛掷；大鼠空闲时也会主动去拍它。", "Click to bat, drag & flick to throw across screens. Dashu bats it when idle.") }

    public var soundSection: String { t("轻柔音效", "Soft Sounds") }
    public var soundToggle: String { t("开启大鼠音效", "Enable Sound Effects") }
    public var volumeLabel: String { t("音量", "Volume") }
    public var previewSound: String { t("试听吱一声", "Test Squeak") }

    public var systemSection: String { t("系统与性能", "System & Performance") }
    public var hotkeyLabel: String { t("全局开关快捷键", "Global Toggle Hotkey") }
    public var launchAtLogin: String { t("开机自动启动", "Open at Login") }
    public var languageLabel: String { t("界面语言", "Language") }
    public var performanceTitle: String { t("实时性能监控（Apple Silicon 120Hz ProMotion）", "Live Performance (Apple Silicon ProMotion)") }
    public var creditNote: String { t("角色形象致敬原作者 @美叽和大鼠，仅作非商业个人学习与自用二创。", "Character inspired by @美叽和大鼠 (non-commercial personal fan art).") }
    public var resetButton: String { t("恢复默认设置", "Reset Defaults") }
    public var quitButton: String { t("退出大鼠指针", "Quit Dashu Cursor") }

    public var menuToggle: String { t("暂停 / 恢复大鼠 (⌃⌥⌘R)", "Pause / Resume Dashu (⌃⌥⌘R)") }
    public var menuSettings: String { t("打开设置面板...", "Open Settings...") }
    public var menuRecallToy: String { t("召回桌面玩具", "Recall Desktop Toy") }
    public var menuForceNap: String { t("让大鼠立刻睡粘鼠板", "Nap on Sticky Pad Now") }
    public var menuForceSip: String { t("来一杯「老鼠药」", "Drink Rat Poison Now") }
    public var menuQuit: String { t("退出大鼠指针", "Quit Dashu Cursor") }

    public func stateName(_ state: DashuBehaviorState) -> String {
        switch state {
        case .idleSit: return t("发呆中", "Sitting Idle")
        case .walk: return t("小碎步跟跑", "Walking")
        case .sprint: return t("赶地铁冲刺", "Sprinting")
        case .swatLeft, .swatRight, .swatBoth: return t("挥爪拍打", "Swatting")
        case .dragHold: return t("抱紧拖拽", "Holding Drag")
        case .scrollRoll: return t("团成球翻滚", "Rolling")
        case .dizzy: return t("晃晕转圈", "Dizzy")
        case .pancake: return t("压成鼠饼", "Squished Pancake")
        case .sippingCoffee: return t("续命喝老鼠药", "Drinking Rat Poison")
        case .nappingOnPad: return t("粘鼠板安睡中", "Napping on Sticky Pad")
        case .startleWake: return t("惊醒弹起", "Waking Up")
        case .chasingToy: return t("追着玩具拍", "Chasing Toy")
        }
    }
}
