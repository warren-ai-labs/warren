import XCTest
@testable import WarrenDesktop
import WarrenDesignSystem

/// The workspace row's accessories are drawn in an overlay, which takes no
/// layout space, so the row has to inset its own content by their width or the
/// name and the activity marker are drawn underneath them.
final class WarrenDesktopWorkspaceRowAccessoryTests: XCTestCase {
    func testRowWithNoAccessoriesKeepsItsFullWidth() {
        XCTAssertEqual(
            WarrenDesktopWorkspaceRowAccessories.inset(showsTaskLink: false),
            0,
            "Insetting a row with nothing on its edge would truncate names for no reason."
        )
    }

    func testTaskLinkReservesItsOwnWidth() {
        let inset = WarrenDesktopWorkspaceRowAccessories.inset(showsTaskLink: true)

        XCTAssertEqual(
            inset,
            WarrenDesktopWorkspaceRowAccessories.taskLinkWidth + WarrenSpacing.compact
        )
    }
}
