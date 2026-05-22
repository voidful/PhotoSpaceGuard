import Foundation
import os

/// Thin wrapper around os.Logger so services can be tested behind protocols later.
public enum AppLogger {
    public static let app = Logger(subsystem: "PhotoSpaceGuard", category: "App")
    public static let scanner = Logger(subsystem: "PhotoSpaceGuard", category: "Scanner")
    public static let deletion = Logger(subsystem: "PhotoSpaceGuard", category: "Deletion")
    public static let background = Logger(subsystem: "PhotoSpaceGuard", category: "Background")
}

