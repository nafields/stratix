// InputControllerTests.swift
// Exercises input controller behavior.
//

import Foundation
import Testing
@testable import StratixCore

@MainActor
@Suite(.serialized)
struct InputControllerTests {
    @Test
    func vibrationStartsLowerAndRespectsZeroAndSavedPreferences() {
        let name = UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SettingsStore(defaults: defaults)
        let input = InputController()
        input.updateControllerSettings(from: store)
        #expect(input.controllerSettings.vibrationIntensity == 0.4)
        #expect(!input.startupHapticsProbeEnabled(from: store))
        store.controller.vibrationIntensity = 0
        store.diagnostics.startupHapticsProbeEnabled = true
        input.updateControllerSettings(from: store)
        #expect(input.controllerSettings.vibrationIntensity == 0)
        #expect(!input.startupHapticsProbeEnabled(from: store))
        store.controller.vibrationIntensity = 0.65
        store.controller.vibrationEnabled = false
        input.updateControllerSettings(from: store)
        #expect(input.controllerSettings.vibrationIntensity == 0)
        #expect(!input.startupHapticsProbeEnabled(from: store))
        store.controller.vibrationEnabled = true
        let reopened = SettingsStore(defaults: defaults)
        input.updateControllerSettings(from: reopened)
        #expect(input.controllerSettings.vibrationIntensity == 0.65)
        #expect(input.startupHapticsProbeEnabled(from: reopened))
        reopened.controller.vibrationIntensity = .nan
        input.updateControllerSettings(from: reopened)
        #expect(input.controllerSettings.vibrationIntensity == 0)
        #expect(!input.startupHapticsProbeEnabled(from: reopened))
    }

    @Test
    func updateControllerSettings_clampsInvalidValues() {
        let suiteName = "InputControllerTests.updateControllerSettings.clampsInvalidValues"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defaults.set(0.0, forKey: "guide.controller_deadzone")
        defaults.set(0.0, forKey: "guide.trigger_sensitivity")
        defaults.set(2.5, forKey: "stratix.controller.vibrationIntensity")

        let settingsStore = SettingsStore(defaults: defaults)
        let controller = InputController()
        controller.updateControllerSettings(from: settingsStore)

        #expect(controller.controllerSettings.deadzone == 0.15)
        #expect(controller.controllerSettings.triggerSensitivity == 0.5)
        #expect(controller.controllerSettings.vibrationIntensity == 1.0)
    }

    @Test
    func startupHapticsProbeEnabled_readsTypedDiagnosticsSetting() {
        let suiteName = "InputControllerTests.startupHapticsProbeEnabled.readsTypedDiagnosticsSetting"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let settingsStore = SettingsStore(defaults: defaults)
        settingsStore.diagnostics.startupHapticsProbeEnabled = false
        let controller = InputController()

        #expect(controller.startupHapticsProbeEnabled(from: settingsStore) == false)
    }

    @Test
    func holdComboInterpreter_startSelectHoldFiresNexusTap() async {
        var commands: [HoldComboCommandInterpreter.Command] = []
        let interpreter = HoldComboCommandInterpreter(holdDurationMs: 40) { command in
            commands.append(command)
        }

        interpreter.update(startSelectPressed: true, l3r3Pressed: false)
        try? await Task.sleep(nanoseconds: 90_000_000)

        #expect(commands == [.nexusTap])
    }

    @Test
    func holdComboInterpreter_startSelectReleaseEarlyDoesNotFire() async {
        var commands: [HoldComboCommandInterpreter.Command] = []
        let interpreter = HoldComboCommandInterpreter(holdDurationMs: 80) { command in
            commands.append(command)
        }

        interpreter.update(startSelectPressed: true, l3r3Pressed: false)
        try? await Task.sleep(nanoseconds: 20_000_000)
        interpreter.update(startSelectPressed: false, l3r3Pressed: false)
        try? await Task.sleep(nanoseconds: 90_000_000)

        #expect(commands.isEmpty)
    }

    @Test
    func holdComboInterpreter_overlayMappedToL3R3Only() async {
        var commands: [HoldComboCommandInterpreter.Command] = []
        let interpreter = HoldComboCommandInterpreter(holdDurationMs: 40) { command in
            commands.append(command)
        }

        interpreter.update(startSelectPressed: true, l3r3Pressed: false)
        try? await Task.sleep(nanoseconds: 90_000_000)
        #expect(commands == [.nexusTap])

        commands.removeAll()
        interpreter.update(startSelectPressed: false, l3r3Pressed: false)
        interpreter.update(startSelectPressed: false, l3r3Pressed: true)
        try? await Task.sleep(nanoseconds: 90_000_000)

        #expect(commands == [.overlayToggle])
    }
}
