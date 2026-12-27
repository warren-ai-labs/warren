import XCTest
@testable import WarrenDesignSystem

final class WarrenDesignSystemResourcesTests: XCTestCase {
    func testLocateFindsTheBundleInsideTheFirstRootThatHasIt() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let bundleDirectory = root
            .appendingPathComponent(WarrenDesignSystemResources.bundleName, isDirectory: true)
        try FileManager.default.createDirectory(at: bundleDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let bundle = WarrenDesignSystemResources.locate(in: [nil, root])

        XCTAssertEqual(bundle?.bundleURL.standardizedFileURL, bundleDirectory.standardizedFileURL)
    }

    func testLocateReturnsNilInsteadOfTrappingWhenNoRootHasTheBundle() {
        let empty = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)

        XCTAssertNil(WarrenDesignSystemResources.locate(in: [empty, nil]))
    }

    func testTheRunningProcessResolvesAllBundledGeistFonts() {
        guard let bundle = WarrenDesignSystemResources.bundle else {
            XCTFail("Expected WarrenDesignSystemResources.bundle to resolve in tests")
            return
        }

        for name in ["Geist-Regular", "Geist-Medium", "Geist-SemiBold", "Geist-Bold"] {
            XCTAssertNotNil(
                bundle.url(forResource: name, withExtension: "ttf"),
                "Expected bundled font \(name).ttf to resolve"
            )
        }
    }
}
