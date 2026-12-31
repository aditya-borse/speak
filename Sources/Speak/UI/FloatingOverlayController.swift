import AppKit
import Observation
import SpeakCore
import SwiftUI

private final class NonActivatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // AppKit otherwise pushes the panel below the menu bar, away from the notch.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class OverlayHostingView: NSHostingView<FloatingOverlayView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class FloatingOverlayController {
    private static let collapseDuration: TimeInterval = 0.24

    private let appState: AppState
    private let presentation = OverlayPresentation()
    private var panel: NonActivatingPanel?
    private var hideTask: Task<Void, Never>?
    private var hitTestTimer: Timer?
    private var screenObserver: NSObjectProtocol?

    init(appState: AppState) {
        self.appState = appState
        presentation.style = appState.settings.overlayStyle
        observeState()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let panel = self.panel, panel.isVisible else { return }
                self.place(panel)
                self.updateHitTesting()
            }
        }
    }

    private func observeState() {
        withObservationTracking {
            _ = appState.overlayStatus
            _ = appState.liveTranscript
            _ = appState.settings.showLivePreview
            _ = appState.settings.overlayStyle
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.sync()
                self.observeState()
            }
        }
    }

    private func sync() {
        let style = appState.settings.overlayStyle
        if presentation.style != style {
            orderOut()
            presentation.style = style
        }

        if appState.overlayStatus == .hidden {
            collapse()
        } else {
            show(appState.overlayStatus)
        }
        updateHitTesting()
    }

    private func show(_ status: OverlayStatus) {
        hideTask?.cancel()
        hideTask = nil

        let showsTranscript = appState.settings.showLivePreview && !appState.liveTranscript.isEmpty
        let panel = ensurePanel()

        guard panel.isVisible else {
            presentation.isExpanded = false
            presentation.status = status
            presentation.showsTranscript = showsTranscript
            place(panel)
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.orderFrontRegardless()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.hideTask == nil, panel.isVisible else { return }
                withAnimation(Self.expandAnimation) { self.presentation.isExpanded = true }
            }
            return
        }

        guard presentation.status != status
            || presentation.showsTranscript != showsTranscript
            || !presentation.isExpanded
        else { return }

        withAnimation(Self.expandAnimation) {
            presentation.status = status
            presentation.showsTranscript = showsTranscript
            presentation.isExpanded = true
        }
    }

    private func collapse() {
        guard let panel, panel.isVisible, hideTask == nil else { return }
        withAnimation(Self.collapseAnimation) { presentation.isExpanded = false }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.collapseDuration))
            guard !Task.isCancelled else { return }
            self?.orderOut()
        }
    }

    private func orderOut() {
        hideTask?.cancel()
        hideTask = nil
        panel?.orderOut(nil)
        presentation.isExpanded = false
        presentation.status = .hidden
        presentation.showsTranscript = false
    }

    private static var expandAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.82)
    }

    private static var collapseAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.22, dampingFraction: 1)
    }

    private static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func ensurePanel() -> NonActivatingPanel {
        if let panel { return panel }

        let hosting = OverlayHostingView(
            rootView: FloatingOverlayView(appState: appState, presentation: presentation)
        )
        hosting.sizingOptions = []
        hosting.safeAreaRegions = []

        let panel = NonActivatingPanel(
            contentRect: NSRect(origin: .zero, size: OverlayLayout.pillCanvas),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle,
        ]
        panel.contentView = hosting
        self.panel = panel
        return panel
    }

    private func place(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        else { return }

        switch presentation.style {
        case .dynamicNotch:
            let notch = NotchGeometry(
                screenFrame: screen.frame,
                visibleFrame: screen.visibleFrame,
                safeAreaTop: screen.safeAreaInsets.top,
                auxiliaryLeftWidth: screen.auxiliaryTopLeftArea?.width,
                auxiliaryRightWidth: screen.auxiliaryTopRightArea?.width
            )
            presentation.notch = notch
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
            panel.setFrame(
                OverlayPlacement.notchPanelFrame(
                    screenFrame: screen.frame,
                    canvas: OverlayLayout.notchCanvas(notch)
                ),
                display: true
            )
        case .bottomPill:
            panel.level = .statusBar
            panel.setFrame(
                OverlayPlacement.pillPanelFrame(
                    visibleFrame: screen.visibleFrame,
                    canvas: OverlayLayout.pillCanvas,
                    bottomInset: OverlayLayout.pillBottomInset
                ),
                display: true
            )
        }
    }

    private func updateHitTesting() {
        guard let panel, panel.isVisible, interactiveRect != nil else {
            hitTestTimer?.invalidate()
            hitTestTimer = nil
            panel?.ignoresMouseEvents = true
            return
        }

        trackPointer()
        guard hitTestTimer == nil else { return }
        let timer = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.trackPointer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        hitTestTimer = timer
    }

    private func trackPointer() {
        guard let panel, NSEvent.pressedMouseButtons == 0 else { return }
        let isOverButtons = interactiveRect?.contains(NSEvent.mouseLocation) ?? false
        if panel.ignoresMouseEvents == isOverButtons {
            panel.ignoresMouseEvents = !isOverButtons
        }
    }

    private var interactiveRect: CGRect? {
        guard let panel, hideTask == nil else { return nil }
        return OverlayLayout.interactiveRect(
            style: presentation.style,
            status: presentation.status,
            notch: presentation.notch,
            panelFrame: panel.frame
        )
    }
}
