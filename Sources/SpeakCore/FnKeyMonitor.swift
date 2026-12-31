import AppKit
import Carbon.HIToolbox
import Foundation
import os

public enum FnShortcutAction: Equatable, Sendable {
    case none
    case beginPreCapture
    case confirmHoldRecording
    case pauseForPossibleDoubleTap
    case startLockedRecording
    case finishRecording(DictationTriggerMode)
    case cancelCapture
}

public enum FnShortcutState: Equatable, Sendable {
    case idle
    case fnDownPending(downAt: TimeInterval, chorded: Bool)
    case holdRecording
    case awaitingSecondTap(firstUpAt: TimeInterval)
    case lockedRecording(waitingInitialRelease: Bool)
    case waitingForFnRelease
}

public struct FnShortcutMachine: Sendable {
    public var holdThreshold: TimeInterval
    public var doubleTapWindow: TimeInterval
    public private(set) var state: FnShortcutState = .idle

    public init(holdThreshold: TimeInterval = 0.24, doubleTapWindow: TimeInterval = 0.38) {
        self.holdThreshold = holdThreshold
        self.doubleTapWindow = doubleTapWindow
    }

    public var isActivelyRecording: Bool {
        switch state {
        case .holdRecording, .lockedRecording:
            return true
        case .idle, .fnDownPending, .awaitingSecondTap, .waitingForFnRelease:
            return false
        }
    }

    public mutating func fnDown(at now: TimeInterval, hasOtherModifiers: Bool) -> FnShortcutAction {
        switch state {
        case .idle:
            if hasOtherModifiers {
                state = .waitingForFnRelease
                return .none
            }
            state = .fnDownPending(downAt: now, chorded: false)
            return .beginPreCapture

        case .awaitingSecondTap(let firstUpAt):
            if hasOtherModifiers {
                state = .waitingForFnRelease
                return .cancelCapture
            }
            if now - firstUpAt <= doubleTapWindow {
                state = .lockedRecording(waitingInitialRelease: true)
                return .startLockedRecording
            } else {
                state = .fnDownPending(downAt: now, chorded: false)
                return .beginPreCapture
            }

        case .lockedRecording(let waitingInitialRelease):
            if waitingInitialRelease {
                return .none
            }
            if hasOtherModifiers {
                return .none
            }
            state = .waitingForFnRelease
            return .finishRecording(.handsFree)

        case .fnDownPending, .holdRecording, .waitingForFnRelease:
            return .none
        }
    }

    public mutating func fnUp(at now: TimeInterval) -> FnShortcutAction {
        switch state {
        case .fnDownPending(let downAt, let chorded):
            if chorded {
                state = .idle
                return .none
            }
            if now - downAt >= holdThreshold {
                state = .idle
                return .finishRecording(.hold)
            }
            state = .awaitingSecondTap(firstUpAt: now)
            return .pauseForPossibleDoubleTap

        case .holdRecording:
            state = .idle
            return .finishRecording(.hold)

        case .lockedRecording(let waitingInitialRelease):
            if waitingInitialRelease {
                state = .lockedRecording(waitingInitialRelease: false)
            }
            return .none

        case .waitingForFnRelease:
            state = .idle
            return .none

        case .idle, .awaitingSecondTap:
            return .none
        }
    }

    public mutating func otherKeyPressed(isEscape: Bool) -> (FnShortcutAction, Bool) {
        switch state {
        case .fnDownPending(let downAt, let chorded):
            if !chorded {
                state = .fnDownPending(downAt: downAt, chorded: true)
                return (.cancelCapture, false)
            }
            return (.none, false)

        case .awaitingSecondTap:
            state = .idle
            return (.cancelCapture, false)

        case .holdRecording:
            if isEscape {
                state = .waitingForFnRelease
                return (.cancelCapture, true)
            }
            return (.none, false)

        case .lockedRecording(let waitingInitialRelease):
            if isEscape {
                state = waitingInitialRelease ? .waitingForFnRelease : .idle
                return (.cancelCapture, true)
            }
            return (.none, false)

        case .idle, .waitingForFnRelease:
            return (.none, false)
        }
    }

