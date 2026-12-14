import XCTest
import WarrenDesignSystem
@testable import WarrenDesktop
import WarrenDomain
import WarrenTransport

final class WarrenKubaiIconCoverageTests: XCTestCase {
    @MainActor
    func testAllDynamicDesktopIconProvidersMapToKubai() {
        for kind in [WarrenDesktopNotice.Kind.info, .warning, .error, .success] {
            let symbol = WarrenNoticeToneIcon.glyph(of: kind)
            XCTAssertNotNil(
                WarrenKubaiIconCatalog.icon(forSystemName: symbol),
                "Notice tone \(kind) glyph \(symbol) must resolve to a Kubai icon"
            )
        }

        for kind in [
            WarrenMarkdownAlertKind.note,
            .tip,
            .important,
            .warning,
            .caution,
        ] {
            XCTAssertNotNil(
                WarrenKubaiIconCatalog.icon(forSystemName: kind.symbol),
                "Markdown alert \(kind) symbol \(kind.symbol) must resolve to a Kubai icon"
            )
        }

        for kind in TerminalSessionKind.allCases {
            XCTAssertNotNil(
                WarrenKubaiIconCatalog.icon(forSystemName: kind.symbolName),
                "Session kind \(kind) symbol \(kind.symbolName) must resolve to a Kubai icon"
            )
        }

        for section in WarrenDesktopSettingsSection.allCases {
            XCTAssertNotNil(
                WarrenKubaiIconCatalog.icon(forSystemName: section.symbol),
                "Settings section \(section) symbol \(section.symbol) must resolve to a Kubai icon"
            )
        }

        let paletteKinds: [WarrenDesktopCommandPaletteSearch.Kind] = [
            .task(TaskID()),
            .project(ProjectID()),
            .workspace(WorkspaceID()),
            .session(TerminalSessionID()),
            .tab("tab-1"),
        ]
        for kind in paletteKinds {
            XCTAssertNotNil(
                WarrenKubaiIconCatalog.icon(forSystemName: kind.systemImage),
                "Command palette row \(kind) symbol \(kind.systemImage) must resolve to a Kubai icon"
            )
        }
    }
}
