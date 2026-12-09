//
//  HeadLandmarkExtractor.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Một cặp tương ứng: điểm khối đầu ↔ vị trí trên ảnh.
struct HeadCorrespondence: Sendable, Equatable {
    let point: HeadModel.Point
    let image: CGPoint
}

/// Lấy các cặp tương ứng 2D ↔ 3D từ landmark của một khuôn mặt.
///
/// Khoé mắt, cánh mũi, khoé miệng, đuôi lông mày lấy bằng điểm cực trị của
/// vùng contour theo trục ngang của mặt. Trái/phải gán theo **vị trí trên ảnh**
/// chứ không theo tên landmark, nên frame lật gương vẫn đúng.
enum HeadLandmarkExtractor {

    /// Ít nhất bấy nhiêu điểm mới khớp.
    static let minimumCount = 6

    static func correspondences(for face: FaceObservation) -> [HeadCorrespondence] {
        let landmarks = face.landmarks
        guard let pupilA = landmarks[.leftPupil] ?? landmarks[.leftEye],
              let pupilB = landmarks[.rightPupil] ?? landmarks[.rightEye] else {
            return []
        }
        let eyes = FaceGeometry.midpoint(pupilA, pupilB)

        // Trục "lên": mắt → miệng ổn định cả khi quay ngang; thiếu miệng thì
        // dùng roll.
        let up: CGVector
        if let mouth = landmarks[.mouthCenter] ?? landmarks[.upperLip],
           FaceGeometry.distance(eyes, mouth) > 1 {
            let length = FaceGeometry.distance(eyes, mouth)
            up = CGVector(dx: (eyes.x - mouth.x) / length, dy: (eyes.y - mouth.y) / length)
        } else {
            up = FaceGeometry.up(roll: face.pose.roll)
        }
        let right = CGVector(dx: -up.dy, dy: up.dx)
        func along(_ point: CGPoint) -> CGFloat { point.x * right.dx + point.y * right.dy }

        var result: [HeadCorrespondence] = []
        func add(_ point: HeadModel.Point, _ image: CGPoint?) {
            guard let image, image.x.isFinite, image.y.isFinite else { return }
            result.append(HeadCorrespondence(point: point, image: image))
        }

        let (leftPupil, rightPupil) = along(pupilA) <= along(pupilB) ? (pupilA, pupilB) : (pupilB, pupilA)
        add(.leftPupil, leftPupil)
        add(.rightPupil, rightPupil)

        // Viền mắt → khoé trong/ngoài.
        let eyeRegions = sortedPair(landmarks.region(.leftEyeContour),
                                    landmarks.region(.rightEyeContour),
                                    along: along)
        if let left = eyeRegions.left {
            add(.leftEyeOuter, extreme(left, along: along, maximum: false))
            add(.leftEyeInner, extreme(left, along: along, maximum: true))
        }
        if let right = eyeRegions.right {
            add(.rightEyeInner, extreme(right, along: along, maximum: false))
            add(.rightEyeOuter, extreme(right, along: along, maximum: true))
        }

        // Lông mày: giữa + đuôi.
        let browRegions = sortedPair(landmarks.region(.leftEyebrowContour),
                                     landmarks.region(.rightEyebrowContour),
                                     along: along)
        if let left = browRegions.left {
            add(.leftBrow, centroid(left))
            add(.leftBrowOuter, extreme(left, along: along, maximum: false))
        }
        if let right = browRegions.right {
            add(.rightBrow, centroid(right))
            add(.rightBrowOuter, extreme(right, along: along, maximum: true))
        }
        if browRegions.left == nil, browRegions.right == nil,
           let a = landmarks[.leftEyebrow], let b = landmarks[.rightEyebrow] {
            let (left, right) = along(a) <= along(b) ? (a, b) : (b, a)
            add(.leftBrow, left)
            add(.rightBrow, right)
        }

        let crest = landmarks.region(.noseCrest)
        if !crest.isEmpty {
            add(.noseBridge, extreme(crest, along: { $0.x * up.dx + $0.y * up.dy }, maximum: true))
        }
        add(.noseTip, landmarks[.noseTip])
        let nose = landmarks.region(.noseContour)
        if nose.count >= 3 {
            add(.leftAlar, extreme(nose, along: along, maximum: false))
            add(.rightAlar, extreme(nose, along: along, maximum: true))
        }

        let lips = landmarks.region(.outerLips)
        if lips.count >= 3 {
            add(.mouthLeft, extreme(lips, along: along, maximum: false))
            add(.mouthRight, extreme(lips, along: along, maximum: true))
        } else if let a = landmarks[.mouthLeft], let b = landmarks[.mouthRight] {
            let (left, right) = along(a) <= along(b) ? (a, b) : (b, a)
            add(.mouthLeft, left)
            add(.mouthRight, right)
        }
        add(.upperLip, landmarks[.upperLip])
        add(.lowerLip, landmarks[.lowerLip])
        add(.chin, landmarks[.chin])

        return result
    }

    // MARK: - Private

    private static func sortedPair(_ a: [CGPoint],
                                   _ b: [CGPoint],
                                   along: (CGPoint) -> CGFloat) -> (left: [CGPoint]?, right: [CGPoint]?) {
        switch (a.isEmpty, b.isEmpty) {
        case (true, true):
            return (nil, nil)
        case (false, true), (true, false):
            // Chỉ có một vùng: không biết chắc bên nào, bỏ qua.
            return (nil, nil)
        case (false, false):
            guard let ca = centroid(a), let cb = centroid(b) else { return (nil, nil) }
            return along(ca) <= along(cb) ? (a, b) : (b, a)
        }
    }

    private static func extreme(_ points: [CGPoint],
                                along: (CGPoint) -> CGFloat,
                                maximum: Bool) -> CGPoint? {
        points.max { lhs, rhs in
            maximum ? along(lhs) < along(rhs) : along(lhs) > along(rhs)
        }
    }

    private static func centroid(_ points: [CGPoint]) -> CGPoint? {
        guard !points.isEmpty else { return nil }
        var sum = CGPoint.zero
        for point in points {
            sum.x += point.x
            sum.y += point.y
        }
        return CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count))
    }
}
