import Foundation
import XCTest
import WarrenClientCore
@testable import WarrenDesktop
import WarrenDomain

final class WarrenDesktopDirectoryWorkspaceTests: XCTestCase {
    func testProjectionPartitionsStandaloneDirectoryWorkspaces() {
        let host = Host(name: "Mac")
        let project = Project(hostID: host.id, name: "warren", rootPath: "/repos/warren")
        let repoWorkspace = Workspace(
            projectID: project.id,
            kind: .root,
            name: "warren",
            path: "/repos/warren",
            branch: "main"
        )
        let dirWorkspace = Workspace(
            projectID: nil,
            kind: .directory,
            name: "notes",
            path: "/Users/alice/notes"
        )
        let session = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: dirWorkspace.id,
            tabID: "tab-dir",
            title: "Shell",
            kind: .shell,
            state: .attached,
            workingDirectory: "/Users/alice/notes"
        )
        let tab = ClientTab(id: "tab-dir", title: "Shell", sessionID: session.id, kind: .shell)

        let projection = WarrenDesktopProjection(
            host: host,
            projects: [project],
            workspaces: [repoWorkspace, dirWorkspace],
            sessions: [session],
            tabs: [tab]
        )

        XCTAssertEqual(projection.groups.count, 1)
        XCTAssertEqual(projection.groups[0].workspaces.map(\.id), [repoWorkspace.id])
        XCTAssertEqual(projection.standaloneWorkspaces.map(\.id), [dirWorkspace.id])
        XCTAssertEqual(projection.workspace(id: dirWorkspace.id), dirWorkspace)
        XCTAssertEqual(projection.allWorkspaces.map(\.id), [repoWorkspace.id, dirWorkspace.id])
        XCTAssertTrue(projection.reconciliationKey.workspaceIDs.contains(dirWorkspace.id))
        XCTAssertEqual(projection.activeSessions(in: dirWorkspace.id).map(\.id), [session.id])
    }

    func testProjectionWithOnlyStandaloneDirectoryWorkspaceReconcilesSelection() {
        let host = Host(name: "Mac")
        let dirWorkspace = Workspace(
            projectID: nil,
            kind: .directory,
            name: "~",
            path: "/Users/alice"
        )
        let projection = WarrenDesktopProjection(
            host: host,
            projects: [],
            workspaces: [dirWorkspace]
        )

        XCTAssertEqual(projection.firstWorkspace?.id, dirWorkspace.id)
        let initial = WarrenDesktopNavigationReducer.initial(for: projection)
        XCTAssertEqual(initial.selection, .workspace(dirWorkspace.id))

        let selected = WarrenDesktopNavigationReducer.reduce(
            initial,
            action: .selectWorkspace(dirWorkspace.id),
            in: projection
        )
        XCTAssertEqual(selected.selection, .workspace(dirWorkspace.id))
        XCTAssertTrue(selected.memory.workspaceByProjectID.isEmpty)
    }

    func testCommandPaletteIndexesStandaloneDirectoryWorkspaces() {
        let host = Host(name: "Mac")
        let dirWorkspace = Workspace(
            projectID: nil,
            kind: .directory,
            name: "scratchpad",
            path: "/Users/alice/scratchpad"
        )
        let projection = WarrenDesktopProjection(
            host: host,
            projects: [],
            workspaces: [dirWorkspace]
        )

        let matches = WarrenDesktopCommandPaletteSearch.results(
            for: "scratchpad",
            in: projection
        )
        XCTAssertTrue(matches.contains(where: { $0.kind == .workspace(dirWorkspace.id) }))
    }

    func testMultiHostSidebarLookupFindsStandaloneDirectoryWorkspace() {
        let dirWorkspace = Workspace(
            projectID: nil,
            kind: .directory,
            name: "ops",
            path: "/srv/ops"
        )
        let hostProjection = WarrenDesktopSidebarHostProjection(
            endpointID: "vps",
            endpointLabel: "VPS",
            connectionState: .attached,
            standaloneWorkspaces: [dirWorkspace]
        )
        let sidebar = WarrenDesktopSidebarProjection(hosts: [hostProjection], currentEndpointID: "vps")

        let found = sidebar.workspace(hostProjection.workspaceReference(dirWorkspace.id))
        XCTAssertEqual(found, dirWorkspace)
    }
}
