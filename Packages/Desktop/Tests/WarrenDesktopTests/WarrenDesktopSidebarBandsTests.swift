import XCTest
@testable import WarrenDesktop
import WarrenDomain

final class WarrenDesktopSidebarBandsTests: XCTestCase {
    func testActivityAgeUsesTheSidebarsSingleForm() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 16, hour: 12))!
        func age(_ seconds: TimeInterval) -> String {
            WarrenDesktopActivityAge.label(since: now.addingTimeInterval(-seconds), now: now, calendar: calendar)
        }
        XCTAssertEqual(WarrenDesktopActivityAge.label(since: nil, now: now), "")
        XCTAssertEqual(age(10), "now")
        XCTAssertEqual(age(59), "now")
        XCTAssertEqual(age(5 * 60), "5m")
        XCTAssertEqual(age(3 * 3_600), "3h")
        XCTAssertEqual(age(2 * 86_400), "2d")
        XCTAssertEqual(age(8 * 86_400), "1w")
        XCTAssertEqual(age(15 * 86_400), "2w")
        XCTAssertEqual(age(35 * 86_400), "5w", "Five whole weeks is still a week count")
        XCTAssertEqual(age(42 * 86_400), "Sep 4", "Past five weeks the age becomes a date")
        let lastYear = calendar.date(from: DateComponents(year: 2025, month: 10, day: 3))!
        XCTAssertEqual(
            WarrenDesktopActivityAge.label(since: lastYear, now: now, calendar: calendar),
            "Oct 3, 2025",
            "A date from another year carries the year"
        )
    }

    func testActivityAgeHasAWholeWordSpokenForm() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 16, hour: 12))!
        func spoken(_ seconds: TimeInterval) -> String {
            WarrenDesktopActivityAge.spokenLabel(since: now.addingTimeInterval(-seconds), now: now, calendar: calendar)
        }
        XCTAssertEqual(WarrenDesktopActivityAge.spokenLabel(since: nil, now: now), "")
        XCTAssertEqual(spoken(10), "just now")
        XCTAssertEqual(spoken(60), "1 minute ago")
        XCTAssertEqual(spoken(5 * 60), "5 minutes ago")
        XCTAssertEqual(spoken(3 * 3_600), "3 hours ago")
        XCTAssertEqual(spoken(8 * 86_400), "1 week ago")
        XCTAssertEqual(spoken(42 * 86_400), "on Sep 4")
    }

    func testWorkspaceFallsBackToItsCreationForLastActivity() {
        let created = Date(timeIntervalSince1970: 100)
        let active = Date(timeIntervalSince1970: 200)
        var workspace = Workspace(projectID: ProjectID(), name: "w", path: "/tmp/w", createdAt: created)
        XCTAssertEqual(workspace.lastActiveAt, created)
        workspace.lastActivityAt = active
        XCTAssertEqual(workspace.lastActiveAt, active)
    }
}
