import XCTest
@testable import WarrenDesignSystem

final class WarrenInterfaceFontTests: XCTestCase {
    func testDefaultInterfaceFontPresetIsGeist() {
        XCTAssertEqual(WarrenInterfaceFontPreset.defaultValue, .geist)
        XCTAssertEqual(WarrenInterfaceFontPreset(storedValue: nil), .geist)
        XCTAssertEqual(WarrenInterfaceFontPreset(storedValue: "unknown"), .geist)
        XCTAssertEqual(WarrenInterfaceFontPreset.allCases, [.geist, .system, .custom])
    }

    func testPreferenceRoundTripsThroughUserDefaults() {
        let suiteName = "WarrenInterfaceFontTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertEqual(WarrenInterfaceFontPreference.load(from: defaults), .defaultValue)

        defaults.set(WarrenInterfaceFontPreset.system.rawValue, forKey: WarrenInterfaceFontPreference.presetKey)
        XCTAssertEqual(
            WarrenInterfaceFontPreference.load(from: defaults),
            WarrenInterfaceFontPreference(preset: .system, customFamily: "")
        )

        defaults.set(WarrenInterfaceFontPreset.custom.rawValue, forKey: WarrenInterfaceFontPreference.presetKey)
        defaults.set("  Helvetica Neue  ", forKey: WarrenInterfaceFontPreference.customFamilyKey)
        let loaded = WarrenInterfaceFontPreference.load(from: defaults)
        XCTAssertEqual(loaded.preset, .custom)
        XCTAssertEqual(loaded.customFamily, "Helvetica Neue")
        XCTAssertEqual(loaded.effectiveDisplayName, "Helvetica Neue")
    }

    @MainActor
    func testStoreUpdatesTypographyPreference() {
        let suiteName = "WarrenInterfaceFontStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            WarrenTypography.setInterfaceFont(.defaultValue)
        }

        let store = WarrenInterfaceFontStore(defaults: defaults)
        XCTAssertEqual(store.preference, .defaultValue)
        XCTAssertEqual(WarrenTypography.interfaceFont, .defaultValue)

        let custom = WarrenInterfaceFontPreference(preset: .custom, customFamily: "Avenir Next")
        store.update(custom)
        XCTAssertEqual(store.preference, custom)
        XCTAssertEqual(WarrenTypography.interfaceFont, custom)
    }
}
