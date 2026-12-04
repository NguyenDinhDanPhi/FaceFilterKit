//
//  FaceFilterCameraView.swift
//  FaceFilterKit
//

#if os(iOS)
import SwiftUI
import FaceFilterCore
import FaceFilterUI

/// Preview SwiftUI đã nối sẵn vào session.
public struct FaceFilterCameraView: UIViewRepresentable {

    @ObservedObject private var session: FaceFilterSession

    public init(session: FaceFilterSession) {
        self.session = session
    }

    public func makeUIView(context: Context) -> FaceFilterPreviewView {
        session.makePreviewView()
    }

    public func updateUIView(_ uiView: FaceFilterPreviewView, context: Context) {
        uiView.isMirrored = session.cameraPosition == .front
    }
}
#endif
