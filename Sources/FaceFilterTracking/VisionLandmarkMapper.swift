//
//  VisionLandmarkMapper.swift
//  FaceFilterTracking
//

import CoreGraphics
import CoreMedia
import Foundation
import Vision
import FaceFilterCore

/// Đổi kết quả `VNFaceObservation` sang model của FaceFilterKit.
///
/// Vision trả tọa độ chuẩn hoá với gốc dưới-trái, y hướng lên; mapper lật sang
/// frame pixel space (gốc trên-trái, y xuống) mà toàn pipeline dùng.
///
/// Quy ước pose:
/// - `roll` tính từ đường nối hai mắt, dương = xoay theo chiều kim đồng hồ trên ảnh.
/// - `yaw` giữ dấu của Vision: dương = mặt quay sang phải ảnh.
/// - `pitch` đảo dấu của Vision (Vision dương = cúi xuống): dương = ngẩng lên.
public enum VisionLandmarkMapper {

    /// Map danh sách kết quả Vision, gán `FaceID` tạm theo thứ tự 1, 2, …
    public static func observations(from results: [VNFaceObservation],
                                    frameSize: CGSize) -> [FaceFilterCore.FaceObservation] {
        results.enumerated().map { index, result in
            observation(from: result,
                        id: FaceID(rawValue: index + 1),
                        frameSize: frameSize)
        }
    }

    /// Map một kết quả Vision.
    public static func observation(from result: VNFaceObservation,
                                   id: FaceID = FaceID(rawValue: 1),
                                   frameSize: CGSize) -> FaceFilterCore.FaceObservation {
        let landmarks = result.landmarks

        let leftEyePoints = pixelPoints(landmarks?.leftEye, frameSize: frameSize)
        let rightEyePoints = pixelPoints(landmarks?.rightEye, frameSize: frameSize)
        let leftEyebrowPoints = pixelPoints(landmarks?.leftEyebrow, frameSize: frameSize)
        let rightEyebrowPoints = pixelPoints(landmarks?.rightEyebrow, frameSize: frameSize)
        let nosePoints = pixelPoints(landmarks?.nose, frameSize: frameSize)
        let noseCrestPoints = pixelPoints(landmarks?.noseCrest, frameSize: frameSize)
        let outerLipsPoints = pixelPoints(landmarks?.outerLips, frameSize: frameSize)
        let innerLipsPoints = pixelPoints(landmarks?.innerLips, frameSize: frameSize)
        let faceContourPoints = pixelPoints(landmarks?.faceContour, frameSize: frameSize)
        let medianLinePoints = pixelPoints(landmarks?.medianLine, frameSize: frameSize)

        let leftEye = centroid(leftEyePoints)
        let rightEye = centroid(rightEyePoints)

        let roll: Double
        if let leftEye, let rightEye {
            roll = AngleMath.roll(from: leftEye, to: rightEye)
        } else {
            // Vision roll dương = ngược chiều kim đồng hồ; đổi sang quy ước của package.
            roll = -(result.roll?.doubleValue ?? 0)
        }

        let pose = facePose(rawYaw: result.yaw?.doubleValue ?? 0,
                            rawPitch: result.pitch?.doubleValue ?? 0,
                            roll: roll)

        let leftPupil = centroid(pixelPoints(landmarks?.leftPupil, frameSize: frameSize)) ?? leftEye
        let rightPupil = centroid(pixelPoints(landmarks?.rightPupil, frameSize: frameSize)) ?? rightEye

        let lipGeometry = mouthGeometry(points: outerLipsPoints, roll: pose.roll)
        let noseTip = extremePoint(points: nosePoints, axis: upAxis(roll: pose.roll), pickMaximum: false)
        let chin = extremePoint(points: faceContourPoints, axis: upAxis(roll: pose.roll), pickMaximum: false)

        var points: [FaceLandmark: CGPoint] = [:]
        points[.leftEye] = leftEye
        points[.rightEye] = rightEye
        points[.leftPupil] = leftPupil
        points[.rightPupil] = rightPupil
        points[.leftEyebrow] = centroid(leftEyebrowPoints)
        points[.rightEyebrow] = centroid(rightEyebrowPoints)
        points[.noseTip] = noseTip
        points[.noseBase] = midpoint(noseTip, lipGeometry.upperLip)
        points[.upperLip] = lipGeometry.upperLip
        points[.lowerLip] = lipGeometry.lowerLip
        points[.mouthCenter] = lipGeometry.center
        points[.mouthLeft] = lipGeometry.left
        points[.mouthRight] = lipGeometry.right
        points[.chin] = chin

        var regions: [FaceLandmark: [CGPoint]] = [:]
        regions[.leftEyeContour] = leftEyePoints
        regions[.rightEyeContour] = rightEyePoints
        regions[.leftEyebrowContour] = leftEyebrowPoints
        regions[.rightEyebrowContour] = rightEyebrowPoints
        regions[.noseContour] = nosePoints
        regions[.noseCrest] = noseCrestPoints
        regions[.outerLips] = outerLipsPoints
        regions[.innerLips] = innerLipsPoints
        regions[.faceContour] = faceContourPoints
        regions[.medianLine] = medianLinePoints
        regions = regions.filter { !$0.value.isEmpty }

        let boundingBox = pixelRect(fromNormalized: result.boundingBox, frameSize: frameSize)

        return FaceFilterCore.FaceObservation(id: id,
                               boundingBox: boundingBox,
                               landmarks: FaceLandmarks(points: points, regions: regions),
                               pose: pose,
                               confidence: result.confidence,
                               presence: 1,
                               trackedDuration: 0)
    }

