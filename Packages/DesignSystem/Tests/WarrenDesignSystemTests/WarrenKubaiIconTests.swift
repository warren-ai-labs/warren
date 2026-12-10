import CoreGraphics
import XCTest
@testable import WarrenDesignSystem

final class WarrenKubaiIconTests: XCTestCase {
    func testAllKubaiIconsParseToNonEmptyFinitePaths() {
        XCTAssertGreaterThanOrEqual(WarrenKubaiIconName.allCases.count, 90)
        for icon in WarrenKubaiIconName.allCases {
            let segments = WarrenKubaiIconCatalog.segments(for: icon)
            XCTAssertFalse(segments.isEmpty, "Kubai icon \(icon.rawValue) has no path segments")
            var combinedNonEmpty = false
            for segment in segments {
                let cgPath = WarrenSVGPathParser.parse(segment.d)
                if !cgPath.isEmpty {
                    combinedNonEmpty = true
                    let box = cgPath.boundingBoxOfPath
                    XCTAssertTrue(box.origin.x.isFinite && box.origin.y.isFinite, "Non-finite origin for \(icon.rawValue)")
                    XCTAssertTrue(box.size.width.isFinite && box.size.height.isFinite, "Non-finite size for \(icon.rawValue)")
                }
            }
            XCTAssertTrue(combinedNonEmpty, "Kubai icon \(icon.rawValue) parsed to empty path")
        }
    }

    func testCommonSystemSymbolsResolveToKubaiIcons() {
        let requiredSymbols = [
            "magnifyingglass",
            "plus",
            "xmark",
            "checkmark",
            "pin.fill",
            "folder",
            "terminal",
            "gearshape",
            "chevron.down",
            "chevron.right",
            "arrow.triangle.branch",
            "arrow.clockwise",
            "bell.slash",
            "doc.on.doc",
            "exclamationmark.triangle",
            "globe",
            "cpu",
        ]
        for symbol in requiredSymbols {
            XCTAssertNotNil(
                WarrenKubaiIconCatalog.icon(forSystemName: symbol),
                "SF Symbol \(symbol) must map to a Kubai icon"
            )
        }
    }
}
