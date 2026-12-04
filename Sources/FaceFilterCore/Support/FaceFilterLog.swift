//
//  FaceFilterLog.swift
//  FaceFilterCore
//

import Foundation
import os

/// Log nội bộ của package. Dùng `Logger` để log không chặn đường xử lý frame.
public enum FaceFilterLog {

    /// Subsystem dùng cho `os_log` / Console.app.
    public static let subsystem = "com.facefilterkit"

    private static let logger = Logger(subsystem: subsystem, category: "FaceFilterKit")

    public static func debug(_ message: @autoclosure () -> String) {
        let text = message()
        logger.debug("\(text, privacy: .public)")
    }

    public static func info(_ message: @autoclosure () -> String) {
        let text = message()
        logger.info("\(text, privacy: .public)")
    }

    public static func warning(_ message: @autoclosure () -> String) {
        let text = message()
        logger.warning("\(text, privacy: .public)")
    }

    public static func error(_ message: @autoclosure () -> String) {
        let text = message()
        logger.error("\(text, privacy: .public)")
    }
}