    static func facePose(rawYaw: Double, rawPitch: Double, roll: Double) -> FacePose {
        FacePose(roll: AngleMath.normalize(roll),
                 yaw: rawYaw,
                 pitch: -rawPitch)
    }

    // MARK: - Private

    private static func pixelPoints(_ region: VNFaceLandmarkRegion2D?,
                                    frameSize: CGSize) -> [CGPoint] {
        guard let region else { return [] }
        return region.pointsInImage(imageSize: frameSize).map {
            CGPoint(x: $0.x, y: frameSize.height - $0.y)
        }
    }

    private static func pixelRect(fromNormalized rect: CGRect, frameSize: CGSize) -> CGRect {
        CGRect(x: rect.minX * frameSize.width,
               y: (1 - rect.maxY) * frameSize.height,
               width: rect.width * frameSize.width,
               height: rect.height * frameSize.height)
    }

    private static func centroid(_ points: [CGPoint]) -> CGPoint? {
        guard !points.isEmpty else { return nil }
        var sum = CGPoint.zero
        for point in points {
            sum.x += point.x
            sum.y += point.y
        }
        let count = CGFloat(points.count)
        return CGPoint(x: sum.x / count, y: sum.y / count)
    }

    private static func midpoint(_ a: CGPoint?, _ b: CGPoint?) -> CGPoint? {
        guard let a, let b else { return a ?? b }
        return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }

    private static func upAxis(roll: Double) -> CGVector {
        CGVector(dx: CGFloat(sin(roll)), dy: CGFloat(-cos(roll)))
    }

    private static func rightAxis(roll: Double) -> CGVector {
        CGVector(dx: CGFloat(cos(roll)), dy: CGFloat(sin(roll)))
    }

    private static func projection(_ point: CGPoint, onto axis: CGVector) -> CGFloat {
        point.x * axis.dx + point.y * axis.dy
    }

    private static func extremePoint(points: [CGPoint],
                                     axis: CGVector,
                                     pickMaximum: Bool) -> CGPoint? {
        guard !points.isEmpty else { return nil }
        return points.max { lhs, rhs in
            let l = projection(lhs, onto: axis)
            let r = projection(rhs, onto: axis)
            return pickMaximum ? l < r : l > r
        }
    }

    private struct MouthGeometry {
        var center: CGPoint?
        var upperLip: CGPoint?
        var lowerLip: CGPoint?
        var left: CGPoint?
        var right: CGPoint?
    }

    private static func mouthGeometry(points: [CGPoint], roll: Double) -> MouthGeometry {
        guard !points.isEmpty else { return MouthGeometry() }

        let up = upAxis(roll: roll)
        let right = rightAxis(roll: roll)
        let ups = points.map { projection($0, onto: up) }
        guard let minUp = ups.min(), let maxUp = ups.max() else {
            return MouthGeometry(center: centroid(points))
        }
        let span = max(maxUp - minUp, 0.0001)

        let upperPoints = points.filter { projection($0, onto: up) >= maxUp - span * 0.25 }
        let lowerPoints = points.filter { projection($0, onto: up) <= minUp + span * 0.2 }

        return MouthGeometry(center: centroid(points),
                             upperLip: centroid(upperPoints),
                             lowerLip: centroid(lowerPoints),
                             left: extremePoint(points: points, axis: right, pickMaximum: false),
                             right: extremePoint(points: points, axis: right, pickMaximum: true))
    }
}
