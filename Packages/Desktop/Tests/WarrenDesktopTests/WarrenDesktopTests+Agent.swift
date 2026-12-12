import XCTest
import SwiftUI
import AppKit
import Combine
@testable import WarrenDesktop
import WarrenDesktopFixtures
import WarrenDesignSystem
import WarrenDomain
import WarrenClientCore
import WarrenObservation

extension WarrenDesktopTests {
    /// The plan's current entry stands in when the tool step alone cannot say
    /// what the Agent is doing.
    /// A running Agent with neither a tool step nor a plan keeps the last
    /// primary fact it showed, instead of swapping to a foreground command or
    /// the previous turn's past-tense summary.
    @MainActor
    func testTaskCreationSubmitPreventsDuplicatesAndExpandsReturnedID() async {
        let requestID = UUID()
        let started = expectation(description: "Task creation started")
        let fake = PausingTaskCreationFake(callExpectations: [started])
        let host = WarrenDomain.Host(name: "Task Host")
        let first = WarrenTask(hostID: host.id, name: "Delivery")
        let returned = WarrenTask(hostID: host.id, name: "Delivery")
        var tree = WarrenDesktopSidebarTreeState()
        var isPresented = true
        let coordinator = WarrenDesktopTaskCreationCoordinator(
            requestID: requestID,
            name: "Delivery",
            source: "tapd",
            externalID: "123",
            url: "https://tracker.example/tasks/123",
            onCreate: fake.create,
            onCreated: { taskID in
                WarrenDesktopTaskCreationPresentation.complete(
                    taskID: taskID,
                    tree: &tree,
                    onDismiss: { isPresented = false }
                )
            }
        )

        let submission = Task { await coordinator.submit() }
        await fulfillment(of: [started], timeout: 1)

        XCTAssertEqual(fake.callCount, 1)
        XCTAssertEqual(fake.requests, [WarrenDesktopTaskCreationRequest(
            requestID: requestID,
            name: "Delivery",
            source: "tapd",
            externalID: "123",
            url: "https://tracker.example/tasks/123"
        )])
        XCTAssertTrue(coordinator.isSubmitting)
        XCTAssertTrue(isPresented)

        await coordinator.submit()
        XCTAssertEqual(fake.callCount, 1)

        fake.succeed(returned.id)
        await submission.value

        XCTAssertFalse(coordinator.isSubmitting)
        XCTAssertFalse(isPresented)
        XCTAssertNotEqual(first.id, returned.id)
        XCTAssertFalse(tree.collapsedTaskIDs.contains(returned.id))
        XCTAssertTrue(tree.collapsedTaskIDs.isEmpty)
        XCTAssertFalse(tree.tasksCollapsed)
    }
    /// Claude, Codex, and OpenCode launch as a Conversation over ACP when the
    /// interface asks for it; every other preset ignores the choice.
    func testConversationLaunchUsesACPOnlyForSupportingPresets() {
        let presets = Dictionary(uniqueKeysWithValues: WarrenDesktopSessionPreset.pinned.map { ($0.id, $0) })

        XCTAssertEqual(
            WarrenDesktopSessionPreset.pinned.filter(\.supportsConversation).map(\.id),
            ["claude", "codex", "opencode"]
        )
        XCTAssertEqual(
            presets["claude"]?.resolvedRequest(commandOverride: "claude --model sonnet", conversation: true),
            TerminalSessionLaunchRequest(kind: .claude, agentHandler: "acp")
        )
        XCTAssertEqual(
            presets["codex"]?.resolvedRequest(commandOverride: "", conversation: false),
            .codex
        )
        XCTAssertEqual(
            presets["pi"]?.resolvedRequest(commandOverride: "", conversation: true),
            .pi
        )
        XCTAssertEqual(WarrenAgentInterface(storedValue: nil), .ask)
        XCTAssertEqual(WarrenAgentInterface(storedValue: "bogus"), .ask)
        XCTAssertEqual(WarrenAgentInterface(storedValue: "acp"), .acp)
    }
    func testTabTitleNamesAnAgentByItsKindWhenNoTitleIsSet() {
        let workspaceID = WorkspaceID()
        let sessionID = TerminalSessionID()
        let tab = ClientTab(
            id: "tab-2",
            title: "Codex",
            sessionID: sessionID,
            kind: .codex
        )
        let session = WarrenDesktopSession(
            id: sessionID,
            workspaceID: workspaceID,
            title: "Codex",
            kind: .codex,
            runtimeProcess: "codex",
            workingDirectory: "/Users/me/Workspace/superset"
        )

        XCTAssertEqual(
            WarrenDesktopTabTitle.displayTitle(
                tab: tab,
                session: session,
                workspace: nil
            ),
            "Codex"
        )
    }
    func testTabTitleKeepsManagedAgentPurposeWhenForegroundProcessIsShell() {
        let workspaceID = WorkspaceID()
        let sessionID = TerminalSessionID()
        let tab = ClientTab(
            id: "tab-codex-shell",
            title: "Codex",
            sessionID: sessionID,
            kind: .codex
        )
        let session = WarrenDesktopSession(
            id: sessionID,
            workspaceID: workspaceID,
            title: "Codex",
            kind: .codex,
            runtimeProcess: "zsh",
            workingDirectory: "/Users/me/Workspace/warren"
        )

        XCTAssertEqual(
            WarrenDesktopTabTitle.displayTitle(
                tab: tab,
                session: session,
                workspace: nil
            ),
            "Codex"
        )
    }
    func testRestoringSettingsPositionReturnsToThePreviousWorkspaceAndTab() {
        let fixture = WarrenDesktopFixture.preview
        let previous = WarrenDesktopNavigationState(
            selection: .workspace(fixture.groups[1].workspaces[0].id),
            selectedTabID: "tab-review"
        )
        let current = WarrenDesktopNavigationState(
            selection: .workspace(fixture.groups[0].workspaces[0].id),
            selectedTabID: "tab-main"
        )

        let restored = WarrenDesktopNavigationReducer.reduce(
            current,
            action: .restoreNavigation(previous),
            in: fixture.projection
        )

        XCTAssertEqual(restored.selection, previous.selection)
        XCTAssertEqual(restored.selectedTabID, previous.selectedTabID)
    }
    func testDeletingWorkspaceReturnsToTheMostRecentlyVisitedWorkspace() {
        let fixture = WarrenDesktopFixture.preview
        let workspaceA = fixture.groups[0].workspaces[0]
        let workspaceB = fixture.groups[1].workspaces[0]

        // 1. Visit workspace A
        let stateA = WarrenDesktopNavigationReducer.reduce(
            .init(),
            action: .selectWorkspace(workspaceA.id),
            in: fixture.projection
        )
        XCTAssertEqual(stateA.selection, .workspace(workspaceA.id))

        // 2. Jump to workspace B
        let stateB = WarrenDesktopNavigationReducer.reduce(
            stateA,
            action: .selectWorkspace(workspaceB.id),
            in: fixture.projection
        )
        XCTAssertEqual(stateB.selection, .workspace(workspaceB.id))

        // 3. Delete workspace B and reconcile with a projection that no longer has workspace B
        let deletedState = WarrenDesktopNavigationReducer.reduce(
            stateB,
            action: .deleteWorkspace(workspaceB.id, removeLocalWorktree: false),
            in: fixture.projection
        )

        let projectionWithoutB = WarrenDesktopProjection(
            host: fixture.host,
            groups: [fixture.groups[0]],
            sessions: fixture.sessions.filter { $0.workspaceID != workspaceB.id },
            tabs: fixture.tabs.filter { fixture.projection.workspaceID(forTabID: $0.id) != workspaceB.id }
        )

        let reconciled = WarrenDesktopNavigationReducer.reconcile(deletedState, with: projectionWithoutB)
        XCTAssertEqual(reconciled.selection, .workspace(workspaceA.id))
        XCTAssertEqual(reconciled.selectedTabID, "tab-main")
    }
    func testDeletingSessionReturnsToTheMostRecentlyVisitedTab() {
        let fixture = WarrenDesktopFixture.preview
        let workspaceID = fixture.groups[0].workspaces[0].id
        let session1 = WarrenDesktopSession(id: TerminalSessionID(), workspaceID: workspaceID, tabID: "tab-s1", title: "S1", kind: .shell)
        let session2 = WarrenDesktopSession(id: TerminalSessionID(), workspaceID: workspaceID, tabID: "tab-s2", title: "S2", kind: .shell)
        let tab1 = ClientTab(id: "tab-s1", title: "S1", sessionID: session1.id, kind: .shell)
        let tab2 = ClientTab(id: "tab-s2", title: "S2", sessionID: session2.id, kind: .shell)
        let projection = WarrenDesktopProjection(
            host: fixture.host,
            groups: fixture.groups,
            sessions: [session1, session2],
            tabs: [tab1, tab2],
            sessionWorkspaceIDs: [session1.id: workspaceID, session2.id: workspaceID],
            tabWorkspaceIDs: [tab1.id: workspaceID, tab2.id: workspaceID]
        )

        let s1 = WarrenDesktopNavigationReducer.reduce(.init(), action: .selectTab(tab1.id), in: projection)
        let s2 = WarrenDesktopNavigationReducer.reduce(s1, action: .selectTab(tab2.id), in: projection)
        XCTAssertEqual(s2.selectedTabID, tab2.id)

        let afterDeleteSession2 = WarrenDesktopNavigationReducer.reduce(s2, action: .deleteSession(session2.id), in: projection)
        XCTAssertEqual(afterDeleteSession2.selectedTabID, tab1.id)
    }
    /// A Host can report an attention payload alongside a lifecycle value that
    /// has not caught up yet. Reading the lifecycle first drew the quiet idle
    /// marker on the one Session that needed someone.
    func testAStaleReadyCarryingAttentionStillReadsAsActionable() {
        let fixture = WarrenDesktopFixture.preview
        let workspaceID = fixture.groups[0].workspaces[0].id
        let session = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: workspaceID,
            tabID: "stale",
            title: "Stale",
            kind: .claude,
            agentStatus: AgentStatus(
                activity: .ready,
                attention: AgentAttention(kind: .input, reason: "Which branch?")
            )
        )
        let projection = WarrenDesktopProjection(
            host: fixture.host,
            groups: fixture.groups,
            sessions: [session]
        )

