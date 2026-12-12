import Foundation
import SwiftUI
import WarrenDesignSystem
import WarrenDomain

/// A row's activity age, kept current while the row is on screen.
struct WarrenDesktopActivityAgeText: View {
    let date: Date
    let color: Color

    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(WarrenDesktopActivityAge.label(since: date, now: context.date))
                .font(WarrenDesktopTreeTypography.age)
                .foregroundStyle(color)
                .fixedSize()
        }
        .accessibilityHidden(true)
    }
}

/// How long ago something was last active, in the sidebar's one form: `now`,
/// `5m`, `2h`, `3d`, `2w`, and then a date once it is older than five weeks.
enum WarrenDesktopActivityAge {
    static func label(since date: Date?, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let date else { return "" }
        let seconds = max(0, now.timeIntervalSince(date))
        let minute: Double = 60
        let hour = 60 * minute
        let day = 24 * hour
        let week = 7 * day
        switch seconds {
        case ..<minute: return "now"
        case ..<hour: return "\(Int(seconds / minute))m"
        case ..<day: return "\(Int(seconds / hour))h"
        case ..<week: return "\(Int(seconds / day))d"
        case ..<(6 * week): return "\(Int(seconds / week))w"
        default:
            let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
            return (sameYear ? Self.monthDay : Self.monthDayYear).string(from: date)
        }
    }

    private static let monthDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    private static let monthDayYear: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMM d, yyyy"
        return formatter
    }()

    /// The age as assistive technology reads it: whole words, and "just now"
    /// rather than "now ago".
    static func spokenLabel(since date: Date?, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let date else { return "" }
        let seconds = max(0, now.timeIntervalSince(date))
        let minute: Double = 60
        let hour = 60 * minute
        let day = 24 * hour
        let week = 7 * day
        func ago(_ value: Double, _ unit: String) -> String {
            let count = Int(value)
            return "\(count) \(unit)\(count == 1 ? "" : "s") ago"
        }
        switch seconds {
        case ..<minute: return "just now"
        case ..<hour: return ago(seconds / minute, "minute")
        case ..<day: return ago(seconds / hour, "hour")
        case ..<week: return ago(seconds / day, "day")
        case ..<(6 * week): return ago(seconds / week, "week")
        default: return "on \(label(since: date, now: now, calendar: calendar))"
        }
    }
}
