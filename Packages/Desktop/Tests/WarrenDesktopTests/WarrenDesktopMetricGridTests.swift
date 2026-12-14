import XCTest
import WarrenDesignSystem

/// Runtime layout metric invariants on the window grid.
final class WarrenDesktopMetricGridTests: XCTestCase {
    func testPublishedChromeMetricsSitOnTheGrid() {
        let measures: [(String, CGFloat)] = [
            ("windowInset", WarrenLayoutMetrics.windowInset),
            ("cardGap", WarrenLayoutMetrics.cardGap),
            ("cardRadius", WarrenLayoutMetrics.cardRadius),
            ("tabBarHeight", WarrenLayoutMetrics.tabBarHeight),
            ("paneHeaderHeight", WarrenLayoutMetrics.paneHeaderHeight),
            ("paneMinimumWidth", WarrenLayoutMetrics.paneMinimumWidth),
            ("paneMinimumHeight", WarrenLayoutMetrics.paneMinimumHeight),
            ("sidebarExpandedWidth", WarrenLayoutMetrics.sidebarExpandedWidth),
        ]
        for (name, value) in measures {
            XCTAssertTrue(
                WarrenWindowGrid.contains(value),
                "\(name) = \(value) is off the \(Int(WarrenWindowGrid.unit))pt grid"
            )
        }
    }

    func testCardInsetAndGutterAreTheSameMargin() {
        XCTAssertEqual(WarrenLayoutMetrics.windowInset, WarrenLayoutMetrics.cardGap)
        XCTAssertEqual(WarrenLayoutMetrics.windowInset, WarrenWindowGrid.inset)
        XCTAssertEqual(WarrenWindowGrid.hairline, 1)
    }
}
