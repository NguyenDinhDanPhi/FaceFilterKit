//
//  DebugOverlayView.swift
//  FaceFilterUI
//

#if os(iOS)
import CoreGraphics
import UIKit
import FaceFilterCore

/// Overlay debug: bounding box, landmark và anchor của mặt.
public final class DebugOverlayView: UIView {

    public var showsLandmarks = true {
        didSet { setNeedsDisplay() }
    }

    public var showsRegions = true {
        didSet { setNeedsDisplay() }
    }

    private var faces: [FaceObservation] = []
    private var frameSize: CGSize = .zero

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isOpaque = false
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isOpaque = false
    }

    public func update(faces: [FaceObservation], frameSize: CGSize) {
        self.faces = faces
        self.frameSize = frameSize
        setNeedsDisplay()
    }

    public override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), !faces.isEmpty, frameSize.width > 0 else {
            return
        }

        let mapping = ViewMapping(frameSize: frameSize, viewSize: bounds.size, mode: .fill)
        context.setLineWidth(1.5)

        for face in faces {
            let box = mapping.rect(face.boundingBox)
            context.setStrokeColor(UIColor.yellow.cgColor)
            context.stroke(box)

            if showsRegions {
                context.setStrokeColor(UIColor.cyan.withAlphaComponent(0.8).cgColor)
                for (_, points) in face.landmarks.regions where points.count > 1 {
                    let path = UIBezierPath()
                    path.move(to: mapping.point(points[0]))
                    for point in points.dropFirst() {
                        path.addLine(to: mapping.point(point))
                    }
                    path.stroke()
                }
            }

            if showsLandmarks {
                context.setFillColor(UIColor.white.cgColor)
                for (_, point) in face.landmarks.points {
                    let mapped = mapping.point(point)
                    context.fillEllipse(in: CGRect(x: mapped.x - 1.5, y: mapped.y - 1.5,
                                                   width: 3, height: 3))
                }
            }

            let anchors: [FaceAnchor] = [.forehead, .eyesCenter, .noseTip, .upperLip, .chin]
            context.setStrokeColor(UIColor.green.cgColor)
            for anchor in anchors {
                guard let point = anchor.point(on: face) else { continue }
                let mapped = mapping.point(point)
                context.move(to: CGPoint(x: mapped.x - 4, y: mapped.y))
                context.addLine(to: CGPoint(x: mapped.x + 4, y: mapped.y))
                context.move(to: CGPoint(x: mapped.x, y: mapped.y - 4))
                context.addLine(to: CGPoint(x: mapped.x, y: mapped.y + 4))
                context.strokePath()
            }
        }
    }
}
#endif
