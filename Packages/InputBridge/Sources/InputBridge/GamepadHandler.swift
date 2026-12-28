// GamepadHandler.swift
// Defines gamepad handler.
//

import Foundation
import StratixModels
import GameController
import CoreHaptics

/// Stream-level shortcuts that the input layer can synthesize from controller chords.
public enum ShortcutAction: Sendable, Equatable {
    case toggleStatsHUD
    case toggleStreamMenu
    case disconnectStream
    case muteToggle
}

/// Describes a held-button combination that should emit a single shortcut action.
public struct ChordDefinition: Sendable {
    public let buttons: GamepadButtons
    public let holdDurationMs: Int
    public let action: ShortcutAction

    public init(buttons: GamepadButtons, holdDurationMs: Int, action: ShortcutAction) {
        self.buttons = buttons
        self.holdDurationMs = holdDurationMs
        self.action = action
    }
}

/// Tracks chord hold timing so one shortcut fires once per sustained press sequence.
public struct ChordRecognizer: Sendable {
    private var startedAt: [ShortcutAction: TimeInterval] = [:]
    private var fired: Set<ShortcutAction> = []
    public var definitions: [ChordDefinition]

    public init(definitions: [ChordDefinition]) {
        self.definitions = definitions
    }

    /// Evaluates the latest input frame and returns any newly triggered shortcut actions.
    public mutating func process(frame: GamepadInputFrame) -> [ShortcutAction] {
        var actions: [ShortcutAction] = []
        let now = ProcessInfo.processInfo.systemUptime

        for definition in definitions {
            let matched = frame.buttons.contains(definition.buttons)
            if matched {
                let start = startedAt[definition.action] ?? now
                startedAt[definition.action] = start
                let elapsedMs = Int((now - start) * 1000)
                if !fired.contains(definition.action) && elapsedMs >= max(0, definition.holdDurationMs) {
                    actions.append(definition.action)
                    fired.insert(definition.action)
                }
            } else {
                startedAt.removeValue(forKey: definition.action)
                fired.remove(definition.action)
            }
        }
        return actions
    }
}

/// Each report replaces the complete state of the four motors. Retain cancellation
/// handles only until the next update, even for a controller with a single actuator.
@MainActor
final class RumblePlayback {
    typealias Stop = @MainActor () -> Void
    private var active: [Stop] = []

    func stop() {
        for cancel in active { cancel() }
        active.removeAll(keepingCapacity: true)
    }

    func replace(
        with report: VibrationReport,
        intensity: Float,
        supported: Set<GCHapticsLocality>,
        start: (GCHapticsLocality, Float, TimeInterval) -> Stop?
    ) {
        stop()
        guard report.durationMs > 0, intensity.isFinite, intensity > 0 else { return }
        // A lost stop packet must not leave a motor running for seconds.
        let duration = Double(min(report.durationMs, 500)) / 1_000
        let gain = min(intensity, 1)
        func play(_ locality: GCHapticsLocality, _ level: Float) {
            guard level.isFinite, level > 0 else { return }
            let strength = min(level, 1) * gain
            guard strength > 0.01, let cancel = start(locality, strength, duration) else { return }
            active.append(cancel)
        }

        if supported.contains(.leftHandle) || supported.contains(.rightHandle) {
            if supported.contains(.leftHandle) { play(.leftHandle, report.leftMotorPercent) }
            if supported.contains(.rightHandle) { play(.rightHandle, report.rightMotorPercent) }
        } else {
            // Never turn trigger-only effects into whole-controller rumble.
            play(supported.contains(.handles) ? .handles : .default,
                 max(report.leftMotorPercent, report.rightMotorPercent))
        }
        if supported.contains(.leftTrigger) { play(.leftTrigger, report.leftTriggerMotorPercent) }
        if supported.contains(.rightTrigger) { play(.rightTrigger, report.rightTriggerMotorPercent) }
    }
}

// MARK: - Input Frame Builder from GCController

/// Reads physical gamepad state from GCExtendedGamepad and converts it
/// into the binary GamepadInputFrame used by the Xbox input protocol.
///
/// Mirrors gamepad.ts getGamepadState() and getDefaultFamepadFrame().
@MainActor
public final class GamepadHandler {

    enum TriggerSide {
        case left
        case right
    }

    private enum ResolvedTriggerMode {
        case analogOnly
        case digitalFallback
    }

    public let gamepadIndex: UInt8

    /// The physical GCController this handler drives. Used for haptics.
    /// Weak ref — the controller is owned by GameController framework.
    public weak var controller: GCController? {
        didSet {
            if oldValue !== controller {
                stopHaptics()
                hapticEnginesByLocality.removeAll()
            }
        }
    }
    private let rumble = RumblePlayback()

