// MacStreamWindowView.swift
// Hosts the shared StreamView in its own window. StreamView's `dismiss` closes this window,
// and closing the window tears the stream down through StreamView.onDisappear.
//

import AppKit
import SwiftUI
import StratixCore
import XCloudAPI

struct MacStreamWindowView: View {
    let consoleID: String?

    @Environment(ConsoleController.self) private var consoleController
    @Environment(StreamController.self) private var streamController

    private var console: RemoteConsole? {
        guard let consoleID else { return nil }
        return consoleController.consoles.first { $0.serverId == consoleID }
    }

    var body: some View {
        Group {
            if let console {
                StreamControllerInputHost(onOverlayToggle: {
                    streamController.requestOverlayToggle()
                }) {
                    StreamView(context: .home(console: console))
                }
                .navigationTitle(console.deviceName)
            } else {
                ContentUnavailableView(
                    "Console Unavailable",
                    systemImage: "xbox.logo",
                    description: Text("Close this window and pick a console from the main window.")
                )
            }
        }
        .frame(minWidth: 640, minHeight: 360)
        .background(Color.black)
        .background(FullScreenOnAppear())
    }
}

/// Puts the hosting window into native full screen the first time it appears.
private struct FullScreenOnAppear: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window,
                  !window.styleMask.contains(.fullScreen) else { return }
            window.toggleFullScreen(nil)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// Menu commands for the active stream window.
struct StreamCommands: Commands {
    let streamController: StreamController

    var body: some Commands {
        CommandMenu("Stream") {
            Button("Toggle Stream Overlay") {
                streamController.requestOverlayToggle()
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
        }
    }
}
