import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers
import DashuCursorCore

public struct DashuSettingsView: View {
    @ObservedObject var settings: DashuSettingsStore
    @ObservedObject var perfStats: LivePerformanceStats
    let onRecallToy: () -> Void
    let onPreviewSound: () -> Void
    let onForceState: (DashuBehaviorState) -> Void
    let onQuit: () -> Void

    @State private var selectedTab: SettingsTab = .appearance
    @State private var launchAtLogin: Bool = (SMAppService.mainApp.status == .enabled)

    private enum SettingsTab: String, CaseIterable, Identifiable {
        case appearance
        case behaviors
        case toysSound
        case system

        var id: String { rawValue }
    }

    public init(
        settings: DashuSettingsStore,
        perfStats: LivePerformanceStats,
        onRecallToy: @escaping () -> Void,
        onPreviewSound: @escaping () -> Void,
        onForceState: @escaping (DashuBehaviorState) -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.settings = settings
        self.perfStats = perfStats
        self.onRecallToy = onRecallToy
        self.onPreviewSound = onPreviewSound
        self.onForceState = onForceState
        self.onQuit = onQuit
    }

    public var body: some View {
        let l10n = L10n(settings.language)
        VStack(spacing: 14) {
            // Header Bar
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.appTitle)
                        .font(.title3.weight(.bold))
                    Text(l10n.appSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle("", isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            // Live Interactive Preview Card
            DashuLivePreviewCard(settings: settings, onPreviewSound: onPreviewSound)

            // Tab Switcher
            Picker("", selection: $selectedTab) {
                Text(l10n.tabAppearance).tag(SettingsTab.appearance)
                Text(l10n.tabBehaviors).tag(SettingsTab.behaviors)
                Text(l10n.tabToysSound).tag(SettingsTab.toysSound)
                Text(l10n.tabSystem).tag(SettingsTab.system)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            // Scrollable Tab Content
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch selectedTab {
                    case .appearance:
                        appearanceTab(l10n)
                    case .behaviors:
                        behaviorsTab(l10n)
                    case .toysSound:
                        toysSoundTab(l10n)
                    case .system:
                        systemTab(l10n)
                    }
                }
                .padding(.vertical, 2)
                .padding(.horizontal, 2)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(16)
        .frame(width: 410, height: 590)
    }

    // MARK: - Tab 1: Appearance

    @ViewBuilder
    private func appearanceTab(_ l10n: L10n) -> some View {
        sectionCard(title: l10n.stylePreset) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(DashuPreset.allCases) { preset in
                    let isSelected = settings.preset == preset
                    Button {
                        settings.applyPreset(preset)
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color(hex: preset.bodyColorHex))
                                .frame(width: 14, height: 14)
                                .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                            Text(l10n.presetName(preset))
                                .font(.callout.weight(isSelected ? .semibold : .regular))
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.04))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.2)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        sectionCard {
            VStack(spacing: 12) {
                sliderRow(
                    title: l10n.sizeLabel,
                    valueText: "\(Int(settings.size)) pt",
                    value: $settings.size,
                    range: 48...150
                )

                Divider()

                sliderRow(
                    title: l10n.eyeBagLabel,
                    valueText: "\(Int(settings.eyeBagIntensity * 100))%",
                    value: $settings.eyeBagIntensity,
                    range: 0.0...1.0
                )

                Divider()

                Toggle(l10n.shadingToggle, isOn: $settings.enableShading)
                Toggle(l10n.outlineToggle, isOn: $settings.enableOutline)
                Toggle(l10n.shrinkOverMenu, isOn: $settings.shrinkOverMenuBar)
                Toggle(l10n.hideInScreenshots, isOn: $settings.hideFromScreenshots)
            }
        }

        sectionCard(title: l10n.customSpriteTitle) {
            HStack {
                Button(l10n.chooseImage) {
                    pickCustomImage()
                }
                if settings.customSpritePath != nil {
                    Button(l10n.clearCustomImage) {
                        settings.customSpritePath = nil
                    }
                }
                Spacer()
            }
        }
    }

    // MARK: - Tab 2: Behaviors & Hotspot