        XCTAssertEqual(session.activityMark, .inputNeeded)
        XCTAssertEqual(projection.mark(in: workspaceID), .inputNeeded)
        XCTAssertEqual(session.activityMark?.tier, .actionable)
    }
    /// A shell that the Host bound to an Agent must be named and drawn as that
    /// provider. Reading only the durable launch kind made every Agent started
    /// inside a shell render as a plain terminal.
    func testSessionPresentationFollowsTheBoundAgentProvider() {
        let workspaceID = WorkspaceID()
        let boundShell = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: workspaceID,
            title: "Implement API",
            kind: .shell,
            agentProvider: .claude,
            activity: .working
        )
        XCTAssertEqual(boundShell.presentedKind, .claude)
        XCTAssertEqual(boundShell.kind, .shell, "The durable launch kind must not be rewritten")
        XCTAssertTrue(boundShell.isAgentSession)

        // A dedicated Agent Session keeps its own kind even if the Host also
        // reports a provider for it.
        let codex = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: workspaceID,
            title: "Review",
            kind: .codex,
            agentProvider: .claude
        )
        XCTAssertEqual(codex.presentedKind, .codex)

        let plainShell = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: workspaceID,
            title: "Shell",
            kind: .shell
        )
        XCTAssertEqual(plainShell.presentedKind, .shell)
        XCTAssertFalse(plainShell.isAgentSession)
    }
    /// The leaf names the provider and reports what the Session is actually
    /// doing: why an Agent is blocked, or what a plain shell is running. A
    /// shell with no Agent binding contributes no activity word.
    /// A long conversation's first-turn title drifts, so an Agent Session can be
    /// renamed from what it is about now. A shell has no conversation to read,
    /// and the Host decides when the action can run: it knows whether the Agent
    /// has exchanged a user and an assistant text and whether a title endpoint
    /// is configured.
    /// Turning the Sessions on while their projects are closed looks like the
    /// control did nothing, so it opens the projects that gained rows — and only
    /// those, since opening the rest would add empty depth.
}
