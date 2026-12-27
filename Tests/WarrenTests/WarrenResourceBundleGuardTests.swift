import XCTest

final class WarrenResourceBundleGuardTests: XCTestCase {
    /// SwiftPM's generated `Bundle.module` accessor only looks beside
    /// `Bundle.main.bundleURL` and at the build machine's absolute `.build`
    /// path, so calling it inside a packaged macOS `.app` (whose resource
    /// bundles live in `Contents/Resources`) traps in `fatalError` once the
    /// build directory is removed or on another Mac.
    func testProductionSwiftSourcesDoNotUseSwiftPMBundleModule() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // WarrenTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root

        var searchRoots: [URL] = [
            repositoryRoot.appendingPathComponent("Sources", isDirectory: true),
        ]

        let packagesRoot = repositoryRoot.appendingPathComponent("Packages", isDirectory: true)
        let packageDirs = try FileManager.default.contentsOfDirectory(
            at: packagesRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        for packageDir in packageDirs where packageDir.lastPathComponent != "Vendor" {
            let sourcesDir = packageDir.appendingPathComponent("Sources", isDirectory: true)
            if FileManager.default.fileExists(atPath: sourcesDir.path) {
                searchRoots.append(sourcesDir)
            }
        }

        var violations: [String] = []
        let fileManager = FileManager.default
        for root in searchRoots {
            guard let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }
            for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
                let contents = try String(contentsOf: fileURL, encoding: .utf8)
                for (index, rawLine) in contents.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                    let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
                    if trimmed.hasPrefix("//") || trimmed.hasPrefix("/*") || trimmed.hasPrefix("*") {
                        continue
                    }
                    let codePortion = rawLine.components(separatedBy: "//").first ?? ""
                    if codePortion.contains("Bundle.module") {
                        let relativePath = fileURL.path.replacingOccurrences(of: repositoryRoot.path + "/", with: "")
                        violations.append("\(relativePath):\(index + 1): \(trimmed)")
                    }
                }
            }
        }

        XCTAssertTrue(
            violations.isEmpty,
            "Production Swift sources must not call SwiftPM's Bundle.module (use a Contents/Resources-aware resolver instead):\n"
                + violations.joined(separator: "\n")
        )
    }
}
