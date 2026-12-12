import Foundation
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

    func testDesktopAndAppSourcesUseNoUnmappedOrDirectSFSymbols() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let scanRoots = [
            repoRoot.appendingPathComponent("Sources/Warren"),
            repoRoot.appendingPathComponent("Packages/Desktop/Sources/WarrenDesktop"),
        ]

        let directSFPattern = try NSRegularExpression(
            pattern: #"Image\(\s*systemName:|Label\([^,\n]+,\s*systemImage:|Button\([^,\n]+,\s*systemImage:|NSImage\(\s*systemSymbolName:"#
        )
        let symbolLiteralPatterns = try [
            #"WarrenKubaiIcon\(\s*systemName:\s*"([^"]+)""#,
            #"iconButton\(\s*"([^"]+)""#,
            #"\.symbol\(\s*"([^"]+)""#,
            #"systemImage:\s*"([^"]+)""#,
            #"symbolName:\s*"([^"]+)""#,
        ].map { try NSRegularExpression(pattern: $0) }
        let ternaryKubaiPattern = try NSRegularExpression(
            pattern: #"WarrenKubaiIcon\(\s*systemName:[^?\n]+\?\s*"([^"]+)"\s*:\s*"([^"]+)""#
        )

        var directViolations: [String] = []
        var unmappedViolations: [String] = []

        for root in scanRoots {
            guard let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: nil
            ) else { continue }
            for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
                let relPath = fileURL.path.replacingOccurrences(of: repoRoot.path + "/", with: "")
                let content = try String(contentsOf: fileURL, encoding: .utf8)
                let lines = content.components(separatedBy: .newlines)
                for (index, line) in lines.enumerated() {
                    let lineRange = NSRange(line.startIndex..., in: line)
                    if directSFPattern.firstMatch(in: line, range: lineRange) != nil {
                        directViolations.append("\(relPath):\(index + 1): \(line.trimmingCharacters(in: .whitespaces))")
                    }
                    for regex in symbolLiteralPatterns {
                        for match in regex.matches(in: line, range: lineRange) {
                            guard let symRange = Range(match.range(at: 1), in: line) else { continue }
                            let symbol = String(line[symRange])
                            if WarrenKubaiIconCatalog.icon(forSystemName: symbol) == nil {
                                unmappedViolations.append("\(relPath):\(index + 1): unmapped symbol '\(symbol)'")
                            }
                        }
                    }
                    for match in ternaryKubaiPattern.matches(in: line, range: lineRange) {
                        for group in 1...2 {
                            guard let symRange = Range(match.range(at: group), in: line) else { continue }
                            let symbol = String(line[symRange])
                            if WarrenKubaiIconCatalog.icon(forSystemName: symbol) == nil {
                                unmappedViolations.append("\(relPath):\(index + 1): unmapped ternary symbol '\(symbol)'")
                            }
                        }
                    }
                }
            }
        }

        XCTAssertTrue(
            directViolations.isEmpty,
            "Desktop/App views must render Kubai icons instead of direct SF Symbols:\n" + directViolations.joined(separator: "\n")
        )
        XCTAssertTrue(
            unmappedViolations.isEmpty,
            "All SF Symbol names passed to WarrenKubaiIcon must exist in WarrenKubaiIconCatalog:\n" + unmappedViolations.joined(separator: "\n")
        )
    }
}
