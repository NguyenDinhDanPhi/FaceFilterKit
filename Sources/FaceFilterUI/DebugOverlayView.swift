//
//  DebugOverlayView.swift
//  FaceFilterUI
//

#if os(iOS)
import CoreGraphics
import UIKit
import FaceFilterCore

/// Overlay debug: bounding box, landmark, anchor và khối đầu 3D của mặt.
public final class DebugOverlayView: UIView {

    /// Vẽ khối đầu đã khớp: 3 trục, điểm chuẩn, đỉnh đầu, sai số.
    public var showsHead = true {
        didSet { setNeedsDisplay() }
    }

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

            if showsHead, let head = face.head {
                drawHead(head, mapping: mapping, in: context)
            }

            let anchors: [FaceAnchor] = [.headTop, .forehead, .eyesCenter, .noseTip, .upperLip, .chin]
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

    private func drawHead(_ head: HeadPose, mapping: ViewMapping, in context: CGContext) {
        let origin = mapping.point(head.project(SIMD3<Float>.zero))
        let axes: [(SIMD3<Float>, UIColor)] = [
            (SIMD3<Float>(1, 0, 0), .red),
            (SIMD3<Float>(0, 1, 0), .green),
            (SIMD3<Float>(0, 0, 1), .cyan),
        ]
        for (axis, color) in axes {
            context.setStrokeColor(color.cgColor)
            context.move(to: origin)
            context.addLine(to: mapping.point(head.project(axis)))
            context.strokePath()
        }

        // Điểm chuẩn đã chiếu: xanh = khớp tốt, cam = sai số lớn.
        let good = head.fitError < 0.06
        context.setFillColor((good ? UIColor.systemGreen : UIColor.systemOrange).cgColor)
        for point in HeadModel.Point.allCases {
            let mapped = mapping.point(head.project(point))
            context.fillEllipse(in: CGRect(x: mapped.x - 2, y: mapped.y - 2, width: 4, height: 4))
        }

        let label = String(format: "err %.3f", head.fitError) as NSString
        label.draw(at: CGPoint(x: origin.x + 6, y: origin.y + 6),
                   withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 10, weight: .regular),
                                    .foregroundColor: UIColor.white])
    }
}
#endif
