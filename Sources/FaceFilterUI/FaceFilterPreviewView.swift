//
//  FaceFilterPreviewView.swift
//  FaceFilterUI
//

#if os(iOS)
import AVFoundation
import CoreMedia
import CoreVideo
import UIKit
import FaceFilterCore

/// Sink enqueue sample buffer vào `AVSampleBufferDisplayLayer` từ queue pipeline.
public final class PreviewFrameSink: VideoFrameSink, @unchecked Sendable {

    private let displayLayer: AVSampleBufferDisplayLayer

    init(displayLayer: AVSampleBufferDisplayLayer) {
        self.displayLayer = displayLayer
    }

    public func consume(_ frame: VideoFrame) {
        guard let sampleBuffer = Self.makeSampleBuffer(from: frame) else { return }

        if displayLayer.status == .failed {
            displayLayer.flush()
        }
        displayLayer.enqueue(sampleBuffer)
    }

    public func flush() {
        displayLayer.flush()
    }

    private static func makeSampleBuffer(from frame: VideoFrame) -> CMSampleBuffer? {
        var formatDescription: CMFormatDescription?
        let formatStatus = CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: frame.pixelBuffer,
            formatDescriptionOut: &formatDescription
        )
        guard formatStatus == noErr, let formatDescription else { return nil }

        var timing = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: frame.timestamp,
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        let status = CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: frame.pixelBuffer,
            formatDescription: formatDescription,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        )
        guard status == noErr else { return nil }
        return sampleBuffer
    }
}

/// Preview hiển thị frame đã vẽ filter.
public final class FaceFilterPreviewView: UIView {

    public override class var layerClass: AnyClass {
        AVSampleBufferDisplayLayer.self
    }

    private var displayLayer: AVSampleBufferDisplayLayer {
        layer as! AVSampleBufferDisplayLayer
    }

    /// Sink để session đẩy frame vào. Preview mirror camera trước.
    public private(set) var sink: PreviewFrameSink!

    /// Camera trước hiển thị như gương. Không ảnh hưởng buffer trong pipeline.
    public var isMirrored: Bool = false {
        didSet {
            displayLayer.transform = isMirrored
                ? CATransform3DMakeScale(-1, 1, 1)
                : CATransform3DIdentity
        }
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        backgroundColor = .black
        displayLayer.videoGravity = .resizeAspectFill
        displayLayer.backgroundColor = UIColor.black.cgColor
        isUserInteractionEnabled = false
        sink = PreviewFrameSink(displayLayer: displayLayer)
    }

    public func flush() {
        sink?.flush()
    }
}
#endif
