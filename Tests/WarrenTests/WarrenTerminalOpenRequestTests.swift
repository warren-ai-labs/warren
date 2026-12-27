import XCTest
@testable import Warren

final class WarrenTerminalOpenRequestTests: XCTestCase {
    func testParsesProjectWorkspaceAndSessionSelectors() throws {
        let request = try XCTUnwrap(
            WarrenTerminalOpenRequest(url: URL(
                string: "warren://terminal?project=Warren&workspace=feature&session=Claude%20Code"
            )!)
        )

        XCTAssertEqual(request.project, "Warren")
        XCTAssertEqual(request.workspace, "feature")
        XCTAssertEqual(request.session, "Claude Code")
        XCTAssertTrue(request.hasResourceTarget)
    }

    func testParsesResourceHostPathSelector() throws {
        let request = try XCTUnwrap(
            WarrenTerminalOpenRequest(url: URL(string: "warren://workspace/feature")!)
        )

        XCTAssertEqual(request.workspace, "feature")
        XCTAssertNil(request.project)
        XCTAssertNil(request.session)
    }

    func testParsesResourcePathFromTerminalHost() throws {
        let request = try XCTUnwrap(
            WarrenTerminalOpenRequest(url: URL(
                string: "warren://terminal/project/Warren/workspace/feature/session/Claude"
            )!)
        )

        XCTAssertEqual(request.project, "Warren")
        XCTAssertEqual(request.workspace, "feature")
        XCTAssertEqual(request.session, "Claude")
    }

    func testBareTerminalLinkHasNoResourceTarget() throws {
        let request = try XCTUnwrap(
            WarrenTerminalOpenRequest(url: URL(string: "warren://terminal")!)
        )

        XCTAssertFalse(request.hasResourceTarget)
    }

    func testIgnoresRemovedGroupSelector() throws {
        let request = try XCTUnwrap(
            WarrenTerminalOpenRequest(url: URL(string: "warren://terminal?group=Shell")!)
        )

        XCTAssertFalse(request.hasResourceTarget)
        XCTAssertNil(WarrenTerminalOpenRequest(url: URL(string: "warren://group/Shell")!))
    }

    func testRejectsUnknownURL() {
        XCTAssertNil(WarrenTerminalOpenRequest(url: URL(string: "https://example.com")!))
        XCTAssertNil(WarrenTerminalOpenRequest(url: URL(string: "warren://project")!))
        XCTAssertNil(WarrenTerminalOpenRequest(url: URL(string: "warren://unknown/thing")!))
        XCTAssertNil(WarrenTerminalOpenRequest(url: URL(string: "warren://open")!))
    }

    func testParsesOpenPathDeepLinkWithOptions() throws {
        let request = try XCTUnwrap(
            WarrenTerminalOpenRequest(url: URL(
                string: "warren://open?path=%2FUsers%2Falice%2Fmy%20notes&newTab=1&cmd=git%20status"
            )!)
        )

        XCTAssertTrue(request.hasPathTarget)
        XCTAssertFalse(request.hasResourceTarget)
        XCTAssertEqual(request.path, "/Users/alice/my notes")
        XCTAssertTrue(request.newTab)
        XCTAssertNil(request.split)
        XCTAssertEqual(request.command, "git status")

        let splitRequest = try XCTUnwrap(
            WarrenTerminalOpenRequest(url: URL(
                string: "warren://open?path=%2Ftmp%2Fwork&split=right"
            )!)
        )
        XCTAssertEqual(splitRequest.path, "/tmp/work")
        XCTAssertFalse(splitRequest.newTab)
        XCTAssertEqual(splitRequest.split, .right)
    }

    func testParsesFileURLForFinderOpenWith() throws {
        let request = try XCTUnwrap(
            WarrenTerminalOpenRequest(url: URL(fileURLWithPath: "/tmp/my folder"))
        )

        XCTAssertTrue(request.hasPathTarget)
        XCTAssertEqual(request.path, "/tmp/my folder")
        XCTAssertFalse(request.newTab)
        XCTAssertNil(request.split)
        XCTAssertNil(request.command)
    }
}
