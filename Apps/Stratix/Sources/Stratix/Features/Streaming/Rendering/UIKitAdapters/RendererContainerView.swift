// RendererContainerView.swift
// Defines the renderer container view used in the Streaming / UIKitAdapters surface.
//

#if WEBRTC_AVAILABLE && (canImport(UIKit) || canImport(AppKit)) && canImport(Metal)
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
import MetalKit

final class RendererContainerView: PlatformView {
    weak var mtkView: MTKView?
    weak var sampleBufferView: SampleBufferDisplayView?
    private var didLogFirstLayout = false

    #if canImport(UIKit)
    override func layoutSubviews() {
        super.layoutSubviews()
        layoutRendererViews()
    }
    #else
    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        layoutRendererViews()
    }
    #endif

    private func layoutRendererViews() {
        if let mtkView {
            mtkView.frame = bounds
            #if canImport(UIKit)
            mtkView.setNeedsLayout()
            #else
            mtkView.needsLayout = true
            #endif
        }
        if let sampleBufferView {
            sampleBufferView.frame = bounds
            #if canImport(UIKit)
            sampleBufferView.setNeedsLayout()
            sampleBufferView.layoutIfNeeded()
            #else
            sampleBufferView.needsLayout = true
            sampleBufferView.layoutSubtreeIfNeeded()
            #endif
        }
        if !didLogFirstLayout, window != nil {
            didLogFirstLayout = true
            let mtkWidth = Int(mtkView?.bounds.width ?? 0)
            let mtkHeight = Int(mtkView?.bounds.height ?? 0)
            streamLog("[StreamView] RendererContainerView first layout bounds=\(Int(bounds.width))x\(Int(bounds.height)) mtkView=\(mtkWidth)x\(mtkHeight)")
        }
    }
}
#endif
