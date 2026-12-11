// StratixMacApp.swift
// macOS entry point: a small native shell (sign-in, console picker) around the shared
// StratixCore controller graph and the tvOS app's streaming surface (StreamView).
//

import SwiftUI
import StratixCore

@main
struct StratixMacApp: App {
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        WindowGroup("Stratix", id: MacSceneID.main) {
            MacRootView()
                .withStratixEnvironment(coordinator)
                .frame(minWidth: 560, minHeight: 420)
                .task {
                    await coordinator.onAppear()
                }
        }
        .defaultSize(width: 720, height: 520)
        .commands {
            StreamCommands(streamController: coordinator.streamController)
        }

        // One stream window per console; closing it ends the stream (StreamView.onDisappear).
        WindowGroup("Stream", id: MacSceneID.stream, for: String.self) { $consoleID in
            MacStreamWindowView(consoleID: consoleID)
                .withStratixEnvironment(coordinator)
        }
        .defaultSize(width: 1280, height: 720)
        .windowResizability(.contentMinSize)
    }
}

enum MacSceneID {
    static let main = "main"
    static let stream = "stream"
}

extension View {
    /// Injects the shared controller graph the same way the tvOS app's root scene does.
    func withStratixEnvironment(_ coordinator: AppCoordinator) -> some View {
        self
            .environment(coordinator.sessionController)
            .environment(coordinator.libraryController)
            .environment(coordinator.profileController)
            .environment(coordinator.consoleController)
            .environment(coordinator.streamController)
            .environment(coordinator.shellBootstrapController)
            .environment(coordinator.achievementsController)
            .environment(coordinator.inputController)
            .environment(coordinator.previewExportController)
            .environment(coordinator.settingsStore)
    }
}
