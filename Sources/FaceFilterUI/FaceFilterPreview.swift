//
//  FaceFilterPreview.swift
//  FaceFilterUI
//

#if os(iOS)
import SwiftUI
import UIKit

/// Wrapper SwiftUI cho `FaceFilterPreviewView`.
public struct FaceFilterPreview: UIViewRepresentable {

    public let previewView: FaceFilterPreviewView

    public init(previewView: FaceFilterPreviewView) {
        self.previewView = previewView
    }

    public func makeUIView(context: Context) -> FaceFilterPreviewView {
        previewView
    }

    public func updateUIView(_ uiView: FaceFilterPreviewView, context: Context) {}
}
#endif
