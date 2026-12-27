import XCTest
import GhosttyAdapter

final class TerminalDraggedPathsTests: XCTestCase {
    func testQuotesPlainAndSpecialPathsWithTrailingSpace() {
        XCTAssertEqual(
            TerminalDraggedPaths.quoteForPOSIXShell(["/tmp/shot.png"]),
            "/tmp/shot.png "
        )
        XCTAssertEqual(
            TerminalDraggedPaths.quoteForPOSIXShell(["/tmp/my shot.png", "/a/b"]),
            "'/tmp/my shot.png' /a/b "
        )
        XCTAssertEqual(
            TerminalDraggedPaths.quoteForPOSIXShell(["/tmp/it's.png"]),
            "'/tmp/it'\\''s.png' "
        )
        XCTAssertEqual(
            TerminalDraggedPaths.quoteForPOSIXShell(["/work/中文 O'Brien/notes.txt", "/work/a folder"]),
            "'/work/中文 O'\\''Brien/notes.txt' '/work/a folder' "
        )
        XCTAssertEqual(
            TerminalDraggedPaths.quoteForPOSIXShell(["/tmp/a,b.txt"]),
            "/tmp/a,b.txt "
        )
    }

    func testRejectsEmptyOrControlCharacterPaths() {
        XCTAssertNil(TerminalDraggedPaths.quoteForPOSIXShell([]))
        for unsafe in ["", "/work/a\nb", "/work/a\rb", "/work/\u{1B}[201~", "/work/\tfile", "/work/\u{7F}file"] {
            XCTAssertNil(TerminalDraggedPaths.quoteForPOSIXShell([unsafe]), "Expected rejection for \(unsafe.debugDescription)")
            XCTAssertNil(TerminalDraggedPaths.quoteForPOSIXShell(["/work/safe.txt", unsafe]))
        }
    }
}
