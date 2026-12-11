// PlatformViewSupport.swift
// Maps the renderer stack's view-layer needs onto UIKit (tvOS) or AppKit (macOS), so the
// renderer coordinators and sample-buffer / Metal pipelines stay platform-neutral.
//

#if canImport(UIKit)
import UIKit

typealias PlatformView = UIView

extension UIView {
    /// Fills the view with an opaque color (UIKit draws `backgroundColor` directly).
    func stratixSetOpaqueBackground(_ color: CGColor) {
        backgroundColor = UIColor(cgColor: color)
        isOpaque = true
    }

    func stratixSetClearBackground() {
        backgroundColor = .clear
    }

    func stratixResizeWithSuperview() {
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
    }

    func stratixDisableUserInteraction() {
        isUserInteractionEnabled = false
    }

    /// Native pixel size of the screen hosting this view, when it is in a window.
    var stratixScreenNativeSize: CGSize? {
        guard let screen = window?.windowScene?.screen ?? window?.screen else { return nil }
        return screen.nativeBounds.size
    }

    /// Points-to-pixels scale for this view's current screen.
    var stratixDisplayScale: CGFloat {
        max(window?.screen.nativeScale ?? contentScaleFactor, 1)
    }
}

#elseif canImport(AppKit)
import AppKit

typealias PlatformView = NSView

extension NSView {
    /// Fills the view with an opaque color (AppKit views draw through their backing layer).
    func stratixSetOpaqueBackground(_ color: CGColor) {
        wantsLayer = true
        layer?.backgroundColor = color
        layer?.isOpaque = true
    }

    func stratixSetClearBackground() {
        wantsLayer = true
        layer?.backgroundColor = .clear
    }

    func stratixResizeWithSuperview() {
        autoresizingMask = [.width, .height]
    }

    /// AppKit views receive mouse events only if they hit-test; video views have no handlers,
    /// so there is nothing to disable.
    func stratixDisableUserInteraction() {}

    /// Native pixel size of the screen hosting this view, when it is in a window.
    var stratixScreenNativeSize: CGSize? {
        guard let screen = window?.screen ?? NSScreen.main else { return nil }
        let scale = screen.backingScaleFactor
        return CGSize(width: screen.frame.width * scale, height: screen.frame.height * scale)
    }

    /// Points-to-pixels scale for this view's current screen.
    var stratixDisplayScale: CGFloat {
        max(window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2, 1)
    }
}
#endif
