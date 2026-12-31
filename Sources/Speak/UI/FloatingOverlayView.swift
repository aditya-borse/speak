import AppKit
import Observation
import SpeakCore
import SwiftUI

@MainActor
@Observable
final class OverlayPresentation {
    var style: OverlayStyle = .dynamicNotch
    var status: OverlayStatus = .hidden
    var showsTranscript = false
    var isExpanded = false
    var notch = NotchGeometry(
        screenFrame: .zero,
        visibleFrame: .zero,
        safeAreaTop: 0,
        auxiliaryLeftWidth: nil,
        auxiliaryRightWidth: nil
    )
}

enum OverlayLayout {
    static let pillWidth: CGFloat = 272
    static let pillHeight: CGFloat = 36
    static let pillGap: CGFloat = 6
    static let pillTranscriptHeight: CGFloat = 78
    static let pillTranscriptPadding: CGFloat = 10
    static let pillBottomInset: CGFloat = 22
    private static let pillShadowMargin: CGFloat = 26

    static var pillCanvas: CGSize {
        CGSize(
            width: pillWidth + pillShadowMargin * 2,
            height: pillBottomInset + pillHeight + pillGap
                + pillTranscriptHeight + pillTranscriptPadding * 2 + pillShadowMargin
        )
    }

    static func pillSize(for status: OverlayStatus) -> CGSize {
        switch status {
        case .hidden, .recording:
            return CGSize(width: pillWidth, height: pillHeight)
        case .transcribing:
            return CGSize(width: 126, height: 32)
        case .downloading:
            return CGSize(width: pillWidth, height: 42)
        case .toast(let message, _):
            let text = toastTextSize(message, maxWidth: pillWidth - 28 - toastIconWidth)
            return CGSize(
                width: min(pillWidth, text.width + toastIconWidth + 28),
                height: text.height > 20 ? 48 : 34
            )
        }
    }

    // MARK: Notch

    static let notchFlare: CGFloat = 8
    static let notchTranscriptHeight: CGFloat = 68
    private static let notchWing: CGFloat = 88
    private static let notchShadowMargin: CGFloat = 24

    static func notchCanvas(_ notch: NotchGeometry) -> CGSize {
        CGSize(
            width: notch.closedWidth + (notchWing + notchFlare + notchShadowMargin) * 2,
            height: notch.closedHeight + notchTranscriptHeight + 16 + notchShadowMargin
        )
    }

    static func notchWingWidth(for status: OverlayStatus) -> CGFloat {
        switch status {
        case .hidden, .recording, .transcribing: return notchWing
        case .downloading: return 40
        case .toast: return 28
        }
    }

    static func notchDrawerHeight(for status: OverlayStatus, showsTranscript: Bool, notch: NotchGeometry) -> CGFloat {
        switch status {
        case .hidden, .transcribing:
            return 0
        case .recording:
            return showsTranscript ? notchTranscriptHeight + 16 : 0
        case .downloading:
            return 40
        case .toast(let message, _):
            let width = notch.closedWidth + notchWingWidth(for: status) * 2 - 32 - toastIconWidth
            return toastTextSize(message, maxWidth: width).height > 20 ? 48 : 32
        }
    }

    static func interactiveRect(
        style: OverlayStyle,
        status: OverlayStatus,
        notch: NotchGeometry,
        panelFrame: CGRect
    ) -> CGRect? {
        guard case .recording(let mode) = status else { return nil }
        switch style {
        case .dynamicNotch:
            return CGRect(
                x: panelFrame.midX + notch.closedWidth / 2,
                y: panelFrame.maxY - notch.closedHeight,
                width: notchWing,
                height: notch.closedHeight
            )
        case .bottomPill:
            guard mode != .hold else { return nil }
            return CGRect(
                x: panelFrame.midX - pillWidth / 2,
                y: panelFrame.minY + pillBottomInset,
                width: pillWidth,
                height: pillHeight
            )
        }
    }

    // MARK: Text measurement

    private static let toastIconWidth: CGFloat = 24

    private static func toastTextSize(_ message: String, maxWidth: CGFloat) -> CGSize {
        let bounds = (message as NSString).boundingRect(
            with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium)]
        )
        return CGSize(width: ceil(bounds.width) + 2, height: ceil(bounds.height))
    }
}

struct FloatingOverlayView: View {
    let appState: AppState
    let presentation: OverlayPresentation

