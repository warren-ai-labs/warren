import Foundation
import XCTest
@testable import Warren
import WarrenDesktop
import WarrenDomain
import WarrenTransport

final class WarrenMultiHostSidebarModelTests: XCTestCase {
    func testResolveAliasesPreservesDisplayOrderAndPrependsUnlistedCurrentHost() {
        let unlisted = WarrenMultiHostSidebarModel.resolveAliases(
            display: WarrenDisplayConfiguration(endpoints: ["dev", "dev", "prod"]),
            current: "local"
        )

        XCTAssertEqual(unlisted.aliases, ["local", "dev", "prod"])
        XCTAssertNil(unlisted.error)

        // Switching to a Host already in the sidebar keeps the configured
        // order so clicking a project never reorders the Host sections.
        let switched = WarrenMultiHostSidebarModel.resolveAliases(
            display: WarrenDisplayConfiguration(endpoints: ["local", "dev", "prod"]),
            current: "prod"
        )
        XCTAssertEqual(switched.aliases, ["local", "dev", "prod"])
        XCTAssertNil(switched.error)

        let legacy = WarrenMultiHostSidebarModel.resolveAliases(
            display: nil,
            current: "prod"
        )
        XCTAssertEqual(legacy.aliases, ["prod"])
        XCTAssertNil(legacy.error)
    }

    /// A Host whose route failed to come up is retried on its own, starting
    /// soon and backing off to a minute so a Mac left asleep costs little.
    func testFailedRouteRetriesBackOffToAMinute() {
        XCTAssertEqual(WarrenMultiHostSidebarModel.startRetryDelay(failures: 0), .seconds(5))
        XCTAssertEqual(WarrenMultiHostSidebarModel.startRetryDelay(failures: 1), .seconds(10))
        XCTAssertEqual(WarrenMultiHostSidebarModel.startRetryDelay(failures: 3), .seconds(40))
        XCTAssertEqual(WarrenMultiHostSidebarModel.startRetryDelay(failures: 4), .seconds(60))
        XCTAssertEqual(WarrenMultiHostSidebarModel.startRetryDelay(failures: 50), .seconds(60))
    }

    func testResolveAliasesFallsBackForMalformedOrFutureConfiguration() {
        let malformed = WarrenMultiHostSidebarModel.resolveAliases(
            display: WarrenDisplayConfiguration(endpoints: [" dev"]),
            current: "local"
        )
        XCTAssertEqual(malformed.aliases, ["local"])
        XCTAssertEqual(malformed.error, "The display endpoint set is invalid.")

        let future = WarrenMultiHostSidebarModel.resolveAliases(
            display: WarrenDisplayConfiguration(version: 2, endpoints: ["prod"]),
            current: "local"
        )
        XCTAssertEqual(future.aliases, ["local"])
        XCTAssertEqual(future.error, "Unsupported display configuration version 2.")
    }

    func testRosterRevisionPreventsOlderSnapshotFromReplacingNewerRoster() {
        let current = roster(revision: 4)

        XCTAssertFalse(WarrenMultiHostSidebarModel.shouldApplyRoster(
            roster(revision: 3),
            over: current
        ))
        XCTAssertTrue(WarrenMultiHostSidebarModel.shouldApplyRoster(
            roster(revision: 4),
            over: current
        ))
        XCTAssertTrue(WarrenMultiHostSidebarModel.shouldApplyRoster(
            roster(revision: 5),
            over: current
        ))
        XCTAssertFalse(WarrenMultiHostSidebarModel.shouldApplyRoster(
            roster(revision: nil),
            over: current
        ))
    }

