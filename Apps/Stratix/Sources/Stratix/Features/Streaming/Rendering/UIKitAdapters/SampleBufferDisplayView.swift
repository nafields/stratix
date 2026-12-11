// SampleBufferDisplayView.swift
// Defines the sample buffer display view used in the Streaming / UIKitAdapters surface.
//

#if WEBRTC_AVAILABLE && (canImport(UIKit) || canImport(AppKit)) && canImport(AVFoundation)
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
@preconcurrency import AVFoundation

final class SampleBufferDisplayView: PlatformView {
    #if canImport(UIKit)
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }

    var displayLayer: AVSampleBufferDisplayLayer {
        layer as! AVSampleBufferDisplayLayer
    }
    #else
    // AppKit: back the view with an AVSampleBufferDisplayLayer (layer-backed via makeBackingLayer).
    let displayLayer = AVSampleBufferDisplayLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func makeBackingLayer() -> CALayer {
        displayLayer
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let scale = window?.backingScaleFactor {
            displayLayer.contentsScale = scale
        }
    }
    #endif

    var displayTargetDimensions: (width: Int?, height: Int?) {
        if let nativeSize = stratixScreenNativeSize {
            let width = Int(nativeSize.width.rounded())
            let height = Int(nativeSize.height.rounded())
            if width > 0, height > 0 {
                return (width, height)
            }
        }

        let scale = max(stratixDisplayScale, displayLayer.contentsScale, 1)
        let width = Int((bounds.width * scale).rounded())
        let height = Int((bounds.height * scale).rounded())
        return (
            width: width > 0 ? width : nil,
            height: height > 0 ? height : nil
        )
    }
}
#endif
