import Foundation

public enum TimeFormatter {
    public static func durationString(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return "\(minutes):\(String(format: "%02d", seconds))"
    }

    public static func relativeDate(_ date: Date?) -> String {
        guard let date else { return "尚未掃描" }
        return RelativeDateTimeFormatter().localizedString(for: date, relativeTo: Date())
    }
}

