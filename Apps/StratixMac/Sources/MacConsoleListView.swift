// MacConsoleListView.swift
// Lists the account's remote-play consoles and opens a stream window for the chosen one.
//

import SwiftUI
import StratixCore
import XCloudAPI

struct MacConsoleListView: View {
    @Environment(ConsoleController.self) private var consoleController
    @Environment(SessionController.self) private var sessionController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            content
        }
        .task {
            if consoleController.consoles.isEmpty {
                await consoleController.refresh()
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Your Consoles")
                .font(.title2.bold())
            Spacer()
            Button {
                Task { await consoleController.refresh() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .disabled(consoleController.isLoading)
            .keyboardShortcut("r", modifiers: .command)

            Button("Sign Out") {
                Task { await sessionController.signOut() }
            }
        }
        .padding(16)
    }

    @ViewBuilder
    private var content: some View {
        if consoleController.isLoading && consoleController.consoles.isEmpty {
            ProgressView("Finding consoles…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if consoleController.consoles.isEmpty {
            ContentUnavailableView {
                Label("No Consoles Found", systemImage: "xbox.logo")
            } description: {
                Text(consoleController.lastError
                     ?? "Turn on Remote Features on your Xbox (Settings › Devices & connections › Remote features) and set Power mode to Sleep.")
            } actions: {
                Button("Try Again") {
                    Task { await consoleController.refresh() }
                }
            }
        } else {
            List(consoleController.consoles, id: \.serverId) { console in
                MacConsoleRow(console: console) {
                    openWindow(id: MacSceneID.stream, value: console.serverId)
                }
            }
            .listStyle(.inset)
        }
    }
}

private struct MacConsoleRow: View {
    let console: RemoteConsole
    let onStream: () -> Void

    private var isOn: Bool {
        console.powerState.caseInsensitiveCompare("On") == .orderedSame
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "xbox.logo")
                .font(.system(size: 28))
                .foregroundStyle(.green)
                .frame(width: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(console.deviceName)
                    .font(.headline)
                HStack(spacing: 6) {
                    Text(console.consoleType)
                    Text("·")
                    Text(console.powerState)
                        .foregroundStyle(isOn ? .green : .secondary)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                if console.wirelessWarning {
                    Label("Console is on Wi-Fi; wired Ethernet streams more smoothly.", systemImage: "wifi.exclamationmark")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Spacer()

            Button("Stream", action: onStream)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(.vertical, 8)
    }
}