    @ViewBuilder
    private func behaviorsTab(_ l10n: L10n) -> some View {
        sectionCard(title: l10n.hotspotSection) {
            VStack(alignment: .leading, spacing: 10) {
                Picker(l10n.hotspotStyleLabel, selection: $settings.hotspotStyle) {
                    ForEach(HotspotMarkerStyle.allCases) { style in
                        Text(l10n.hotspotName(style)).tag(style)
                    }
                }
                .pickerStyle(.segmented)

                if settings.hotspotStyle != .none {
                    HStack(spacing: 10) {
                        ForEach(HotspotColorOption.allCases) { opt in
                            Button {
                                settings.hotspotColor = opt
                            } label: {
                                Circle()
                                    .fill(Color(cgColor: opt.cgColor))
                                    .frame(width: 20, height: 20)
                                    .overlay(
                                        Circle()
                                            .stroke(
                                                settings.hotspotColor == opt ? Color.primary : Color.clear,
                                                lineWidth: 2
                                            )
                                            .padding(-2)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                    .padding(.top, 2)

                    sliderRow(
                        title: l10n.hotspotSizeLabel,
                        valueText: "\(Int(settings.hotspotSize)) pt",
                        value: $settings.hotspotSize,
                        range: 6...22
                    )
                }

                Divider()

                Toggle(l10n.hideSystemCursorLabel, isOn: $settings.hideSystemCursor)
                    .font(.callout)
            }
        }

        sectionCard(title: l10n.movesSection) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(l10n.clickSwat, isOn: $settings.enableClickSwat)
                Toggle(l10n.clickRipple, isOn: $settings.enableClickRipple)
                Toggle(l10n.dragHold, isOn: $settings.enableDragHold)
                Toggle(l10n.scrollRoll, isOn: $settings.enableScrollRoll)
                Toggle(l10n.shakeDizzy, isOn: $settings.enableShakeDizzy)
                Toggle(l10n.idleActions, isOn: $settings.enableIdleActions)
                Divider()
                Toggle(l10n.reduceMotion, isOn: $settings.reduceMotion)
            }
        }
    }

    // MARK: - Tab 3: Toys & Sound

    @ViewBuilder
    private func toysSoundTab(_ l10n: L10n) -> some View {
        sectionCard(title: l10n.toySection) {
            VStack(alignment: .leading, spacing: 10) {
                Picker("", selection: $settings.toyKind) {
                    ForEach(DesktopToyKind.allCases) { toy in
                        Text(l10n.toyName(toy)).tag(toy)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text(l10n.toyHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    Button(l10n.recallToy) {
                        onRecallToy()
                    }
                    Button(l10n.menuForceSip) {
                        onForceState(.sippingCoffee)
                    }
                    Button(l10n.menuForceNap) {
                        onForceState(.nappingOnPad)
                    }
                }
                .controlSize(.small)
            }
        }

        sectionCard(title: l10n.soundSection) {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(l10n.soundToggle, isOn: $settings.soundEnabled)

                HStack {
                    Text(l10n.volumeLabel)
                    Spacer()
                    Text("\(Int(settings.soundVolume * 100))%")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Slider(
                    value: Binding(
                        get: { Double(settings.soundVolume) },
                        set: { settings.soundVolume = Float($0) }
                    ),
                    in: 0.0...1.0
                )

                Button(l10n.previewSound) {
                    onPreviewSound()
                }
                .controlSize(.small)
            }
        }
    }

    // MARK: - Tab 4: System & Live Performance

    @ViewBuilder
    private func systemTab(_ l10n: L10n) -> some View {
        sectionCard(title: l10n.performanceTitle) {
            HStack(spacing: 12) {
                metricBox(
                    label: "FPS",
                    value: String(format: "%.0f Hz", perfStats.currentFPS),
                    sub: "Target \(Int(perfStats.targetFPS))Hz"
                )
                metricBox(
                    label: settings.language == .zhHans ? "单帧耗时" : "Render",
                    value: String(format: "%.2f ms", perfStats.frameRenderMs),
                    sub: "Apple Silicon"
                )
                metricBox(
                    label: settings.language == .zhHans ? "当前状态" : "State",
                    value: l10n.stateName(perfStats.currentState),
                    sub: "CADisplayLink"
                )
            }
        }

        sectionCard(title: l10n.systemSection) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(l10n.hotkeyLabel)
                    Spacer()
                    Text("⌃ ⌥ ⌘ R")
                        .font(.system(.callout, design: .monospaced).weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                }

                Divider()

                Toggle(l10n.launchAtLogin, isOn: Binding(
                    get: { launchAtLogin },
                    set: { enabled in
                        launchAtLogin = enabled
                        toggleLaunchAtLogin(enabled)
                    }
                ))

                Divider()

                HStack {
                    Text(l10n.languageLabel)
                    Spacer()
                    Picker("", selection: $settings.language) {
                        Text("简体中文").tag(AppLanguage.zhHans)
                        Text("English").tag(AppLanguage.en)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                    .labelsHidden()
                }
            }
        }

        Text(l10n.creditNote)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.top, 2)

        HStack {
            Button(l10n.resetButton) {
                settings.resetDefaults()
            }
            Spacer()
            Button(role: .destructive) {
                onQuit()
            } label: {
                Text(l10n.quitButton)
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Helpers

    private func sectionCard<Content: View>(title: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            content()
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.07), lineWidth: 1)
                )
        }
    }

    private func sliderRow(
        title: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: value, in: range)
        }
    }

    private func metricBox(label: String, value: String, sub: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(sub)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }

    private func pickCustomImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .gif, .jpeg, .webP]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            settings.customSpritePath = url.path
        }
    }

    private func toggleLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }
}

private extension Color {
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