    /// Keep haptic engines alive per-locality; short-lived engines can drop pulses on some controllers.
    private var hapticEnginesByLocality: [String: CHHapticEngine] = [:]

    private var leftTriggerAutoMode: ResolvedTriggerMode = .analogOnly
    private var rightTriggerAutoMode: ResolvedTriggerMode = .analogOnly
    /// Runtime-tunable input preferences applied to trigger interpretation and haptic scaling.
    public var settings = ControllerSettings()

    public init(gamepadIndex: UInt8 = 0) {
        self.gamepadIndex = gamepadIndex
    }

    // MARK: - Read frame from GCExtendedGamepad

    /// Call this at ~60 Hz from a timer/display-link.
    /// Accepts a ControllerSettings value so user prefs (deadzone, invertY, swapAB,
    /// triggerSensitivity) are applied per-frame without any global state.
    public func readFrame(from gamepad: GCExtendedGamepad, settings: ControllerSettings = ControllerSettings()) -> GamepadInputFrame {
        var buttons = GamepadButtons()

        // Face buttons (default/original mapping)
        if gamepad.buttonA.isPressed { buttons.insert(.a) }
        if gamepad.buttonB.isPressed { buttons.insert(.b) }
        if gamepad.buttonX.isPressed { buttons.insert(.x) }
        if gamepad.buttonY.isPressed { buttons.insert(.y) }

        // Shoulders
        if gamepad.leftShoulder.isPressed  { buttons.insert(.leftShoulder) }
        if gamepad.rightShoulder.isPressed { buttons.insert(.rightShoulder) }

        // Thumbstick clicks
        if gamepad.leftThumbstickButton?.isPressed == true  { buttons.insert(.leftThumb) }
        if gamepad.rightThumbstickButton?.isPressed == true { buttons.insert(.rightThumb) }

        // D-pad
        if gamepad.dpad.up.isPressed    { buttons.insert(.dpadUp) }
        if gamepad.dpad.down.isPressed  { buttons.insert(.dpadDown) }
        if gamepad.dpad.left.isPressed  { buttons.insert(.dpadLeft) }
        if gamepad.dpad.right.isPressed { buttons.insert(.dpadRight) }

        // Menu / View
        let menuPressed = gamepad.buttonMenu.isPressed
        let viewPressed = gamepad.buttonOptions?.isPressed ?? false

        if menuPressed { buttons.insert(.menu) }
        if viewPressed { buttons.insert(.view) }

        // Swap A and B face buttons if the user configured it
        if settings.swapAB {
            let hasA = buttons.contains(.a)
            let hasB = buttons.contains(.b)
            if hasA  { buttons.insert(.b)  } else { buttons.remove(.b) }
            if hasB  { buttons.insert(.a)  } else { buttons.remove(.a) }
        }

        // Triggers (analog 0–1) scaled by triggerSensitivity.
        // A sensitivity of 0.5 means a half-pull already outputs 1.0 (hair trigger).
        let ltRaw = resolveTriggerRaw(
            rawValue: gamepad.leftTrigger.value,
            isPressed: gamepad.leftTrigger.isPressed,
            side: .left,
            settings: settings
        )
        let rtRaw = resolveTriggerRaw(
            rawValue: gamepad.rightTrigger.value,
            isPressed: gamepad.rightTrigger.isPressed,
            side: .right,
            settings: settings
        )
        let sensitivity = max(settings.triggerSensitivity, 0.01)
        let lt = min(ltRaw / sensitivity, 1.0)
        let rt = min(rtRaw / sensitivity, 1.0)

        // Thumbsticks with user-configured deadzone
        let lx = applyDeadzone(gamepad.leftThumbstick.xAxis.value, deadzone: settings.deadzone)
        // GameController uses up=+1, while browser Gamepad/xCloud uses up=-1.
        // Normalize to browser semantics first so the protocol matches the JS client.
        var ly = -applyDeadzone(gamepad.leftThumbstick.yAxis.value, deadzone: settings.deadzone)
        let rx = applyDeadzone(gamepad.rightThumbstick.xAxis.value, deadzone: settings.deadzone)
        var ry = -applyDeadzone(gamepad.rightThumbstick.yAxis.value, deadzone: settings.deadzone)

        // Optional user invert is applied after baseline normalization.
        if settings.invertY {
            ly = -ly
            ry = -ry
        }

        return GamepadInputFrame(
            gamepadIndex: gamepadIndex,
            buttons: buttons,
            leftThumb: SIMD2(lx, ly),
            rightThumb: SIMD2(rx, ry),
            triggers: SIMD2(lt, rt)
        )
    }

