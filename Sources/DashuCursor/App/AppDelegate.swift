import AppKit
import SwiftUI
import DashuCursorCore

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settingsStore = DashuSettingsStore()
    private var coordinator: DashuRuntimeCoordinator?
    private var hotkeyManager: GlobalHotkeyManager?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Run as sleek menu-bar companion without Dock clutter
        NSApp.setActivationPolicy(.accessory)

        let coord = DashuRuntimeCoordinator(settingsStore: settingsStore)
        self.coordinator = coord

        setupStatusBarItem()
        coord.onEnabledChanged = { [weak self] enabled in
            self?.updateStatusIcon(enabled: enabled)
        }

        let hk = GlobalHotkeyManager { [weak self] in
            self?.coordinator?.toggleEnabled()
        }
        hk.registerDefaultHotkey()
        self.hotkeyManager = hk

        coord.start()

        // Open settings automatically on launch unless --background flag is passed
        if !CommandLine.arguments.contains("--background") {
            openSettingsWindow()
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        hotkeyManager?.unregister()
        coordinator?.stop()
    }

    // MARK: - Menu Bar Icon & Menu

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = DashuIconFactory.makeMenuBarIcon(paused: !settingsStore.isEnabled)
            button.action = #selector(handleStatusBarClick(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = L10n(settingsStore.language).appTitle
        }
        self.statusItem = item
    }

    private func updateStatusIcon(enabled: Bool) {
        statusItem?.button?.image = DashuIconFactory.makeMenuBarIcon(paused: !enabled)
    }

    @objc private func handleStatusBarClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            openSettingsWindow()
            return
        }
        if event.type == .rightMouseUp {
            showQuickMenu(from: sender)
        } else {
            openSettingsWindow()
        }
    }

    private func showQuickMenu(from button: NSStatusBarButton) {
        let l10n = L10n(settingsStore.language)
        let menu = NSMenu()

        let toggleItem = NSMenuItem(title: l10n.menuToggle, action: #selector(menuToggleDashu), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let settingsItem = NSMenuItem(title: l10n.menuSettings, action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let sipItem = NSMenuItem(title: l10n.menuForceSip, action: #selector(menuForceSip), keyEquivalent: "")
        sipItem.target = self
        menu.addItem(sipItem)

        let napItem = NSMenuItem(title: l10n.menuForceNap, action: #selector(menuForceNap), keyEquivalent: "")
        napItem.target = self
        menu.addItem(napItem)

        let toyItem = NSMenuItem(title: l10n.menuRecallToy, action: #selector(menuRecallToy), keyEquivalent: "")
        toyItem.target = self
        menu.addItem(toyItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: l10n.menuQuit, action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func menuToggleDashu() { coordinator?.toggleEnabled() }
    @objc private func menuOpenSettings() { openSettingsWindow() }
    @objc private func menuRecallToy() { coordinator?.recallToy() }
    @objc private func menuForceNap() { coordinator?.forceDashuState(.nappingOnPad) }
    @objc private func menuForceSip() { coordinator?.forceDashuState(.sippingCoffee) }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    // MARK: - Settings Window

    public func openSettingsWindow() {
        if let existing = settingsWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        guard let coordinator else { return }
        let rootView = DashuSettingsView(
            settings: settingsStore,
            perfStats: coordinator.perfStats,
            onRecallToy: { [weak coordinator] in coordinator?.recallToy() },
            onPreviewSound: { [weak coordinator] in coordinator?.previewSound() },
            onForceState: { [weak coordinator] state in coordinator?.forceDashuState(state) },
            onQuit: { NSApp.terminate(nil) }
        )

        let hosting = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hosting)
        window.title = L10n(settingsStore.language).appTitle
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)

        NSApp.activate(ignoringOtherApps: true)
        self.settingsWindow = window
    }
}
