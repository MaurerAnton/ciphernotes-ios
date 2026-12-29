// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Upstream: `dev.cipher.notes.utils.DateUtils`
public enum DateUtils {
    private static let fullFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM dd, yyyy HH:mm"
        return formatter
    }()

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        formatter.locale = Locale(identifier: "en_US")
        return formatter
    }()

    public static func formatRelative(
        timeMillis: Int64,
        nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) -> String {
        let targetDate = Date(timeIntervalSince1970: Double(timeMillis) / 1000.0)
        let nowDate = Date(timeIntervalSince1970: Double(nowMillis) / 1000.0)
        let deltaSeconds = targetDate.timeIntervalSince(nowDate)

        if abs(deltaSeconds) < 60 {
            return "Just now"
        }
        return relativeFormatter.localizedString(for: targetDate, relativeTo: nowDate)
    }

    public static func formatFull(timeMillis: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(timeMillis) / 1000.0)
        return fullFormatter.string(from: date)
    }
}
