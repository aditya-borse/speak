import AppKit
import Observation
import SpeakCore
import SwiftUI

@main
@MainActor
final class SpeakAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var appState: AppState!
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var popoverHostingController: NSHostingController<MenuBarView>!
    private var overlayController: FloatingOverlayController!
    private var settingsWindow: NSWindow?

    static func main() {
        let app = NSApplication.shared
        let delegate = SpeakAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        appState = AppState()
        overlayController = FloatingOverlayController(appState: appState)

        setupStatusBar()
        observeMenuBarIconState()
        appState.bootstrap()

        if !appState.permissions.allRequiredGranted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.showPopover()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        appState.shutdown()
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Speak")
            button.image?.isTemplate = true
            button.action = #selector(togglePopover(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        let hosting = NSHostingController(
            rootView: MenuBarView(
                appState: appState,
                onOpenSettings: { [weak self] in
                    self?.popover.performClose(nil)
                    self?.openSettingsWindow()
                },
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        )
        hosting.sizingOptions = .preferredContentSize
        popoverHostingController = hosting

        let pop = NSPopover()
        pop.behavior = .transient
        pop.contentViewController = hosting
        popover = pop
    }

    private func observeMenuBarIconState() {
        withObservationTracking {
            _ = appState.overlayStatus
            _ = appState.isDictating
            _ = appState.isModelReady
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateStatusBarIcon()
                self.observeMenuBarIconState()
            }
        }
    }

    private func updateStatusBarIcon() {
        guard let button = statusItem.button else { return }
        let symbolName: String
        let tintColor: NSColor?

        switch appState.overlayStatus {
        case .recording where appState.isDictating:
            symbolName = "waveform.circle.fill"
            tintColor = SpeakTheme.statusItemBlue
        case .transcribing:
            symbolName = "ellipsis.circle.fill"
            tintColor = SpeakTheme.statusItemBlue
        case .downloading:
            symbolName = "arrow.down.circle.fill"
            tintColor = SpeakTheme.statusItemBlue
        case .hidden, .toast, .recording:
            symbolName = "waveform"
            tintColor = nil
        }

        if let tint = tintColor {
            let config = NSImage.SymbolConfiguration(paletteColors: [tint])
            let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Speak")?
                .withSymbolConfiguration(config)
            img?.isTemplate = false
            button.image = img
        } else {
            let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Speak")
            img?.isTemplate = true
            button.image = img
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            showContextMenu()
            return
        }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        appState.permissions.refresh()
        // Pre-compute popover height before show so macOS anchors its top edge below the menu bar.
        let fitting = popoverHostingController.sizeThatFits(
            in: CGSize(width: 336, height: CGFloat.greatestFiniteMagnitude)
        )
        popover.contentSize = NSSize(width: 336, height: ceil(fitting.height))
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func showContextMenu() {
        let menu = NSMenu()
        let toggleItem = NSMenuItem(
            title: appState.isDictating ? "Stop Dictation" : "Start Hands-Free Dictation",
            action: #selector(menuToggleDictation),
            keyEquivalent: ""
        )
        toggleItem.target = self
        menu.addItem(toggleItem)
        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(title: "Quit Speak", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuToggleDictation() {
        appState.toggleManualDictation()
    }

    @objc private func menuOpenSettings() {
        openSettingsWindow()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    func openSettingsWindow() {
        if let existing = settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(rootView: SettingsView(appState: appState))
        hosting.sizingOptions = []
        hosting.sceneBridgingOptions = [.title, .toolbars]

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 540),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Speak Settings"
        window.titlebarSeparatorStyle = .automatic
        window.isReleasedWhenClosed = false
        window.delegate = self

        let toolbar = NSToolbar(identifier: "SpeakSettingsToolbar")
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.toolbarStyle = .unified

        window.contentViewController = hosting
        window.contentMinSize = NSSize(width: 640, height: 480)
        window.setContentSize(NSSize(width: 720, height: 540))
        window.center()

        settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
