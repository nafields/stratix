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
        .background(StreamWindowBehavior(onEscape: {
            streamController.requestOverlayToggle()
        }))
    }
}

/// Hooks the hosting NSWindow: enters native full screen on first appearance and maps Esc
/// (pressed while this stream window is key) to the stream overlay toggle. A local event
/// monitor is used because SwiftUI's onExitCommand needs keyboard focus inside the view tree,
/// which the video surface never takes.
private struct StreamWindowBehavior: NSViewRepresentable {
    let onEscape: @MainActor () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onEscape: onEscape)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window else { return }
            context.coordinator.attach(to: window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onEscape = onEscape
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class Coordinator {
        var onEscape: @MainActor () -> Void
        private weak var window: NSWindow?
        private var keyMonitor: Any?

        init(onEscape: @escaping @MainActor () -> Void) {
            self.onEscape = onEscape
        }

        func attach(to window: NSWindow) {
            guard self.window == nil else { return }
            self.window = window
            if !window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
            }
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let isEscape = event.keyCode == 53
                let eventWindowNumber = event.windowNumber
                guard isEscape else { return event }
                let handled = MainActor.assumeIsolated { () -> Bool in
                    guard let self, eventWindowNumber == self.window?.windowNumber else { return false }
                    self.onEscape()
                    return true
                }
                return handled ? nil : event
            }
        }

        func detach() {
            if let keyMonitor {
                NSEvent.removeMonitor(keyMonitor)
            }
            keyMonitor = nil
        }
    }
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