    var body: some View {
        Group {
            switch presentation.style {
            case .dynamicNotch:
                NotchOverlay(appState: appState, presentation: presentation)
            case .bottomPill:
                PillOverlay(appState: appState, presentation: presentation)
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .tint(SpeakTheme.blue)
    }
}

// MARK: - Dynamic Notch

private struct NotchOverlay: View {
    let appState: AppState
    let presentation: OverlayPresentation

    var body: some View {
        let notch = presentation.notch
        let status = presentation.status
        let expanded = presentation.isExpanded
        let wing = OverlayLayout.notchWingWidth(for: status)
        let drawer = OverlayLayout.notchDrawerHeight(
            for: status,
            showsTranscript: presentation.showsTranscript,
            notch: notch
        )
        let bodyWidth = notch.closedWidth + wing * 2
        let bodyHeight = notch.closedHeight + drawer
        let topRadius = expanded ? OverlayLayout.notchFlare : 4
        let bottomRadius: CGFloat = expanded ? (drawer > 0 ? 18 : 12) : 8

        VStack(spacing: 0) {
            topRow(status: status, notch: notch, wing: wing)
                .frame(height: notch.closedHeight)
            drawerContent(status: status)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .frame(height: drawer, alignment: .top)
        }
        .frame(width: bodyWidth, height: bodyHeight, alignment: .top)
        .opacity(expanded ? 1 : 0)
        .frame(
            width: expanded ? bodyWidth + OverlayLayout.notchFlare * 2 : notch.closedWidth,
            height: expanded ? bodyHeight : notch.closedHeight,
            alignment: .top
        )
        .background(Color.black)
        .clipShape(NotchShape(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius))
        .overlay {
            NotchEdge(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius)
                .stroke(.white.opacity(expanded ? 0.08 : 0), lineWidth: 1)
        }
        .shadow(color: .black.opacity(expanded ? 0.32 : 0), radius: 9, y: 3)
        .opacity(expanded || notch.hasPhysicalNotch ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func topRow(status: OverlayStatus, notch: NotchGeometry, wing: CGFloat) -> some View {
        HStack(spacing: 0) {
            leftWing(status: status)
                .frame(width: wing)
            Color.clear
                .frame(width: notch.closedWidth)
            rightWing(status: status)
                .frame(width: wing)
        }
    }

    @ViewBuilder
    private func leftWing(status: OverlayStatus) -> some View {
        switch status {
        case .recording:
            HStack(spacing: 8) {
                ActiveDot()
                LiveWaveform(appState: appState, barCount: 12, maxHeight: 14)
            }
            .transition(.opacity)
        case .transcribing:
            BlueSpinner()
                .transition(.opacity)
        case .downloading:
            Image(systemName: "arrow.down")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(SpeakTheme.blue)
                .transition(.opacity)
        case .hidden, .toast:
            Color.clear
        }
    }

    @ViewBuilder
    private func rightWing(status: OverlayStatus) -> some View {
        switch status {
        case .recording(let mode):
            HStack(spacing: 4) {
                ElapsedTimer(appState: appState)
                    .frame(maxWidth: .infinity)
                OverlayIconButton(kind: .cancel) { appState.cancelFromUI() }
                if mode != .hold {
                    OverlayIconButton(kind: .finish) { appState.finishFromUI() }
                }
            }
            .padding(.trailing, 7)
            .transition(.opacity)
        case .transcribing:
            TranscribingLabel()
                .transition(.opacity)
        case .hidden, .downloading, .toast:
            Color.clear
        }
    }

    @ViewBuilder
    private func drawerContent(status: OverlayStatus) -> some View {
        switch status {
        case .recording where presentation.showsTranscript:
            LiveTranscriptView(appState: appState, height: OverlayLayout.notchTranscriptHeight)
                .transition(.opacity)
        case .downloading(let label, let fraction):
            DownloadRow(label: label, fraction: fraction)
                .transition(.opacity)
        case .toast(let message, let isError):
            ToastRow(message: message, isError: isError)
                .transition(.opacity)
        case .hidden, .recording, .transcribing:
            Color.clear
        }
    }
}

// MARK: - Minimal Bottom Pill

private struct PillOverlay: View {
    let appState: AppState
    let presentation: OverlayPresentation

    var body: some View {
        let status = presentation.status
        let expanded = presentation.isExpanded
        let size = OverlayLayout.pillSize(for: status)

        VStack(spacing: OverlayLayout.pillGap) {
            if case .recording = status, presentation.showsTranscript {
                LiveTranscriptView(appState: appState, height: OverlayLayout.pillTranscriptHeight)
                    .padding(.horizontal, 14)
                    .padding(.vertical, OverlayLayout.pillTranscriptPadding)
                    .frame(width: OverlayLayout.pillWidth)
                    .background(OverlaySurface(cornerRadius: 18))
                    .transition(
                        .opacity
                            .combined(with: .scale(scale: 0.94, anchor: .bottom))
                            .combined(with: .offset(y: 6))
                    )
            }

            pillContent(status: status)
                .frame(width: size.width, height: size.height)
                .background(OverlaySurface(cornerRadius: min(size.height / 2, 21)))
        }
        .scaleEffect(expanded ? 1 : 0.86, anchor: .bottom)
        .offset(y: expanded ? 0 : 8)
        .opacity(expanded ? 1 : 0)
        .padding(.bottom, OverlayLayout.pillBottomInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    @ViewBuilder
    private func pillContent(status: OverlayStatus) -> some View {
        switch status {
        case .hidden:
            Color.clear
        case .recording(let mode):
            HStack(spacing: 10) {
                ActiveDot()
                LiveWaveform(appState: appState, barCount: 27, maxHeight: 18, mirrored: true)
                    .frame(maxWidth: .infinity)
                ElapsedTimer(appState: appState)
                if mode != .hold {
                    HStack(spacing: 6) {
                        OverlayIconButton(kind: .cancel) { appState.cancelFromUI() }
                        OverlayIconButton(kind: .finish) { appState.finishFromUI() }
                    }
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, mode == .hold ? 14 : 8)
            .transition(.opacity)
        case .transcribing:
            HStack(spacing: 8) {
                BlueSpinner()
                TranscribingLabel()
            }
            .transition(.opacity)
        case .downloading(let label, let fraction):
            DownloadRow(label: label, fraction: fraction)
                .padding(.horizontal, 16)
                .transition(.opacity)
        case .toast(let message, let isError):
            ToastRow(message: message, isError: isError)
                .padding(.horizontal, 14)
                .transition(.opacity)
        }
    }
}

private struct OverlaySurface: View {
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape
            .fill(Color(white: 0.05).opacity(0.95))
            .overlay(shape.strokeBorder(.white.opacity(0.10), lineWidth: 1))
            .shadow(color: .black.opacity(0.32), radius: 10, y: 4)
    }
}
