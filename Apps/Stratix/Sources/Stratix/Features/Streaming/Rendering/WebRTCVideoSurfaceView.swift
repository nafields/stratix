// WebRTCVideoSurfaceView.swift
// Defines the web rtc video surface view used in the Features / Streaming surface.
//

import SwiftUI
import StratixCore

#if WEBRTC_AVAILABLE && (canImport(UIKit) || canImport(AppKit))
#if canImport(UIKit)
typealias PlatformViewRepresentable = UIViewRepresentable
#else
typealias PlatformViewRepresentable = NSViewRepresentable
#endif

/// Bridges the stream's renderer coordinator into a UIKit- or AppKit-backed video surface.
struct WebRTCVideoSurfaceView: PlatformViewRepresentable {
    let videoTrack: AnyObject?
    let attachmentCoordinator: RendererAttachmentCoordinator
    let callbacks: RendererAttachmentCoordinator.Callbacks
    @Environment(SettingsStore.self) private var settingsStore

    /// Derives the renderer configuration from the current settings store and callbacks.
    private var configuration: RendererAttachmentCoordinator.Configuration {
        .make(settingsStore: settingsStore, callbacks: callbacks)
    }

    /// Reuses the supplied attachment coordinator as the representable coordinator.
    func makeCoordinator() -> RendererAttachmentCoordinator {
        attachmentCoordinator
    }

    /// Creates the host container and installs the renderer stack into it.
    private func makeContainer(context: Context) -> PlatformView {
        let container = RendererContainerView()
        context.coordinator.install(in: container, configuration: configuration)
        context.coordinator.update(
            in: container,
            videoTrack: videoTrack,
            configuration: configuration
        )
        return container
    }

    /// Updates the host container when track or configuration state changes.
    private func updateContainer(_ view: PlatformView, context: Context) {
        context.coordinator.update(
            in: view,
            videoTrack: videoTrack,
            configuration: configuration
        )
    }

    #if canImport(UIKit)
    func makeUIView(context: Context) -> UIView {
        makeContainer(context: context)
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        updateContainer(uiView, context: context)
    }

    /// Clears renderer attachments when the surface is torn down.
    static func dismantleUIView(_ uiView: UIView, coordinator: RendererAttachmentCoordinator) {
        coordinator.clear()
    }
    #else
    func makeNSView(context: Context) -> NSView {
        makeContainer(context: context)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        updateContainer(nsView, context: context)
    }

    /// Clears renderer attachments when the surface is torn down.
    static func dismantleNSView(_ nsView: NSView, coordinator: RendererAttachmentCoordinator) {
        coordinator.clear()
    }
    #endif
}
#else
/// Fallback SwiftUI stub used when WebRTC or a native view framework is unavailable.
struct WebRTCVideoSurfaceView: View {
    let videoTrack: AnyObject?
    let attachmentCoordinator: AnyObject
    let callbacks: AnyObject

    var body: some View {
        Color.black
    }
}
#endif