    private func applyDeadzone(_ value: Float, deadzone: Float) -> Float {
        let abs = Swift.abs(value)
        guard abs >= deadzone else { return 0 }
        let sign: Float = value >= 0 ? 1 : -1
        // Rescale remaining range to 0–1
        return sign * (abs - deadzone) / (1.0 - max(deadzone, 0.0001))
    }

    /// Resolves the outgoing trigger value according to the caller's compatibility mode.
    func resolveTriggerRaw(
        rawValue: Float,
        isPressed: Bool,
        side: TriggerSide,
        settings: ControllerSettings
    ) -> Float {
        let clampedRaw = max(0, min(rawValue, 1))

        switch settings.triggerInterpretationMode {
        case .analogOnly:
            return clampedRaw
        case .digitalFallback:
            return max(clampedRaw, isPressed ? 1.0 : 0.0)
        case .auto:
            return resolveAutoTriggerRaw(clampedRaw, isPressed: isPressed, side: side)
        }
    }

    /// Learns whether a trigger behaves like a true analog axis or only a digital button.
    private func resolveAutoTriggerRaw(_ raw: Float, isPressed: Bool, side: TriggerSide) -> Float {
        let digitalPressedEpsilon: Float = 0.02
        let analogEvidenceMin: Float = 0.05
        let analogEvidenceMax: Float = 0.95

        var mode = side == .left ? leftTriggerAutoMode : rightTriggerAutoMode

        // Intermediate analog travel is strong evidence that fallback should stay disabled.
        if raw > analogEvidenceMin && raw < analogEvidenceMax {
            mode = .analogOnly
        } else if isPressed && raw <= digitalPressedEpsilon {
            // Some digital-trigger controllers report pressed state without analog value.
            mode = .digitalFallback
        }

        if side == .left {
            leftTriggerAutoMode = mode
        } else {
            rightTriggerAutoMode = mode
        }

        switch mode {
        case .analogOnly:
            return raw
        case .digitalFallback:
            return max(raw, isPressed ? 1.0 : 0.0)
        }
    }

    // MARK: - Siri Remote as minimal gamepad

    /// Translate Siri Remote micro-gamepad to a minimal gamepad frame.
    /// Used when no physical controller is connected.
    public func readFrameFromMicroGamepad(_ micro: GCMicroGamepad) -> GamepadInputFrame {
        var buttons = GamepadButtons()
        if micro.buttonA.isPressed { buttons.insert(.a) }
        if micro.buttonX.isPressed { buttons.insert(.b) }
        if micro.dpad.up.isPressed    { buttons.insert(.dpadUp) }
        if micro.dpad.down.isPressed  { buttons.insert(.dpadDown) }
        if micro.dpad.left.isPressed  { buttons.insert(.dpadLeft) }
        if micro.dpad.right.isPressed { buttons.insert(.dpadRight) }
        if micro.buttonMenu.isPressed { buttons.insert(.menu) }

        return GamepadInputFrame(
            gamepadIndex: gamepadIndex,
            buttons: buttons,
            leftThumb: .zero,
            rightThumb: .zero,
            triggers: .zero
        )
    }

    // MARK: - Haptics / Rumble

    public func stopHaptics() {
        rumble.stop()
    }

    public func sendHaptics(from report: VibrationReport) {
        guard report.gamepadIndex == gamepadIndex else { return }
        guard let haptics = controller?.haptics else {
            stopHaptics()
            return
        }
        rumble.replace(
            with: report,
            intensity: settings.vibrationIntensity,
            supported: haptics.supportedLocalities
        ) { locality, strength, duration in
            let key = locality.rawValue
            do {
                let engine: CHHapticEngine
                if let existing = hapticEnginesByLocality[key] {
                    engine = existing
                } else {
                    guard let created = haptics.createEngine(withLocality: locality) else { return nil }
                    try created.start()
                    hapticEnginesByLocality[key] = created
                    engine = created
                }
                let event = CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: strength),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5)
                    ],
                    relativeTime: 0,
                    duration: duration
                )
                let pattern = try CHHapticPattern(events: [event], parameters: [])
                let player = try engine.makePlayer(with: pattern)
                try player.start(atTime: CHHapticTimeImmediate)
                return {
                    do {
                        try player.cancel()
                    } catch {
                        try? player.stop(atTime: CHHapticTimeImmediate)
                    }
                }
            } catch {
                // Recreate an interrupted engine on the next report.
                hapticEnginesByLocality[key] = nil
                return nil
            }
        }
    }

    // MARK: - Null frame (no input)

    /// Returns a neutral frame for idle polling when no buttons or sticks are active.
    public func idleFrame() -> GamepadInputFrame {
        GamepadInputFrame(
            gamepadIndex: gamepadIndex,
            buttons: [],
            leftThumb: .zero,
            rightThumb: .zero,
            triggers: .zero
        )
    }
}
