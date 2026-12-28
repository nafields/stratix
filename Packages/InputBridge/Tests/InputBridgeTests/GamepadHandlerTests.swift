// GamepadHandlerTests.swift
// Exercises gamepad handler behavior.
//

import Testing
import GameController
import Foundation
import StratixModels
@testable import InputBridge

@MainActor
@Suite
struct GamepadHandlerTests {
    private func rumble(_ left: Float, _ right: Float = 0, trigger: Float = 0,
                        duration: UInt16 = 100) -> VibrationReport {
        VibrationReport(gamepadIndex: 0, leftMotorPercent: left, rightMotorPercent: right,
                        leftTriggerMotorPercent: trigger, rightTriggerMotorPercent: 0,
                        durationMs: duration, delayMs: 0, repeatCount: 0)
    }

    @Test
    func newReportReplacesEachMotorAndSilenceCancelsIt() {
        let playback = RumblePlayback()
        var running: [GCHapticsLocality: Float] = [:]
        var maximumCount = 0
        var starts = 0
        var stops = 0
        func apply(_ report: VibrationReport, gain: Float = 0.4) {
            playback.replace(with: report, intensity: gain, supported: [.leftHandle, .rightHandle]) { motor, level, _ in
                #expect(running[motor] == nil)
                running[motor] = level
                maximumCount = max(maximumCount, running.count)
                starts += 1
                return {
                    running.removeValue(forKey: motor)
                    stops += 1
                }
            }
        }

        for _ in 0..<100 { apply(rumble(1, 0.5)) }
        #expect(maximumCount == 2)
        #expect(running[.leftHandle] == 0.4)
        #expect(running[.rightHandle] == 0.2)
        apply(rumble(0, 1))
        #expect(running.count == 1)
        #expect(running[.leftHandle] == nil)
        apply(rumble(0))
        #expect(running.isEmpty)
        apply(rumble(1))
        apply(rumble(1), gain: 0)
        #expect(running.isEmpty)
        apply(rumble(1))
        apply(rumble(1, duration: 0))
        #expect(running.isEmpty)
        apply(rumble(1))
        playback.stop()
        playback.stop()
        #expect(starts == stops)
        #expect(running.isEmpty)
    }

    @Test
    func rumbleLimitsStrengthAndDurationWithoutPromotingTriggerEffects() {
        let playback = RumblePlayback()
        var motors: [GCHapticsLocality] = []
        var levels: [Float] = []
        var durations: [TimeInterval] = []
        func play(_ report: VibrationReport, supported: Set<GCHapticsLocality>) {
            playback.replace(with: report, intensity: 0.4, supported: supported) { motor, level, duration in
                motors.append(motor)
                levels.append(level)
                durations.append(duration)
                return {}
            }
        }

        play(rumble(0, trigger: 1), supported: [.default])
        play(rumble(0, trigger: 1), supported: [.leftHandle, .rightHandle])
        #expect(motors.isEmpty)
        play(rumble(0, trigger: 0.5), supported: [.leftTrigger, .rightTrigger])
        play(rumble(0.25, 0.5, trigger: 1), supported: [.handles])
        play(rumble(2.55, duration: .max), supported: [.default])
        #expect(motors == [.leftTrigger, .handles, .default])
        #expect(levels == [0.2, 0.2, 0.4])
        #expect(durations == [0.1, 0.1, 0.5])
    }

    @Test
    func triggerInterpretation_digitalFallbackForcesPressedToOne() {
        let handler = GamepadHandler(gamepadIndex: 0)
        var settings = ControllerSettings()
        settings.triggerInterpretationMode = .digitalFallback

        let resolved = handler.resolveTriggerRaw(
            rawValue: 0.0,
            isPressed: true,
            side: .left,
            settings: settings
        )

        #expect(resolved == 1.0)
    }

    @Test
    func triggerInterpretation_analogOnlyKeepsRawValue() {
        let handler = GamepadHandler(gamepadIndex: 0)
        var settings = ControllerSettings()
        settings.triggerInterpretationMode = .analogOnly

        let resolved = handler.resolveTriggerRaw(
            rawValue: 0.24,
            isPressed: true,
            side: .left,
            settings: settings
        )

        #expect(abs(resolved - 0.24) < 0.0001)
    }

    @Test
    func triggerInterpretation_autoDetectsDigitalFallbackFromPressedZero() {
        let handler = GamepadHandler(gamepadIndex: 0)
        var settings = ControllerSettings()
        settings.triggerInterpretationMode = .auto

        let resolved = handler.resolveTriggerRaw(
            rawValue: 0.0,
            isPressed: true,
            side: .left,
            settings: settings
        )

        #expect(resolved == 1.0)
    }

    @Test
    func triggerInterpretation_autoReturnsToAnalogWhenIntermediateTravelAppears() {
        let handler = GamepadHandler(gamepadIndex: 0)
        var settings = ControllerSettings()
        settings.triggerInterpretationMode = .auto

        _ = handler.resolveTriggerRaw(
            rawValue: 0.0,
            isPressed: true,
            side: .left,
            settings: settings
        )
        let resolved = handler.resolveTriggerRaw(
            rawValue: 0.42,
            isPressed: true,
            side: .left,
            settings: settings
        )

        #expect(abs(resolved - 0.42) < 0.0001)
    }
}