    public mutating func tickHoldThreshold(at now: TimeInterval) -> FnShortcutAction {
        guard case .fnDownPending(let downAt, let chorded) = state, !chorded else {
            return .none
        }
        if now - downAt >= holdThreshold - 0.005 {
            state = .holdRecording
            return .confirmHoldRecording
        }
        return .none
    }

    public mutating func tickDoubleTapTimeout(at now: TimeInterval) -> FnShortcutAction {
        guard case .awaitingSecondTap(let firstUpAt) = state else {
            return .none
        }
        if now - firstUpAt >= doubleTapWindow - 0.005 {
            state = .idle
            return .cancelCapture
        }
        return .none
    }

    public mutating func forceFinish() -> FnShortcutAction {
        switch state {
        case .holdRecording:
            state = .waitingForFnRelease
            return .finishRecording(.hold)
        case .lockedRecording(let waiting):
            state = waiting ? .waitingForFnRelease : .idle
            return .finishRecording(.handsFree)
        default:
            return .none
        }
    }

    public mutating func forceCancel() -> FnShortcutAction {
        switch state {
        case .holdRecording, .fnDownPending:
            state = .waitingForFnRelease
            return .cancelCapture
        case .lockedRecording(let waiting):
            state = waiting ? .waitingForFnRelease : .idle
            return .cancelCapture
        case .awaitingSecondTap:
            state = .idle
            return .cancelCapture
        case .idle, .waitingForFnRelease:
            return .none
        }
    }

    public mutating func reset() {
        state = .idle
    }
}

public final class FnKeyMonitor {
    public var onAction: ((FnShortcutAction) -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isPhysicalFnDown = false
    private var machine: FnShortcutMachine
    private var holdTimer: DispatchWorkItem?
    private var doubleTapTimer: DispatchWorkItem?

    private let recordingFlag = OSAllocatedUnfairLock(initialState: false)

    public private(set) var isRunning = false
    public private(set) var isActiveTap = false

    private static let fnKeyCodes: Set<Int64> = [63, 179]
    private static let escapeKeyCode: Int64 = 53
    private static let chordModifierMask: CGEventFlags = [
        .maskCommand,
        .maskControl,
        .maskAlternate,
        .maskShift,
    ]

    public init(holdThreshold: TimeInterval = 0.24, doubleTapWindow: TimeInterval = 0.38) {
        self.machine = FnShortcutMachine(
            holdThreshold: holdThreshold,
            doubleTapWindow: doubleTapWindow
        )
    }

    deinit {
        stop()
    }

    public func updateTimings(holdThreshold: TimeInterval, doubleTapWindow: TimeInterval) {
        machine.holdThreshold = holdThreshold
        machine.doubleTapWindow = doubleTapWindow
    }

    @discardableResult
    public func start() -> Bool {
        if isRunning { return true }

        let mask: CGEventMask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        var tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: Self.eventTapCallback,
            userInfo: userInfo
        )
        var active = true
        if tap == nil {
            active = false
            tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .listenOnly,
                eventsOfInterest: mask,
                callback: Self.eventTapCallback,
                userInfo: userInfo
            )
        }