    func testRosterProjectionRetainsTasksAndWorkspaceActivity() throws {
        let hostID = "00000000-0000-4000-8000-000000000001"
        let taskID = "00000000-0000-4000-8000-000000000002"
        let projectID = "00000000-0000-4000-8000-000000000003"
        let workspaceID = "00000000-0000-4000-8000-000000000004"
        let sessionID = "00000000-0000-4000-8000-000000000005"
        let roster = WarrenRemoteRoster(
            revision: 7,
            host: .init(id: hostID, name: "Build VPS"),
            tasks: [.init(id: taskID, name: "Release")],
            projects: [.init(id: projectID, name: "repository-a", path: "/srv/repository-a")],
            workspaces: [.init(
                id: workspaceID,
                projectID: projectID,
                taskID: taskID,
                name: "release/test",
                path: "/srv/repository-a"
            )],
            sessions: [.init(
                id: sessionID,
                workspaceID: workspaceID,
                title: "Codex",
                kind: "codex",
                lifecycle: "running",
                agentStatus: .init(activity: .working)
            )]
        )

        let projection = WarrenMultiHostSidebarModel.makeProjection(
            endpointID: "build",
            endpointLabel: "Build",
            roster: roster,
            connectionState: .attached,
            lastError: nil
        )
        let domainWorkspaceID = try XCTUnwrap(WorkspaceID(uuidString: workspaceID))

        XCTAssertEqual(projection.title, "Build · Build VPS")
        XCTAssertEqual(projection.tasks.map(\.name), ["Release"])
        XCTAssertEqual(projection.projectGroups.map(\.project.name), ["repository-a"])
        XCTAssertEqual(projection.projectGroups.first?.workspaces.map(\.name), ["release/test"])
        XCTAssertEqual(projection.activeWorkspaceIDs, [domainWorkspaceID])
        XCTAssertEqual(projection.workspaceActivitySummaries[domainWorkspaceID]?.activity, .working)
        XCTAssertEqual(projection.workspaceActivitySummaries[domainWorkspaceID]?.activeTabCount, 1)
    }

    /// The roster reports the provider bound to a shell Session. Dropping it
    /// made every Agent started inside a shell render as a plain terminal.
    func testRosterProjectionCarriesTheBoundAgentProviderIntoPresentation() throws {
        let hostID = "00000000-0000-4000-8000-000000000011"
        let projectID = "00000000-0000-4000-8000-000000000012"
        let workspaceID = "00000000-0000-4000-8000-000000000013"
        let sessionID = "00000000-0000-4000-8000-000000000014"
        let roster = WarrenRemoteRoster(
            revision: 1,
            host: .init(id: hostID, name: "Build VPS"),
            projects: [.init(id: projectID, name: "repository-a", path: "/srv/repository-a")],
            workspaces: [.init(
                id: workspaceID,
                projectID: projectID,
                name: "main",
                path: "/srv/repository-a"
            )],
            sessions: [.init(
                id: sessionID,
                workspaceID: workspaceID,
                title: "Implement API",
                kind: "shell",
                agentProvider: "claude",
                lifecycle: "running",
                agentStatus: .init(activity: .working)
            )]
        )

        let projection = WarrenMultiHostSidebarModel.makeProjection(
            endpointID: "build",
            endpointLabel: "Build",
            roster: roster,
            connectionState: .attached,
            lastError: nil
        )
        let domainWorkspaceID = try XCTUnwrap(WorkspaceID(uuidString: workspaceID))
        let session = try XCTUnwrap(projection.activeSessions(in: domainWorkspaceID).first)

        XCTAssertEqual(session.kind, .shell, "The durable launch kind must survive the roster")
        XCTAssertEqual(session.presentedKind, .claude)
        XCTAssertTrue(session.isAgentSession)
    }