        guard let createdTap = tap else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, createdTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: createdTap, enable: true)

        self.eventTap = createdTap
        self.runLoopSource = source
        self.isRunning = true
        self.isActiveTap = active
        return true
    }

    public func stop() {
        cancelTimers()
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isRunning = false
        isActiveTap = false
        isPhysicalFnDown = false
        machine.reset()
        recordingFlag.withLock { $0 = false }
    }

    public func forceFinish() {
        cancelTimers()
        let action = machine.forceFinish()
        syncRecordingFlag()
        emit(action)
    }

    public func forceCancel() {
        cancelTimers()
        let action = machine.forceCancel()
        syncRecordingFlag()
        emit(action)
    }

    private static let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }
        let monitor = Unmanaged<FnKeyMonitor>.fromOpaque(userInfo).takeUnretainedValue()

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = monitor.eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        let now = ProcessInfo.processInfo.systemUptime

        if type == .keyDown && keyCode == FnKeyMonitor.escapeKeyCode {
            let active = monitor.recordingFlag.withLock { $0 }
            if active {
                DispatchQueue.main.async {
                    monitor.handleKeyDown(keyCode: keyCode)
                }
                return nil
            }
        }

        if type == .flagsChanged {
            DispatchQueue.main.async {
                monitor.handleFlagsChanged(keyCode: keyCode, flags: flags, at: now)
            }
        } else if type == .keyDown {
            DispatchQueue.main.async {
                monitor.handleKeyDown(keyCode: keyCode)
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func handleFlagsChanged(keyCode: Int64, flags: CGEventFlags, at now: TimeInterval) {
        if Self.fnKeyCodes.contains(keyCode) {
            // fn only sends flagsChanged, so the flag distinguishes press from release.
            let nowFnDown = flags.contains(.maskSecondaryFn)
            guard nowFnDown != isPhysicalFnDown else { return }
            isPhysicalFnDown = nowFnDown

            if nowFnDown {
                let hasOtherMods = !flags.intersection(Self.chordModifierMask).isEmpty
                cancelDoubleTapTimer()
                let action = machine.fnDown(at: now, hasOtherModifiers: hasOtherMods)
                if case .fnDownPending = machine.state {
                    scheduleHoldTimer(delay: machine.holdThreshold)
                }
                syncRecordingFlag()
                emit(action)
            } else {
                cancelHoldTimer()
                let action = machine.fnUp(at: now)
                if case .awaitingSecondTap = machine.state {
                    scheduleDoubleTapTimer(delay: machine.doubleTapWindow)
                }
                syncRecordingFlag()
                emit(action)
            }
        } else if isPhysicalFnDown {
            let hasOtherMods = !flags.intersection(Self.chordModifierMask).isEmpty
            if hasOtherMods {
                let (action, _) = machine.otherKeyPressed(isEscape: false)
                cancelTimers()
                syncRecordingFlag()
                emit(action)
            }
        }
    }

    private func handleKeyDown(keyCode: Int64) {
        let isEsc = (keyCode == Self.escapeKeyCode)
        let (action, _) = machine.otherKeyPressed(isEscape: isEsc)
        if action != .none {
            cancelTimers()
            syncRecordingFlag()
            emit(action)
        }
    }

    private func scheduleHoldTimer(delay: TimeInterval) {
        cancelHoldTimer()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let action = self.machine.tickHoldThreshold(at: ProcessInfo.processInfo.systemUptime)
            self.syncRecordingFlag()
            self.emit(action)
        }
        holdTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func scheduleDoubleTapTimer(delay: TimeInterval) {
        cancelDoubleTapTimer()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let action = self.machine.tickDoubleTapTimeout(at: ProcessInfo.processInfo.systemUptime)
            self.syncRecordingFlag()
            self.emit(action)
        }
        doubleTapTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func cancelHoldTimer() {
        holdTimer?.cancel()
        holdTimer = nil
    }

    private func cancelDoubleTapTimer() {
        doubleTapTimer?.cancel()
        doubleTapTimer = nil
    }

    private func cancelTimers() {
        cancelHoldTimer()
        cancelDoubleTapTimer()
    }

    private func syncRecordingFlag() {
        let active = machine.isActivelyRecording
        recordingFlag.withLock { $0 = active }
    }

    private func emit(_ action: FnShortcutAction) {
        guard action != .none else { return }
        onAction?(action)
    }
}