    func testBackgroundHostProjectionListsStoppedSessionsConsistently() throws {
        let hostID = "00000000-0000-4000-8000-000000000021"
        let projectID = "00000000-0000-4000-8000-000000000022"
        let workspaceID = "00000000-0000-4000-8000-000000000023"
        let stoppedID = "00000000-0000-4000-8000-000000000024"
        let supersededID = "00000000-0000-4000-8000-000000000025"
        let runningID = "00000000-0000-4000-8000-000000000026"
        let closedID = "00000000-0000-4000-8000-000000000027"
        let roster = WarrenRemoteRoster(
            revision: 2,
            host: .init(id: hostID, name: "Build VPS"),
            projects: [.init(id: projectID, name: "repo", path: "/srv/repo")],
            workspaces: [.init(id: workspaceID, projectID: projectID, name: "main", path: "/srv/repo")],
            sessions: [
                .init(
                    id: stoppedID,
                    workspaceID: workspaceID,
                    title: "Codex",
                    kind: "codex",
                    lifecycle: "ended",
                    agentSessionID: "thread-1",
                    endReason: "runtimeMissing"
                ),
                .init(
                    id: supersededID,
                    workspaceID: workspaceID,
                    title: "Claude Code",
                    kind: "claude",
                    lifecycle: "ended",
                    agentSessionID: "thread-2",
                    endReason: "runtimeMissing"
                ),
                .init(
                    id: runningID,
                    workspaceID: workspaceID,
                    title: "Claude Code",
                    kind: "claude",
                    lifecycle: "running",
                    agentSessionID: "thread-2",
                    resumedFrom: supersededID
                ),
                .init(
                    id: closedID,
                    workspaceID: workspaceID,
                    title: "Shell",
                    kind: "shell",
                    lifecycle: "ended",
                    endReason: "userClosed"
                ),
            ]
        )

        let projection = WarrenMultiHostSidebarModel.makeProjection(
            endpointID: "build",
            endpointLabel: "Build",
            roster: roster,
            connectionState: .attached,
            lastError: nil
        )
        let domainWorkspaceID = try XCTUnwrap(WorkspaceID(uuidString: workspaceID))
        let listedIDs = projection.activeSessions(in: domainWorkspaceID).map(\.id.description)

        XCTAssertEqual(listedIDs, [stoppedID, runningID])
        let stopped = try XCTUnwrap(projection.activeSessions(in: domainWorkspaceID).first)
        XCTAssertTrue(stopped.isStopped)
        XCTAssertEqual(stopped.endReason, .runtimeMissing)
        XCTAssertEqual(stopped.stoppedAction, .resume)
    }

    @MainActor
    func testUnknownAndOverflowHostsDoNotReplaceTheActiveHostProjection() {
        let model = WarrenMultiHostSidebarModel()
        defer { model.stop() }

        let host = Host(name: "Local Mac")
        let project = Project(hostID: host.id, name: "local-project", rootPath: "/tmp/local-project")
        let activeProjection = WarrenDesktopProjection(
            host: host,
            groups: [.init(project: project)],
            connectionState: .attached
        )
        let aliases = ["local"] + (1...8).map { "missing-\($0)" }

        model.configure(
            display: WarrenDisplayConfiguration(endpoints: aliases),
            endpoints: [],
            activeEndpointID: "local",
            activeProjection: activeProjection,
            activeConnectionError: nil
        )

        XCTAssertEqual(model.projection.host(for: "local")?.projectGroups, activeProjection.groups)
        XCTAssertEqual(model.projection.host(for: "missing-1")?.connectionState, .failed)
        XCTAssertEqual(model.projection.host(for: "missing-8")?.connectionState, .disconnected)
        XCTAssertEqual(
            model.projection.host(for: "missing-8")?.lastError,
            "Sidebar connection limit reached."
        )
        XCTAssertEqual(
            model.configurationError,
            "Display endpoint missing-1 is not configured. Update the endpoint catalog and retry."
        )
    }

    @MainActor
    func testDisplayNamesApplyToLocalAndRemoteHostSections() {
        let model = WarrenMultiHostSidebarModel()
        defer { model.stop() }

        let host = Host(name: "Local Mac")
        let activeProjection = WarrenDesktopProjection(
            host: host,
            groups: [],
            connectionState: .attached
        )
        let remote = WarrenRemoteEndpointConfiguration(
            name: "prod",
            url: "http://127.0.0.1:1",
            token: "token"
        )

        model.configure(
            display: WarrenDisplayConfiguration(
                endpoints: ["local", "prod"],
                names: ["local": "Office Mac", "prod": "Production"]
            ),
            endpoints: [remote],
            activeEndpointID: "local",
            activeProjection: activeProjection,
            activeConnectionError: nil
        )

        XCTAssertEqual(model.projection.host(for: "local")?.endpointLabel, "Office Mac")
        XCTAssertEqual(model.projection.host(for: "local")?.title, "Office Mac · Local Mac")
        XCTAssertEqual(model.projection.host(for: "prod")?.endpointLabel, "Production")
    }

    @MainActor
    func testPromotingAHostNeitherMisfilesNorEmptiesEitherHostMidSwitch() {
        let model = WarrenMultiHostSidebarModel()
        defer { model.stop() }

        let host = Host(name: "Local Mac")
        let project = Project(hostID: host.id, name: "local-project", rootPath: "/tmp/local-project")
        let localProjection = WarrenDesktopProjection(
            host: host,
            groups: [.init(project: project)],
            connectionState: .attached
        )
        let remote = WarrenRemoteEndpointConfiguration(
            name: "prod",
            url: "http://127.0.0.1:1",
            token: "token"
        )
        let display = WarrenDisplayConfiguration(endpoints: ["local", "prod"])

        model.configure(
            display: display,
            endpoints: [remote],
            activeEndpointID: "local",
            activeProjection: localProjection,
            activeConnectionError: nil
        )

        // The selection moved to prod, but the interactive model still
        // publishes the local roster.
        model.configure(
            display: display,
            endpoints: [remote],
            activeEndpointID: "prod",
            activeProjection: localProjection,
            activeProjectionIsCurrent: false,
            activeConnectionError: nil
        )
        XCTAssertEqual(model.projection.hosts.map(\.endpointID), ["local", "prod"])
        XCTAssertEqual(model.projection.host(for: "prod")?.projectGroups, [])
        XCTAssertEqual(model.projection.host(for: "prod")?.connectionState, .connecting)
        XCTAssertEqual(model.projection.host(for: "local")?.projectGroups, localProjection.groups)
        XCTAssertEqual(model.projection.host(for: "local")?.connectionState.isConnected, false)

        // The interactive model then resets to an empty connecting projection.
        model.configure(
            display: display,
            endpoints: [remote],
            activeEndpointID: "prod",
            activeProjection: WarrenDesktopProjection
                .empty(host: Host(name: "prod"))
                .withConnectionState(.connecting),
            activeConnectionError: nil
        )
        XCTAssertEqual(model.projection.hosts.map(\.endpointID), ["local", "prod"])
        XCTAssertEqual(model.projection.host(for: "local")?.projectGroups, localProjection.groups)
    }

    private func roster(revision: UInt64?) -> WarrenRemoteRoster {
        WarrenRemoteRoster(
            revision: revision,
            host: .init(
                id: "00000000-0000-4000-8000-000000000099",
                name: "Test Host"
            )
        )
    }

    func testAnAttachedHostWithoutItsFirstRosterStaysConnecting() {
        let awaiting = WarrenMultiHostSidebarModel.makeProjection(
            endpointID: "studio",
            endpointLabel: "studio",
            roster: nil,
            connectionState: .attached,
            lastError: nil
        )
        XCTAssertEqual(
            WarrenMultiHostSidebarModel.connectingUntilRoster(awaiting).connectionState,
            .connecting
        )
        let failed = WarrenMultiHostSidebarModel.makeProjection(
            endpointID: "studio",
            endpointLabel: "studio",
            roster: nil,
            connectionState: .failed,
            lastError: "refused"
        )
        XCTAssertEqual(WarrenMultiHostSidebarModel.connectingUntilRoster(failed), failed)
    }

}
